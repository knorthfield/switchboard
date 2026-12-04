# Switchboard: Build Brief

*A native macOS team chat and video meeting app built on Matrix and LiveKit.*

Working title: **Switchboard**. Owner: Kris. Status: brief for a coding agent, v1.

---

## 1. Read this first (instructions to the agent)

- Build a **native macOS app in Swift and SwiftUI**, **Apple Silicon only** (arm64), **macOS 15 or later**.
- **No web views for core features.** Chat, calls and screen sharing must be native. A `WKWebView` is acceptable only for rendering link previews or HTML message bodies, if at all.
- **Do not use Jitsi.** Calls use **MatrixRTC with LiveKit** as the media layer.
- **Check current versions before writing code.** matrix-rust-sdk, the LiveKit Swift SDK and the MatrixRTC spec proposals all change often. Look up the current release tags, API docs and MSC status at the start of every phase, and pin exact versions in `Package.resolved`. Don't rely on remembered APIs.
- **Work in phases (section 9).** Finish each phase, meet its acceptance criteria, commit, and write a short `PROGRESS.md` entry before moving on.
- **Ask before** adding a dependency not listed in section 5, changing the minimum OS version, or making a decision marked as open in section 12.
- Use British English for all user-facing strings.

---

## 2. Goal

An internal replacement for Microsoft Teams for a small company (under 50 users). It should cover:

1. Persistent team chat organised into teams and channels
2. Direct messages and small group chats
3. Voice and video calls inside any channel or DM, including screen sharing
4. Everything self-hosted, end-to-end encrypted where practical, with no dependence on Microsoft or Google

Because it's built on standard Matrix, users on Windows, iOS or Android can join the same server with Element. Switchboard is the first-class Mac client.

## 3. Non-goals (v1)

- Windows, Linux, iOS or iPadOS clients
- Intel Mac support
- Federation with the public Matrix network (federation is off by default; see section 12)
- Office document co-editing, wikis, Planner-style task boards
- Call recording and transcription (planned for v2; see section 11)
- Bridges to Teams, Slack, WhatsApp or similar
- Large webinars (over 50 participants)

---

## 4. Concepts and how they map to Matrix

| Switchboard concept | Matrix implementation |
|---|---|
| Team | Matrix **Space** |
| Channel | Room that is a child of a Space |
| Direct message | Room with the `m.direct` account-data flag |
| Thread | `m.thread` relation |
| Reply / reaction / edit | `m.in_reply_to`, `m.annotation`, `m.replace` |
| Meeting in a channel | MatrixRTC session in that room, media via LiveKit |
| Presence | Matrix presence plus the "in a call" state taken from RTC membership |
| Scheduled meeting | Room plus a calendar event (section 8.6) |

---

## 5. Technology stack

### Client

| Area | Choice |
|---|---|
| Language | Swift 6, strict concurrency enabled |
| UI | SwiftUI first; AppKit via `NSViewRepresentable` only where SwiftUI falls short (for example a high-performance timeline or video rendering) |
| Matrix | `matrix-rust-components-swift` (official Swift bindings for matrix-rust-sdk) |
| Calls | `client-sdk-swift` (LiveKit) and optionally `components-swift` for building blocks |
| Screen capture | ScreenCaptureKit, through LiveKit's macOS screen-share support |
| Persistence | Whatever matrix-rust-sdk provides (its SQLite stores) plus `UserDefaults` for app settings. Don't add a separate database. |
| Secrets | Keychain only: session tokens, store passphrase, recovery key |
| Notifications | `UserNotifications` (local), APNs for push (phase 6) |
| Calendar | EventKit |
| Packaging | Xcode project with Swift Package Manager. Signed and notarised with Developer ID. Updates through Sparkle. |
| Testing | Swift Testing for unit tests, XCUITest for smoke tests |

Matrix sync must use the SDK's current recommended mechanism (Sliding Sync / Simplified Sliding Sync and the `RoomListService` / `SyncService` APIs at the time of writing). Confirm this before you start.

### Server (self-hosted, Docker Compose)

| Service | Purpose |
|---|---|
| Homeserver | **Synapse** (default), PostgreSQL backed. Ask before choosing Continuwuity instead. |
| Matrix Authentication Service (MAS) | Next-gen OIDC auth, which matrix-rust-sdk prefers. Phase 0 must confirm whether it's needed or whether password login is enough for v1. |
| LiveKit SFU | Media server for calls |
| lk-jwt-service | Exchanges a Matrix OpenID token for a LiveKit access token |
| TURN (coturn or LiveKit's built-in TURN) | NAT traversal for calls |
| Caddy | TLS reverse proxy, `.well-known` delegation, RTC transport discovery |
| Sygnal | Push gateway for APNs (phase 6) |

Ship this as `server/docker-compose.yml` plus a `server/README.md`. It must run on one Linux host behind a single domain, for example `chat.example.co.uk`. Keep secrets in `.env` and commit only `.env.example`.

---

## 6. Architecture

```
Switchboard.app
├── App/                  App entry point, window/scene management, menu bar commands
├── Features/
│   ├── Auth/             Server discovery, login, logout, session restore
│   ├── Sidebar/          Teams (spaces), channels, DMs, unread badges
│   ├── Timeline/         Message list, composer, threads, reactions, media
│   ├── Call/             Call window, participant grid, controls, screen share
│   ├── Search/           Message and people search
│   ├── Settings/         Account, notifications, devices, audio/video
│   └── Security/         Device verification, key backup, recovery
├── Services/
│   ├── MatrixService     Wraps matrix-rust-sdk: client, sync, room list, encryption
│   ├── CallService       MatrixRTC membership + LiveKit Room lifecycle
│   ├── NotificationService
│   └── CalendarService
├── Models/               Swift view models (@Observable), app-level types
└── Support/              Logging (os.Logger), Keychain helpers, formatters
```

Rules:

- Views never call the Rust SDK directly. All SDK access goes through `MatrixService` and `CallService`, which expose `@Observable` state and `async` methods.
- Map SDK listener callbacks to Swift `AsyncStream`s and consume them on the `@MainActor`.
- One `Client` per signed-in account. v1 supports a single account; structure the code so multiple accounts could be added later.
- Use `os.Logger` with a subsystem per service. Never log message bodies or keys.

---

## 7. Calls: MatrixRTC and LiveKit

This is the least mature part of the stack, so it gets its own phase 0 spike.

### Intended flow

1. The client finds the room's RTC transport (LiveKit SFU URL and JWT service URL) using the current transport discovery mechanism (see the relevant MSCs, for example MSC4195 for the LiveKit transport and MSC4519 for transport discovery; check their status).
2. The client gets an OpenID token from the homeserver and swaps it at `lk-jwt-service` for a LiveKit JWT scoped to that room.
3. The client publishes its MatrixRTC membership in the Matrix room so other clients can see who is in the call, and renews or removes it according to the spec (including the delayed-event / expiry handling so ghost members disappear if the app crashes).
4. The client connects to LiveKit with the JWT and publishes its microphone, camera and, optionally, a screen share.
5. Other clients reading the membership state can show "call in progress" with avatars and a Join button.

### Interop requirement

A Switchboard user and an Element X / Element Web user **must be able to join the same call** in the same room. Use Element Call as the reference implementation for event formats and E2EE key exchange. If matrix-rust-sdk already exposes a native MatrixRTC API, use it. If it doesn't, implement the membership events through the SDK's state and raw event APIs, kept behind `CallService`.

### Call E2EE

Element Call encrypts media end to end, with per-participant keys shared over Matrix. Phase 3 must include media E2EE compatible with Element Call, using LiveKit's frame encryption. Without it, calls with Element users fail in encrypted rooms (found in phase 0; see `docs/DECISIONS.md`).

### Call UI

- Calls open in a separate window. The chat window stays usable.
- Grid view for up to 9 tiles, a speaker view and a filmstrip. The active speaker gets a highlighted border.
- Controls: mute, camera, screen share (window or display picker using ScreenCaptureKit), choice of audio input/output device, leave.
- Per-participant indicators: muted, speaking, connection quality.
- A floating mini window or PiP when the call window isn't focused.
- Global keyboard shortcut to mute/unmute; the push-to-talk option is optional.
- A menu bar item showing call state while in a call.

---

## 8. Functional requirements

Each requirement has an ID so commits and tests can refer to it.

### 8.1 Account and session

- **AUTH-1** Sign in with a homeserver URL (or a domain resolved via `.well-known`), then username and password or OIDC (whichever phase 0 settles on).
- **AUTH-2** Restore the session on launch without asking the user to sign in again.
- **AUTH-3** Sign out, which removes the device from the server and wipes local stores and Keychain items.
- **AUTH-4** Settings lists your other devices, and you can sign them out.

### 8.2 Encryption and security

- **SEC-1** Encrypted DMs and private channels by default.
- **SEC-2** Set up secure backup and a recovery key on first sign-in; recover keys on a new device.
- **SEC-3** Verify a new device from an existing one (emoji SAS), or with the recovery key.
- **SEC-4** Show clear trust indicators for unverified devices and decryption failures. No silent failures.

### 8.3 Sidebar and navigation

- **NAV-1** A three-column layout: teams rail, channel/DM list, content.
- **NAV-2** Unread and mention badges, and bold for unread channels.
- **NAV-3** Create teams (spaces) and channels; join public channels within a team; invite people.
- **NAV-4** A quick switcher (⌘K) that fuzzy-searches channels, DMs and people.
- **NAV-5** Pin channels to the top; mute channels.

### 8.4 Messaging

- **MSG-1** Send and receive text with Markdown (bold, italic, code, code blocks, links, lists).
- **MSG-2** Replies, threads (with a thread side panel), reactions, edits and deletes (redactions).
- **MSG-3** @mentions with autocomplete, plus @room.
- **MSG-4** Attach images, video and files by drag and drop or paste; inline image previews; Quick Look for files.
- **MSG-5** Typing indicators and read receipts.
- **MSG-6** Paginate backwards smoothly through long histories with no visible jumps.
- **MSG-7** Keep drafts per room across restarts.
- **MSG-8** Link previews (server-side URL preview), which a setting can turn off.

### 8.5 Search

- **SRCH-1** Search people in the user directory.
- **SRCH-2** Search messages. Note: server-side search doesn't cover encrypted rooms. Phase 0 must establish what matrix-rust-sdk offers for local search of encrypted rooms and propose an approach.

### 8.6 Meetings

- **MEET-1** Start or join a call from any room (section 7).
- **MEET-2** "Schedule meeting" creates a dedicated room (or uses an existing one) and an EventKit calendar event whose notes contain a `matrix.to` link and a `switchboard://` deep link.
- **MEET-3** The `switchboard://` URL scheme opens the right room and, with `?join=1`, joins the call.
- **MEET-4** Ring for incoming 1:1 calls (a notification with Accept/Decline). Channel calls show a banner, without ringing.

### 8.7 Presence and notifications

- **PRES-1** Online, away (idle for a period), do-not-disturb and offline, plus a status message.
- **PRES-2** "In a call" status taken from RTC membership.
- **NOTIF-1** Local notifications while the app is running, using push rules (mentions, DMs, keywords).
- **NOTIF-2** Per-room notification level: all, mentions only, none.
- **NOTIF-3** The dock badge shows the total number of unread mentions and DMs.
- **NOTIF-4** Do-not-disturb respects macOS Focus.

### 8.8 Mac polish

- **MAC-1** Full keyboard navigation and a menu bar command set with standard shortcuts.
- **MAC-2** Multiple windows: you can pop a channel out into its own window.
- **MAC-3** Light and dark mode; Dynamic Type where SwiftUI supports it; VoiceOver labels on every control.
- **MAC-4** Launch at login (optional), using `SMAppService`.

---

## 9. Phases and acceptance criteria

### Phase 0: spikes and decisions (no UI polish)

Deliver a short `docs/DECISIONS.md` covering:

- Current matrix-rust-sdk Swift package version, its sync approach, and a confirmed macOS arm64 build.
- Whether the SDK has native MatrixRTC support, or whether we write the membership events ourselves.
- Auth: password login or MAS/OIDC for v1.
- The approach for searching encrypted rooms.
- A command-line or bare-bones SwiftUI proof: log in, list rooms, send a message, and join a LiveKit room with a JWT from `lk-jwt-service`.
- `server/docker-compose.yml` that brings up the whole stack locally.

**Done when:** the spike app sends a message visible in Element Web, and joins a call that an Element Web user in the same room can see and hear.

### Phase 1: skeleton and chat basics

AUTH-1 to AUTH-3, NAV-1, NAV-2, MSG-1, MSG-6, plus basic MSG-5.

**Done when:** you can sign in, see all rooms with correct unread counts, read history, and send and receive messages in real time with Element Web.

### Phase 2: full messaging

MSG-2 to MSG-8, NAV-3 to NAV-5, SEC-1 to SEC-4.

**Done when:** encrypted DMs work both ways with Element X, a new Mac device can be verified and reads old encrypted history, and threads, reactions and edits show up correctly in both clients.

### Phase 3: calls

MEET-1, the call UI from section 7, PRES-2, and media E2EE compatible with Element Call.

**Done when:** a 4-person call (2 on Switchboard, 2 on Element) runs for 30 minutes with no dropouts on a normal broadband connection; the same call works in an encrypted room; screen sharing works both ways; leaving or force-quitting clears membership within the spec's timeout.

### Phase 4: meetings, presence, notifications

MEET-2 to MEET-4, PRES-1, NOTIF-1 to NOTIF-4, SRCH-1, SRCH-2.

**Done when:** a scheduled meeting appears in Calendar and its link opens straight into the call; notifications follow the per-room levels and Focus.

### Phase 5: hardening

Reconnection after sleep/wake and network changes. Memory and CPU profiling.

**Done when:** the app recovers by itself after the lid has been shut for 10 minutes; idle CPU stays under 1%.

### Phase 6: distribution

Developer ID signing, notarisation, Sparkle updates, APNs push via Sygnal, MAC-1 to MAC-4.

**Done when:** a notarised DMG installs cleanly on a fresh Mac, push notifications arrive when the app is closed, and an update installs through Sparkle.

---

## 10. Non-functional requirements

| Area | Target |
|---|---|
| Cold launch to usable room list | Under 2 seconds with 200 rooms on an M1 |
| Timeline scrolling | 120 fps on ProMotion displays, no dropped frames |
| Idle CPU (not in a call) | Under 1% |
| Memory | Under 400 MB with 200 rooms, not in a call |
| Call quality | 720p camera by default, simulcast on, adaptive streaming on |
| Privacy | No analytics or telemetry. Crash reports only if the user opts in. |
| Accessibility | Every control labelled for VoiceOver; full keyboard use |
| Sandbox | App Sandbox on, with only the entitlements needed (network client, camera, microphone, user-selected files, screen recording via the system prompt) |

---

## 11. Later (v2 ideas, don't build now)

- Call recording and transcription through LiveKit Egress, with summaries generated by a local model
- Whiteboard or shared notes in a channel
- iOS/iPadOS client sharing the `Services` layer
- Guest links for external people
- Bots and integrations (CRM alerts, calendar digests)

---

## 12. Open questions for Kris

1. **Name.** Is "Switchboard" the final name?
2. **Domain.** Which domain and server will host it?
3. **Federation.** Stay closed (recommended for internal use) or federate with other Matrix servers?
4. **Identity.** Local Matrix accounts, or sign-in through an existing identity provider (Google Workspace / Microsoft 365) via MAS?
5. **Apple Developer account.** Is there one available for signing, notarisation and APNs?
6. **External guests.** Do clients need to join meetings? If yes, Element Call's web app on the same server is the easy route for v1.

---

## 13. Reference projects

- **Element X iOS:** Swift, SwiftUI, matrix-rust-sdk. The best reference for SDK usage patterns (it embeds Element Call in a web view, which we don't).
- **Element Call:** the reference for MatrixRTC events and call E2EE.
- **Mactrix:** a native macOS Matrix client written in SwiftUI on matrix-rust-sdk.
- **LiveKit `client-example-swift`:** a macOS/iOS example app for the LiveKit Swift SDK.

Read code from these for patterns only. Don't copy files wholesale, and respect their licences (Element X is AGPL; check before reusing anything).
