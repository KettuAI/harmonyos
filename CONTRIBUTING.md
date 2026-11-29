# Contributing to Kettu for HarmonyOS

Thank you for helping bring Kettu to **HarmonyOS NEXT**! This repository is **community-driven**, backed by Kettu's verified end-to-end encrypted protocol (`@kettu/kit`) and open-source reference clients ([`KettuAI/ios`](https://github.com/KettuAI/ios) and [`KettuAI/android`](https://github.com/KettuAI/android)).

## How to Get Started

1. Browse open issues tagged [`good first issue`](https://github.com/KettuAI/harmonyos/labels/good%20first%20issue) or [`help wanted`](https://github.com/KettuAI/harmonyos/labels/help%20wanted).
2. Leave a short comment on the issue to claim it so work does not duplicate.
3. Fork the repository, create a feature branch, and open a Pull Request against `main`.

## Reference Implementations

When porting a screen, interaction, or host RPC method, keep behavior consistent with the other native Kettu clients:

- **UI & information architecture**: [`KettuAI/ios`](https://github.com/KettuAI/ios) (`Kettu/` and `Packages/KettuKit/`)
- **Kotlin / Android parity reference**: [`KettuAI/android`](https://github.com/KettuAI/android) (`kettu-kit/` and `app/`)
- **Wire protocol & desktop host**: [`KettuAI/Kettu`](https://github.com/KettuAI/Kettu) (`src/shared/remote/`)

## Development Checks

### Protocol & Model Tests (required on every PR)

```sh
npm test --prefix kettu_kit
```

All 4 shared protocol vector suites (`noise-vectors.json`, `pair-code-vectors.json`, `relay-vectors.json`, and `push-vectors.json`) must stay green.

### HarmonyOS Build (for `entry/` or HarmonyOS SDK changes)

Open the project in **DevEco Studio 6.1.0+** (API 23+) or run:

```sh
ohpm install --all
hvigorw assembleHap --mode module -p module=entry@default -p product=default
```

Please attach screenshots or a short screen recording from the HarmonyOS emulator or a physical device when changing UI.

## Code Conventions

- **ArkTS strictness**: Avoid `any`, untyped object literals, and Node/DOM globals inside `kettu_kit/src/main/ets/` so the core library runs identically in both HarmonyOS ArkTS and Node CI.
- **Language**: Write code comments, commit messages ([Conventional Commits 1.0.0](https://www.conventionalcommits.org/)), and PR descriptions in English (or bilingual EN / 简体中文). Localized user-facing strings belong in `entry/src/main/ets/theme/Strings.ets` and `resources/`.
- **License hygiene**: This project is licensed under **AGPL-3.0** with [LICENSE-EXCEPTION](./LICENSE-EXCEPTION). Check third-party library licenses before introducing dependencies, and never commit signing certificates (`.p12`, `.p7b`, `.cer`) or credentials.

## Becoming a Community Maintainer

Contributors who land helpful fixes, bring up HarmonyOS NEXT builds, or own a Batch 2 / Batch 3 module are warmly invited to become repository maintainers — reach out in an issue or in the Kettu community channels!
