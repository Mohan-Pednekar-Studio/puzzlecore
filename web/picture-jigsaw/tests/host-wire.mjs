import {spawnSync} from 'node:child_process';
import {fileURLToPath} from 'node:url';
const script=fileURLToPath(new URL('./host-wire.py',import.meta.url));
export function hostWire(text) {
  if (!process.env.PUZZLECORE_HOST_LIBRARY) throw Error('Set PUZZLECORE_HOST_LIBRARY to the built PuzzleMechanicsC library.');
  const p=spawnSync('python3',[script],{input:text+'\n',encoding:'utf8',timeout:10000,maxBuffer:131072});
  if(p.error||p.status!==0)throw Error('Real Swift wire failed: '+(p.error?.message??p.stderr));
  return p.stdout.trim();
}
export function generated(identity) {
  return JSON.parse(hostWire(JSON.stringify({schemaVersion:1,family:'pictureJigsaw',operation:'generate',...identity})));
}
// A witness from the real engine's public picture metadata, used only in tests.
// Browser interaction tests apply it to visible controls by their accessible names.
export const witness=(board,piece)=>({pieceID:piece.id,cell:piece.imageOrigin.y/board.unitsPerCell*board.columns+piece.imageOrigin.x/board.unitsPerCell,quarterTurns:(4-piece.initialQuarterTurns)%4});
