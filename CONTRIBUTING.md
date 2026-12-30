# Contributing to Kettu for HarmonyOS

[简体中文](./CONTRIBUTING.zh-CN.md)

Thank you for helping bring Kettu to **HarmonyOS NEXT**! This repository is **community-driven**, backed by Kettu's verified end-to-end encrypted protocol (`@kettu/kit`) and open-source reference clients ([`KettuAI/ios`](https://github.com/KettuAI/ios) and [`KettuAI/android`](https://github.com/KettuAI/android)).

## How to Get Started

1. Browse open issues tagged [`good first issue`](https://github.com/KettuAI/harmonyos/labels/good%20first%20issue) or [`help wanted`](https://github.com/KettuAI/harmonyos/labels/help%20wanted) (for anything over 100 non-test changed lines without such an issue, open one first and wait for the `ready` label).
2. Leave a short comment on the issue to claim it so work does not duplicate.
3. Fork the repository, branch from **`dev`** (never `main`), and open a Pull Request targeting **`dev`** with an English Conventional Commits 1.0.0 title.
4. **Sign the CLA**: every author of the pull request must sign the [KettuAI Contributor License Agreement (CLA)](https://github.com/KettuAI/.github/blob/main/CLA.md) before it can merge. Read it, then post this exact sentence as a comment on your pull request: `I have read the CLA Document and I hereby sign the CLA`. Once per repository is enough until a new version of the CLA is published.
5. **Review and merge**: CI runs from forks start once the maintainer allows them. After the review described [below](#how-pull-requests-are-reviewed), the pull request is squash-merged into `dev`. New commits are reviewed again.
6. Follow the [KettuAI Code of Conduct](https://github.com/KettuAI/.github/blob/main/CODE_OF_CONDUCT.md) and report security vulnerabilities privately via [SECURITY.md](./SECURITY.md).

### Review requirements (mandatory for community PRs)

To make end-to-end review fast and actionable, every pull request must include:

1. **UI changes — Before & After comparison required**: attach clear **Before and After screenshots** (or a short screen recording), covering both light and dark themes where applicable. PR Guard checks for two pictures or a recording. If you touched interface code and nothing users see changes, write a line `No visual change: <why>` instead; the reviewer checks it.
2. **Logic or behavior changes — explain how it works**: clearly describe the root cause or goal, **how the change is implemented**, key edge cases, and **how you verified the end-to-end result**.

### How pull requests are reviewed

1. **Automatic checks**: the CLA, the target branch and title, the description, the linked issue, the Before and After pictures, and CI.
2. **Two reviews that agree**: each one reads the whole change, and one approval is never enough. For now both are automated reviews run by the project; reviewers from the community take this over as they join. Fix or answer each comment.
3. **Who decides**:
   - **Interface changes** are also looked at by the maintainer (`@Amigoer`), from the Before and After pictures.
   - **Workflows, dependencies, signing and updates, permissions, remote access, and licenses** are also approved by the maintainer.
   - **Everything else**, such as a bug fix or an approved feature that changes nothing users see, merges once both reviews agree and CI is green.

A pull request merges only when the CLA is signed, every check is green, and every review conversation is resolved. Pull requests merge into `dev`; only the maintainer merges into `main` and releases.

- **At most 5 open pull requests per person** in this repository. Finish or close one before opening the next.
- **14 days without an answer** to a review closes the pull request. You can reopen it when you are ready to go on.
- **Becoming a reviewer**: after about 10 good merged pull requests the maintainer may invite you. A reviewer's approval counts as one of the two reviews, except on their own pull requests, and a new commit needs new approvals.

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
- **License & dependency hygiene**: This project is licensed under **AGPL-3.0** with [LICENSE-EXCEPTION](./LICENSE-EXCEPTION), and contributions are covered by the [KettuAI CLA](https://github.com/KettuAI/.github/blob/main/CLA.md). Ask in an issue before adding third-party dependencies, use only permissive commercial-compatible licenses (MIT, Apache-2.0, BSD, ISC), and never commit signing certificates (`.p12`, `.p7b`, `.cer`) or credentials.
- **AI-assisted contributions**: Coding assistants are welcome, but you must read, understand, and test every line of your diff yourself; unverified bulk-generated pull requests will be closed.
- **Trademarks**: The Kettu name, logo, and official brand assets belong to KettuAI and are not covered by the source license.

## Becoming a Community Maintainer

Contributors who land helpful fixes, bring up HarmonyOS NEXT builds, or own a Batch 2 / Batch 3 module are warmly invited to become repository maintainers — reach out in an issue or in the Kettu community channels!
