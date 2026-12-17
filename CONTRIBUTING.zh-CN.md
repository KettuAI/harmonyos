# Kettu for HarmonyOS 社区贡献指南

[English](./CONTRIBUTING.md)

感谢你参与共建 **Kettu 鸿蒙原生客户端**！本仓库采用**社区共建运营模式**：由 Kettu 官方提供经过字节级验证的端到端加密协议库（`@kettu/kit`）与 ArkUI MVP 基座，持续的鸿蒙真机适配、功能补齐与应用市场上架欢迎所有鸿蒙开发者共同推进。

## 如何开始

1. 前往 [Issues](https://github.com/KettuAI/harmonyos/issues)，查看带有 [`good first issue`](https://github.com/KettuAI/harmonyos/labels/good%20first%20issue) 或 [`help wanted`](https://github.com/KettuAI/harmonyos/labels/help%20wanted) 标签的任务（较大功能或架构改动请先开 Issue 讨论确认）。
2. 在对应 Issue 下留言认领，避免重复开发。
3. Fork 本仓库，从 **`dev`** 分支切出开发分支，完成后向 **`dev`** 提交 Pull Request（请勿直接提向 `main`），PR 标题遵循英文 Conventional Commits 1.0.0。
4. **签署 CLA**：首次提 PR 时请按 PR 下的机器人指引签署 [KettuAI 贡献者许可协议（CLA）](https://github.com/KettuAI/.github/blob/main/CLA.md)。
5. **维护者审核**：所有 PR 均须通过检查并获得 `@Amigoer` Review 批准后以 Squash Merge 合入 `dev`。
6. 请遵守 [KettuAI 行为准则](https://github.com/KettuAI/.github/blob/main/CODE_OF_CONDUCT.md)，安全漏洞请按 [SECURITY.md](./SECURITY.md) 私下报告。

### PR 评审硬性要求（社区 PR 必填）

所有社区及外部 PR 在合并到 `dev` 或 `main` 之前，均须经过维护者（`@Amigoer`）评审同意。为方便直接按端到端效果高效评审，提交 PR 时必须满足以下两点：

1. **涉及 UI 改动：必须附上修改前后的对比截图（或短录屏）**（如适用，需包含浅色与深色主题）。未提供前后对比视觉材料的 UI PR 无法进行评审。
2. **涉及逻辑或行为改动：必须写清楚具体是怎么做的**——说明问题根因或需求背景、**核心实现思路**、影响范围以及**端到端实际验证结果**。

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
