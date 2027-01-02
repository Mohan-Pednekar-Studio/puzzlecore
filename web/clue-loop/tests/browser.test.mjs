import test from 'node:test';
import assert from 'node:assert/strict';
import {createServer} from 'node:http';
import {readFile} from 'node:fs/promises';
import {fileURLToPath,pathToFileURL} from 'node:url';
import {hostWire} from './host-wire.mjs';

const identity={recipeVersion:1,difficulty:'beginner',seed:'931'};
const occurrence='fixture:2027-01-02:beginner';
const raw=JSON.parse(hostWire(JSON.stringify({family:'clueLoopFence',schemaVersion:1,operation:'open',...identity,history:[]})));
const initial=raw.board,first=initial.editableEdgeIDs[0];
const label=(id,mark='Unmarked')=>{
  const e=initial.edges[id],v=initial.vertices[e.from],to=initial.vertices[e.to];
  return (v.y===to.y?'Horizontal':'Vertical')+' edge, row '+(v.y+1)+', column '+(v.x+1)+': '+mark+(initial.fixed[id]!==0?', fixed':'');
};
const root=fileURLToPath(new URL('../',import.meta.url));
const allowed=new Set(['/controller.mjs','/view.mjs','/style.css']);
const page='<!doctype html><html lang="en"><head><meta charset="utf-8"><meta name="viewport" content="width=device-width,initial-scale=1"><link rel="stylesheet" href="/style.css"></head><body style="margin:8px"><main id="fixture"></main><script type="module">'+
'import {createClueLoopController} from "/controller.mjs";import {mountClueLoop} from "/view.mjs";'+
'const occurrence='+JSON.stringify(occurrence)+',identity='+JSON.stringify(identity)+
',storage="clue-loop-fixture:"+occurrence,read=()=>JSON.parse(localStorage.getItem(storage)||"[]");'+
'const controller=createClueLoopController({identity,occurrence,history:read(),request:async text=>(await fetch("/wire",{method:"POST",body:text})).text(),commit:({occurrence:scope,previous,next})=>{if(scope!==occurrence||JSON.stringify(previous)!==JSON.stringify(read()))return false;localStorage.setItem(storage,JSON.stringify(next));return true;}});'+
'mountClueLoop({root:document.getElementById("fixture"),controller});</script></body></html>';

test('real Chromium controls: direct, compact, keyboard, touch and durable local replay with actual native engine responses',async()=>{
  const mod=process.env.PLAYWRIGHT_MODULE;
  const library=await import(mod?pathToFileURL(mod).href:'playwright');
  const {chromium}=library.default??library;
  const requests=[];
  const server=createServer(async(req,res)=>{
    try{
      if(req.url==='/'&&req.method==='GET'){res.writeHead(200,{'Content-Type':'text/html'});res.end(page);}
      else if(allowed.has(req.url)&&req.method==='GET'){res.writeHead(200,{'Content-Type':req.url.endsWith('css')?'text/css':'text/javascript'});res.end(await readFile(root+req.url.slice(1)));}
      else if(req.url==='/wire'&&req.method==='POST'){
        let text='';for await(const chunk of req)text+=chunk;
        requests.push(JSON.parse(text));res.writeHead(200,{'Content-Type':'application/json'});res.end(hostWire(text));
      }else{res.writeHead(404);res.end();}
    }catch(e){res.writeHead(500);res.end();}
  });
  await new Promise(resolve=>server.listen(0,'127.0.0.1',resolve));
  let browser;
  try{
    browser=await chromium.launch({headless:true,executablePath:process.env.CHROMIUM_EXECUTABLE||undefined,args:['--no-sandbox']});
    const url='http://127.0.0.1:'+server.address().port+'/';
    const desktop=await browser.newContext({viewport:{width:420,height:850},hasTouch:true,deviceScaleFactor:1});
    const p=await desktop.newPage(),errors=[];
    p.on('pageerror',e=>errors.push(e.message));
    await p.goto(url);
    const current=()=>p.locator('.pc-loop-current');
    const ready=async(page)=>page.waitForFunction(()=>document.querySelector('.pc-loop')?.getAttribute('aria-busy')==='false');
    const edge=p.getByRole('button',{name:label(first),exact:true});
    await edge.waitFor();await edge.tap();await ready(p);
    assert.equal(await edge.getAttribute('aria-pressed'),'true');
    await edge.focus();await p.keyboard.press('ArrowRight');await ready(p);
    const moved=p.locator('.pc-loop-edge[aria-pressed="true"]');
    assert.notEqual(await moved.getAttribute('aria-label'),label(first));
    // Return through a real visible edge control. No scripted board movement.
    await edge.tap();await ready(p);
    const select=p.getByRole('button',{name:'Select',exact:true});
    await select.focus();await p.keyboard.press('Space');await ready(p);
    assert.equal(await current().textContent(),label(first,'Selected'));
    assert.deepEqual(requests.filter(r=>r.operation==='mark').at(-1).input,[first,2]);
    await p.reload();await ready(p);
    assert.equal(await current().textContent(),label(first,'Selected'));
    await p.getByRole('button',{name:'Exclude',exact:true}).tap();await ready(p);
    assert.equal(await current().textContent(),label(first,'Excluded'));
    await p.getByRole('button',{name:'Clear',exact:true}).tap();await ready(p);
    assert.equal(await current().textContent(),label(first));
    await p.getByRole('button',{name:'Undo',exact:true}).tap();await ready(p);
    assert.equal(await current().textContent(),label(first,'Excluded'));
    const beforeRestart=requests.length;
    p.once('dialog',dialog=>dialog.dismiss());
    await p.getByRole('button',{name:'Restart',exact:true}).tap();await ready(p);
    assert.equal(await current().textContent(),label(first,'Excluded'));
    assert.equal(await p.getByRole('status').textContent(),'Restart cancelled.');
    assert.equal(requests.length,beforeRestart);
    await p.reload();await ready(p);
    assert.equal(await current().textContent(),label(first,'Excluded'));
    p.once('dialog',dialog=>dialog.accept());
    await p.getByRole('button',{name:'Restart',exact:true}).tap();await ready(p);
    assert.equal(requests.filter(r=>r.operation==='restart').length,1);
    assert.equal(await current().textContent(),label(first));
    assert.equal(await p.evaluate(()=>document.documentElement.scrollWidth),420);
    assert.equal(await p.evaluate(()=>Array.from(document.querySelectorAll('.pc-loop-edge')).every(b=>{
      const r=b.getBoundingClientRect();return r.width>=44&&r.height>=44;
    })),true);
    assert.equal(await p.evaluate(()=>{
      const rects=Array.from(document.querySelectorAll('.pc-loop-edge'),b=>b.getBoundingClientRect());
      return rects.every((a,i)=>rects.slice(i+1).every(b=>
        Math.min(a.right,b.right)-Math.max(a.left,b.left)<=0 ||
        Math.min(a.bottom,b.bottom)-Math.max(a.top,b.top)<=0));
    }),true);
    const compact=await browser.newContext({viewport:{width:280,height:750},hasTouch:true,deviceScaleFactor:1});
    const q=await compact.newPage();q.on('pageerror',e=>errors.push(e.message));
    await q.goto(url);await ready(q);
    assert.equal(await q.getByRole('button',{name:label(first),exact:true}).count(),0);
    await q.getByRole('button',{name:'Next edge',exact:true}).tap();await ready(q);
    assert.notEqual(await q.locator('.pc-loop-current').textContent(),label(first));
    await q.getByRole('button',{name:'Previous edge',exact:true}).tap();await ready(q);
    assert.equal(await q.locator('.pc-loop-current').textContent(),label(first));
    await q.getByRole('button',{name:'Select',exact:true}).tap();await ready(q);
    assert.equal(await q.locator('.pc-loop-current').textContent(),label(first,'Selected'));
    await q.reload();await ready(q);
    assert.equal(await q.locator('.pc-loop-current').textContent(),label(first,'Selected'));
    assert.equal(await q.evaluate(()=>document.documentElement.scrollWidth),280);
    assert.equal(await q.evaluate(()=>Array.from(document.querySelectorAll('.pc-loop-controls button')).every(b=>{
      const r=b.getBoundingClientRect();return r.width>=44&&r.height>=44;
    })),true);
    // Independently measure the exact CSS-container breakpoint with the
    // page's ordinary 8px margins: 320 viewport -> 304 board (compact),
    // 324 viewport -> 308 board (direct). No hidden or forced input.
    for(const width of [320,324]){
      const breakpoint=await browser.newContext({viewport:{width,height:750},hasTouch:true,deviceScaleFactor:1});
      const page=await breakpoint.newPage();page.on('pageerror',e=>errors.push(e.message));
      await page.goto(url);await ready(page);
      const boardWidth=await page.locator('.pc-loop-board').evaluate(e=>e.getBoundingClientRect().width);
      assert.equal(boardWidth,width-16);
      const visibleEdge=page.getByRole('button',{name:label(first),exact:true});
      assert.equal(await visibleEdge.count(),width===324?1:0);
      if(width===324){
        await visibleEdge.tap();await ready(page);
        assert.equal(await visibleEdge.getAttribute('aria-pressed'),'true');
        assert.equal(await page.evaluate(()=>{
          const rects=Array.from(document.querySelectorAll('.pc-loop-edge'),b=>b.getBoundingClientRect());
          return rects.length===24&&rects.every((a,i)=>a.width>=44&&a.height>=44&&rects.slice(i+1).every(b=>
            Math.min(a.right,b.right)-Math.max(a.left,b.left)<=0.05 ||
            Math.min(a.bottom,b.bottom)-Math.max(a.top,b.top)<=0.05));
        }),true);
      }else{
        await page.getByRole('button',{name:'Next edge',exact:true}).tap();await ready(page);
        await page.getByRole('button',{name:'Previous edge',exact:true}).tap();await ready(page);
        assert.equal(await page.locator('.pc-loop-current').textContent(),label(first));
      }
      await page.getByRole('button',{name:'Select',exact:true}).tap();await ready(page);
      assert.equal(await page.locator('.pc-loop-current').textContent(),label(first,'Selected'));
      assert.equal(await page.evaluate(()=>document.documentElement.scrollWidth),width);
      assert.equal(await page.evaluate(()=>Array.from(document.querySelectorAll('.pc-loop-controls button')).every(b=>{
        const r=b.getBoundingClientRect();return r.width>=44&&r.height>=44;
      })),true);
      console.log('ACTUAL viewport:',width,'board:',boardWidth,'mode:',width===324?'direct':'compact');
      await breakpoint.close();
    }
    assert.deepEqual(errors,[]);
  } finally {await browser?.close();await new Promise(resolve=>server.close(resolve));}
});
