import test from 'node:test';
import assert from 'node:assert/strict';
import {readFile} from 'node:fs/promises';
import {createClueLoopController} from '../controller.mjs';
import {confirmClueLoopRestart} from '../view.mjs';
import {hostWire} from './host-wire.mjs';
const identity={recipeVersion:1,difficulty:'beginner',seed:'931'};
const occurrence='test:2027-01-02:beginner';
const config=(extra={})=>({identity,occurrence,request:hostWire,commit:()=>true,...extra});

test('actual shared C engine: focus is ephemeral, durable select/exclude/clear/undo/restart and reopen',async()=>{
  let saved=[],commits=0;
  const controller=createClueLoopController(config({commit:({occurrence:scope,identity:actual,previous,next})=>{
    assert.equal(scope,occurrence);assert.deepEqual(actual,identity);
    assert.deepEqual(previous,saved);saved=next;commits++;return true;
  }}));
  const first=await controller.open(),id=first.focusedEdgeID;
  assert.equal(first.board.edges.length,24);
  controller.step(1);controller.move('left');controller.focus(id);
  assert.deepEqual(controller.history,[]);assert.equal(commits,0);
  assert.equal((await controller.mark(2)).board.marks[id],2);
  assert.equal((await controller.mark(1)).board.marks[id],1);
  assert.equal((await controller.mark(0)).board.marks[id],0);
  assert.deepEqual(saved,[[id,2],[id,1],[id,0]]);
  const reloaded=createClueLoopController(config({history:saved,commit:()=>true}));
  assert.deepEqual((await reloaded.open()).board,controller.current.board);
  assert.equal((await controller.undo()).board.marks[id],1);
  assert.equal((await controller.restart()).board.marks[id],first.board.marks[id]);
  assert.deepEqual(saved,[]);assert.equal(commits,5);
  const fixed=first.board.fixed.findIndex(v=>v!==0);
  assert(fixed>=0);controller.focus(fixed);
  await assert.rejects(controller.mark(0),e=>e.code==='moveUnavailable');
  assert.equal(commits,5);
  const easy=createClueLoopController(config({identity:{...identity,difficulty:'easy',seed:'18446744073709551615'}}));
  assert.equal((await easy.open()).board.edges.length,24);
});

test('actual engine reply with wrong history, geometry or identity never reaches CAS',async()=>{
  for(const [code,alter] of [
    ['identityMismatch',r=>r.seed='5'],
    ['historyMismatch',r=>r.history=[]],
    ['invalidResponse',r=>r.board.edges[0].to=15],
    ['invalidResponse',r=>r.board.marks[r.history[0][0]]=0],
    ['invalidResponse',r=>r.board.extra=true],
    ['invalidResponse',r=>{const a=r.board.edges[0],b=r.board.edges[1];[a.from,b.from]=[b.from,a.from];[a.to,b.to]=[b.to,a.to];}],
    ['invalidResponse',r=>r.board.editableEdgeIDs.pop()],
    ['geometryMismatch',r=>{const i=r.board.clues.findIndex((_,i)=>!r.board.clueConflicts.includes(i));r.board.clues[i]=r.board.clues[i]===null?1:null;}],
  ]){
    let commits=0;
    const c=createClueLoopController(config({
      request:text=>{
        const req=JSON.parse(text),raw=hostWire(text);
        if(req.operation!=='mark')return raw;
        const response=JSON.parse(raw);alter(response);return JSON.stringify(response);
      },commit:()=>{commits++;return true;}
    }));
    const start=await c.open();
    await assert.rejects(c.mark(2),e=>e.code===code);
    assert.deepEqual(c.current,start);assert.deepEqual(c.history,[]);assert.equal(commits,0);
  }
});

test('CAS false, rejection and concurrent actions leave the committed scene intact',async()=>{
  let rejectCommit,received;
  const c=createClueLoopController(config({commit:async args=>{
    received=args;return new Promise(resolve=>{rejectCommit=resolve;});
  }}));
  const start=await c.open(),pending=c.mark(2);
  while(!rejectCommit)await new Promise(resolve=>setImmediate(resolve));
  assert.equal(received.occurrence,occurrence);
  assert.deepEqual(received.previous,[]);
  assert.deepEqual(received.next,[[start.focusedEdgeID,2]]);
  await assert.rejects(c.mark(1),e=>e.code==='busy');
  assert.throws(()=>c.focus(0),e=>e.code==='busy');
  rejectCommit(false);
  await assert.rejects(pending,e=>e.code==='commitRejected');
  assert.deepEqual(c.current,start);assert.deepEqual(c.history,[]);
  assert.equal(c.reloadReason,'commitRejected');
  for(const attempt of [()=>c.mark(2),()=>c.undo(),()=>c.restart(),()=>c.open()])
    await assert.rejects(attempt(),e=>e.code==='reloadRequired');
  // False is a confirmed nonwrite; only a new observed record is usable.
  const noWriteFresh=createClueLoopController(config({history:[],commit:()=>true}));
  await noWriteFresh.open();await noWriteFresh.mark(2);
  assert.equal(noWriteFresh.history.length,1);
  assert.equal(c.reloadReason,'commitRejected');
  const duplicate=createClueLoopController(config({request:text=>hostWire(text).replace('"family":','"family":"ignored","family":')}));
  await assert.rejects(duplicate.open(),e=>e.code==='invalidResponse');
  const rejected=createClueLoopController(config({commit:async()=>{throw Error('stale');}}));
  const old=await rejected.open();await assert.rejects(rejected.mark(2),e=>e.code==='commitUnknown');
  assert.deepEqual(rejected.current,old);
  for(const bad of [{identity:{...identity,seed:'01'}},{history:[[24,2]]},{occurrence:''},{history:Array(1)}])
    assert.throws(()=>createClueLoopController(config(bad)),TypeError);
});

test('source-only visible control and compact layout contract',async()=>{
  const [view,css]=await Promise.all(['../view.mjs','../style.css'].map(p=>readFile(new URL(p,import.meta.url),'utf8')));
  assert.match(view,/createElement\(tag\)/);
  assert.match(view,/type:'button','aria-label':label/);
  for(const label of ['Previous edge','Next edge','Select','Exclude','Clear','Undo','Restart'])
    assert.ok(view.includes("'"+label+"'"),label);
  assert.match(view,/aria-pressed/);
  assert.match(view,/ArrowUp:'up',ArrowDown:'down',ArrowLeft:'left',ArrowRight:'right'/);
  assert.match(css,/min-inline-size:\s*44px;\s*min-block-size:\s*44px/);
  assert.match(css,/width:\s*44px;\s*height:\s*44px/);
  assert.match(css,/@container \(min-width: 308px\)/);
  assert.match(view,/commitUnknown:'Save outcome unknown\. Reload authoritative progress before continuing\.'/);
  assert.match(view,/const canMark=!controller\.reloadReason&&/);
  assert.match(view,/\(\)=>controller\.undo\(\),!!controller\.reloadReason/);
  assert.match(view,/\(\)=>confirmClueLoopRestart\(\{controller,confirm,isCurrent:\(\)=>!removed\}\),!!controller\.reloadReason/);
  assert.match(view,/messages\[controller\.reloadReason\?\?error\?\.code\]/);
});

test('ambiguous durable save is fenced until a new authoritative controller opens',async()=>{
  let saved=[],writes=0,requests=0;
  const request=text=>{requests++;return hostWire(text);};
  const c=createClueLoopController(config({request,commit:async ({previous,next})=>{
    assert.deepEqual(previous,saved);
    saved=next;writes++;throw Error('connection lost after durable write');
  }}));
  const start=await c.open(),id=start.focusedEdgeID;
  await assert.rejects(c.mark(2),e=>e.code==='commitUnknown');
  assert.equal(c.reloadReason,'commitUnknown');
  assert.deepEqual(saved,[[id,2]]);assert.equal(writes,1);
  assert.deepEqual(c.current,start);assert.deepEqual(c.history,[]);
  const count=requests;
  for(const attempt of [()=>c.mark(1),()=>c.undo(),()=>c.restart(),()=>c.open()])
    await assert.rejects(attempt(),e=>e.code==='reloadRequired');
  c.focus(id);
  assert.equal(requests,count);assert.equal(writes,1);
  // Only a separately observed authoritative record can create a new instance.
  const fresh=createClueLoopController(config({history:saved,request,commit:({previous,next})=>{
    assert.deepEqual(previous,saved);saved=next;writes++;return true;
  }}));
  const reopened=await fresh.open();
  assert.equal(fresh.reloadReason,null);assert.equal(reopened.board.marks[id],2);
  await fresh.undo();assert.deepEqual(saved,[]);assert.equal(writes,2);
  // Even though history has returned to the old value, the stale instance
  // cannot exploit an ABA match and must remain fenced.
  await assert.rejects(c.mark(2),e=>e.code==='reloadRequired');
  assert.equal(writes,2);
  const unknown=createClueLoopController(config({commit:()=>undefined}));
  await unknown.open();await assert.rejects(unknown.mark(2),e=>e.code==='commitUnknown');
  assert.equal(unknown.reloadReason,'commitUnknown');
});

test('restart confirmation precedes engine/CAS: cancel, destroy, stale open, history ABA, duplicate approval',async()=>{
  let saved=[],commits=0,requests=[];
  const c=createClueLoopController(config({request:text=>{requests.push(JSON.parse(text));return hostWire(text);},
    commit:({previous,next})=>{assert.deepEqual(previous,saved);saved=next;commits++;return true;}}));
  await c.open();await c.mark(2);
  const prior=c.current,version=c.observationVersion,requestCount=requests.length;
  for(const confirm of [()=>false,()=>undefined,()=>{throw Error('cancelled');},()=>Promise.reject(Error('cancelled'))]){
    assert.equal(await confirmClueLoopRestart({controller:c,confirm,isCurrent:()=>true}),null);
    assert.deepEqual(c.current,prior);assert.equal(c.observationVersion,version);
    assert.equal(c.reloadReason,null);assert.equal(commits,1);assert.equal(requests.length,requestCount);
  }
  let resolveDialog,alive=true;
  const destroyed=confirmClueLoopRestart({controller:c,confirm:()=>new Promise(r=>{resolveDialog=r;}),isCurrent:()=>alive});
  alive=false;resolveDialog(true);assert.equal(await destroyed,null);assert.equal(commits,1);assert.equal(requests.length,requestCount);
  const reopened=confirmClueLoopRestart({controller:c,confirm:()=>new Promise(r=>{resolveDialog=r;}),isCurrent:()=>true});
  await c.open();assert.deepEqual(c.current,prior);assert.notEqual(c.observationVersion,version);
  const afterOpen=requests.length;resolveDialog(true);assert.equal(await reopened,null);
  assert.equal(commits,1);assert.equal(requests.length,afterOpen);assert.equal(c.reloadReason,null);
  const stale=confirmClueLoopRestart({controller:c,confirm:()=>new Promise(r=>{resolveDialog=r;}),isCurrent:()=>true});
  await c.mark(1);await c.undo();assert.deepEqual(c.current,prior);
  const afterABA=requests.length;resolveDialog(true);assert.equal(await stale,null);
  assert.equal(commits,3);assert.equal(requests.length,afterABA);assert.equal(c.reloadReason,null);
  let resolveOld,resolveNew;
  const old=confirmClueLoopRestart({controller:c,confirm:()=>new Promise(r=>{resolveOld=r;}),isCurrent:()=>true});
  const fresh=confirmClueLoopRestart({controller:c,confirm:()=>new Promise(r=>{resolveNew=r;}),isCurrent:()=>true});
  resolveNew(true);resolveNew(true);const result=await fresh;
  assert.deepEqual(result.board.marks,result.board.fixed);assert.deepEqual(saved,[]);
  resolveOld(true);assert.equal(await old,null);
  assert.equal(requests.filter(r=>r.operation==='restart').length,1);
  assert.equal(commits,4);assert.equal(c.reloadReason,null);
});
