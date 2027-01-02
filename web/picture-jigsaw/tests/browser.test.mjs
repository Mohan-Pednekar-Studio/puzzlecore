import test from 'node:test';
import assert from 'node:assert/strict';
import {createServer} from 'node:http';
import {readFile} from 'node:fs/promises';
import {fileURLToPath,pathToFileURL} from 'node:url';
import {hostWire,generated,witness} from './host-wire.mjs';

const identity={recipeVersion:1,difficulty:'easy',seed:'14'};
const board=generated(identity), piece=board.pieces.find(p=>p.initialQuarterTurns!==0), move=witness(board,piece);
const root=fileURLToPath(new URL('../',import.meta.url));
const allowed=new Set(['/controller.mjs','/view.mjs','/style.css']);
const asset='<svg xmlns="http://www.w3.org/2000/svg" viewBox="0 0 400 400"><rect width="400" height="400" fill="#2456ad"/><circle cx="100" cy="100" r="80" fill="#ffdc48"/><path d="M0 400 L400 20 L400 400Z" fill="#e86689"/><rect x="25" y="250" width="65" height="100" fill="#a5d65a"/></svg>';
const page=`<!doctype html><html lang="en"><head><meta charset="utf-8"><meta name="viewport" content="width=device-width,initial-scale=1"><link rel="stylesheet" href="/style.css"></head><body style="margin:8px"><div id="fixture"></div><script type="module">
import {createPictureJigsawController} from '/controller.mjs'; import {mountPictureJigsaw} from '/view.mjs';
const controller=createPictureJigsawController({identity:${JSON.stringify(identity)},placements:JSON.parse(localStorage.getItem('fixture')||'[]'),request:async text=>(await fetch('/wire',{method:'POST',body:text})).text(),commit:(next,previous)=>{if(JSON.stringify(previous)!==JSON.stringify(JSON.parse(localStorage.getItem('fixture')||'[]')))throw Error('stale');localStorage.setItem('fixture',JSON.stringify(next));}});
mountPictureJigsaw({root:document.getElementById('fixture'),controller,imageURL:'/image.svg',imageDescription:'Blue, gold, pink and green geometric shapes'});
</script></body></html>`;
test('real browser: visible keyboard and touch controls use real Swift projection, correct durable replay',async()=>{
  const mod=process.env.PLAYWRIGHT_MODULE;
  const {chromium}=await import(mod?pathToFileURL(mod).href:'playwright');
  let requests=[];
  const server=createServer(async(req,res)=>{
    try{
      if(req.url==='/'&&req.method==='GET'){res.writeHead(200,{'Content-Type':'text/html'});res.end(page);}
      else if(req.url==='/image.svg'){res.writeHead(200,{'Content-Type':'image/svg+xml'});res.end(asset);}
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
    const context=await browser.newContext({viewport:{width:320,height:740},hasTouch:true,deviceScaleFactor:1});
    const p=await context.newPage(), errors=[];
    p.on('pageerror',e=>errors.push(e.message));
    await p.goto('http://127.0.0.1:'+server.address().port+'/');
    await p.getByText('0 of 16 pieces placed.',{exact:false}).waitFor();
    const selected=p.getByRole('button',{name:new RegExp('^Piece '+(piece.id+1)+',')});
    await selected.focus(); await p.keyboard.press('Enter');
    await p.getByText('Piece '+(piece.id+1)+' selected.',{exact:false}).waitFor();
    assert.equal(await selected.getAttribute('aria-pressed'),'true');
    const pose=JSON.parse(hostWire(JSON.stringify({family:'pictureJigsaw',schemaVersion:1,operation:'presentation',...identity,placements:[],selection:{pieceID:piece.id,quarterTurns:0}}))).presentation.tray.find(x=>x.pieceID===piece.id);
    assert.equal(await selected.locator('image').getAttribute('transform'),'matrix('+['a','b','c','d','tx','ty'].map(k=>pose.sourceToScene[k]).join(' ')+')');
    const cell=p.getByRole('button',{name:'Row '+(Math.floor(move.cell/4)+1)+', column '+(move.cell%4+1)+', empty'});
    await cell.tap();
    await p.getByText('That piece does not fit there in its current orientation.',{exact:true}).waitFor();
    for(let n=0;n<move.quarterTurns;n++){
      const rotate=p.getByRole('button',{name:'Rotate clockwise'});
      const index=requests.length;
      await rotate.tap();
      await p.waitForFunction(()=>document.querySelector('.pc-jigsaw')?.getAttribute('aria-busy')==='false');
      assert.equal(requests[index].selection.quarterTurns,(n+1)%4);
    }
    await cell.tap();
    await p.getByText('1 of 16 pieces placed.',{exact:false}).waitFor();
    assert.equal(await p.getByRole('button',{name:new RegExp('occupied by piece '+(piece.id+1)+'$')}).count(),1);
    assert.equal(await p.evaluate(()=>document.documentElement.scrollWidth),320);
    await p.reload();
    await p.getByText('1 of 16 pieces placed.',{exact:false}).waitFor();
    const undo=p.getByRole('button',{name:'Undo'}); await undo.focus(); await p.keyboard.press('Space');
    await p.getByText('0 of 16 pieces placed.',{exact:false}).waitFor();
    assert.deepEqual(errors,[]);
  } finally{await browser?.close();await new Promise(resolve=>server.close(resolve));}
});
