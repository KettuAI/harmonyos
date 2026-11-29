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

## Pairing with Kettu on Your Computer

1. Launch [Kettu](https://github.com/KettuAI/Kettu) on macOS, Windows, or Linux (or headless `kettu daemon`).
2. Open **Settings › Remote access › Add device**.
3. In Kettu for HarmonyOS, tap **Add computer** and scan the QR code or paste the `https://kettu.sh/pair#...` link.
4. Confirm that the 6-digit verification code matches on both screens and approve the device on your computer.

## Signing & Releases

- Bundle Name: `sh.kettu.harmonyos`
- Never commit signing keystores, AppGallery Connect `agconnect-services.json`, or release secrets to this repository.
- Official releases follow `v0.x.y` tags and ship under AGPL-3.0 with `LICENSE-EXCEPTION`.
