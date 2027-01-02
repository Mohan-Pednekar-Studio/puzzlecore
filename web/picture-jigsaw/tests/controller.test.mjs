import test from 'node:test';
import assert from 'node:assert/strict';
import {createPictureJigsawController} from '../controller.mjs';
import {hostWire,generated,witness} from './host-wire.mjs';
const identity={recipeVersion:1,difficulty:'easy',seed:'18446744073709551615'};
test('real Swift wire: all four rotations, wrong drop, accepted save, undo, completion and replay',async()=>{
  const board=generated(identity), accepted=[];
  let persisted=[];
  const controller=createPictureJigsawController({request:hostWire,identity,commit:(next,previous)=>{
    assert.deepEqual(previous,persisted); persisted=next; accepted.push(next);
  }});
  const initial=await controller.open();
  assert.equal(initial.tray.length,16);
  assert.equal(initial.rows,4);
  assert.equal(initial.cells.length,16);
  const piece=board.pieces.find(p=>p.initialQuarterTurns!==0);
  const move=witness(board,piece);
  await controller.select(piece.id);
  const allShapes=new Set();
  for(let i=0;i<4;i++){
    const scene=controller.current;
    allShapes.add(JSON.stringify(scene.tray.find(p=>p.pieceID===piece.id).sourceToScene));
    await controller.rotate();
  }
  assert.equal(allShapes.size,4); assert.equal(accepted.length,0);
  await assert.rejects(controller.place(move.cell),{code:'moveUnavailable'});
  assert.equal(accepted.length,0);
  for(let i=0;i<move.quarterTurns;i++)await controller.rotate();
  await assert.rejects(controller.place((move.cell+1)%16),{code:'moveUnavailable'});
  await controller.place(move.cell);
  assert.equal(controller.current.cells[move.cell],piece.id);
  assert.deepEqual(persisted,[move]);
  assert.equal(controller.current.placed.length,1);
  await controller.undo();
  assert.deepEqual(controller.current,initial);
  for(const p of board.pieces){
    const m=witness(board,p);
    await controller.select(p.id);
    for(let i=0;i<m.quarterTurns;i++)await controller.rotate();
    await controller.place(m.cell);
  }
  assert.equal(controller.current.solved,true);
  assert.equal(controller.current.tray.length,0);
  assert.equal(controller.current.canUndo,false);
  const replay=createPictureJigsawController({request:hostWire,identity,placements:persisted,commit:()=>assert.fail()});
  assert.deepEqual(await replay.open(),controller.current);
});
test('real Swift wire: rejected persistence changes neither history nor presentation; retry succeeds',async()=>{
  const input={recipeVersion:1,difficulty:'beginner',seed:'5'};
  const board=generated(input), move=witness(board,board.pieces[0]);
  let reject=true;
  const ui=createPictureJigsawController({request:hostWire,identity:input,commit:()=>{if(reject)throw Error('save conflict');}});
  await ui.open(); await ui.select(move.pieceID);
  assert.equal(ui.current.canRotate,false);
  await assert.rejects(ui.rotate(),{code:'moveUnavailable'});
  const before=ui.current;
  await assert.rejects(ui.place(move.cell),/save conflict/);
  assert.deepEqual(ui.placements,[]); assert.deepEqual(ui.current,before);
  reject=false; await ui.place(move.cell); assert.deepEqual(ui.placements,[move]);
});
test('real Swift wire: concurrent operation blocked and corrupted history not replaced',async()=>{
  let unblock, hold=false;
  const input={recipeVersion:1,difficulty:'beginner',seed:'1'};
  const ui=createPictureJigsawController({identity:input,request:async text=>{
    if(hold)await new Promise(r=>unblock=r);
    return hostWire(text);
  },commit:()=>assert.fail()});
  await ui.open();
  hold=true; const selecting=ui.select(0);
  await assert.rejects(ui.undo(),{code:'busy'});
  unblock(); await selecting;
  const broken=createPictureJigsawController({identity:input,placements:[{pieceID:99,cell:99,quarterTurns:0}],request:hostWire,commit:()=>assert.fail()});
  await assert.rejects(broken.open(),{code:'engineRejected'});
  assert.equal(broken.current,null);
});
