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
  - Relay protocol messages, Ed25519 sign-in challenge verification, host ID derivation, and trusted origin checks
  - End-to-end encrypted push envelope seal/open & push tag derivation
  - Multi-language syntax highlighter & streaming thread patch reducer
- **Design System & Navigation (`entry`)**
  - Exact light & dark color palette ported from `ios/Kettu/Theme/Palette.swift`
  - Scalable typography ramp (`KettuType`, bundled Source Serif 4 & JetBrains Mono) & instant English / Simplified Chinese / follow-system localization
  - Hugeicons stroke icons (`KettuIcon`, drawn with `Path2D`) and agent marks generated from Kettu for Android by `tools/generate-android-assets.mjs`
  - Edge-to-edge window: `EntryAbility` publishes the status / navigation bar insets to `AppStorage`, the onboarding draws under the status bar and other pages pad themselves
  - Adaptive phone 4-tab shell (`Sessions`, `Bots`, `Artifacts`, `Usage`) + floating New Session action, matching `ios/Kettu/Main/MainView.swift`
  - Tablet/foldable split layout (`>= 720vp` width)
- **Core Workflows (`entry`)**
  - First-run onboarding ported 1:1 from Kettu for Android `WelcomeScreen` (snow stage, fox and agent tiles, language pill, Sign in / Continue without an account, then *Pair your computer* with QR scan and pasted link) + Pairing sheet with 6-digit verification code display. Browser sign-in uses the mobile OAuth PKCE flow. HarmonyOS Asset Store holds paired-device keys and the encryption key for saved account credentials.
  - The phone shell uses HdsNavigation for account, computer scope, Overview and Search. HdsTabs renders the floating tab bar and compose button with the system immersive material at the device-adaptive level.
  - Overview screen ported from Kettu for Android `OverviewScreen` / iOS Overview: cross-computer work items classified into Needs you / Ready to deliver / Running / Stopped buckets, presented in three switchable modes — Inbox (folded running/stopped groups), Flow (status filter chips, plan step marks and report previews) and Timeline (a shared two-hour clock with per-item activity bars) — behind the top-bar grid button
  - Multi-computer Sessions home ported from `HomeScreen` (greeting and status line, Bots card, `Needs you` / Running / Recent groups with sticky headers, host filter, search)
  - Android-compatible host RPC for the live session list, watch/open, streamed text patches, prompt and queue. The basic new-session form selects a connected computer, an installed agent and an optional project path. The offline demo also renders local approval and question cards.
  - Desktop-grade Composer tray (model, reasoning effort, permission mode, context ring, send / queue / stop)
  - Hosts list & status view (direct LAN / relay transport indicators, latency, add/unpair)
  - *You* settings screen ported from `YouScreen` (sign-in prompt, GitHub star card, Computers, This device, Connection with the offline demo toggle, About & Support) with Appearance (color mode, text size) and Language sub pages

### Batch 2 — Full Session Workbench & Agents (Planned)

- Full **Bots** coordinator thread, dispatched work sessions, and channel configuration (Telegram, Feishu/Lark, GitHub)
- **Workflows** multi-stage timeline & interactive flowchart canvas
- Session side panels: **Files** browser, **Git Changes** viewer, interactive VT100 **Terminal**, **Sub-sessions**, and **Remote Devices** stream viewer
- **New Session** wizard (host, project directory, agent picker, branch/worktree)

### Batch 3 — Deep HarmonyOS Integration (Planned)

- Sandboxed **Artifacts** viewer & canvas powered by `@kit.ArkWeb`
- **Routines** schedule editor & run history
- Full **Usage** analytics (heatmaps, daily cost bars, token breakdown, subscription limit rings)
- Huawei **Push Kit** end-to-end encrypted notifications with lock-screen quick approvals
- **FormExtensionAbility** home screen widgets (Waiting Requests & Plan Limits)
- **ShareExtensionAbility** share-to-session target & biometric app lock (`@kit.UserAuthenticationKit`)
