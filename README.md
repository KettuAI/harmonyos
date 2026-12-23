<div align="center">

<h1>
  <picture>
    <source media="(prefers-color-scheme: dark)" srcset="./assets/lockup-horizontal-dark.svg">
    <img src="./assets/lockup-horizontal.svg" alt="Kettu" width="280">
  </picture>
  <br>
  for HarmonyOS
</h1>

<p>
  <a href="https://github.com/KettuAI/harmonyos/actions/workflows/kit-tests.yml"><img src="https://img.shields.io/github/actions/workflow/status/KettuAI/harmonyos/kit-tests.yml?branch=main&label=kettu_kit%20CI&style=flat-square&labelColor=3f3f46" alt="kettu_kit CI"></a>
  <a href="https://github.com/KettuAI/harmonyos/issues?q=is%3Aissue+is%3Aopen+label%3A%22help+wanted%22"><img src="https://img.shields.io/badge/community-maintainers%20welcome-fa5615?style=flat-square&labelColor=3f3f46" alt="Community-driven, maintainers welcome"></a>
  <a href="#roadmap"><img src="https://img.shields.io/badge/platform-HarmonyOS%20NEXT%20(API%2023%2B)-2563eb?style=flat-square&labelColor=3f3f46" alt="HarmonyOS NEXT API 23+"></a>
  <a href="./docs/development.md"><img src="https://img.shields.io/badge/built%20with-ArkTS%20%7C%20ArkUI-0f766e?style=flat-square&labelColor=3f3f46" alt="Built with ArkTS and ArkUI"></a>
  <a href="./LICENSE"><img src="https://img.shields.io/badge/license-AGPL--3.0-71717a?style=flat-square&labelColor=3f3f46" alt="AGPL-3.0 License"></a>
</p>

<h3>Beauty is productivity.</h3>

<p>
  Community-driven native ArkTS &amp; ArkUI companion for <b>Kettu</b> — reach <b>Claude Code</b>, <b>Codex</b>,<br>
  <b>OpenCode</b>, <b>Pi</b>, and 44 more coding agents on your own computers, end-to-end encrypted.
</p>

<p>
  <a href="./CONTRIBUTING.md"><b>Contribute &amp; Claim a Task</b></a> ·
  <a href="https://github.com/KettuAI/harmonyos/issues">Issues</a> ·
  <a href="https://github.com/KettuAI/Kettu">Desktop App</a> ·
  <a href="https://github.com/KettuAI/ios">iOS App</a> ·
  <a href="https://github.com/KettuAI/android">Android App</a> ·
  <a href="https://www.kettu.sh">Website</a> ·
  <a href="https://github.com/KettuAI/relay">Self-Hosted Relay</a> ·
  <a href="https://kettu.sh/discord">Discord</a> ·
  <a href="https://t.me/KettuAI">Telegram</a> ·
  <a href="https://www.kettu.sh/community/">Community</a> ·
  <a href="./README.zh-CN.md">简体中文</a>
</p>

</div>

<p align="center">
  <picture>
    <source media="(prefers-color-scheme: dark)" srcset="./assets/mobile-dark.webp">
    <img src="./assets/mobile-light.webp" width="100%" alt="Kettu mobile experience: multi-computer session inbox, inline code diff approval, and structured agent questions">
  </picture>
</p>

> [!IMPORTANT]
> **Community-Driven Port — Looking for HarmonyOS Contributors & Maintainers!**
>
> Kettu's core team seeded this repository with a verified end-to-end encrypted protocol library (`@kettu/kit`, passing all 4 shared Kettu protocol test vector suites) and an ArkUI MVP modeled directly after [**KettuAI/ios**](https://github.com/KettuAI/ios). Ongoing compilation on HarmonyOS NEXT devices, feature parity, and AppGallery releases are **open to the HarmonyOS community** to build and steward together.
>
> Want to help bring Kettu to HarmonyOS NEXT? Pick an open [`help wanted`](https://github.com/KettuAI/harmonyos/labels/help%20wanted) or [`good first issue`](https://github.com/KettuAI/harmonyos/labels/good%20first%20issue) ticket and read [CONTRIBUTING.md](./CONTRIBUTING.md)!

## What's Already Built

Kettu for HarmonyOS (`sh.kettu.harmonyos`) targets **HarmonyOS NEXT (API 23 / HarmonyOS 6.1.0+)** on the Stage model and mirrors the clean layered architecture of [Kettu for iOS](https://github.com/KettuAI/ios) and [Kettu for Android](https://github.com/KettuAI/android).

### `@kettu/kit` HAR — Verified Protocol & Crypto Core

Pure ArkTS-compatible library with zero Node.js or browser-only globals, tested in CI against all 4 shared Kettu vector suites:

- **End-to-end encryption**: `Noise_IK_25519_AESGCM_SHA256` and `Noise_IKpsk1_25519_AESGCM_SHA256` handshakes & transport ciphers (`noise-vectors.json`)
- **Padded encrypted channel**: 256 B – 65,519 B bucket padding, multi-frame fragmentation, priority control queue, and forward-secret rekeying
- **Pairing & discovery**: v1 (direct LAN), v2 (relay), and v3 (certificate-pinned relay) QR/link payload codecs + deterministic 6-digit single/group verification codes (`pair-code-vectors.json`), plus the account discovery pairing state machine (pair-commit/nonce/reveal over Noise IK)
- **Relay & push**: Relay protocol parsers, Ed25519 challenge signatures, trusted-origin checks (`relay-vectors.json`), the signed region list with Ed25519 verification and whole-path endpoint ranking, the `relay.regions` / `relay.prefer` / `relay.own` channel messages, and E2EE push envelope decryption (`push-vectors.json`)
- **Account client**: OAuth PKCE sign-in, token refresh and rotation, relay token renewal, and the `/api/v1/me/clients` device list merged with `/v1/hosts` across relay regions into ranked connect/added/remoteOff/offline rows
- **HarmonyOS runtime adapters**: `@kit.CryptoArchitectureKit` crypto provider and `@kit.NetworkKit` direct TCP / relay WebSocket transport
- **Persistent host links** support parallel authenticated routes, reconnect backoff, protocol v2 resume and request replay, v3 heartbeats, and foreground/network changes.
- **State & rendering helpers**: Needs-You `InboxSort`, multi-language `CodeHighlighter`

### `entry` HAP — Native ArkUI MVP

- **Design system**: 1:1 port of Kettu's light & dark semantic palette from `KettuAI/ios`, 7 scalable text sizes, and instant English / Simplified Chinese switching
- **Adaptive layout**: Four icon-only tabs (`Home`, `Library`, `Routines`, `Computers`) with a New session button; tablets and foldables split from 600 vp, dock the list from 850 vp and fit a third column from 1100 vp
- **Home** is one list of Bots and projects, grouped by computer, with a computer switcher that shows live load, search, display options, long-press menus, swipe actions and Undo
- **Usage**, opened from the ring on Home, shows plan limits, token composition, trends, breakdowns and activity for the selected computers.
- **Account and chat**: Browser sign-in, saved computer pairings, live session lists, session creation, text messaging and streamed replies.
- **Account devices & official relay**: after sign-in the account's computers show on the Computers page and in onboarding with one-tap quick-connect through the official relay (discovery pairing with the shared 6-digit code). The Connection settings screen ports the iOS ConnectionView: the official-relay toggle, selectable relay nodes with live speed testing, how each computer is reached now, and what the relay can and cannot see.
- **Session experience** follows the iOS conversation flow with Markdown, grouped tool output and image previews, plan progress, live run status, history paging, approvals and structured answers. The rounded composer supports host-provided model and mode choices, stop, queue editing and immediate send, plus saved drafts and messages held during reconnection.
- **Core screens**: Welcome onboarding (matching Kettu for Android), QR (`@kit.ScanKit`) & pairing link sheet with 6-digit code confirmation, multi-computer Needs-You Inbox, live Session Thread (inline permission approvals, structured agent questions, syntax-highlighted diffs), desktop-grade Composer, Computers management, Settings

<a id="roadmap"></a>

## Community Roadmap & How You Can Help

Use [KettuAI/ios](https://github.com/KettuAI/ios) and [KettuAI/android](https://github.com/KettuAI/android) as living reference implementations for UX and wire behavior.

| Milestone | Scope | Status |
| :--- | :--- | :--- |
| **Batch 1 — Foundation & MVP** | `@kettu/kit` protocol core + 4 vector suites + ArkUI theme & core screens | Done (protocol CI green) |
| **Milestone 1.5 — DevEco Bring-Up** | Test signed builds and live pairing with production macOS, Linux and Windows computers | **Help wanted** |
| **Batch 2 — Full Workbench** | Full **Bots** coordinator, **Workflows** canvas, **Files** browser, **Git Changes**, VT100 **Terminal**, **New Session** wizard | **Help wanted** |
| **Batch 3 — HarmonyOS Native** | **ArkWeb** sandboxed Artifacts, **Routines**, **local notifications** while the app runs, **FormExtensionAbility** widgets, **ShareExtensionAbility** | **Help wanted** |

## Privacy & End-to-End Encryption

- **Local-first, zero telemetry**: Your code, sessions, files, and agent credentials stay on your own computers.
- **End-to-end encrypted transport**: All remote sessions use Noise_IK / IKpsk1 authenticated encryption over direct LAN/VPN TCP or relay WebSockets — relays only forward ciphertext they cannot decrypt.
- **No account required on LAN**: Pair directly over Wi-Fi / Tailscale with no Kettu account, sign in for Kettu's relays, or connect through your own self-hosted [`KettuAI/relay`](https://github.com/KettuAI/relay).

## Quick Start

### 1. Run `@kettu/kit` tests (Node.js 22+, no DevEco Studio required)

```sh
npm test --prefix kettu_kit
```

### 2. Build & run the HarmonyOS HAP (DevEco Studio 6.1.0+ / API 23+)

Open this folder in **DevEco Studio 6.1.0+** (or install HarmonyOS Command Line Tools):

```sh
ohpm install --all
hvigorw assembleHap --mode module -p module=entry@default -p product=default
```

See [docs/development.md](./docs/development.md) for signing and simulator setup, [docs/architecture.md](./docs/architecture.md) for the iOS-to-HarmonyOS mapping, and [CONTRIBUTING.md](./CONTRIBUTING.md) for contributor guidelines.

## Open-Source Ecosystem

| Repository                                                          | Description                                                                                    |
| :------------------------------------------------------------------ | :--------------------------------------------------------------------------------------------- |
| [**KettuAI/Kettu**](https://github.com/KettuAI/Kettu)               | Desktop workbench (macOS, Windows, Linux), headless daemon, and web client                     |
| [**KettuAI/ios**](https://github.com/KettuAI/ios)                   | Native SwiftUI app for iPhone and iPad (iOS 18+)                                               |
| [**KettuAI/android**](https://github.com/KettuAI/android)           | Native Kotlin & Jetpack Compose app for Android (Android 8.0+)                                 |
| [**KettuAI/harmonyos**](https://github.com/KettuAI/harmonyos)       | Community-driven native ArkTS & ArkUI app for HarmonyOS NEXT (API 23+) — _this repository_     |
| [**KettuAI/relay**](https://github.com/KettuAI/relay)               | Lightweight Go self-hosted relay server (`kettu-relay`) for end-to-end encrypted remote access |
| [**KettuAI/plugins**](https://github.com/KettuAI/plugins)           | Official sandboxed plugins published to the Kettu Marketplace (`@kettu-labs`)                  |
| [**KettuAI/workflows**](https://github.com/KettuAI/workflows)       | Official multi-agent workflow definitions for the Kettu Marketplace                            |
| [**KettuAI/themes**](https://github.com/KettuAI/themes)             | Community and official color themes catalog                                                    |

## Community & Contributing

- **Contributor Guide**: Read [CONTRIBUTING.md](./CONTRIBUTING.md) ([中文指南](./CONTRIBUTING.zh-CN.md)) to claim an issue, submit a PR, or join as a community maintainer.
- **Issues & Discussions**: Open an [issue](https://github.com/KettuAI/harmonyos/issues/new/choose) in any language.
- **Community**: Join [Discord (`kettu.sh/discord`)](https://kettu.sh/discord), the [Telegram group (`@KettuAI`)](https://t.me/KettuAI), or get the latest WeChat group QR code at [kettu.sh/community](https://www.kettu.sh/community/).
- **Security**: Report vulnerabilities privately as described in [SECURITY.md](./SECURITY.md).

## License

[AGPL-3.0](./LICENSE) (with the AppGallery distribution and HarmonyOS platform SDK exception in [LICENSE-EXCEPTION](./LICENSE-EXCEPTION)).
