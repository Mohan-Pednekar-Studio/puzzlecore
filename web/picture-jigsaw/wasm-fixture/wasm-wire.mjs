// Test-only loader for the actual generated BridgeJS browser-target package.
// No host bridge fallback, simulated engine or product page.
import {readFile, realpath} from 'node:fs/promises';
import {join} from 'node:path';
import {pathToFileURL} from 'node:url';

export async function createWasmWire(directory) {
  if (!directory) throw Error('Set PUZZLECORE_WASM_PACKAGE_DIR to the generated fixture package.');
  const folder = await realpath(directory);
  const bytes = await readFile(join(folder, 'PictureJigsawWasmFixture.wasm'));
  // Passing the compiled module into the generated loader is the same
  // supported interface as the product's compressed browser loader.
  const module = await WebAssembly.compile(bytes);
  const {init} = await import(pathToFileURL(join(folder, 'index.js')).href);
  const result = await init({module, getImports: () => ({})});
  if (!(result.instance instanceof WebAssembly.Instance) ||
      typeof result.exports?.pictureJigsawWireRequest !== 'function') {
    throw Error('Fixture did not instantiate its actual WASM BridgeJS export.');
  }
  return text => {
    const resultText = result.exports.pictureJigsawWireRequest(text);
    if (typeof resultText !== 'string') throw Error('WASM wire did not return UTF-8 JSON text.');
    return resultText;
  };
}
