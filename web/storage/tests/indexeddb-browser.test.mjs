import test from 'node:test';
import assert from 'node:assert/strict';
import {createServer} from 'node:http';
import {readFile} from 'node:fs/promises';
import {pathToFileURL} from 'node:url';
import {hostWire} from '../../clue-loop/tests/host-wire.mjs';

const identity={recipeVersion:1,difficulty:'beginner',seed:'931'};
const scope={product:'neutral-fixture',slot:'one',occurrence:'2027-01-02:beginner'};
const databaseName='puzzlecore-test-practice-cas-v1';
const sources={
  '/storage.mjs':new URL('../indexeddb-cas.mjs',import.meta.url),
  '/controller.mjs':new URL('../../clue-loop/controller.mjs',import.meta.url),
  '/view.mjs':new URL('../../clue-loop/view.mjs',import.meta.url),
  '/style.css':new URL('../../clue-loop/style.css',import.meta.url)
};
// A fault is deliberately injected *after* the real IndexedDB commit only
// in the test page. All player actions still use ordinary visible controls.
const page='<!doctype html><html lang="en"><meta charset="utf-8"><meta name="viewport" content="width=device-width,initial-scale=1"><link rel="stylesheet" href="/style.css"><main id="fixture"></main><script type="module">'+
'import {openIndexedPracticeCAS} from "/storage.mjs";import {createClueLoopController} from "/controller.mjs";import {mountClueLoop} from "/view.mjs";'+
'const params=new URLSearchParams(location.search),scope={...'+JSON.stringify(scope)+',slot:params.get("slot")||"one"},identity={...'+JSON.stringify(identity)+',seed:params.get("seed")||"931"};'+
'try{const storage=await openIndexedPracticeCAS({databaseName:'+JSON.stringify(databaseName)+',scope,identity});'+
'let lose=params.has("lost");const controller=createClueLoopController({identity,occurrence:scope.occurrence,history:storage.history,request:async text=>(await fetch("/wire",{method:"POST",body:text})).text(),commit:async args=>{const ack=await storage.commit(args);if(ack&&lose){lose=false;throw Error("lost acknowledgment after actual commit");}return ack;}});'+
'mountClueLoop({root:document.getElementById("fixture"),controller});}catch{document.getElementById("fixture").textContent="Practice unavailable. Reload authoritative progress.";}</script></html>';

test('actual same-origin IndexedDB transactions: ABA fence, two tabs, lost acknowledgment and visible reopen',async()=>{
  const mod=process.env.PLAYWRIGHT_MODULE,library=await import(mod?pathToFileURL(mod).href:'playwright');
  const {chromium}=library.default??library;
  const server=createServer(async(req,res)=>{
    try{
      const pathname=new URL(req.url,'http://127.0.0.1').pathname;
      if(pathname==='/'&&req.method==='GET'){res.writeHead(200,{'Content-Type':'text/html'});res.end(page);}
      else if(Object.hasOwn(sources,pathname)&&req.method==='GET'){
        res.writeHead(200,{'Content-Type':pathname.endsWith('.css')?'text/css':'text/javascript'});res.end(await readFile(sources[pathname]));
      }else if(pathname==='/wire'&&req.method==='POST'){
        let body='';for await(const chunk of req)body+=chunk;
        res.writeHead(200,{'Content-Type':'application/json'});res.end(hostWire(body));
      }else{res.writeHead(404);res.end();}
    }catch{res.writeHead(500);res.end();}
  });
  await new Promise(resolve=>server.listen(0,'127.0.0.1',resolve));
  let browser;
  try{
    browser=await chromium.launch({headless:true,executablePath:process.env.CHROMIUM_EXECUTABLE||undefined,args:['--no-sandbox']});
    const url='http://127.0.0.1:'+server.address().port+'/';
    const context=await browser.newContext({viewport:{width:420,height:850},hasTouch:true});
    const a=await context.newPage(),b=await context.newPage(),errors=[];
    for(const p of [a,b])p.on('pageerror',e=>errors.push(e.message));
    const ready=async p=>p.waitForFunction(()=>document.querySelector('.pc-loop')?.getAttribute('aria-busy')==='false');
    const click=async(p,label)=>{await p.getByRole('button',{name:label,exact:true}).tap();await ready(p);};
    const current=async p=>p.locator('.pc-loop-current').textContent();
    const status=async p=>p.getByRole('status').textContent();
    const disabled=async p=>{
      for(const label of ['Select','Exclude','Clear','Undo','Restart'])
        assert.equal(await p.getByRole('button',{name:label,exact:true}).isDisabled(),true,label);
    };
    // Independent read-only inspection of the real database after visible
    // UI actions. Never writes state, revisions, or fixture shortcuts.
    const observe=(p,slot='one')=>p.evaluate(({databaseName,scope,slot})=>new Promise((resolve,reject)=>{
      const request=indexedDB.open(databaseName,1);
      request.onerror=()=>reject(request.error);
      request.onsuccess=()=>{
        const db=request.result,tx=db.transaction('records','readonly');
        const get=tx.objectStore('records').get([scope.product,slot,scope.occurrence]);
        tx.oncomplete=()=>{db.close();resolve(get.result??null);};
        tx.onabort=()=>{db.close();reject(tx.error);};
      };
    }),{databaseName,scope,slot});

    // Both tabs observe an absent record before any visible move.
    await Promise.all([a.goto(url),b.goto(url)]);await Promise.all([ready(a),ready(b)]);
    const empty=await current(a);assert.match(empty,/Unmarked/);assert.equal(await current(b),empty);
    assert.equal(await observe(a),null);
    await click(a,'Select');
    const first=await observe(a);assert.equal(first.revision,'1');assert.equal(JSON.parse(first.history).length,1);
    await click(a,'Undo');
    const ab=await observe(a);assert.equal(ab.revision,'2');assert.equal(ab.generation,first.generation);
    assert.deepEqual(JSON.parse(ab.history),[]);assert.equal(await current(a),empty);

    // B has the exact same empty input history but the older absent revision.
    // A history-only CAS would silently overwrite here; the real one must not.
    await click(b,'Select');assert.match(await status(b),/progress changed elsewhere/i);
    await disabled(b);assert.deepEqual(await observe(b),ab);
    await b.reload();await ready(b);assert.equal(await current(b),empty);
    await click(b,'Select');
    const third=await observe(b);assert.equal(third.revision,'3');assert.equal(third.generation,ab.generation);
    await click(a,'Select');assert.match(await status(a),/progress changed elsewhere/i);
    await disabled(a);assert.deepEqual(await observe(a),third);

    // Real durable write followed by lost acknowledgment. Only authoritative
    // reload may discover the actual successful mark.
    await b.goto(url+'?lost=1');await ready(b);const selected=await current(b);
    assert.match(selected,/Selected/);
    await click(b,'Exclude');assert.match(await status(b),/Save outcome unknown/);await disabled(b);
    assert.equal(await current(b),selected);
    const fourth=await observe(b);assert.equal(fourth.revision,'4');
    assert.equal(fourth.generation,third.generation);
    assert.equal(JSON.parse(fourth.history).at(-1)[1],1);
    await b.goto(url);await ready(b);assert.match(await current(b),/Excluded/);
    await click(b,'Undo');
    const fifth=await observe(b);assert.equal(fifth.revision,'5');assert.equal(fifth.generation,fourth.generation);
    assert.match(await current(b),/Selected/);

    // Slot isolation and same-occurrence identity mismatch fail closed.
    const other=await context.newPage();await other.goto(url+'?slot=two');await ready(other);
    assert.match(await current(other),/Unmarked/);assert.equal(await observe(other,'two'),null);
    await click(other,'Select');assert.equal((await observe(other,'two')).revision,'1');
    assert.deepEqual(await observe(b),fifth);
    await other.goto(url+'?seed=932');
    await other.getByText('Practice unavailable. Reload authoritative progress.',{exact:true}).waitFor();
    assert.deepEqual(await observe(b),fifth);
    // Concurrent normal visible writes in separate same-origin tabs. Exactly
    // one overlapping first-write transaction wins; the other is fenced.
    const raceA=await context.newPage(),raceB=await context.newPage();
    for(const p of [raceA,raceB])p.on('pageerror',e=>errors.push(e.message));
    await Promise.all([raceA.goto(url+'?slot=race'),raceB.goto(url+'?slot=race')]);
    await Promise.all([ready(raceA),ready(raceB)]);
    assert.equal(await observe(raceA,'race'),null);
    await Promise.all([click(raceA,'Select'),click(raceB,'Exclude')]);
    const conflicts=await Promise.all([status(raceA),status(raceB)]);
    assert.equal(conflicts.filter(s=>/progress changed elsewhere/i.test(s)).length,1);
    await disabled(/progress changed elsewhere/i.test(conflicts[0])?raceA:raceB);
    const winner=await observe(raceA,'race');
    assert.equal(winner.revision,'1');assert.equal(JSON.parse(winner.history).length,1);
    await Promise.all([raceA.reload(),raceB.reload()]);await Promise.all([ready(raceA),ready(raceB)]);
    assert.equal(await current(raceA),await current(raceB));
    assert.match(await current(raceA),JSON.parse(winner.history)[0][1]===2?/Selected/:/Excluded/);
    assert.deepEqual(await observe(raceB,'race'),winner);
    // Separate adversarial STORAGE API probes in a real browser. These are
    // not gameplay controls or UI assertions; the visible flows above remain
    // untouched. No fake IndexedDB or mocked transaction outcomes.
    const malicious=await a.evaluate(async({databaseName,scope,identity})=>{
      const {openIndexedPracticeCAS}=await import('/storage.mjs');
      let reads=0,accessorRejected=false,prototypeRejected=false,identityRejected=false,identityReads=0;
      const getterScope={product:scope.product,occurrence:scope.occurrence};
      Object.defineProperty(getterScope,'slot',{enumerable:true,get(){
        reads++;return reads===1?'getter-expected':'getter-other';
      }});
      try{const bad=await openIndexedPracticeCAS({databaseName,scope:getterScope,identity});bad.close();}
      catch(e){accessorRejected=e instanceof TypeError;}
      const prototypeScope=Object.assign(Object.create({undesired:true}),scope,{slot:'prototype-slot'});
      try{const bad=await openIndexedPracticeCAS({databaseName,scope:prototypeScope,identity});bad.close();}
      catch(e){prototypeRejected=e instanceof TypeError;}
      const getterIdentity={recipeVersion:identity.recipeVersion,difficulty:identity.difficulty};
      Object.defineProperty(getterIdentity,'seed',{enumerable:true,get(){identityReads++;return identity.seed;}});
      try{const bad=await openIndexedPracticeCAS({databaseName,scope:{...scope,slot:'identity-getter'},identity:getterIdentity});bad.close();}
      catch(e){identityRejected=e instanceof TypeError;}
      return {reads,accessorRejected,prototypeRejected,identityRejected,identityReads};
    },{databaseName,scope,identity});
    assert.deepEqual(malicious,{reads:0,accessorRejected:true,prototypeRejected:true,identityRejected:true,identityReads:0});
    for(const slot of ['getter-expected','getter-other','prototype-slot','identity-getter'])
      assert.equal(await observe(a,slot),null,slot);

    const acceptedHistory=JSON.parse(first.history),emptyHistory=JSON.parse(ab.history);
    const overlap=await a.evaluate(async({databaseName,scope,identity,acceptedHistory,emptyHistory})=>{
      const {openIndexedPracticeCAS}=await import('/storage.mjs');
      const observedScope={...scope,slot:'adapter-overlap'};
      const storage=await openIndexedPracticeCAS({databaseName,scope:observedScope,identity});
      const args={occurrence:scope.occurrence,identity,previous:emptyHistory,next:acceptedHistory};
      // Both calls use one adapter before the asynchronous get/put completes.
      const first=storage.commit(args),second=storage.commit(args);
      const results=await Promise.allSettled([first,second]);
      let laterRejected=false;
      try{await storage.commit({...args,previous:acceptedHistory,next:emptyHistory});}
      catch{laterRejected=true;}
      const prior={fenced:storage.fenced,revision:storage.revision,history:storage.history};
      storage.close();
      const fresh=await openIndexedPracticeCAS({databaseName,scope:observedScope,identity});
      const reopened={revision:fresh.revision,history:fresh.history};
      const ack=await fresh.commit({...args,previous:acceptedHistory,next:emptyHistory});
      const after={revision:fresh.revision,history:fresh.history};
      fresh.close();
      return {results:results.map(r=>r.status==='fulfilled'?r.value:r.status),laterRejected,prior,reopened,ack,after};
    },{databaseName,scope,identity,acceptedHistory,emptyHistory});
    assert.deepEqual(overlap,{
      results:[true,'rejected'],laterRejected:true,
      prior:{fenced:true,revision:'1',history:acceptedHistory},
      reopened:{revision:'1',history:acceptedHistory},ack:true,
      after:{revision:'2',history:emptyHistory}
    });
    const overlapRecord=await observe(a,'adapter-overlap');
    assert.equal(overlapRecord.revision,'2');
    assert.deepEqual(JSON.parse(overlapRecord.history),emptyHistory);
    assert.deepEqual(errors,[]);
  }finally{await browser?.close();await new Promise(resolve=>server.close(resolve));}
});
