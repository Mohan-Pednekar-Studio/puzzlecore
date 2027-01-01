## Exact source parity baseline (2027-01-02)

Puzzall 93f091ba0266011385c29b1d65f316f8b0236a56; PanchaTarka f8efa40ed4741245e236989f8485dcdb4eb3523b; neutral PuzzleCore 7735be61726ae421d4f4bdef89db268c35e91584. Evidence is catalog and consumer source, not a fresh device run. B/E/M/H/X = proof-qualified common Beginner/Easy/Medium/Hard/Expert (Puzzall Lunar through Cosmic). Mini = existing Watch miniature, not calibrated band parity; legacy = TV uses its existing nominal generator, not qualified V2. Pilot = native source only. A dash is missing or deliberately not in that profile; not an approved permanent platform exception.

### Puzzall

23 released families / 72 certified pairs; two internal solo previews add 4 pairs (25 / 76). The singular Nonogram league-only recipe is excluded here. Historic uncertified solo extras are preserved and inventoried separately; no claim of certified equivalence. iPad shares phone. Web/Mac/Vision use the released public solo catalog; Mac/Vision are source-only. Puzzall Android now admits 11 / 25 pairs. Watch has all 23 released family miniatures but no common calibrated band selector. Apple TV has 4 families with nominal three levels.

| Family ID | iOS qualified target | Android | Mac/Vision/web source | Watch | TV |
|---|---|---|---|---|---|
| sudoku | BEM | BEM | BEM | Mini | legacy BEM |
| futoshiki | BEMH | BE | BEMH | Mini | — |
| takuzu | BMHX | BM | BMHX | Mini | — |
| nonogram | BEMHX | — | BEMHX | Mini | legacy BEM |
| latinSquare | BE | BE | BE | Mini | legacy BEM |
| magicSquare | BEMHX | BE | BEMHX | Mini | — |
| maze | BE | — | BE | Mini | — |
| pegSolitaire | BEM | — | BEM | Mini | — |
| shapeFit | EM | — | EM | Mini | — |
| sowing | BE | — | BE | Mini | — |
| queens | BEM | — | BEM | Mini | legacy BEM |
| mapColouring | BE | — | BE | Mini | — |
| knightsTour | BEMHX | BEMH | BEMHX | Mini | — |
| storehouseSowing | BE | — | BE | Mini | — |
| towerOfHanoi | BE | — | BE | Mini | — |
| waterJugs | BE | — | BE | Mini | — |
| skyscrapers | BEMHX | BE | BEMHX | Mini | — |
| kropki | BEM | BE | BEM | Mini | — |
| jigsawSudoku | BEMH | BE | BEMH | Mini | — |
| sumCages | BEMH | BE | BEMH | Mini | — |
| cageMath | BEMH | BE | BEMH | Mini | — |
| lightUp | EM | — | EM | Mini | — |
| loneNumbers | EM | — | EM | Mini | — |
| slidingTiles (internal) | BE | — | — | — | — |
| mineLogic (internal) | BE | — | — | — | — |

### PanchaTarka

14 iOS internal families / 41 qualified pairs. Source-backed Android now has all 14 families / 33 pairs (older README summary is stale; actual visible routes and difficulty matrix show regional routes). Public web uses 7 / 24 pairs from config/release-profiles.json, excluding internal families by profile. Mac/Vision/TV pilot exposes 2 / 4 pairs, Watch pilot 1 / 1. These are not signed Apple platform or installed Android proof.

| Family | iOS internal | Android internal | Web public | Mac/Vision/TV pilot | Watch pilot |
|---|---|---|---|---|---|
| magic | BEMHX | BE | BEMHX | BE | B |
| pandiagonal | BEMH | BE | BEMH | BE | — |
| hunt | BEM | BE | BEM | — | — |
| loop | BE | BE | BE | — | — |
| knight | BEMH | BEMH | BEMH | — | — |
| relay | BEM | BE | BEM | — | — |
| mill | BEM | BE | BEM | — | — |
| meru | BE | BE | — | — | — |
| pretwa | BEM | BEM | — | — | — |
| dashGuti | BEM | BEM | — | — | — |
| terhuchu | BEM | BEM | — | — | — |
| baghBandi | BE | BE | — | — | — |
| vaiLungThlan | BEM | BEM | — | — | — |
| chakravyuha | B | B | — | — | — |

### Architecture findings

1. Puzzall Apple and WASM still link an app-local Swift package, while Android links neutral PuzzleCore at the snapshot commit above. Among 33 same-named mechanical Swift files, only 7 are byte-identical and 26 differ (some access modifiers/metadata, others may be behavioral). This is an actual duplicated implementation boundary. Mine Logic is present in the app-local model but absent from the neutral model. Migrate through exact seeded/replay fixtures, not a wholesale untested package replacement.
2. PanchaTarka Swift+iOS-derived WASM pins neutral 2d57a58674b23427e011138370e71fe81d6742f8; Android pins 56729799fb00bf53ff949048e2025bbd85188393. Both already reuse neutral mechanics, but catalog/adapters differ and pins need deliberate reconciliation.
3. Next implement the neutral versioned family/band/action/geometry descriptor as source of truth, expose on existing bridge targets. Migrate Puzzall compatibility wrapper to import neutral source, retain product metadata and save compatibility. A cheap parity audit must fail for new admitted families missing a renderer/band; existing gaps tracked until closed. Do not disable existing content or expand public profiles to make numbers match.
4. Reference [Puzzall matrix](https://github.com/Mohan-Pednekar-Studio/puzzall/blob/93f091ba0266011385c29b1d65f316f8b0236a56/docs/puzzle-difficulty-matrix.md), [PanchaTarka matrix](https://github.com/Mohan-Pednekar-Studio/panchatarka/blob/f8efa40ed4741245e236989f8485dcdb4eb3523b/docs/puzzle-difficulty-matrix.md), and actual Swift/Java/web catalog definitions. Next source PR maintains machine-readable manifest and generated report together instead of a second hand-maintained contract.
