# Kettu for HarmonyOS 社区贡献指南

[English](./CONTRIBUTING.md)

感谢你参与共建 **Kettu 鸿蒙原生客户端**！本仓库采用**社区共建运营模式**：由 Kettu 官方提供经过字节级验证的端到端加密协议库（`@kettu/kit`）与 ArkUI MVP 基座，持续的鸿蒙真机适配、功能补齐与应用市场上架欢迎所有鸿蒙开发者共同推进。

## 如何开始

1. 前往 [Issues](https://github.com/KettuAI/harmonyos/issues)，查看带有 [`good first issue`](https://github.com/KettuAI/harmonyos/labels/good%20first%20issue) 或 [`help wanted`](https://github.com/KettuAI/harmonyos/labels/help%20wanted) 标签的任务（非测试代码改动超过 100 行且没有对应 Issue 时，请先开 Issue 并等待 `ready` 标签）。
2. 在对应 Issue 下留言认领，避免重复开发。
3. Fork 本仓库，从 **`dev`** 分支切出开发分支，完成后向 **`dev`** 提交 Pull Request（请勿直接提向 `main`），PR 标题遵循英文 Conventional Commits 1.0.0。
4. **签署 CLA**：PR 的每位作者都必须先签署 [KettuAI 贡献者许可协议（CLA）](https://github.com/KettuAI/.github/blob/main/CLA.md) 才能合并。阅读后，在你的 PR 下评论这句完整的英文即可：`I have read the CLA Document and I hereby sign the CLA`。每个仓库签一次，协议更新版本后需要重签。
5. **评审与合并**：来自 Fork 的 CI 需要维护者先放行。按[下文](#pr-如何评审)评审通过后，以 Squash Merge 合入 `dev`；之后推送的新提交会重新评审。
6. 请遵守 [KettuAI 行为准则](https://github.com/KettuAI/.github/blob/main/CODE_OF_CONDUCT.md)，安全漏洞请按 [SECURITY.md](./SECURITY.md) 私下报告。

### PR 评审硬性要求（社区 PR 必填）

为方便直接按端到端效果高效评审，提交 PR 时必须满足以下两点：

1. **涉及 UI 改动：必须附上修改前后的对比截图（或短录屏）**（如适用，需包含浅色与深色主题）。PR Guard 会检查是否有两张图片或一段录屏。如果改了界面代码，但用户看不到任何变化，请改写一行 `No visual change: <原因>`，评审时会核对。
2. **涉及逻辑或行为改动：必须写清楚具体是怎么做的**——说明问题根因或需求背景、**核心实现思路**、影响范围以及**端到端实际验证结果**。

### PR 如何评审

1. **自动检查**：CLA、目标分支与标题、PR 描述、关联的 Issue、界面前后对比图，以及 CI。
2. **两份评审都同意**：每份评审都会通读整个改动，只有一个人批准不能合并。目前两份都由项目的自动评审完成，社区评审者加入后逐步由他们接手。请逐条修改或回复评审意见。
3. **由谁决定合并**：
   - **涉及界面的改动**：还需要维护者（`@Amigoer`）对照前后对比图亲自审核。
   - **涉及工作流、依赖、签名与更新、权限、远程访问和许可证的改动**：还需要维护者批准。
   - **其他改动**，例如用户看不到界面变化的 Bug 修复或已批准的功能：两份评审都同意且 CI 通过后即可合并。

CLA 已签署、检查全部通过、评审对话全部解决后，PR 才会合并。PR 只合入 `dev`；合入 `main` 和发版只由维护者操作。

- **每人在本仓库最多同时开放 5 个 PR**，请先完成或关闭已有的再提新的。
- **评审意见 14 天没有回应**，PR 会被关闭；准备好继续时可以重新打开。
- **成为评审者**：合并约 10 个高质量 PR 后，维护者可能会邀请你。评审者的批准算作两份评审中的一份（自己的 PR 除外）；推送新提交后需要重新批准。

## 对照参考仓库

移植页面、交互逻辑或主机 RPC 协议时，可直接参考以下已开源仓库保持体验一致：

- **UI 与信息架构基准**：[`KettuAI/ios`](https://github.com/KettuAI/ios)（`Kettu/` 与 `Packages/KettuKit/`）
- **Android 原生移植参考**：[`KettuAI/android`](https://github.com/KettuAI/android)（`kettu-kit/` 与 `app/`）
- **桌面主机端与底层协议**：[`KettuAI/Kettu`](https://github.com/KettuAI/Kettu)（`src/shared/remote/`）

## 本地验证要求

### 1. 协议与模型单测（每次 PR 必跑）

```sh
npm test --prefix kettu_kit
```

请确保全部 4 套共享协议测试向量（`noise-vectors.json`、`pair-code-vectors.json`、`relay-vectors.json`、`push-vectors.json`）全部通过。

### 2. HarmonyOS HAP 构建（修改 `entry/` 或系统 Kit 时）

使用 **DevEco Studio 6.1.0+（API 23+）** 打开仓库编译，或运行命令行：

```sh
ohpm install --all
hvigorw assembleHap --mode module -p module=entry@default -p product=default
```

涉及 UI 改动的 PR，建议附上鸿蒙模拟器或真机的截图 / 录屏，方便其他社区成员评审。

## 编码与协作规范

- **ArkTS 严格模式**：在 `kettu_kit/src/main/ets/` 中避免使用 `any`、未声明接口的对象字面量以及 Node / DOM 全局变量，保证同一份核心代码在鸿蒙运行时与 Node CI 均可零改动运行。
- **注释与提交规范**：源码注释与 Commit Message（遵循 [Conventional Commits 1.0.0](https://www.conventionalcommits.org/)）请使用英文；Issue 和 PR 描述中英文皆可。用户可见文案请同步维护中英双语（`entry/src/main/ets/theme/Strings.ets`）。
- **许可证、依赖与签名安全**：本项目基于 **AGPL-3.0** + [LICENSE-EXCEPTION](./LICENSE-EXCEPTION) 开源，所有贡献受 [KettuAI CLA](https://github.com/KettuAI/.github/blob/main/CLA.md) 约束。引入第三方依赖前请先在 Issue 中确认且仅限 MIT / Apache-2.0 / BSD / ISC 等宽松商业友好协议；严禁提交 `.p12`、`.p7b`、`.cer` 签名文件或 AppGallery Connect 密钥。
- **AI 辅助规范**：欢迎使用编程助手，但提交前必须亲自阅读、理解并测试每一行改动，未经验证的生成式低质 PR 会被关闭。
- **商标声明**：Kettu 名称、Logo 与官方品牌资产归 KettuAI 所有，不包含在源码许可授权范围内。

## 成为核心维护者（Maintainer）

只要你在本仓库持续提交高质量 PR、帮助打通 DevEco 真机编译或主导 Batch 2 / Batch 3 任一模块，欢迎在 Issue 或 Kettu 社区群联系我们，直接成为仓库核心 Maintainer 共同管理项目！
