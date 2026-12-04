# Decisions

Phase 0 results, 2026-12-04. Check the versions again at the start of each phase.

## Versions

| Part | Version | Note |
|---|---|---|
| matrix-rust-components-swift | 26.11.23 | `matrix-org` repository. The `element-hq` fork is for iOS only. |
| LiveKit client-sdk-swift | 2.20.1 | Needs Xcode 26 or later. `components-swift` is not used. |
| Synapse | 1.166.0 | |
| LiveKit server | 1.13.11 | |
| lk-jwt-service | 0.10.0 | Standalone mode with `LIVEKIT_FULL_ACCESS_HOMESERVERS`. |
| Element Web (test client) | 1.12.36 | |

`project.yml` pins the two Swift packages with `exactVersion`. The `.xcodeproj` and its
`Package.resolved` are generated and are not in git, so `project.yml` is the pin.

The macOS arm64 build of the Matrix SDK is confirmed: the app builds, links and runs with it.

## Decided

1. **Auth: password login.** Local Matrix accounts (Kris, 2026-12-03). `Client.login` works with
   plain Synapse. No MAS. Only QR login would need MAS.
2. **Sync:** `SyncService` and `RoomListService`, with sliding sync version `.discover`. Synapse
   supports it without a proxy.
3. **MatrixRTC: our own session logic in `CallService`.** The SDK has no full session API for macOS.
   It has the necessary primitives: `discoverRtcTransports`, `requestOpenidToken`,
   `sendStateEventRaw`, `sendDelayedStateEvent`, `updateDelayedEvent`, `hasActiveRoomCall`,
   `activeRoomCallParticipants`, `sendEncryptedToDeviceMessage`,
   `subscribeToCustomToDeviceMessages`. Element's native call stack (`element-call-ios`,
   `matrix-rust-rtc`) is AGPL and for iOS only, so we do not use it.
4. **Membership format: the legacy state event** `org.matrix.msc3401.call.member`, with the token
   from `POST /sfu/get`. This is the default ("compatibility") mode of Element Call 0.29. The newer
   sticky-event format (`m.rtc.member`) comes later; Synapse has it on already (`msc4354_enabled`).
5. **Ghost members:** a delayed leave event of 18 s, restarted each 4 s (the Element Call values).
6. **Search in encrypted rooms (proposal for phase 4):** the local index of the SDK,
   `ClientBuilder.withSearchIndexStore(path:key:)` and `Client.searchService()`, with the index key
   in the Keychain. It indexes decrypted events. Element X and Mactrix use it.
7. **Store encryption:** a random 32-byte key for the SDK's SQLite stores, kept in the Keychain with
   the session.
8. **Development server: native, no Docker.** The development VM cannot run Docker. Development
   uses SQLite; production uses PostgreSQL. `server/docker-compose.yml` is written but not tested.

## Differences from the brief

- **Entitlement `com.apple.security.network.server`** is necessary. Without it the LiveKit
  connection fails in the sandbox, because WebRTC receives media on UDP sockets that it opens.
- **MSC numbers.** Transport discovery is `GET /_matrix/client/v1/rtc/transports` from MSC4143
  (merged). MSC4519 is a registry of transport types. `.well-known` discovery is obsolete.
- **`NSAllowsLocalNetworking`** is in Info.plist for the plain-HTTP development server.
- **Deployment target** stays macOS 15.0 as in the brief. The sibling projects use 26.0.

## Found in the spike

- **Call permission in rooms.** A member needs the permission to send
  `org.matrix.msc3401.call.member` (a state event). Element sets it when it makes a room. Switchboard
  must set it too when it makes a room (NAV-3), or members cannot join calls.
- **Sign-in rate limit.** Synapse permits 5 sign-ins, then one each 5 minutes. On the limit, the SDK
  waits and tries again without an error. Phase 1 must show this condition to the user.
- **Sandbox and Keychain** work with ad-hoc signing from the command line.
- **Element Web leaves a ghost membership** on this stack when its browser closes suddenly. Its
  request to lk-jwt-service (`/delegate_delayed_leave`) fails with "error reading body". Switchboard's
  own leave works. To examine before production; the app-service mode of lk-jwt-service with
  Synapse 1.167 can change this.

## Verified

| Check | Result |
|---|---|
| Sign in, room list, send a message, sign out | Pass (automatic test against the development server) |
| The message shows in Element Web | Pass (headless Chrome) |
| Join a call: membership event, LiveKit connection, 25 s in the call, leave | Pass (automatic test) |
| Element Web shows the Switchboard user in the call | Pass (headless Chrome, one run) |
| After a sudden stop of the app, the membership goes in less than 20 s | Pass |
| Switchboard and Element Web (Safari) in one call, unencrypted room | Pass (2026-12-04, by hand in the VM). Each side shows the other. Switchboard shows Element's audio level above zero during sound. Element shows Switchboard with the microphone on. |
| A person hears the audio on each side | **Not verified** (the agent cannot hear) |
| Camera video from Switchboard | **Not verified** (the development VM has no camera) |
| The same call in an encrypted room | **Fail, as expected.** The two sides join, but Element shows an error mark on the Switchboard tile: Switchboard sends no media keys and cannot decrypt Element's media. |

To do the checks again: `SpikeView` in the app, and Element Web at `http://localhost:8080`. The
rooms are `#general:localhost` (not encrypted) and `#private:localhost` (encrypted; make it by hand,
it is not in `make-test-data.sh`).

## Open

1. **Media E2EE and phase 3.** Confirmed: Element Call encrypts media in encrypted rooms, and a call
   with Switchboard does not work there. The brief makes DMs and private channels encrypted (SEC-1)
   but puts media E2EE in phase 5. Recommendation: move media E2EE into phase 3. Kris decides. The
   LiveKit settings that agree with Element Call are known: per-participant keys, HKDF, 128 bits,
   key ring 256, ratchet window 10, keys by encrypted to-device `io.element.call.encryption_keys`.
2. **Distribution (phase 6).** The brief asks for a DMG and Sparkle. The sibling apps use a
   notarised zip and a Homebrew cask.
3. The open questions of the brief (name, domain, federation, guests).
