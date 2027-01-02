import assert from 'node:assert/strict';
import {spawnSync} from 'node:child_process';
import {fileURLToPath} from 'node:url';
const script=fileURLToPath(new URL('./host-wire.py',import.meta.url));
export function hostWire(text){
  const r=spawnSync('python3',[script],{input:text,encoding:'utf8',env:process.env});
  assert.equal(r.status,0,r.stderr);return r.stdout;
}
