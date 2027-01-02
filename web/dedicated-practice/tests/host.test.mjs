import test from 'node:test';
import assert from 'node:assert/strict';
import {spawnSync} from 'node:child_process';
import {bindObservedDedicatedPractice} from '../host.mjs';
import {hostWire as clueC} from '../../clue-loop/tests/host-wire.mjs';
import {hostWire as bridgeC} from '../../bridge-network/tests/host-wire.mjs';

const executable=process.env.PUZZLECORE_DEDICATED_HOST;
function command(op,family='',input=''){
  assert(executable,'Build actual dedicated registry host first.');
  const args=family?[op,family]:[op];
  const result=spawnSync(executable,args,{input,encoding:'utf8'});
  if(op==='record'&&result.status===3)return null;
  assert.equal(result.status,0,result.stderr);return result.stdout;
}
const transport={
  describe:()=>command('describe'),
  request:(family,text)=>{
    const r=command('request',family,text);
    assert.equal(r,(family==='clueLoopFence'?clueC:bridgeC)(text),'Raw dispatcher/C bytes differ.');
    return r;
  },
  validateRecord:(family,text)=>command('record',family,text)
};
const scope={product:'host-test',slot:'local',occurrence:'2027-01-02:practice'};
const identity=(family,difficulty='beginner')=>({family,schemaVersion:1,recipeVersion:1,difficulty,seed:'42'});
// Not an IndexedDB proof: conformance port deliberately controls actual
// acknowledgement and records the exact envelope sent to the real adapter.
function observed(initial=[],receipt=true){
  let history=structuredClone(initial),closed=false,calls=[];
  return {get history(){return structuredClone(history);},get fenced(){return closed;},calls,
    commit(args){
      calls.push(structuredClone(args));
      if(receipt==='throw')throw Error('unknown');
      if(receipt===true)history=structuredClone(args.next);
      return receipt;
    }, close(){closed=true;}};
}
const use=async (id,storage=observed(),extra={})=>bindObservedDedicatedPractice({scope,identity:id,transport,storage,...extra});
async function move(session,family){
  const c=session.controller;
  if(family==='clueLoopFence'){
    const edge=c.current.board.editableEdgeIDs[0];
    c.focus(edge);await c.mark(2);
  }else{c.focus(0);await c.setCount(1);}
}
test('both dedicated families and both actual qualified bands: native raw parity and exact accepted record',async()=>{
  for(const family of ['clueLoopFence','bridgeNetwork'])for(const band of ['beginner','easy']){
    const id=identity(family,band),storage=observed(),session=await use(id,storage);
    const c=session.controller;await c.open();
    assert.deepEqual(JSON.parse(session.record),{...id,history:[]});
    await move(session,family);
    assert.equal(storage.calls.length,1);
    assert.deepEqual(storage.calls[0],{occurrence:scope.occurrence,identity:id,previous:[],next:c.history});
    assert.deepEqual(JSON.parse(session.record),{...id,history:c.history});
    assert.equal(command('record',family,session.record),session.record);
    const other=family==='clueLoopFence'?'bridgeNetwork':'clueLoopFence';
    assert.equal(command('record',other,session.record),null);
    const reopened=await use(id,observed(c.history));
    assert.deepEqual((await reopened.controller.open()).board,c.current.board);
    await c.undo();assert.deepEqual(JSON.parse(session.record).history,[]);
    await move(session,family);await c.restart();
    assert.deepEqual(storage.history,[]);assert.equal(storage.calls.length,4);
    session.close();reopened.close();
  }
});
test('unknown family, downgraded identity, getters and mismatched registry/record fail closed',async()=>{
  for(const id of [identity('constructor'),identity('loopTree'),{...identity('bridgeNetwork'),schemaVersion:0},
    {...identity('clueLoopFence'),seed:'042'},identity('bridgeNetwork','cosmic')]){
    const storage=observed();await assert.rejects(use(id,storage));assert.equal(storage.calls.length,0);
  }
  let reads=0;
  const accessor={...scope};Object.defineProperty(accessor,'slot',{enumerable:true,get(){reads++;return 'another';}});
  await assert.rejects(use(identity('bridgeNetwork'),observed(),{scope:accessor}));assert.equal(reads,0);
  const bad=JSON.parse(transport.describe());bad.families[1].family=bad.families[0].family;
  await assert.rejects(use(identity('bridgeNetwork'),observed(),{transport:{...transport,describe:()=>JSON.stringify(bad)}}));
  const storage=observed([[99,2]]);
  await assert.rejects(use(identity('clueLoopFence'),storage));assert.equal(storage.calls.length,0);
  assert.equal(storage.fenced,true);
  await assert.rejects(use(identity('bridgeNetwork'),observed(),{transport:{...transport,validateRecord:(family,raw)=>raw+' '}}));
});
test('wrong-family engine replies never persist; false/unknown and disposed sessions require fresh observation',async()=>{
  for(const family of ['clueLoopFence','bridgeNetwork']){
    const id=identity(family);
    for(const receipt of [false,null,'throw']){
      const storage=observed([],receipt),session=await use(id,storage);
      await session.controller.open();await assert.rejects(move(session,family));
      assert.equal(storage.calls.length,1);assert.deepEqual(session.controller.history,[]);
      assert.throws(()=>session.record);await assert.rejects(session.controller.open());
      assert.equal(storage.calls.length,1);session.close();
    }
    const storage=observed(),session=await use(id,storage,{transport:{...transport,request:(family,text)=>{
      const raw=transport.request(family,text);
      return raw.replace('"family":"'+family+'"','"family":"'+(family==='bridgeNetwork'?'clueLoopFence':'bridgeNetwork')+'"');
    }}});
    await assert.rejects(session.controller.open());assert.equal(storage.calls.length,0);session.close();
    const freshStorage=observed(),fresh=await use(id,freshStorage);
    await fresh.controller.open();fresh.close();await assert.rejects(move(fresh,family));
    assert.equal(freshStorage.calls.length,0);assert.throws(()=>fresh.record);
  }
});

test('stale observed history and closing during candidate validation cannot start a storage write',async()=>{
  const id=identity('bridgeNetwork'),storage=observed();
  const session=await use(id,storage);await session.controller.open();
  // Represent another acknowledged history at the port boundary; the
  // protected browser adapter independently checks its real transaction.
  Object.defineProperty(storage,'history',{get:()=>[[0,2]]});
  await assert.rejects(move(session,'bridgeNetwork'));
  assert.equal(storage.calls.length,0);assert.throws(()=>session.record);
  session.close();
  let release,entered;
  const atValidation=new Promise(r=>{entered=r;});
  const receiptStorage=observed();
  const s=await use(id,receiptStorage,{transport:{...transport,validateRecord:(family,raw)=>{
    if(JSON.parse(raw).history.length===0)return transport.validateRecord(family,raw);
    entered();return new Promise(r=>{release=()=>r(transport.validateRecord(family,raw));});
  }}});
  await s.controller.open();
  const pending=move(s,'bridgeNetwork');await atValidation;
  s.close();release();await assert.rejects(pending);
  assert.equal(receiptStorage.calls.length,0);assert.throws(()=>s.record);
});
