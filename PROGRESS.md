# Progress

## Phase 0: spikes and decisions

2026-12-04. The results and the open items are in `docs/DECISIONS.md`.

Done:

- XcodeGen project, sandbox on, with matrix-rust-components-swift 26.11.23 and LiveKit 2.20.1.
- Development server stack that runs natively (`server/dev`), and production Docker Compose files
  that are not tested (`server/`).
- Chat spike: `MatrixService` (sign in, session in the Keychain, sync, room list, send, sign out).
- Call spike: `CallService` (MatrixRTC membership with a delayed leave event, LiveKit connection).
- `SpikeView`, a crude window for the two spikes. Phase 1 replaces it.

Not done: the phase 0 acceptance check is not complete. Element Web shows Switchboard's message
and shows Switchboard in a call. That the two sides hear each other is not verified, because that
needs a person at the screen.
