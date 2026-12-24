# Architecture & iOS Parity Roadmap

Kettu for HarmonyOS mirrors the layered architecture and design grammar of [Kettu for iOS](https://github.com/KettuAI/ios) and [Kettu for Android](https://github.com/KettuAI/android), adapted cleanly to HarmonyOS NEXT (Stage Model, ArkTS, and ArkUI).

## Layer Mapping

| Layer | Kettu for iOS (`KettuAI/ios`) | Kettu for HarmonyOS (`KettuAI/harmonyos`) |
| :--- | :--- | :--- |
| Core protocol & crypto | `Packages/KettuKit` (SwiftPM) | `kettu_kit/` (`@kettu/kit` HAR) |
| Cryptography backend | Apple CryptoKit | `@kit.CryptoArchitectureKit` (runtime) / WebCrypto (CI & Node tests) |
| Secure key storage | iOS Keychain | HarmonyOS HUKS (`@kit.UniversalKeystoreKit`) |
| Direct & Relay transport | `NWConnection` + `URLSessionWebSocketTask` | `@kit.NetworkKit` (`socket.constructTCPSocketInstance` + `webSocket`) |
| UI framework | SwiftUI | ArkUI declarative components (Stage model, API 23+) |
| Navigation | `TabView` (iPhone) / `NavigationSplitView` (iPad) | `Tabs` (phone) / responsive `Navigation` split mode (tablet & foldable) |
| QR scanning | `AVCaptureSession` | `@kit.ScanKit` (`scanBarcode`) |
| Sandboxed HTML / Artifacts | `WKWebView` | `@kit.ArkWeb` (`Web` with restricted sandbox controller) |
| Push notifications | APNs + `KettuNotifications` NSE | Huawei Push Kit + E2EE envelope decryption in `kettu_kit` |
| Home widgets | `KettuWidgets` (WidgetKit) | `FormExtensionAbility` (planned Batch 3) |
| Share target | `KettuShare` | `ShareExtensionAbility` (planned Batch 3) |

## Feature Parity Matrix

### Batch 1 — Foundation & Core MVP (Implemented)

- **Cryptography & Protocol (`kettu_kit`)**
  - `Noise_IK_25519_AESGCM_SHA256` and `Noise_IKpsk1_25519_AESGCM_SHA256` handshakes & transport ciphers
  - Encrypted padded `Channel` framing (256 B .. 65,519 B bucket padding, fragmentation, priority queue, automatic rekeying)
  - Pairing code v1 (direct), v2 (relay), v3 (certificate-pinned relay) encoding/decoding & link parsing
  - Deterministic 6-digit link pairing verification code & account discovery single/group verification codes
  - Account discovery pairing state machine (pair-commit / nonce / reveal over Noise IK) for quick-connect
  - Relay protocol messages, Ed25519 sign-in challenge verification, host ID derivation, and trusted origin checks
  - Signed relay region list (Ed25519 verification, monotonic serial), whole-path endpoint ranking, staggered multi-relay dialing (`RelayDial` with immediate failover, cancellation, and refusal verdict aggregation), and the `relay.regions` / `relay.prefer` / `relay.own` channel messages
  - Account client: OAuth PKCE, relay token renewal, `/api/v1/me/clients` merged with cross-region `/v1/hosts` into ranked connect/added/remoteOff/offline rows
  - End-to-end encrypted push envelope seal/open & push tag derivation
  - Multi-language syntax highlighter & streaming thread patch reducer
- **Design System & Navigation (`entry`)**
  - Exact light & dark color palette ported from `ios/Kettu/Theme/Palette.swift`
  - Scalable typography ramp (`KettuType`, bundled Source Serif 4 & JetBrains Mono) & instant English / Simplified Chinese / follow-system localization
  - Hugeicons stroke icons (`KettuIcon`, drawn with `Path2D`) and agent marks generated from Kettu for Android by `tools/generate-android-assets.mjs`
  - Edge-to-edge window: `EntryAbility` publishes the status / navigation bar insets to `AppStorage`, the onboarding draws under the status bar and other pages pad themselves
  - Animated launch splash (`LaunchSplash` + `LaunchSplashScene`): a VSync-locked 120Hz choreographed bridge from `start_window_icon` (`resources/base` & `resources/dark`) with dual depth-layered procedural `Canvas` stages (multi-pass organza fox-tail silk ribbons, asymmetric sumi-e *ensō* orbital arc, pearl bokeh & 4-point diamond star motes, elliptical atmospheric glows), spring-damped fox perch with subtle agility tilt and `.syncLoad(true)`, staggered `Source Serif 4` per-glyph wordmark reveal, `reduceMotion` support, and seamless Bezier touchdown onto the onboarding snow-stage fox (or synchronized luminous dissolve on repeat launches)
  - Adaptive phone 4-tab shell (`Sessions`, `Bots`, `Artifacts`, `Usage`) + floating New Session action, matching `ios/Kettu/Main/MainView.swift`
  - Tablet/foldable split layout (`>= 720vp` width)
- **Core Workflows (`entry`)**
  - First-run onboarding ported 1:1 from Kettu for Android `WelcomeScreen` (snow stage, fox and agent tiles, language pill, Sign in / Continue without an account, then *Pair your computer* with QR scan and pasted link) + Pairing sheet with 6-digit verification code display. Browser sign-in uses the mobile OAuth PKCE flow. HarmonyOS Asset Store holds paired-device keys and the encryption key for saved account credentials.
  - The phone shell uses HdsNavigation for account, computer scope, Overview and Search. HdsTabs renders the floating tab bar and compose button with the system immersive material at the device-adaptive level.
  - Global search matches session, artifact and routine metadata locally, then asks each connected computer's message index via `sessions.search` after 120 ms without typing. Results arrive per computer. Selecting a conversation hit opens the session at the matching entry when its history is available.
  - Overview screen ported from Kettu for Android `OverviewScreen` / iOS Overview: defaults to Inbox (retaining the last chosen view), listing one row per waiting request across paired computers with scrollable kind filter chips, direct in-place answering via the shared `RequestSheet`, batch safe-permission approval, Ready to deliver items, and folded running/stopped groups, alongside Flow and Timeline modes behind the top-bar grid button (whose badge counts waiting requests in `attDot` before falling back to gray ready counts)
  - The Usage tab reads totals, summaries, sync status and agent plan limits from the selected hosts. Hourly and calendar-day buckets use local time. Agent, model and project breakdowns share the selected range, while the activity calendar covers the past year.
  - Multi-computer Sessions home ported from `HomeScreen` (greeting and status line, flat `HomeBotsSection` opening Bot chat directly, `Needs you` / Running / Recent groups with sticky headers, host filter, search)
  - Full **Bots** feature ported 1:1 from Kettu for iOS (`kettu_kit/model/BotModels.ts`, `kettu_kit/model/BotFigures.ts`, `entry/state/BotProtocol.ts`, `entry/state/BotHelpers.ts`, `BotsTabView`, `BotChatPage`, `BotWorkbenchSheet`, `BotEditorSheet`, `BotProjectsSheet`, `BotQuickDispatchSheet`, `BotChannelConfigSheet`, `BotApprovalViews`, `BotThreadCards`): twelve native layered-vector origami animal avatars (`whale`..`lamb`) with state poses, corner marks, beat-replayed resting animations, `done` flourish, and legacy preset id compatibility for pre-`v0.1.47` hosts, plus uploaded and pack avatar pictures (`kettu_kit/model/BotAvatarImage.ts`: read once per file name; a pack avatar shows its still idle picture; an SVG is checked and turned into pixels by `entry/state/BotAvatarPixels.ets`, never handed to a web view), live `bot.changed` / `bot.removed` / `bot.request` / `bot.channelsChanged` events, debounced disk caching in `DeviceCache`, Home Bots section, Bots tab with onboarding templates, in-place work approval cards & floating liquid-glass approval dock, Bot coordinator chat with starter suggestions & first-message composer, Workbench (Work / Files / Channels / Details + inline `ROLE.md` editor & workspace preview), Managed Projects authorization & per-host project selection, Quick Dispatch sheet, Channel plugin configuration (Telegram, Feishu/Lark, Discord, Slack, etc.) with pairing codes & test notifications, and in-thread `bot_dispatch` / `bot_handoff` / `bot_change` cards
  - Shared iOS/Android host RPC for the session list, watch/open/snapshot/page, streaming patches, prompt, queue, cancellation, permissions and configuration. The new-session form selects a connected computer, an installed agent and an optional project path.
  - iOS-style conversation with Markdown, grouped tools and thoughts, inline image previews, diffs, expandable plan progress, run status, full in-session approval & interactive request cards (tool permission with risky warnings & full diff sheet, paper plan approval with LCS diff & full plan sheet, multi-question stepped card, MCP form & URL elicitation, device/surface/browser/computer access & setup, project MCP/settings & hooks, MCP library changes with undo, global memory proposals & project memory undo, control ask/note handoffs, settings changes with undo, problem reports, Marketplace publish/unlist, plugin denials, workflow suggestions, and inline GenUI Tier-1/Tier-2 cards), and a liquid-glass bottom `RequestDock` with multi-request paging, countdown timers, and "Reply instead" composer toggle.
  - Rounded composer with host-provided model, mode and effort choices, command insertion, context usage, stop, queue editing/removal/immediate send, and reconnect delivery status.
  - Hosts list & status view (direct LAN / relay transport indicators, latency, add/unpair)
  - Account devices after sign-in: the account's computers (`GET /api/v1/me/clients` merged with relay `/v1/hosts` rows) appear on the Computers page and in onboarding with one-tap quick-connect through the official relay — discovery pairing with the shared 6-digit code, device-level keypair in the Asset Store, then saved as a paired host
  - `RelayRegionStore` mirrors iOS RelayRegionService: verified signed region list cached with ETag, proactive foreground relay-token exchange, single-use HTTP two-ping round-trip measurement, drain and unreachable-dial list refresh, non-empty `relay.prefer` sent on connect and state changes, and token-first ranked `RelayEndpoint` targets feeding `HostConnection` dials (including cold-start verified pinned `lastRelay` recovery). For pinned regions, both the speed test and relay dial verify the leaf SPKI over the bound TLS socket before sending application data.
  - *Connection* settings screen ported from the iOS ConnectionView: official-relay toggle, selectable relay nodes with live speed testing (automatic or manual choice), per-computer reachability (LAN / relay region / connecting / offline), and the what-the-relay-sees privacy pair
  - *You* settings screen ported from `YouScreen` (sign-in prompt, GitHub star card, Computers, This device, Connection, About & Support) with Appearance (color mode, text size), Language, Security & Biometric Lock (`@kit.UserAuthenticationKit` face/fingerprint/device-PIN verification, auto-lock timeouts, full-screen `AppLockOverlay`, and `window.setWindowPrivacyMode` multitasking privacy protection), About and Help (iOS HelpView: documentation, what's new, report and GitHub star rows) sub pages `SettingsTrail.ts` keeps the order its pages were opened in, so back returns to the page one was opened from, and `SettingsScroll.ts` where each was scrolled to.
  - One order for going back (`state/BackSteps.ts`): what opened last closes first. `PageTitleBar` and `BackArrow` are steps while they are on screen, so the system's back does what a tap on the arrow does; a view inside a page that has no such arrow holds a `BackStep`, and a dialog or sheet drawn over a page has a `Scrim` under it, which holds one too.

## Session Ownership

`HostConnection` owns one Noise connection, parallel direct/relay authentication (with staggered `RelayDial`, immediate cancellation of losing sockets, and 250 ms LAN head-start during link pairing), receive acknowledgements and heartbeat probes. `HostLink` retains the paired host and outstanding calls across reconnects with a 1–30 second retry delay, and mirrors iOS `RemoteChannel` by automatically scheduling path comparison 3 s after connecting over a relay (or joining a staggered relay standby when connected directly). A successful v2 resume keeps requests the host has read pending and replays unread requests with increasing wire IDs. A fresh host session rejects uncertain sent requests so a write is never automatically executed twice. Foreground changes adjust host pace. A network change triggers path comparison. On a resumable session the client can move to a better route, and a host advertising standby support can keep a relay ready to take over if the direct path fails. Cellular-only connections skip local addresses.

`LiveHost` binds the protocol to HarmonyOS transport, compression and Asset Store. `HostSessions` associates replies with callers and publishes streaming updates once per 16 ms frame. It publishes every other update as `LiveSessions` read it, with no list of kinds to pass on; `entry/src/test/live-events.test.mjs` fails when an event is read but not named there, not published, or not taken by `AppStore`. What a computer tells only through events (tasks, Routines, workflows, projects and model providers) is also read again on every connection and when the app returns to the foreground. `LiveSessions` owns raw snapshots, patch sequence checks, missing-range recovery, older-page merging, queue IDs and configuration. `OptimisticSend` reconciles local text bubbles with the matching device's host echoes while retaining their render IDs.

`AppStore` coordinates session selection, actions and draft delivery. It assigns `activeThread`, `activeSummary`, `activeHost` and conversation rows directly for ArkUI V1 observation. `DraftStore` serializes local preferences writes for per-session text and held messages. Held messages drain in order after the active session reconnects in the foreground. The sender persists an in-flight marker before each call. After a restart, messages with uncertain delivery return to the draft with a prompt to check the conversation. Failed sends restore editable text and expose an error. `DeviceCache` mirrors Kettu for iOS: a debounced disk cache of each host's session list and recent threads under the entry cache directory, so lists and an offline host's last conversations render before any host answers. The **Storage** settings screen measures it next to the artifact-file and link-icon cache roots and clears each part.

`ConversationRows` groups adjacent tool/thought entries and caches Markdown for completed reply segments. `Markdown` and `MarkdownLinks` mirror Kettu for iOS (`MarkdownText.swift`, `LocalFileLink.swift`, `MediaReferences.prepareMarkdown`, `CodeFence.swift`): CommonMark/GFM inline parsing with highest-precedence code spans, intraword-underscore protection, CJK-friendly flanking, nested emphasis/links, `file:///` and spaced local file links, reference definitions, fenced code titles, list continuations, pipe-safe GFM tables, iOS-aligned reply splitting (`splitReply`), and deterministic per-block `renderKey` hashes. `MarkdownText` renders blocks and spans with V1 `ForEach` keyed by content (avoiding unkeyed `Repeat` LIFO node reversals) while `ThreadEntryView` avoids subscribing regular prose rows to `@ObjectLink store`. Sessions and Bot requests a reply names (`kettu://session/…` and `kettu://request/…` links, or a whole id as inline code) become live references: `ThreadRefs` parses them and places the parts, `ThreadRefDirectory` looks them up in the lists the app already has and never asks a host, and `ThreadRefViews` draws the status mark and the long-press details. Such a link opens nothing but a listed session or a Bot's task. `SessionSanitizer` strips OpenAI/Codex PUA inline citations and streaming fragments, extracts entity display names, formats Codex file citations, and removes legacy `<kettu-bot-context>` user preambles outside code blocks and inline code so prose and previews stay clean. Changed rows receive a new render revision for ArkUI V1, while untouched rows retain their keys and local input state. `SessionDetailPage` retains tool expansion and scroll position, and presents `SessionHeader` (liquid-glass back and side-panel buttons with new-activity dot & long-press last-panel shortcut, centered title with chevron badge and inline rename input, branch/PR/viewer-count subtitle, and liquid-glass find-in-session bar), `SessionBarMenuLayer` (full-width `...` panel dropdown, centered title-bar session action dropdown with agent/model/token header and pull-request drill-down, and connected viewers popover), interactive sheets (`ContextSheet`, `SideChatSheet`, `SessionPanelSheet`, `NewSubSessionSheet`, `PullRequestPreviewSheet`), `PlanStrip`, `WorkLine`, `ThreadEntryView`, `StoreThreadEntryView`, `RunStatusLine`, and `ComposerBar` (with the tray's `LimitRing` plan-limit gauge for reporting agents and clickable `ContextPie`). Removing a session's worktree, discarding a Bot's work and removing a worktree an ended task kept ask one question: `WorktreeQuestions` builds it, `WorktreeRemoval` (`@kettu/kit`) reads what would be lost and sends the answer with exactly that, and `WorktreeRemovalHost` shows it at the root of the app. Inline code, tool summaries and controls use the shared palette in both themes.

Whether a session runs, waits on background tasks or has ended is decided once, by `sessionWork` in `kettu_kit/model/SessionWork.ts`, from its status and the `stillRunning` its computer sends; scheduled wake-ups do not count, and a computer that sends none is told by its status alone. `LiveSessions` turns it into `SessionSummary.phase`, so lists read the phase and count with `isSessionAtWork`. `turnNotice` says what the app's own notification does when that changes: one alert per reply, then only quiet corrections.

`emptyReplies` in `kettu_kit/model/EmptyReply.ts` finds the turns that ended though the agent returned nothing, from the raw entries and by the desktop app's rule. `EmptyReplyNotice` says so under the turn and offers Retry on the latest one.

The Artifacts tab reads each connected host’s active and recently deleted lists and refreshes them on `artifacts.changed`. Cached lists survive disconnection. Cards read the listed version and its files on demand, show a blurred paper placeholder during loading, and take a local thumbnail in ArkWeb. The read-only viewer runs local page scripts under a sandbox policy, serves only that version’s declared resources, and blocks external navigation, peer connections and network access.

Attachment upload, artifact-file and link-icon disk caches remain follow-up work. Unsupported desktop panels appear as a localized placeholder in the conversation.

### Batch 2 — Full Session Workbench & Agents (Planned)

- **Workflows** multi-stage timeline & interactive flowchart canvas
- Session side panels: **Files** browser, **Git Changes** viewer, interactive VT100 **Terminal**, **Sub-sessions**, and **Remote Devices** stream viewer
- **New Session** wizard (host, project directory, agent picker, branch/worktree)

### Batch 3 — Deep HarmonyOS Integration (Planned)

- Artifact viewer comments, version history, exports and interactive canvas editing
- **Routines** schedule editor & run history
- Huawei **Push Kit** end-to-end encrypted notifications with lock-screen quick approvals
- **FormExtensionAbility** home screen widgets (Waiting Requests & Plan Limits)
- **ShareExtensionAbility** share-to-session target

## Liquid glass material

The shell's floating tabs and navigation buttons use the HDS system material with adaptive type and level on API 23. Overview, New Session, Computers and Settings share the same HDS title bar buttons. Their centered titles follow the app's text-size preference. For custom floating controls such as the Overview mode capsule, use the ArkUI backdrop blur rules below.

Rules:

- Floating multi-option bars and capsules: `BlurStyle.COMPONENT_ULTRA_THICK`; small round icon buttons and translucent floating dropdown menus (`SessionBarMenuLayer`): `BlurStyle.COMPONENT_REGULAR` (using `.borderRadius(radius).clip(true)` on a `Stack` without `backgroundColor` on the blurred node so the blur clips cleanly to a circle).
- Always pass options: `policy: BlurStyleActivePolicy.ALWAYS_ACTIVE`, `colorMode` derived from the in-app theme (never `ThemeColorMode.SYSTEM` — the app has its own light/dark setting), and `inactiveColor` set to the control's former solid fill so it stays legible when the blur is deactivated.
- Do not combine `backgroundBlurStyle` with `backgroundColor` on the same node; the material replaces the fill. A 0.5 px `palette.line` border and the existing shadow stay.
- Selected segments inside a glass capsule keep their solid `palette.card` pill, so the active option reads against the blurred backdrop.
- Keep blur off content surfaces themselves — rows, cards and sheets that sit inside the scrolling layout stay solid; glass is for chrome floating above content.
- The richer `.systemMaterial()` / `uiMaterial` immersive API requires API 26; the project targets API 23, so `backgroundBlurStyle` is the shared expression until the minimum SDK moves.
