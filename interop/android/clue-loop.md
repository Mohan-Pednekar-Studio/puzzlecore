# Shared Android clue-loop fence adapter

This standalone Java 8 / Android framework adapter consumes only the dedicated
`ClueLoopFenceWireV1` JNI transport. It introduces no product family, catalogue,
account, timer, reward, provider, or release setting. The existing picture-jigsaw
JSON reader keeps its default 256-item limit; the explicit overload used here
permits the dedicated bounded 4096 accepted-action history.

- `ClueLoopClient` validates the exact response shape, replay identity, accepted
  history and presentation bounds. All immutable coordinates, clues, current
  marks, editable edges, conflicts, undo and solved state come from the neutral
  engine; this adapter has no solver or duplicated reducer.
- `ClueLoopController` replays an isolated consumer-owned record and commits
  accepted candidates only by an atomic compare-and-set of the exact record
  and an opaque, fresh version. A failed/stale/ambiguous write fences further
  edits until an explicit reload. The store must provide atomic durable version
  changes and must never reuse a version (including deleted/missing records).
  The controller does not choose a storage path or import another product's
  saves. Generate cannot overwrite an existing record. Restart requires a
  one-use ticket bound to the displayed state and exact observation.
- `ClueLoopView` exposes real focusable edge buttons with Draw / Exclude / Clear
  radio controls, normal D-pad activation and touch, visible Undo / Restart /
  Reload. Coordinates, mark and fixed status have accessible labels, clue and
  vertex direct conflicts use a non-color-only marker, and solved is the engine
  flag. The 48dp edge grid scrolls horizontally on narrow windows and the
  vertical container preserves access on short windows. No hidden custom
  accessibility actions or implied physical-device proof. Consumer supplies
  localized Labels, a worker executor and a confirmation callback invoked on
  the UI thread; call openOrCreate on the UI thread. The UI fences stale
  attachments and displayed state. A confirmed prior action may persist
  while the view is detached, but cannot redraw a newer attachment.

## Host verification

Compile the existing pure Java Android core, this adapter, JNI declaration and
`ClueLoopNativeWitness` with Java 8. In Linux use the actual freshly built
PuzzleMechanicsC product and JNI bridge as described in [Android picture-jigsaw
adapter](README.md). Run:

```sh
java -Xcheck:jni -Djava.library.path="$HOST" -cp "$CLASSES" \
  com.mohanpednekar.puzzlemechanics.clueloop.ClueLoopNativeWitness
```

The witness exercises the real two bands, seed identity, full accepted history,
replay, mark/undo/restart, direct contradictions, old/new parser bounds and
durable comparison failures. The Android framework source also requires a
separate API 35 compile/package proof and physical touch, D-pad, TalkBack and
small-viewport checks. No product integration or device availability is implied.
