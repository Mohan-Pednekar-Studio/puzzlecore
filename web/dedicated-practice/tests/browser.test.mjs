import test from 'node:test';
import assert from 'node:assert/strict';
import {spawnSync} from 'node:child_process';
import {createServer} from 'node:http';
import {readFile} from 'node:fs/promises';
import {fileURLToPath,pathToFileURL} from 'node:url';

const web=fileURLToPath(new URL('../../',import.meta.url));
const files=new Set(['/dedicated-practice/host.mjs','/storage/indexeddb-cas.mjs',
  '/clue-loop/controller.mjs','/clue-loop/view.mjs','/clue-loop/style.css',
  '/bridge-network/controller.mjs','/bridge-network/view.mjs','/bridge-network/style.css']);
const page=`<!doctype html><html lang="en"><meta charset="utf-8"><meta name="viewport" content="width=device-width,initial-scale=1">
<link rel="stylesheet" href="/clue-loop/style.css"><link rel="stylesheet" href="/bridge-network/style.css">
<body style="margin:8px"><main id="fixture"></main><p id="error" role="alert"></p>
<script type="module">
import {openDedicatedPracticeWeb} from '/dedicated-practice/host.mjs';
const q=new URLSearchParams(location.search), family=q.get('family')||'clueLoopFence';
const call=async(method,family,text='')=>{
  const res=await fetch('/engine/'+method+'/'+family,{method:'POST',body:text});
  if(res.status===422&&method==='record')return null;
  if(!res.ok)throw Error('Actual engine transport failed.');
  return res.text();
};
const abort=new AbortController();
addEventListener('pagehide',()=>abort.abort(),{once:true});
try{
  await openDedicatedPracticeWeb({root:document.querySelector('main'),databaseName:'dedicated-browser-fixture',
    scope:{product:'neutral-browser',slot:q.get('slot')||'clue',occurrence:'occurrence'},
    identity:{family,schemaVersion:1,recipeVersion:1,difficulty:'beginner',seed:'42'},
    signal:abort.signal,transport:{describe:()=>call('describe','registry'),
      request:(f,t)=>call('request',f,t),validateRecord:(f,t)=>call('record',f,t)}});
}catch(e){document.querySelector('#error').textContent=e.message;}
</script></body></html>`;
test('real browser: shared host, normal visible controls, separate family scopes and stale same-origin CAS',async()=>{
  const executable=process.env.PUZZLECORE_DEDICATED_HOST;
  assert(executable,'Build the actual dedicated registry host executable.');
  const library=await import(process.env.PLAYWRIGHT_MODULE?pathToFileURL(process.env.PLAYWRIGHT_MODULE).href:'playwright');
  const {chromium}=library.default??library,requests=[];
  const server=createServer(async(req,res)=>{
    try{
      const path=new URL(req.url,'http://localhost').pathname;
      if(path==='/'&&req.method==='GET'){res.writeHead(200,{'Content-Type':'text/html'});res.end(page);}
      else if(files.has(path)&&req.method==='GET'){
        res.writeHead(200,{'Content-Type':path.endsWith('.css')?'text/css':'text/javascript'});
        res.end(await readFile(web+path.slice(1)));
      }else if(req.method==='POST'&&/^\/engine\/(describe|request|record)\/(registry|clueLoopFence|bridgeNetwork)$/.test(path)){
        const [, ,operation,family]=path.split('/');
        let input='';for await(const chunk of req)input+=chunk;
        if(operation==='request')requests.push(JSON.parse(input));
        const answer=spawnSync(executable,operation==='describe'?[operation]:[operation,family],{input,encoding:'utf8'});
        res.writeHead(answer.status===0?200:answer.status===3?422:500,{'Content-Type':'application/json'});res.end(answer.stdout);
      }else{res.writeHead(404);res.end();}
    }catch(e){res.writeHead(500);res.end(String(e));}
  });
  await new Promise(r=>server.listen(0,'127.0.0.1',r));
  let browser;
  try{
    browser=await chromium.launch({headless:true,executablePath:process.env.CHROMIUM_EXECUTABLE||undefined,args:['--no-sandbox']});
    const ctx=await browser.newContext({viewport:{width:320,height:850},hasTouch:true});
    const url='http://127.0.0.1:'+server.address().port+'/',errors=[];
    const fresh=async(path='')=>{const p=await ctx.newPage();p.on('pageerror',e=>errors.push(e.message));await p.goto(url+path);return p;};
    const ready=p=>p.waitForFunction(()=>document.querySelector('main section')?.getAttribute('aria-busy')==='false');
    const button=(p,name)=>p.getByRole('button',{name,exact:true});
    const clue=await fresh(),stale=await fresh();await ready(clue);await ready(stale);
    await button(clue,'Select').tap();await ready(clue);
    assert.match(await clue.locator('.pc-loop-current').textContent(),/Selected/);
    const before=requests.filter(r=>r.operation==='restart').length;
    clue.once('dialog',d=>d.dismiss());await button(clue,'Restart').tap();await ready(clue);
    assert.match(await clue.locator('.pc-loop-current').textContent(),/Selected/);
    assert.equal(requests.filter(r=>r.operation==='restart').length,before);
    await button(stale,'Exclude').tap();await ready(stale);
    assert.match(await stale.getByRole('status').textContent(),/changed elsewhere/);
    assert(await button(stale,'Select').isDisabled());
    await stale.reload();await ready(stale);assert.match(await stale.locator('.pc-loop-current').textContent(),/Selected/);
    const wrong=await fresh('?family=bridgeNetwork');
    await wrong.getByText('Practice occurrence identity mismatch.',{exact:true}).waitFor();
    assert.equal(await wrong.getByRole('button').count(),0);
    const bridge=await fresh('?family=bridgeNetwork&slot=bridge');await ready(bridge);
    await button(bridge,'Double').tap();await ready(bridge);
    assert.match(await bridge.locator('.pc-bridge-current').textContent(),/2 bridges/);
    bridge.once('dialog',d=>d.dismiss());await button(bridge,'Restart').tap();await ready(bridge);
    assert.match(await bridge.locator('.pc-bridge-current').textContent(),/2 bridges/);
    bridge.once('dialog',d=>d.accept());await button(bridge,'Restart').tap();await ready(bridge);
    assert.match(await bridge.locator('.pc-bridge-current').textContent(),/0 bridges/);
    await clue.reload();await ready(clue);assert.match(await clue.locator('.pc-loop-current').textContent(),/Selected/);
    assert.deepEqual(errors,[]);
  }finally{await browser?.close();await new Promise(r=>server.close(r));}
});
