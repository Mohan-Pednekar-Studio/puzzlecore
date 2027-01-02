import {spawnSync} from 'node:child_process';
import {fileURLToPath} from 'node:url';
const script=fileURLToPath(new URL('./host-wire.py',import.meta.url));
// All existing controller and DOM tests can exercise the actual compiled
// Swift wire in WASM. An explicitly requested WASM build must load or fail.
const wasmDirectory=process.env.PUZZLECORE_WASM_PACKAGE_DIR;
const wasmWire=wasmDirectory===undefined?null:
  await (await import('../wasm-fixture/wasm-wire.mjs')).createWasmWire(wasmDirectory);
export function nativeHostWire(text) {
  if (!process.env.PUZZLECORE_HOST_LIBRARY) throw Error('Set PUZZLECORE_HOST_LIBRARY to the built PuzzleMechanicsC library.');
  const p=spawnSync('python3',[script],{input:text+'\n',encoding:'utf8',timeout:10000,maxBuffer:131072});
  if(p.error||p.status!==0)throw Error('Real Swift wire failed: '+(p.error?.message??p.stderr));
  return p.stdout.trim();
}
export function hostWire(text) {
  return wasmWire?wasmWire(text):nativeHostWire(text);
}
export function generated(identity) {
  return JSON.parse(hostWire(JSON.stringify({schemaVersion:1,family:'pictureJigsaw',operation:'generate',...identity})));
}
// A witness from the real engine's public picture metadata, used only in tests.
// Browser interaction tests apply it to visible controls by their accessible names.
export const witness=(board,piece)=>({pieceID:piece.id,cell:piece.imageOrigin.y/board.unitsPerCell*board.columns+piece.imageOrigin.x/board.unitsPerCell,quarterTurns:(4-piece.initialQuarterTurns)%4});
