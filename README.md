# PuzzleCore

Shared, deterministic Swift puzzle engine for Puzzall (global/cosmic) and PanchaTarka (India-focused, worldwide availability).

This package began at the exact SuTark extraction commit `e288cdccb27cbf6f63be8ab7e564700ca37c6d7a`. Both games now consume reviewed pins of the neutral PuzzleMechanics target in their internal/test implementations. Product policies remain in the compatibility target; the shared engine neither admits a product feature nor establishes public availability.

## Development

```sh
python3 tools/check-engine-boundary.py
python3 tools/test-engine-boundary.py
python3 tools/check-mechanics-compile.py
swift test -c release
```

CI runs on Linux. No app archive, signing, deployment, purchases, provider changes or TestFlight uploads occur from this repository.

See [the extraction and consumer contract](docs/CONSUMERS.md), [Android adoption feasibility](docs/ANDROID.md), and the independent [picture-piece jigsaw practice wire](docs/PICTURE-JIGSAW-WIRE.md) (engine and optional Apple board adapter; not yet admitted into either product).

Publicly visible source; not open-source licensed. See [LICENSE](LICENSE).

The compiled `PuzzleMechanics` library is the neutral algorithm boundary. `PuzzleCore` is transitional compatibility code, not a new shared product contract. Pin a reviewed engine revision only after native consumer parity is established.

`PuzzleFeel` is the haptic and sound vocabulary and player the games share. The app keeps its own on/off switches and storage. It follows the [puzzle game rules](https://github.com/mohanpednekar/.github/blob/main/PUZZLE_GAME_RULES.md).

`PuzzleBoardPresentation` provides an optional native SwiftUI picture-jigsaw board for both games, with a host-testable state adapter and viewport. The presentation target depends only on `PuzzleMechanics`; assets, persistence and catalog admission remain consumer-owned.
