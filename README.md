# PuzzleCore

Shared, deterministic Swift puzzle engine for PentaStellar (global/cosmic) and PanchaTarka (India-focused, worldwide availability).

This is the **extraction baseline**, not yet the shared production dependency. The package sources, resources and tests are preserved from the exact SuTark commit `e288cdccb27cbf6f63be8ab7e564700ca37c6d7a`. Product-bound policies are still present for compatibility and must be separated before either new game adopts this repository.

## Development

```sh
python3 tools/check-engine-boundary.py
python3 tools/test-engine-boundary.py
python3 tools/check-mechanics-compile.py
swift test -c release
```

CI runs on Linux. No app archive, signing, deployment, purchases, provider changes or TestFlight uploads occur from this repository.

See [the extraction and consumer contract](docs/CONSUMERS.md) and [Android adoption feasibility](docs/ANDROID.md).

Publicly visible source; not open-source licensed. See [LICENSE](LICENSE).

The compiled `PuzzleMechanics` library is the neutral algorithm boundary. `PuzzleCore` is transitional compatibility code, not a new shared product contract. Pin a reviewed engine revision only after native consumer parity is established.

`PuzzleFeel` is the haptic and sound vocabulary and player the games share. The app keeps its own on/off switches and storage. It follows the [puzzle game rules](https://github.com/mohanpednekar/.github/blob/main/PUZZLE_GAME_RULES.md).
