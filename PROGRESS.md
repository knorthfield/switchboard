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

Acceptance check: Element Web shows Switchboard's message, and the two clients are in one call
with audio levels in the two directions (unencrypted room). Kris has not yet confirmed by ear that
the audio is good. A call in an encrypted room fails until media E2EE is in.

## Next

1. Kris: confirm by ear that the call audio is good in the two directions (room General, unencrypted).
2. Start phase 1 (AUTH-1 to AUTH-3, NAV-1, NAV-2, MSG-1, MSG-6, basic MSG-5). First check the SDK
   versions again and write a plan. `SpikeView` goes; `MatrixService` and `CallService` stay.
3. Carry into phase 1: show the sign-in rate limit to the user (the SDK waits without an error).
4. Carry into phase 2: set the call membership permission when Switchboard makes a room.
5. Carry into phase 3: media E2EE; extend `expires` of the membership before 4 hours; join again
   if the delayed leave event fired (sleep/wake); the Element ghost membership on this server stack.
6. Not decided: GitHub repository and push (all commits are local), and the open questions of the brief.
