import assert from 'node:assert/strict';
import {spawnSync} from 'node:child_process';
import {fileURLToPath} from 'node:url';
const script=fileURLToPath(new URL('../wasm-fixture/host-wire.py',import.meta.url));
export function hostWire(text){
  const result=spawnSync('python3',[script],{input:text,encoding:'utf8',env:process.env});
  assert.equal(result.status,0,result.stderr);return result.stdout.trim();
}
