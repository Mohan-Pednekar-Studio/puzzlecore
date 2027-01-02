// Requires both independently built products: the existing neutral C ABI
// and this isolated actual SwiftWASM package. Never falls back to host.
import test from 'node:test';
import assert from 'node:assert/strict';
import {hostWire,nativeHostWire,witness} from '../tests/host-wire.mjs';

test('actual WASM and native C wire bytes agree across the picture-jigsaw contract',async()=>{
  assert.ok(process.env.PUZZLECORE_WASM_PACKAGE_DIR, 'Actual WASM fixture package is required');
  function compare(text) {
    const raw=typeof text==='string'?text:JSON.stringify(text);
    const native=nativeHostWire(raw);
    assert.equal(hostWire(raw),native,'wire bytes differ');
    return JSON.parse(native);
  }
  const base={family:'pictureJigsaw',schemaVersion:1};
  const capability=compare({...base,operation:'capabilities'});
  assert.equal(capability.recipeVersion,1);
  for(const [difficulty,seed,size] of [
    ['beginner','0',9],['easy','18446744073709551615',16]
  ]) {
    const keys={...base,recipeVersion:1,difficulty,seed};
    const generated=compare({...keys,operation:'generate'});
    assert.equal(generated.pieces.length,size);
    let placements=[];
    const first=witness(generated,generated.pieces[0]);
    const invalid=compare({...keys,operation:'place',placements,placement:{...first,cell:(first.cell+1)%size}});
    assert.equal(invalid.error,'moveUnavailable');
    for(const piece of generated.pieces) {
      const placement=witness(generated,piece);
      const selection={pieceID:placement.pieceID,quarterTurns:placement.quarterTurns};
      const drawing=compare({...keys,operation:'presentation',placements,selection});
      assert.equal(drawing.presentation.selection.pieceID,placement.pieceID);
      const expectedCount=placements.length+1;
      const next=compare({...keys,operation:'place',placements,placement});
      placements=next.placements;
      assert.equal(placements.length,expectedCount);
      if(placements.length===1) {
        const undone=compare({...keys,operation:'undo',placements});
        assert.deepEqual(undone.placements,[]);
      }
    }
    assert.equal(placements.length,size);
    const restored=compare({...keys,operation:'open',placements});
    assert.equal(restored.solved,true);
    const final=compare({...keys,operation:'presentation',placements,selection:null});
    assert.equal(final.presentation.solved,true);
    assert.equal(final.presentation.tray.length,0);
    assert.equal(compare({...keys,operation:'undo',placements}).error,'moveUnavailable');
    const restarted=compare({...keys,operation:'restart',placements});
    assert.deepEqual(restarted.placements,[]);
    assert.equal(restarted.solved,false);
  }
  for(const raw of [
    '{"schemaVersion":1,"schemaVersion":1,"family":"pictureJigsaw","operation":"capabilities"}',
    JSON.stringify({...base,operation:'capabilities',unreviewed:true}),
    JSON.stringify({...base,operation:'generate',recipeVersion:1,difficulty:'easy',seed:'18446744073709551616'}),
    JSON.stringify({...base,operation:'generate',recipeVersion:1,difficulty:'easy',seed:'01'}),
    JSON.stringify({...base,operation:'capabilities',oversized:'x'.repeat(4097)})
  ]) {
    assert.equal(typeof compare(raw).error,'string');
  }
});
