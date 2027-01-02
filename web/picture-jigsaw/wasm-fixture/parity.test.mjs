import assert from 'node:assert/strict';
import {WASI} from 'node:wasi';
import {createHash} from 'node:crypto';
import {readFileSync, writeFileSync, mkdtempSync, openSync, closeSync, rmSync} from 'node:fs';
import {tmpdir} from 'node:os';
import {join} from 'node:path';
import test from 'node:test';
import {hostWire,witness as expectedPlacement} from '../tests/host-wire.mjs';

test('actual WASI wire bytes match the independent native C ABI', async () => {
  const wasmFile=process.env.PUZZLECORE_WASI_BINARY;
  assert.ok(wasmFile,'Set PUZZLECORE_WASI_BINARY to the built fixture WASM');
  const requests=[], expected=[];
  const compare=text=>{
    const raw=typeof text==='string'?text:JSON.stringify(text);
    const body=hostWire(raw);
    requests.push(raw);expected.push(body);
    return JSON.parse(body);
  };
  const base={family:'pictureJigsaw',schemaVersion:1};
  assert.equal(compare({...base,operation:'capabilities'}).recipeVersion,1);
  for(const [difficulty,seed,size] of [['beginner','0',9],['easy','18446744073709551615',16]]) {
    const identity={...base,recipeVersion:1,difficulty,seed};
    const board=compare({...identity,operation:'generate'});
    assert.equal(board.pieces.length,size);
    const witness=piece=>expectedPlacement(board,piece);
    const first=witness(board.pieces[0]);
    let placements=[];
    assert.equal(compare({...identity,operation:'place',placements,placement:{...first,cell:(first.cell+1)%size}}).error,'moveUnavailable');
    for(const piece of board.pieces) {
      const placement=witness(piece);
      const selection={pieceID:placement.pieceID,quarterTurns:placement.quarterTurns};
      assert.equal(compare({...identity,operation:'presentation',placements,selection}).presentation.selection.pieceID,piece.id);
      const count=placements.length+1;
      placements=compare({...identity,operation:'place',placements,placement}).placements;
      assert.equal(placements.length,count);
      if(count===1) assert.deepEqual(compare({...identity,operation:'undo',placements}).placements,[]);
    }
    assert.equal(compare({...identity,operation:'open',placements}).solved,true);
    assert.equal(compare({...identity,operation:'presentation',placements,selection:null}).presentation.solved,true);
    assert.equal(compare({...identity,operation:'undo',placements}).error,'moveUnavailable');
    assert.deepEqual(compare({...identity,operation:'restart',placements}).placements,[]);
  }
  for(const raw of [
    '{"schemaVersion":1,"schemaVersion":1,"family":"pictureJigsaw","operation":"capabilities"}',
    JSON.stringify({...base,operation:'capabilities',unreviewed:true}),
    JSON.stringify({...base,operation:'generate',recipeVersion:1,difficulty:'easy',seed:'18446744073709551616'}),
    JSON.stringify({...base,operation:'generate',recipeVersion:1,difficulty:'easy',seed:'01'}),
    JSON.stringify({...base,operation:'capabilities',oversized:'x'.repeat(4097)})
  ]) assert.equal(typeof compare(raw).error,'string');
  assert.equal(expected.length,70);
  const scratch=mkdtempSync(join(tmpdir(),'jigsaw-wasi-probe-'));
  try {
    const input=join(scratch,'input'),output=join(scratch,'output');
    writeFileSync(input,requests.join('\n')+'\n');
    const stdin=openSync(input,'r'),stdout=openSync(output,'w');
    try {
      const bytes=readFileSync(wasmFile);
      const wasi=new WASI({version:'preview1',args:['proof'],env:{},preopens:{},returnOnExit:true,stdin,stdout,stderr:2});
      const instance=await WebAssembly.instantiate(await WebAssembly.compile(bytes),wasi.getImportObject());
      assert.equal(wasi.start(instance),0);
      const responses=readFileSync(output,'utf8').trimEnd().split('\n');
      assert.equal(responses.length,70);
      assert.deepEqual(responses,expected);
      console.log('ACTUAL WASI byte-identical native C / WASM responses:',responses.length);
      console.log('WASM_SHA256='+createHash('sha256').update(bytes).digest('hex'));
    } finally { closeSync(stdin);closeSync(stdout); }
  } finally { rmSync(scratch,{recursive:true,force:true}); }
});
