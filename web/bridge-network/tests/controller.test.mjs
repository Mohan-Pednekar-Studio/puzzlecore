import test from 'node:test';
import assert from 'node:assert/strict';
import {createBridgeNetworkController} from '../controller.mjs';
import {supportsDirectControls,confirmBridgeRestart} from '../view.mjs';
import {hostWire} from './host-wire.mjs';
const identity={recipeVersion:1,difficulty:'beginner',seed:'42'}, occurrence='test:bridge:one';
const config=(extra={})=>({identity,occurrence,request:hostWire,commit:()=>true,...extra});
test('real native C: both bands, accepted count/undo/restart, immutable geometry and terminal replay',async()=>{
  for(const [difficulty,solution] of [['beginner',[1,2,1,1,1,0,2,1]],['easy',[2,1,1,1,1,1,2,1,0,1]]]){
    let saved=[],commits=0;
    const id={...identity,difficulty};
    const c=createBridgeNetworkController(config({identity:id,commit:({occurrence:scope,identity:actual,previous,next})=>{
      assert.equal(scope,occurrence);assert.deepEqual(actual,id);assert.deepEqual(previous,saved);saved=next;commits++;return true;
    }}));
    const root=await c.open();
    assert.equal(root.board.size,5);assert.equal(root.board.edges.length,solution.length);
    c.step(1);c.step(-1);assert.equal(commits,0);
    await c.setCount(2);assert.equal(c.current.board.counts[0],2);
    await c.setCount(1);await c.setCount(0);await c.undo();
    assert.equal(c.current.board.counts[0],1);await c.restart();assert.deepEqual(saved,[]);
    assert.deepEqual(c.current.board,root.board);
    for(let e=0;e<solution.length;e++) if(solution[e]>0){c.focus(e);await c.setCount(solution[e]);}
    assert.equal(c.current.board.solved,true);assert(c.current.board.legalCounts.every(a=>a.length===0));
    const reopened=createBridgeNetworkController(config({identity:id,history:saved}));
    assert.deepEqual((await reopened.open()).board,c.current.board);
    await assert.rejects(c.setCount(0),e=>e.code==='moveUnavailable');
    await c.undo();assert.equal(c.current.board.solved,false);
  }
  const max=createBridgeNetworkController(config({identity:{...identity,difficulty:'easy',seed:'18446744073709551615'}}));
  assert((await max.open()).board.edges.length>0);
});
test('immutable exact geometry/history/identity, no corrupted candidate reaches CAS',async()=>{
  for(const [code,alter] of [
    ['identityMismatch',r=>r.seed='43'],['historyMismatch',r=>r.history=[]],
    ['invalidResponse',r=>r.board.edges[0].to=r.board.edges[0].from],
    ['invalidResponse',r=>{const a=r.board.edges[0],b=r.board.edges[1];[a.from,b.from]=[b.from,a.from];[a.to,b.to]=[b.to,a.to];}],
    ['invalidResponse',r=>r.board.counts[0]=0],
    ['invalidResponse',r=>r.board.legalCounts[0]=[2]],
    ['invalidResponse',r=>r.board.islandConflicts=[99]],
    ['geometryMismatch',r=>r.board.islands[0].clue=r.board.islands[0].clue===1?2:1]
  ]){
    let commits=0;
    const c=createBridgeNetworkController(config({request:text=>{
      const raw=hostWire(text);if(JSON.parse(text).operation!=='setCount')return raw;
      const r=JSON.parse(raw);alter(r);return JSON.stringify(r);
    },commit:()=>{commits++;return true;}}));
    const prior=await c.open();await assert.rejects(c.setCount(2),e=>e.code===code);
    assert.deepEqual(c.current,prior);assert.equal(commits,0);
  }
  const duplicate=createBridgeNetworkController(config({request:text=>hostWire(text).replace('"family":','"family":"ignored","family":')}));
  await assert.rejects(duplicate.open(),e=>e.code==='invalidResponse');
});
test('CAS false/unknown and busy reentry; no stale progress accepted',async()=>{
  for(const receipt of [false,null,undefined,'throw']){
    let calls=0;const c=createBridgeNetworkController(config({commit:()=>{calls++;if(receipt==='throw')throw Error('lost');return receipt;}}));
    const prior=await c.open(),code=receipt===false?'commitRejected':'commitUnknown';
    await assert.rejects(c.setCount(2),e=>e.code===code);
    assert.deepEqual(c.current,prior);assert.equal(c.reloadReason,code);
    for(const action of [()=>c.setCount(1),()=>c.undo(),()=>c.restart(),()=>c.open()])await assert.rejects(action(),e=>e.code==='reloadRequired');
    assert.equal(calls,1);
  }
  let resolveCommit;
  const c=createBridgeNetworkController(config({commit:()=>new Promise(resolve=>{resolveCommit=resolve;})}));
  await c.open();const pending=c.setCount(2);
  while(!resolveCommit)await new Promise(r=>setImmediate(r));
  await assert.rejects(c.setCount(1),e=>e.code==='busy');
  assert.throws(()=>c.focus(1),e=>e.code==='busy');
  resolveCommit(true);assert.equal((await pending).board.counts[0],2);
});
test('actual engine crossing blocks and same-midpoint responsive direct control safety',async()=>{
  let witness=null,exact=false;
  for(let seed=0;seed<128&&(!witness||!exact);seed++){
    const c=createBridgeNetworkController(config({identity:{...identity,difficulty:'easy',seed:String(seed)}}));
    const scene=(await c.open()).board;
    const centers=scene.edges.map(({from,to})=>[(scene.islands[from].column+scene.islands[to].column)/2,
      (scene.islands[from].row+scene.islands[to].row)/2]);
    if(centers.some((p,i)=>centers.some((q,j)=>i<j&&p[0]===q[0]&&p[1]===q[1]))){
      exact=true;assert.equal(supportsDirectControls(scene,4000),false);
    }
    if(!witness){
      const direct=scene.edges.find(e=>scene.edges.some(f=>{
        if(e.id===f.id)return false;
        const a=scene.islands[e.from],b=scene.islands[e.to],p=scene.islands[f.from],q=scene.islands[f.to];
        return a.row===b.row&&p.column===q.column&&a.column<p.column&&p.column<b.column&&p.row<a.row&&a.row<q.row;
      }));
      if(direct){
        c.focus(direct.id);await c.setCount(1);
        const blocked=c.current.board.edges.find(e=>c.current.board.legalCounts[e.id].length===0);
        if(blocked){c.focus(blocked.id);await assert.rejects(c.setCount(2),e=>e.code==='moveUnavailable');witness=true;}
      }
    }
  }
  assert(witness&&exact,'real public crossing and identical midpoint witnesses');
  const c=createBridgeNetworkController(config());const board=(await c.open()).board;
  assert.equal(supportsDirectControls(board,240),false);assert.equal(supportsDirectControls(board,640),true);
});
test('full4096 actual history and strict caller identity/history snapshots',async()=>{
  const history=Array.from({length:4096},(_,i)=>[0,i%2?0:2]);
  const c=createBridgeNetworkController(config({identity:{...identity,difficulty:'easy'},history}));
  const board=(await c.open()).board;
  assert.equal(c.history.length,4096);assert(board.legalCounts.every(a=>a.length===0));
  await assert.rejects(c.setCount(1),e=>e.code==='moveUnavailable');await c.undo();
  assert.equal(c.history.length,4095);await c.restart();assert.deepEqual(c.history,[]);
  let reads=0;
  const getter={recipeVersion:1,difficulty:'beginner',get seed(){reads++;return '42';}};
  assert.throws(()=>createBridgeNetworkController(config({identity:getter})),TypeError);assert.equal(reads,0);
  const row=[0,1];Object.defineProperty(row,'1',{get(){reads++;return 1;}});
  assert.throws(()=>createBridgeNetworkController(config({history:[row]})),TypeError);assert.equal(reads,0);
  assert.throws(()=>createBridgeNetworkController(config({identity:{...identity,seed:'42\n'}})),TypeError);
});

test('restart confirmation is a UI preflight: cancel, stale/destroyed, ABA and exact one true commit',async()=>{
  let saves=0,saved=[];
  const c=createBridgeNetworkController(config({commit:({previous,next})=>{
    assert.deepEqual(previous,saved);saved=next;saves++;return true;
  }}));
  await c.open();await c.setCount(2);
  const prior=c.current,version=c.observationVersion;
  for(const confirm of [()=>false,()=>undefined,()=>{throw Error('cancelled');}]){
    assert.equal(await confirmBridgeRestart({controller:c,confirm,isCurrent:()=>true}),null);
    assert.deepEqual(c.current,prior);assert.equal(c.observationVersion,version);
    assert.equal(c.reloadReason,null);assert.equal(saves,1);
  }
  let resolveDialog,alive=true;
  const destroyed=confirmBridgeRestart({controller:c,confirm:()=>new Promise(r=>{resolveDialog=r;}),isCurrent:()=>alive});
  alive=false;resolveDialog(true);assert.equal(await destroyed,null);assert.equal(saves,1);
  const stale=confirmBridgeRestart({controller:c,confirm:()=>new Promise(r=>{resolveDialog=r;}),isCurrent:()=>true});
  await c.setCount(1);await c.undo();
  assert.deepEqual(c.current,prior);assert.notEqual(c.observationVersion,version);
  resolveDialog(true);assert.equal(await stale,null);assert.equal(saves,3);assert.equal(c.reloadReason,null);
  const result=await confirmBridgeRestart({controller:c,confirm:()=>true,isCurrent:()=>true});
  assert.deepEqual(result.board.counts,Array(result.board.edges.length).fill(0));
  assert.deepEqual(saved,[]);assert.equal(saves,4);assert.equal(c.reloadReason,null);
});
