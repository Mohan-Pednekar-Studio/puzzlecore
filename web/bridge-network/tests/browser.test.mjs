import test from 'node:test';
import assert from 'node:assert/strict';
import {createServer} from 'node:http';
import {readFile} from 'node:fs/promises';
import {fileURLToPath,pathToFileURL} from 'node:url';
import {hostWire} from './host-wire.mjs';
const root=fileURLToPath(new URL('../',import.meta.url)), storage=fileURLToPath(new URL('../../storage/indexeddb-cas.mjs',import.meta.url));
const identity={recipeVersion:1,difficulty:'beginner',seed:'42'};
const initial=JSON.parse(hostWire(JSON.stringify({schemaVersion:1,family:'bridgeNetwork',operation:'open',...identity,history:[]}))).board;
const label=(id,count=0)=>{
  const e=initial.edges[id],a=initial.islands[e.from],b=initial.islands[e.to];
  return (a.row===b.row?'Horizontal':'Vertical')+' bridge, row '+(a.row+1)+', column '+(a.column+1)+
    ' to row '+(b.row+1)+', column '+(b.column+1)+': '+count+' '+(count===1?'bridge':'bridges');
};
const page='<!doctype html><html lang="en"><head><meta charset="utf-8"><meta name="viewport" content="width=device-width,initial-scale=1"><link rel="stylesheet" href="/style.css"></head><body style="margin:8px"><main id="fixture"></main><script type="module">'+
'import {createBridgeNetworkController} from "/controller.mjs";import {mountBridgeNetwork} from "/view.mjs";import {openIndexedPracticeCAS} from "/storage.mjs";'+
'const q=new URLSearchParams(location.search),identity='+JSON.stringify(identity)+',occurrence="bridge-fixture",slot=q.get("slot")||"main";'+
'const storage=await openIndexedPracticeCAS({databaseName:"bridge-test",scope:{product:"neutral-fixture",slot,occurrence},identity});'+
'const controller=createBridgeNetworkController({identity,occurrence,history:storage.history,request:async text=>(await fetch("/wire",{method:"POST",body:text})).text(),commit:async args=>{const ack=await storage.commit(args);if(ack&&q.get("lost")==="1")throw Error("lost acknowledgement");return ack;}});'+
'mountBridgeNetwork({root:document.getElementById("fixture"),controller});</script></body></html>';
test('real Chromium: native visible edge/count controls, compact traversal, keyboard, touch, actual IndexedDB CAS and reload',async()=>{
  const library=await import(process.env.PLAYWRIGHT_MODULE?pathToFileURL(process.env.PLAYWRIGHT_MODULE).href:'playwright');
  const {chromium}=library.default??library;
  const requests=[];
  const server=createServer(async(req,res)=>{
    try{
      const path=new URL(req.url,'http://localhost').pathname;
      if(path==='/'&&req.method==='GET'){res.writeHead(200,{'Content-Type':'text/html'});res.end(page);}
      else if(['/controller.mjs','/view.mjs','/style.css','/storage.mjs'].includes(path)&&req.method==='GET'){
        res.writeHead(200,{'Content-Type':path.endsWith('css')?'text/css':'text/javascript'});
        res.end(await readFile(path==='/storage.mjs'?storage:root+path.slice(1)));
      }else if(path==='/wire'&&req.method==='POST'){
        let text='';for await(const chunk of req)text+=chunk;
        requests.push(JSON.parse(text));res.writeHead(200,{'Content-Type':'application/json'});res.end(hostWire(text));
      }else{res.writeHead(404);res.end();}
    }catch(e){res.writeHead(500);res.end(String(e));}
  });
  await new Promise(r=>server.listen(0,'127.0.0.1',r));
  let browser;
  try{
    browser=await chromium.launch({headless:true,executablePath:process.env.CHROMIUM_EXECUTABLE||undefined,args:['--no-sandbox']});
    const ctx=await browser.newContext({viewport:{width:800,height:900},hasTouch:true,deviceScaleFactor:1});
    const url='http://127.0.0.1:'+server.address().port+'/',errors=[];
    const p=await ctx.newPage(),stale=await ctx.newPage();
    for(const page of [p,stale])page.on('pageerror',e=>errors.push(e.message));
    const ready=async page=>page.waitForFunction(()=>document.querySelector('.pc-bridge')?.getAttribute('aria-busy')==='false');
    const current=page=>page.locator('.pc-bridge-current');
    const control=(page,name)=>page.getByRole('button',{name,exact:true});
    await p.goto(url);await ready(p);await stale.goto(url);await ready(stale);
    const edge=control(p,label(0));await edge.waitFor();await edge.tap();await ready(p);
    assert.equal(await edge.getAttribute('aria-pressed'),'true');
    await edge.focus();await p.keyboard.press('ArrowRight');await ready(p);
    assert.notEqual(await current(p).textContent(),label(0));
    await edge.tap();await ready(p);
    await control(p,'Double').focus();await p.keyboard.press('Space');await ready(p);
    assert.equal(await current(p).textContent(),label(0,2));
    assert.deepEqual(requests.filter(r=>r.operation==='setCount').at(-1).input,[0,2]);
    await control(stale,'Single').tap();await ready(stale);
    assert.match(await stale.getByRole('status').textContent(),/changed elsewhere/);
    assert(await control(stale,'Double').isDisabled());
    await stale.reload();await ready(stale);assert.equal(await current(stale).textContent(),label(0,2));
    await p.reload();await ready(p);assert.equal(await current(p).textContent(),label(0,2));
    for(const width of [320,324]){
      await p.setViewportSize({width,height:850});await p.waitForFunction(()=>document.querySelectorAll('.pc-bridge-edge').length===0);
      assert.equal(await p.locator('.pc-bridge-edge').count(),0);
      assert(await control(p,'Next bridge').isVisible());
      await control(p,'Next bridge').tap();await ready(p);
      assert.equal(await current(p).textContent(),label(1));
      await control(p,'Previous bridge').tap();await ready(p);
      assert.equal(await current(p).textContent(),label(0,2));
      const bounds=await p.locator('.pc-bridge-controls button').evaluateAll(bs=>bs.map(b=>({w:b.getBoundingClientRect().width,h:b.getBoundingClientRect().height})));
      assert(bounds.every(b=>b.w>=44&&b.h>=44));
      assert(await p.evaluate(()=>document.documentElement.scrollWidth<=innerWidth));
    }
    await control(p,'Single').tap();await ready(p);assert.equal(await current(p).textContent(),label(0,1));
    await control(p,'Clear').tap();await ready(p);assert.equal(await current(p).textContent(),label(0,0));
    await control(p,'Undo').tap();await ready(p);assert.equal(await current(p).textContent(),label(0,1));
    const beforeRestart=requests.filter(r=>r.operation==='restart').length;
    p.once('dialog',dialog=>dialog.dismiss());
    await control(p,'Restart').tap();await ready(p);
    assert.equal(await current(p).textContent(),label(0,1));
    assert.match(await p.getByRole('status').textContent(),/Restart cancelled/);
    assert.equal(requests.filter(r=>r.operation==='restart').length,beforeRestart);
    assert(await control(p,'Double').isEnabled(),'cancel did not fence the board');
    p.once('dialog',dialog=>dialog.accept());
    await control(p,'Restart').tap();await ready(p);assert.equal(await current(p).textContent(),label(0,0));
    assert.equal(requests.filter(r=>r.operation==='restart').length,beforeRestart+1);
    const lost=await ctx.newPage();lost.on('pageerror',e=>errors.push(e.message));
    await lost.goto(url+'?slot=lost&lost=1');await ready(lost);
    await control(lost,'Double').tap();await ready(lost);
    assert.match(await lost.getByRole('status').textContent(),/outcome unknown/);
    assert.equal(await current(lost).textContent(),label(0,0));
    assert(await control(lost,'Single').isDisabled());
    await lost.goto(url+'?slot=lost');await ready(lost);assert.equal(await current(lost).textContent(),label(0,2));
    assert.deepEqual(errors,[]);
  }finally{await browser?.close();await new Promise(r=>server.close(r));}
});
