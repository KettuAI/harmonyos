# AGENTS.md

Guidance for coding agents working in this repository. `CLAUDE.md` imports this file, so edit this one and keep a single source of truth.

## Project

Kettu for HarmonyOS is the native ArkTS & ArkUI mobile companion for [Kettu](https://github.com/KettuAI/Kettu), targeting HarmonyOS NEXT (API 23 / HarmonyOS 6.1.0+) using the Stage model.

- **Structure**: Multi-module HarmonyOS project:
  - `kettu_kit/` (`@kettu/kit` HAR): Pure ArkTS-compatible protocol, Noise_IK / IKpsk1 cryptography, relay/direct transport abstractions, push envelope decryption, pairing/discovery verification codes, syntax highlighting, and domain models with unit tests verified against Kettu's shared protocol test vectors.
  - `entry/`: Native ArkUI Stage-model application (`sh.kettu.harmonyos`), theme tokens aligned with Kettu for iOS, bilingual UI strings, and core mobile views.
- **Build & test**: See [docs/development.md](./docs/development.md) for DevEco Studio 6.1.0+ setup, HarmonyOS CLI (`hvigorw`/`ohpm`), and `kettu_kit` verification, and [docs/architecture.md](./docs/architecture.md) for the iOS-to-HarmonyOS module map.
- **Core protocol verification**: Run `npm test --prefix kettu_kit` after any protocol, crypto, relay, pairing, push, highlighting, or state reducer changes.
- **Test scope**: Keep tests focused on core boundaries only: Noise/encryption, protocol vectors, relay/direct transport, pairing/discovery, account OAuth/storage, security lock, sanitizer, and core state machines. Do not add unit tests for UI layout, animations, icons, search scroll, usage dashboards, or presentation helpers.

## Conventions

- **License & third-party code**: Licensed under [AGPL-3.0](./LICENSE) with the AppGallery and HarmonyOS platform SDK exception in [LICENSE-EXCEPTION](./LICENSE-EXCEPTION). Check third-party licenses before reusing code; do not pull in GPL/AGPL code from external projects without compatible exception terms.
- **Comments & commits**: Code comments, commit messages (Conventional Commits 1.0.0), and pull requests are in English, except localized user-facing copy and `README.zh-CN.md`.
- **ArkTS strictness**: Keep `kettu_kit/src/main/ets/` free of Node.js or DOM-only globals (`Buffer`, `atob`, `btoa`, `TextEncoder`) and avoid `any` or untyped object literals so the same code compiles cleanly under both ArkTS strict mode and TypeScript.
- **Liquid glass material**: Floating bars, capsules and round chrome buttons use the backdrop blur material described in [docs/architecture.md](./docs/architecture.md#liquid-glass-material), never a solid fill; follow its rules when adding or restyling chrome.
- **Docs**: Keep `README.md` and `README.zh-CN.md` in sync; keep implementation docs in `docs/` up to date with code changes.
- **Signing & releases**: Never commit `.p12` keystores, `.p7b` profiles, `.cer` certificates, signing passwords, or AppGallery Connect credentials. Tagging `v*` and publishing releases are maintainer gates.
