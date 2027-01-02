# Shared dedicated-practice Apple entry

The optional `PuzzleBoardPresentation` target exposes one typed
`DedicatedPracticeBoardView` and immutable `DedicatedPracticeBoardState`
for neutral `clueLoopFence` and `bridgeNetwork`. It reuses the existing
Clue Loop and Bridge Network boards, palette, geometry, controls and
underlying sessions. It does not introduce a product route, legacy
`PuzzleKind`, generic capability change or new puzzle rules.

A consumer opens an authoritative `DedicatedPracticeObservation` with the
strict validated `DedicatedPracticeRecord` and opaque observation token
(the caller's actual generation/revision). The facade reconstructs the exact
recipe and accepted input history using the neutral engine; never substitute
a new puzzle on a mismatch. Apply family-specific actions using the state
reducer; a cross-family action is unavailable. Focus updates retain the same
observation and need no persistence. Each accepted durable input or undo
returns a `DedicatedPracticeBoardProposal` containing expected observation,
exact accepted record and effect. The existing neutral record validation
replays that candidate with its real dedicated wire. Perform generation/
replay and durable work off the UI thread as appropriate.

A normal visible Restart intent returns a confirmation ticket, not a
proposal. Cancel by discarding it. On actual confirmed intent call
`confirmingRestart(ticket)` with the still-current accepted state; an old
observation ticket cannot clear newer (including ABA) progress. The consumer
owns dialog lifecycle and one-shot confirmation and serializes proposals.
The facade is pure and does not commit, display an unacknowledged change,
or fabricate a receipt.

After atomic durable CAS returns the exact candidate record and a new
authoritative observation token, call `adopting(proposal,acknowledged:)` on
the still-current accepted state. Wrong record, reused token or stale
proposal fails; the consumer must ensure token never reuse, actual correct
scope and storage authority. False/ambiguous persistence must fence the
consumer until fresh authoritative reopen, not be converted into a successful
token. Product/slot/occurrence/record scope, generation/revision storage,
error UI, local/cloud policy, timers, ranking and rewards remain consumer
owned. No shared legacy save ID is reassigned.

Use this facade on the normal Apple game shell; the existing child view
buttons provide selection, literal inputs, Undo and Restart intent. Existing
minimum control sizing and accessible labels are retained by those views.
Physical native SDK, keyboard/remote/Crown/pinch/touch and rendered
accessibility testing remains a separate gate; no platform/product admission
is claimed from source or Linux tests.
