# Development Guide

## Prerequisites

1. **For `@kettu/kit` protocol & model tests (no IDE required)**
   - Node.js 22+ (provides WebCrypto X25519, Ed25519, AES-256-GCM, SHA-256, HMAC-SHA256, and `node:test`).
2. **For building & running the HarmonyOS HAP**
   - [DevEco Studio 6.1.0+](https://developer.huawei.com/consumer/en/deveco-studio/) or HarmonyOS Command Line Tools (`ohpm`, `hvigorw`, `hdc`).
   - HarmonyOS NEXT SDK **API 23** (`6.1.0(23)`) or newer.
   - A HarmonyOS 6.1.0+ emulator (arm64 / x86_64) or a HarmonyOS 6.1.0+ device with Developer Mode enabled.

## Running `@kettu/kit` Tests

`@kettu/kit` is written in a strict ArkTS-compatible TypeScript subset with zero Node-only or browser-only globals in its core modules. It is verified directly against the shared Kettu protocol test vectors (`noise-vectors.json`, `relay-vectors.json`, `push-vectors.json`, and `pair-code-vectors.json`).

```sh
npm test --prefix kettu_kit
```

## Building in DevEco Studio

1. Open `/path/to/harmonyos` in **DevEco Studio 6.1.0+**.
2. Let DevEco Studio sync `oh-package.json5` workspaces (`@kettu/kit` and `entry`).
3. Configure automatic signing under **File › Project Structure › Project › Signing Configs** for local debugging (never commit `.p12`, `.p7b`, `.cer`, or passwords).
4. Select the `entry` run configuration and launch on the HarmonyOS emulator or a physical device.

Or from the command line once `ohpm` and `hvigorw` are on your `PATH`:

```sh
ohpm install --all
hvigorw assembleHap --mode module -p module=entry@default -p product=default
```

## Offline Demo Mode

You can explore the complete mobile inbox, streaming thread, inline permission approval, structured agent question card, unified code diff viewer, and composer without pairing a computer:

- On first launch, tap **Try offline demo** under the buttons on the Welcome screen; or
- Toggle **avatar › You › Connection › Offline demo mode** at any time.

The running demo session **搜索旁总览界面三标签视图** presents a Windows computer reconnecting, a completed five-step plan, Markdown and grouped commands. Sending text in this session holds it locally and simulates a restored connection after two seconds. The other demo sessions exercise approvals, questions, diffs and the host queue. Change the appearance and language in **You** to check both palettes and localized controls.

## Session Verification

`npm test --prefix kettu_kit` includes live session snapshots/patches, structured permissions, history cursors, optimistic echoes, Markdown, tool groups, composer decisions and reconnect tests over real Noise handshakes using in-memory transports.

For emulator validation, install the built debug HAP and inspect the current layout before interacting when the emulator is shared. Open the conversation demo in light and dark modes, expand the plan and tool groups, change the text size, scroll away from the end and return, and send during simulated reconnection. Verify approval and multi-choice controls in the other demo sessions.

For a paired computer, send an idle prompt and a running follow-up, answer permissions/questions, change an available model/mode option, stop a turn, and edit/remove/send a queued item. Load older history while new patches arrive. Interrupt the network during a request, restore it, and verify ordered delivery and the absence of duplicated prompts. Repeat with background/foreground and Wi-Fi/cellular changes. Automated in-memory tests and HAP compilation are complemented by this device and production-host check.

Draft text and messages held during reconnection are stored locally per session. A restored draft with an uncertain-delivery message requires checking the conversation before sending again. Long-press the send control to send the current draft immediately or queue it while a turn runs. Local conversation history caching and attachment upload are follow-up work.

## Signing in and chatting

Choose **Sign in** on the Welcome screen or in **You**. Complete the Kettu sign-in in the system browser and return to the app. The client signs in as `kettu-harmonyos` and returns to `sh.kettu.harmonyos:/signin/callback`, with a new PKCE verifier for each attempt and a matching state on callback. The app encrypts the refresh token and pending verifier with a key held in HarmonyOS Asset Store.

Pair a computer to access its sessions. Open a session to read its thread, send a message or queue a follow-up during a running turn. To start a session, choose the compose button, select a connected computer and an installed agent, and optionally enter a directory on that computer.

## Pairing with Kettu on Your Computer

1. Launch [Kettu](https://github.com/KettuAI/Kettu) on macOS, Windows, or Linux (or headless `kettu daemon`).
2. Open **Settings › Remote access › Add device**.
3. In Kettu for HarmonyOS, tap **Add computer** and scan the QR code or paste the `https://kettu.sh/pair#...` link.
4. Compare the 6-digit codes on both screens, tap **Codes match** on the phone, and approve the device on your computer. The app reloads saved computers and attempts to reconnect on launch. A relay that requires certificate pinning currently needs a direct LAN route.

## Signing & Releases

- Bundle Name: `sh.kettu.harmonyos`
- Never commit signing keystores, AppGallery Connect `agconnect-services.json`, or release secrets to this repository.
- Official releases follow `v0.x.y` tags and ship under AGPL-3.0 with `LICENSE-EXCEPTION`.
