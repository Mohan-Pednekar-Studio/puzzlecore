# Catalog parity checker (migration and strict gate)

The neutral descriptor comes from PracticeCapabilities encodedJSON, or the
same C/JNI/WASM byte export. A product manifest selects family IDs and either
"qualified" (all engine-qualified bands) or an explicit product-profile
subset. It names all required platforms for that profile. It never declares a
renderer or solver for a platform. A platform coverage report, produced from
the actual renderer/action registry and the actually linked engine descriptor,
must report the exact linked engine commit and give explicit supported family/band pairs; wildcard "qualified" is rejected.

Inputs (all schemaVersion 1; additional/duplicate keys rejected):
- Engine: exact UTF-8 PracticeCapabilities descriptor.
- Manifest: product, profile, requiredPlatforms, engineRevision (exact immutable commit) and families [{id,bands}].
- Zero or more reports: product, profile, platform, engineRevision, engineDescriptorSHA256
  (SHA-256 of the actual exact descriptor bytes), families [{id,bands}].
- Optional legacy migration baseline: product, profile, requiredPlatforms,
  expectedPairs and allowedGaps (both arrays of {platform,id,band}). Supply
  only the exact protected baseline obtained from main, not a proposed PR
  modification; never regenerate allowed gaps to make CI green.
- For protected CI, require previous-engine and previous-manifest from the
  protected base as well, plus all actual protected previous reports via
  --previous-report. This prevents later removal of any previously admitted
  family/band/platform or loss of previously verified coverage even when a
  migration baseline once allowed that gap.

Exit 0 only if every missing pair is already explicitly in the protected
legacy gap set, or there is strict full coverage. Exit 1 for new missing
coverage; exit 2 for invalid, stale, wrong-profile, duplicate or unsupported
input. CI should also reject modifications to protected baseline/previous
inputs except an explicitly reviewed owner-approved migration; the script
never writes a baseline or requests an approval. A remaining legacy gap is
reported, never described as full parity. No platform report is assumed to
exist: absence means missing coverage, not an available puzzle.

The checker does not prove the correctness of a handwritten claim. CI must verify the engine commit against the actual checked-out/compiled dependency before accepting a report; a matching descriptor hash alone does not prove identical mechanics. Consumer
tests must generate reports from real linked engine and actual routable
renderer/action registrations, and independently exercise accepted seed,
visible action, replay and completion fixtures. Do not replace those tests
with a static table or count. Native SDK/device/TestFlight proof remains a
separate post-merge stage. The issued baseline matrix in #44 is source
evidence, not a fabricated parity receipt. Existing distinct product profiles
and internal-only families are preserved by separately reviewed migration.

Run unit tests with Python 3 standard library only. For the CLI:
    python3 tools/check_catalog_parity.py --engine descriptor.json --manifest product.json --report ios.json --report android.json --previous-engine protected-engine.json --previous-manifest protected-manifest.json --previous-report protected-ios.json --baseline protected-gaps.json

Do not automatically call this on all repositories until consumer exporters
and protected base inputs actually exist. Configure a cheap Linux check
rather than Mac runner or a new paid service.
