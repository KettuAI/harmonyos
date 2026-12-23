<div align="center">

<h1>
  <picture>
    <source media="(prefers-color-scheme: dark)" srcset="./assets/lockup-horizontal-dark.svg">
    <img src="./assets/lockup-horizontal.svg" alt="Kettu" width="280">
  </picture>
  <br>
  HarmonyOS 鸿蒙客户端
</h1>

<p>
  <a href="https://github.com/KettuAI/harmonyos/actions/workflows/kit-tests.yml"><img src="https://img.shields.io/github/actions/workflow/status/KettuAI/harmonyos/kit-tests.yml?branch=main&label=kettu_kit%20CI&style=flat-square&labelColor=3f3f46" alt="kettu_kit CI"></a>
  <a href="https://github.com/KettuAI/harmonyos/issues?q=is%3Aissue+is%3Aopen+label%3A%22help+wanted%22"><img src="https://img.shields.io/badge/%E7%A4%BE%E5%8C%BA%E5%85%B1%E5%BB%BA-%E6%8B%9B%E5%8B%9F%E7%BB%B4%E6%8A%A4%E8%80%85-fa5615?style=flat-square&labelColor=3f3f46" alt="社区共建，招募维护者"></a>
  <a href="#共建路线图"><img src="https://img.shields.io/badge/%E5%B9%B3%E5%8F%B0-HarmonyOS%20NEXT%20(API%2023%2B)-2563eb?style=flat-square&labelColor=3f3f46" alt="支持 HarmonyOS NEXT API 23+"></a>
  <a href="./docs/development.md"><img src="https://img.shields.io/badge/%E6%8A%80%E6%9C%AF%E6%A0%88-ArkTS%20%7C%20ArkUI-0f766e?style=flat-square&labelColor=3f3f46" alt="ArkTS 与 ArkUI"></a>
  <a href="./LICENSE"><img src="https://img.shields.io/badge/%E8%AE%B8%E5%8F%AF%E8%AF%81-AGPL--3.0-71717a?style=flat-square&labelColor=3f3f46" alt="AGPL-3.0 开源许可证"></a>
</p>

<h3>颜值也是生产力。</h3>

<p>
  社区共建的 <b>Kettu</b> 纯血鸿蒙原生 ArkTS / ArkUI 客户端 —— 在鸿蒙手机与平板上随时连接你电脑里的<br>
  <b>Claude Code</b>、<b>Codex</b>、<b>OpenCode</b>、<b>Pi</b> 等 48 款编码 Agent，全程端到端加密。
</p>

<p>
  <a href="./CONTRIBUTING.zh-CN.md"><b>参与共建与认领任务</b></a> ·
  <a href="https://github.com/KettuAI/harmonyos/issues">任务列表</a> ·
  <a href="https://github.com/KettuAI/Kettu">桌面端</a> ·
  <a href="https://github.com/KettuAI/ios">iOS 版</a> ·
  <a href="https://github.com/KettuAI/android">Android 版</a> ·
  <a href="https://www.kettu.sh/zh-CN/">官网</a> ·
  <a href="https://github.com/KettuAI/relay">自建中继</a> ·
  <a href="https://kettu.sh/discord">Discord</a> ·
  <a href="https://t.me/KettuAI">Telegram 群</a> ·
  <a href="https://www.kettu.sh/zh-CN/community/">交流群</a> ·
  <a href="./README.md">English</a>
</p>

</div>

<p align="center">
  <picture>
    <source media="(prefers-color-scheme: dark)" srcset="./assets/mobile-dark.webp">
    <img src="./assets/mobile-light.webp" width="100%" alt="Kettu 移动端体验：多电脑聚合会话收件箱、会话内代码 Diff 审批与移动端提问卡片">
  </picture>
</p>

> [!IMPORTANT]
> **社区驱动项目 —— 诚邀鸿蒙开发者共建与维护！**
>
> Kettu 团队已为本仓库完成经过字节级验证的端到端加密协议核心库（`@kettu/kit`，已通过全部 4 套共享协议测试向量）以及对标 [**KettuAI/ios**](https://github.com/KettuAI/ios) 的原生 ArkUI MVP 骨架。接下来的 DevEco 真机编译调通、全功能补齐及华为应用市场（AppGallery）发布将**开放给鸿蒙社区共同运营与维护**。
>
> 欢迎前往 [`help wanted`](https://github.com/KettuAI/harmonyos/labels/help%20wanted) 或 [`good first issue`](https://github.com/KettuAI/harmonyos/labels/good%20first%20issue) 认领任务，并阅读 [贡献指南（CONTRIBUTING.zh-CN.md）](./CONTRIBUTING.zh-CN.md)！持续活跃的贡献者将直接获邀成为本仓库核心 Maintainer。

## 已有基座一览

Kettu for HarmonyOS（`sh.kettu.harmonyos`）面向 **HarmonyOS NEXT（API 23 / HarmonyOS 6.1.0+）** Stage 模型，分层结构严格对齐 [Kettu for iOS](https://github.com/KettuAI/ios) 与 [Kettu for Android](https://github.com/KettuAI/android)。

### `@kettu/kit` HAR —— 已验证的协议与加密核心

纯 ArkTS 兼容实现，零 Node.js / 浏览器全局依赖，CI 已全量通过 4 套 Kettu 共享协议测试向量：

- **端到端认证加密**：`Noise_IK_25519_AESGCM_SHA256` 与 `Noise_IKpsk1_25519_AESGCM_SHA256` 握手与传输加密（`noise-vectors.json`）
- **填充加密通道**：256 B – 65,519 B 长度分桶填充、大消息分片重组、控制消息高优队列与自动前向保密 rekey
- **配对与发现**：v1（局域网直连）、v2（中继）、v3（证书固定自建中继）配对码编解码 + 6 位单机/批量校验码（`pair-code-vectors.json`），以及账号发现配对状态机（Noise IK 通道上的 pair-commit / nonce / reveal）
- **中继与加密推送**：中继协议解析、Ed25519 挑战签名校验、可信域名验证（`relay-vectors.json`）、Ed25519 签名校验的区域节点列表与全路径端点评分、`relay.regions` / `relay.prefer` / `relay.own` 通道消息，以及端到端推送信封拆包（`push-vectors.json`）
- **账号客户端**：OAuth PKCE 登录、令牌刷新与轮换、中继令牌续期，以及 `/api/v1/me/clients` 设备列表与各中继区域 `/v1/hosts` 合并出的 connect / added / remoteOff / offline 排序行
- **鸿蒙系统适配层**：`@kit.CryptoArchitectureKit` 密码原语适配与 `@kit.NetworkKit` TCP / WebSocket 传输适配
- **常驻主机连接**支持并行认证拨号、退避重连、协议 v2 续传和请求重放、v3 心跳，以及前后台与网络切换。
- **会话状态与高亮**：「待你处理」排序 `InboxSort`、多语言代码高亮 `CodeHighlighter`

### `entry` HAP —— 原生 ArkUI 核心 MVP

- **视觉与多语言**：1:1 移植自 `KettuAI/ios` 的深浅色语义色彩令牌、7 档字号缩放、中英文即时切换
- **多端自适应**：四个纯图标标签（首页 / 资料库 / 定时任务 / 电脑）加「新建会话」按钮；平板与折叠屏 600 vp 起分栏，850 vp 起列表停靠，1100 vp 起可放第三栏
- **首页**把 Bot 和项目放在一个列表里，按电脑分组，带可看实时负载的电脑切换器、搜索、显示选项、长按菜单、左右滑操作和撤销
- **用量**从首页的圆环进入，支持按电脑查看套餐限额、Token 构成、用量趋势、分类明细和活动热力图。
- **账号与聊天**：浏览器登录、保存电脑配对、实时会话列表、新建会话、发送文本和流式回复。
- **账号设备与官方中继**：登录后账号下的电脑会出现在电脑管理页和引导页中，支持一键通过官方中继快速连接（发现配对，双方核对同一个 6 位码）。「连接」设置页移植自 iOS ConnectionView：官方中继开关、可选中继节点与实时测速、每台电脑当前的连接方式，以及中继能/不能看到什么的隐私说明。
- **会话体验**参照 iOS 对话流实现 Markdown、工具分组与输出图片预览、计划进度、运行状态、历史分页、审批和结构化问答。圆角输入框支持主机提供的模型与权限模式选项、停止、队列编辑与立即发送，并保存草稿和重连期间的待发送消息。
- **核心页面**：欢迎引导页（对齐 Kettu 安卓端）、扫码（`@kit.ScanKit`）与链接粘贴配对（含 6 位校验码）、跨电脑聚合「待你处理」收件箱、流式会话详情页（内联权限审批、结构化问答卡片、语法高亮 Diff）、桌面级输入托盘 Composer、电脑管理页、设置页

<a id="共建路线图"></a>

## 共建路线图与可认领模块

所有交互细节与线协议均可直接参考已开源的 [KettuAI/ios](https://github.com/KettuAI/ios) 与 [KettuAI/android](https://github.com/KettuAI/android)。

| 阶段 | 模块内容 | 状态 |
| :--- | :--- | :--- |
| **第一批 —— 核心基座与 MVP** | `@kettu/kit` 协议核心 + 4 套共享向量测试 + ArkUI 主题与核心页面 | 已完成（协议 CI 全绿） |
| **里程碑 1.5 —— DevEco 首次编译与实机联调** | 验证签名安装包及与 macOS、Linux、Windows 电脑端的实机配对 | **诚邀认领** |
| **第二批 —— 完整移动端工作台** | 完整 **Bots** 协调工作台、**Workflows** 流程图、项目 **Files** 浏览、**Git 变更**、VT100 **终端**与新建会话向导 | **诚邀认领** |
| **第三批 —— 鸿蒙生态深度集成** | **ArkWeb** 沙箱 Artifacts、**定时任务（Routines）**、**华为 Push Kit** 端到端推送、**服务卡片（FormExtensionAbility）**与系统分享 | **诚邀认领** |

## 隐私与端到端加密

- **本地优先、零遥测**：你的会话、代码、文件与 Agent 凭据始终保存在你自己的电脑上。
- **全程端到端加密**：所有远程通信均采用 Noise_IK / IKpsk1 认证加密，中继服务器仅转发密文、无法解密任何内容。
- **局域网免账号直连**：支持 Wi-Fi / Tailscale 免账号直连、官方中继，或接入你自己的开源自建中继 [`KettuAI/relay`](https://github.com/KettuAI/relay)。

## 快速开始

### 1. 运行 `@kettu/kit` 核心测试（仅需 Node.js 22+，无需安装 DevEco Studio）

```sh
npm test --prefix kettu_kit
```

### 2. 编译运行鸿蒙 HAP（需 DevEco Studio 6.1.0+ / API 23+）

直接使用 **DevEco Studio 6.1.0+** 打开本仓库根目录，或使用 HarmonyOS 命令行工具构建：

```sh
ohpm install --all
hvigorw assembleHap --mode module -p module=entry@default -p product=default
```

更多说明见 [开发指南（docs/development.md）](./docs/development.md)、[iOS 对照架构文档（docs/architecture.md）](./docs/architecture.md) 以及 [社区贡献指南（CONTRIBUTING.zh-CN.md）](./CONTRIBUTING.zh-CN.md)。

## 开源生态

| 仓库                                                                | 说明                                                                     |
| :------------------------------------------------------------------ | :----------------------------------------------------------------------- |
| [**KettuAI/Kettu**](https://github.com/KettuAI/Kettu)               | 桌面工作台（macOS、Windows、Linux）、服务端无头 Daemon 与 Web 客户端     |
| [**KettuAI/ios**](https://github.com/KettuAI/ios)                   | 原生 SwiftUI iPhone & iPad 应用（iOS 18+）                               |
| [**KettuAI/android**](https://github.com/KettuAI/android)           | 原生 Kotlin & Jetpack Compose Android 应用（Android 8.0+）               |
| [**KettuAI/harmonyos**](https://github.com/KettuAI/harmonyos)       | 社区共建纯血鸿蒙原生 ArkTS & ArkUI 应用（HarmonyOS NEXT）—— _本仓库_     |
| [**KettuAI/relay**](https://github.com/KettuAI/relay)               | 轻量级 Go 自建中继服务（`kettu-relay`），用于端到端加密远程连接          |
| [**KettuAI/plugins**](https://github.com/KettuAI/plugins)           | 发布于 Kettu Marketplace（`@kettu-labs`）的官方沙箱插件源码              |
| [**KettuAI/workflows**](https://github.com/KettuAI/workflows)       | 发布于 Kettu Marketplace 的官方多 Agent 工作流模板                       |
| [**KettuAI/themes**](https://github.com/KettuAI/themes)             | 官方与社区配色主题库                                                     |

## 社区与参与贡献

- **贡献指南**：请阅读 [CONTRIBUTING.zh-CN.md](./CONTRIBUTING.zh-CN.md)（[English](./CONTRIBUTING.md)）了解如何认领 Issue、提交 PR 或申请成为仓库维护者。
- **问题与建议**：欢迎用任意语言提交 [Issue](https://github.com/KettuAI/harmonyos/issues/new/choose)。
- **用户交流群**：加入 [Discord（`kettu.sh/discord`）](https://kettu.sh/discord)、[Telegram 群（`@KettuAI`）](https://t.me/KettuAI)，或访问 [kettu.sh/zh-CN/community](https://www.kettu.sh/zh-CN/community/) 获取最新微信交流群二维码。
- **安全漏洞**：请按 [SECURITY.md](./SECURITY.md) 私密上报。

## 许可证

采用 [AGPL-3.0](./LICENSE) 开源许可（含 [LICENSE-EXCEPTION](./LICENSE-EXCEPTION) 中的华为应用市场 AppGallery 分发与 HarmonyOS 平台 SDK 附加许可）。
