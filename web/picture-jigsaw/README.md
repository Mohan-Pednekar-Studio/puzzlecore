# Shared picture-jigsaw browser adapter (practice prototype)

This is a reusable, dependency-free ES module and CSS layer; not a product,
catalog entry, asset pack or release. The shared engine
[`PictureJigsawWireV1`](../../docs/PICTURE-JIGSAW-WIRE.md) supplies all puzzle
rules and the exact drawing projection. Both product web shells can import
these same files from a reviewed immutable PuzzleCore revision.

## Connecting a consumer

The consumer passes an authorized image URL/description, its exact puzzle
identity and existing input-only save, and a wire transport that sends the
UTF-8 JSON string to the shared WASM engine and returns the UTF-8 JSON response.
No application API or storage, image download, account, scoring, payment or
admission policy is provided here.

```js
import { createPictureJigsawController } from './picture-jigsaw/controller.mjs';
import { mountPictureJigsaw } from './picture-jigsaw/view.mjs';
// Load ./picture-jigsaw/style.css in the host HTML.
const controller = createPictureJigsawController({
  // Existing worker transport invokes the exact engine export described below.
  request: text => pictureJigsawWorkerRequest(text),
  identity: { recipeVersion: 1, difficulty: 'beginner', seed: '42' },
  placements: existingInputOnlyPlacements,
  // Resolve only after atomic isolated save replacement; throw on stale/failure.
  commit: (candidate, previous) => commitPracticeSave(candidate, previous)
});
const view = mountPictureJigsaw({
  root: document.querySelector('#practice-board'), controller,
  imageURL: legalLocalImageURL, imageDescription: 'A description of the full picture'
});
await view.ready;
// view.destroy() when the route closes. In-flight accepted saves belong to the
// consumer and are not cancelled by removing the view.
```

The existing product WASM builders use distinct Swift entry points, rather
than a neutral WASM export package. The only required additional bridge
operation in each builder is the same pass-through. In its existing
JavaScriptKit/BridgeJS target this is (no new package, rule or data copy):

```swift
import Foundation
import PuzzleMechanics
import JavaScriptKit

@JS func pictureJigsawWireRequest(_ text: String) -> String {
    String(decoding: PictureJigsawWireV1.handle(Data(text.utf8)), as: UTF8.self)
}
```

A worker sends the text to that function, returns the string untouched and
correlates requests. This adapter accepts the same promise-based request from
either product. Never implement a separate puzzle generator in a browser;
use the same pinned engine revision on all supported platforms.

**Integration status:** this repository does not contain a Swift WASM package,
SDK or JS export today. The exact bridge snippet follows the existing
product JavaScriptKit pattern; it has not been compiled for WASM. Do not claim
WASM or product/browser-device parity until the product integration runs
through the actual built WASM and visible controls. Host tests use the exact
Swift wire through its already-existing C ABI, not a JS mock engine.

## Controls and drawing

- Native HTML buttons: select a piece, rotate clockwise when the engine allows
  it, choose a board square; Undo and Clear selection are visible. Keyboard
  Tab/Shift+Tab and Enter/Space, pointer and touch use the same actions.
- All accepted placements and replay come from the engine. Wrong drops do
  not change the save or drawing. A save conflict is surfaced without replacing
  accepted history, and temporary selection never persists.
- SVG uses the returned polygon, bounds, source-to-scene affine matrix and
  full picture dimensions verbatim. Each placed piece is clipped in one
  uniform board coordinate space; each tray piece fits its supplied bounds.
- Piece labels use the returned oriented edges; row/column occupancy, selected
  piece, progress and errors are labelled/announced. A full accessible reference
  picture is available independently of the puzzle interaction.
- Consumer controls image suitability/rights and any cropping before mounting.
  The renderer fits that image in the engine's assembled rectangle.

## Focused proof (Linux/host)

Build the existing Swift C ABI product, no package changes:

```sh
swift build --product PuzzleMechanicsC
export PUZZLECORE_HOST_LIBRARY="$PWD/.build/debug/libPuzzleMechanicsC.so"
node --test web/picture-jigsaw/tests/controller.test.mjs
# Optional DOM test: install jsdom in a separate test harness, not runtime.
JSDOM_MODULE=/path/to/jsdom/lib/api.js node --test web/picture-jigsaw/tests/dom.test.mjs
# Browser test: with Playwright and Chromium installed in the test harness.
PLAYWRIGHT_MODULE=/path/to/playwright/index.mjs \
CHROMIUM_EXECUTABLE=/path/to/chromium node --test web/picture-jigsaw/tests/browser.test.mjs
```

The test fixture is a small original geometric SVG, not a consumer asset.
The host ABI transport is for tests only; browsers must use WASM in the product.
The tests exercise real 3×3/4×4 recipes, selection, all rotations, wrong and
correct placement, undo, completion, restored inputs, failed persistence and
concurrent move rejection. DOM/browser tests only act on normal visible
controls; the engine metadata supplies expected witness moves, never a
hidden UI control or a replacement rules engine.
