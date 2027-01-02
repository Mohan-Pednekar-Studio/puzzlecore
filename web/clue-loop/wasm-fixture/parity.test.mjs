import assert from 'node:assert/strict';
import {WASI} from 'node:wasi';
import {createHash} from 'node:crypto';
import {readFileSync, writeFileSync, mkdtempSync, openSync, closeSync, rmSync} from 'node:fs';
import {tmpdir} from 'node:os';
import {join} from 'node:path';
import test from 'node:test';
import {fileURLToPath} from 'node:url';
import {spawnSync} from 'node:child_process';

function vectors() {
  assert.ok(process.env.PUZZLECORE_HOST_LIBRARY,'Set PUZZLECORE_HOST_LIBRARY to the built native C ABI');
  const script=fileURLToPath(new URL('./host-wire.py',import.meta.url));
  const requests=[], nativeOutputs=[];
  const compare=text=>{
    const raw=typeof text==='string'?text:JSON.stringify(text);
    const native=spawnSync('python3',[script],{input:raw+'\n',timeout:10000,maxBuffer:131072});
    assert.equal(native.status,0,native.error?.message??native.stderr?.toString());
    assert.equal(native.stdout.at(-1),10);
    requests.push(raw);nativeOutputs.push(native.stdout);
    return JSON.parse(new TextDecoder('utf-8',{fatal:true}).decode(native.stdout.subarray(0,-1)));
  };
  const base={family:'clueLoopFence',schemaVersion:1};
  assert.equal(compare({...base,operation:'capabilities'}).maximumRequestBytes,32768);
  for(const difficulty of ['beginner','easy']) {
    const identity={...base,recipeVersion:1,difficulty,seed:'18446744073709551615'};
    const generated=compare({...identity,operation:'generate'});
    assert.equal(generated.seed,identity.seed);
    assert.equal(generated.board.edges.length,24);
    assert.equal(generated.board.vertices.length,16);
    assert.deepEqual(generated.history,[]);
    assert.deepEqual(compare({...identity,operation:'open',history:[]}),generated);
  }
  const identity={...base,recipeVersion:1,difficulty:'beginner',seed:'42'};
  const generated=compare({...identity,operation:'generate'});
  const mark=compare({...identity,operation:'mark',history:[],input:[23,1]});
  assert.deepEqual(mark.history,[[23,1]]);
  assert.deepEqual(compare({...identity,operation:'undo',history:mark.history}),generated);
  assert.equal(compare({...identity,operation:'mark',history:mark.history,input:[23,1]}).error,'moveUnavailable');
  const history=Array.from({length:4096},(_,i)=>[23,i%2?0:1]);
  const raw=JSON.stringify({...identity,operation:'open',history});
  assert.ok(raw.length>28000&&raw.length<32768);
  const padded=raw.padEnd(32768,' ');
  const full=compare(padded);
  assert.deepEqual(full.history,history);
  assert.deepEqual(full.board.editableEdgeIDs,[]);
  assert.equal(compare(padded+' ').error,'requestTooLarge');
  assert.equal(compare({...identity,operation:'mark',history,input:[23,1]}).error,'moveUnavailable');
  assert.equal(compare({...identity,operation:'undo',history}).history.length,4095);
  assert.deepEqual(compare({...identity,operation:'restart',history}),generated);
  for(const bad of [
    {...identity,operation:'generate',seed:'01'},
    {...identity,operation:'generate',occurrence:'today'},
    {...identity,operation:'mark',history:[],input:[23,-1]},
    {...identity,operation:'mark',history:[],input:[24,1]},
    {...identity,operation:'open',history:[[23,1],[23,1]]},
    {...identity,operation:'open',history:[...history,[23,1]]},
    '{"schemaVersion":1,"schemaVersion":1,"family":"clueLoopFence","operation":"capabilities"}'
  ])assert.equal(typeof compare(bad).error,'string');
  for(const bad of [
    {...base,operation:'capabilities',schemaVersion:2147483648},
    {...identity,operation:'generate',recipeVersion:2147483648},
    {...identity,operation:'mark',history:[],input:[2147483648,1]},
    {...identity,operation:'mark',history:[],input:[23,2147483648]}
  ])assert.deepEqual(compare(bad),{error:'invalidRequest',schemaVersion:1});
  return {input:requests.join('\n')+'\n',output:Buffer.concat(nativeOutputs),count:requests.length};
}

test('native host C wire vectors exercise both bands and the 32 KiB history',()=>{
  const v=vectors();
  assert.equal(v.count,25);
  console.log('ACTUAL C ABI response bytes:',v.output.length);
});

test('actual WASI wire bytes match native C, including full history',async()=>{
  const wasmFile=process.env.PUZZLECORE_WASI_BINARY;
  assert.ok(wasmFile,'Set PUZZLECORE_WASI_BINARY to the built clue-loop fixture WASM');
  const v=vectors();
  const scratch=mkdtempSync(join(tmpdir(),'clue-loop-wasi-'));
  try {
    const input=join(scratch,'input'),output=join(scratch,'output');
    writeFileSync(input,v.input);
    const stdin=openSync(input,'r'),stdout=openSync(output,'w');
    try {
      const bytes=readFileSync(wasmFile);
      const wasi=new WASI({version:'preview1',args:['proof'],env:{},preopens:{},returnOnExit:true,stdin,stdout,stderr:2});
      const instance=await WebAssembly.instantiate(await WebAssembly.compile(bytes),wasi.getImportObject());
      assert.equal(wasi.start(instance),0);
      assert.ok(readFileSync(output).equals(v.output),'WASI and native C raw bytes/delimiters differ');
      console.log('ACTUAL WASI byte parity responses:',v.count,'SHA256='+createHash('sha256').update(bytes).digest('hex'));
    } finally {closeSync(stdin);closeSync(stdout);}
  } finally {rmSync(scratch,{recursive:true,force:true});}
});
