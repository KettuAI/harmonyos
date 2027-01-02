// "You" settings screen ported from Kettu for Android YouScreen: sign-in prompt, GitHub star card,
// Computers, This device, Connection and About & Support groups, plus the Appearance, Language and
// About sub pages. Rows that lead to features the HarmonyOS app does not have yet show a toast.

import { common } from '@kit.AbilityKit';
import { display, PathShape } from '@kit.ArkUI';
import { deviceInfo, pasteboard } from '@kit.BasicServicesKit';
import type {
  HostSummary,
  InstalledTheme,
  MarketplaceCategory,
  MarketplaceSpace,
} from '@kettu/kit';
import {
  emptyHarmonyUpdateSnapshot,
  extractReleaseSummary,
  HARMONY_GITHUB_RELEASES_URL,
  KETTU_THEME_BUILTIN_ID,
  parseMarkdown,
} from '@kettu/kit';
import type { HarmonyUpdateSnapshot } from '@kettu/kit';
import type { AppStore, LanguagePreference, ThemePreference } from '../state/AppStore';
import { APP_UPDATE_STATE_KEY, appUpdateStore } from '../state/AppUpdateStore';
import { resolveEffectiveDeviceName } from '../state/DeviceNameModel';
import { ACCOUNT_STATE_KEY, accountMessage, accountSession, confirmAccountSignOut, openAccountDevices,
  refreshAccount, signInAccount } from '../state/AccountState';
import {
  APPEARANCE_KEY_READING_FONT,
  loadStoredStringPref,
  writeAppearancePref,
} from '../state/AppearancePrefs';
import { getAppVersionCode, getAppVersionName } from '../state/AppVersion';
import {
  accountDisplayName, accountHasDistinctName, AccountLimitSummary, AccountViewState,
  computeAccountLimits, initialAccountState,
} from '@kettu/kit';
import { AccountAvatar, AccountLimitBar } from '../components/AccountParts';
import { HostIcon } from '../components/HostIcon';
import { AccountPage } from './AccountPage';
import { HostNotificationsSettingsPage } from './HostNotificationsSettingsPage';
import { HostReportPage } from './HostReportPage';
import { ThemeLibraryPage } from './ThemeLibraryPage';
import { artifactCacheRoot, deviceCache, folderSize, linkIconCacheRoot, removeFolder } from '../state/DeviceCacheStore';
import { formatBytes } from '../state/DeviceCache';
import { SettingsScroll } from '../state/SettingsScroll';
import { settingsBack, settingsForward } from '../state/SettingsTrail';
import { relayRegions, RELAY_REGION_STATE_KEY, RelayRegionSnapshot, emptyRelaySnapshot } from '../state/RelayRegionStore';
import { SECURITY_LOCK_STATE_KEY, SecurityLockSnapshot, emptySecuritySnapshot } from '../state/SecurityLockStore';
import {
  THEME_BROKEN_NAME_KEY,
  THEME_PINNED_MODE_KEY,
  THEME_REVISION_KEY,
  THEME_SELECTED_ID_KEY,
  THEME_SELECTED_NAME_KEY,
  themeStore,
} from '../state/ThemeStore';
import { ConnectionSettings } from './ConnectionSettings';
import { SecuritySettings } from './SecuritySettings';
import { BOTTOM_INSET_KEY, SYSTEM_FONT_SCALE_KEY } from '../entryability/EntryAbility';
import type { ThemePalette } from '../theme/Palette';
import {
  kettuThemePreview,
  resolveInstalledThemePreview,
  resolvePalette,
  resolveProtectedPalette,
} from '../theme/Palette';
import {
  APP_ICON_CATALOG,
  APP_ICON_GROUPS,
  AppIconGroup,
  AppIconOption,
  canChangeAppIcon,
  changeAppIcon,
  currentAppIcon,
} from '../state/AppIcon';
import { marketplaceStrings } from '../theme/MarketplaceStrings';
import {
  HELP_FAQ_ITEMS,
  HelpFaqItem,
  providersThemesStrings,
} from '../theme/ProvidersThemesStrings';
import { PageTitleBar } from '../components/PageTitleBar';
import { ThemeBrokenRecoveryBanner, ThemeSwatchPreview } from '../components/MarketplaceThemesView';
import type { KettuStrings } from '../theme/Strings';
import { textSizeStepName } from '../theme/Strings';
import {
  KettuType,
  MONO_FONT_FAMILY,
  normalizeReadingFontChoice,
  ReadingFontChoice,
  readingFontFamily,
  scaledFont,
  setActiveReadingFont,
  systemScaleStepIndex,
  TEXT_SCALE_STEPS,
} from '../theme/Typography';
import { KettuButton } from '../components/KettuControls';
import { KettuIcon } from '../components/KettuIcon';
import { MarkdownText } from '../components/MarkdownText';
import { TurnDots } from '../components/TurnDots';
import { showAppToast } from '../components/ToastOverlay';
import type { PlanLimitDisplayMode } from '../state/UsageLimitsModel';
import { Scrim } from '../components/Scrim';

export type YouSubPage =
  'none' | 'account' | 'appearance' | 'language' | 'about' | 'storage' | 'help' | 'connection' | 'security' | 'input' | 'whatsNew'
  | 'notifications' | 'hostNotifications' | 'themeLibrary' | 'appIcon' | 'report';

const READING_FONT_CHOICES: ReadingFontChoice[] = ['system', 'serif', 'mono'];

interface ReleaseNoteEntry {
  version: string;
  date: string;
  itemsEn: string[];
  itemsZh: string[];
}

const HARMONY_RELEASES: ReleaseNoteEntry[] = [
  {
    version: '0.1.34',
    date: '2027-01',
    itemsEn: [
      'Draw web pictures directly inside replies through the connected computer, with address safety checks, an "Always show" device switch in Settings, and site-icon subdomain scrubbing (#596, #597).',
    ],
    itemsZh: [
      '支持通过已连接电脑在回复中直接加载并展示网页图片，附地址安全校验、设置中的仅限本机「始终显示」开关与站点图标子域名脱敏（#596、#597）。',
    ],
  },
  {
    version: '0.1.33',
    date: '2026-12',
    itemsEn: [
      'Show running workflows as collapsible cards inside their conversation with inline answers, step skipping, and "Good as it is" early finish (#250, #531, #568, #579).',
      'Move Bot upload and theme import file reads off the UI thread (#430).',
      'Keep literal choice card options intact without splitting at colons (#566, #567).',
    ],
    itemsZh: [
      '在发起对话中以可折叠卡片展示工作流进度，支持卡片内直接回复提问、跳过步骤及「到这里就好」提前结束（#250、#531、#568、#579）。',
      '将 Bot 上传与主题导入的文件读取移出 UI 主线程，减少界面卡顿（#430）。',
      '保留选择卡片的字面选项文案，不再按冒号错误拆分（#566、#567）。',
    ],
  },
  {
    version: '0.1.32',
    date: '2026-12',
    itemsEn: [
      'Workflows can be stopped from step sessions and originating conversations, with live row updates and stopped states shown on cancelled steps (#512).',
      'Context meters and detail sheets use the effective auto-compact window size (#510).',
    ],
    itemsZh: [
      '支持在步骤会话与发起对话中停止工作流，原位刷新工作流状态并在已取消步骤上显示已停止标记（#512）。',
      '上下文用量条与详情弹窗改用有效的自动压缩窗口大小（#510）。',
    ],
  },
  {
    version: '0.1.31',
    date: '2026-12',
    itemsEn: [
      'Legacy persisted background-ended notices are hidden from conversation threads instead of rendering as notice boxes (#480).',
    ],
    itemsZh: [
      '历史对话中旧版后台结束通知行不再渲染为通知卡片（#480）。',
    ],
  },
  {
    version: '0.1.30',
    date: '2026-12',
    itemsEn: [
      'Bot deliveries being triaged by a Bot chat stay in progress instead of entering Waiting for you, and the redundant Push & PR action is hidden once a pull request is open (#420).',
    ],
    itemsZh: [
      '正在由 Bot 对话自动分诊的交付不再误标为等待处理，且已有 PR 时隐藏重复的推送并提 PR 按钮（#420）。',
    ],
  },
  {
    version: '0.1.29',
    date: '2026-12',
    itemsEn: [
      'Automatic context compaction settings separate idle and threshold compaction with timeline triggers (#417).',
      'Reply cards render as clean tables and ui gallery cards load images natively into the media viewer (#413, #416).',
      'Bot avatars are cached on disk so they appear on the first frame even offline (#414).',
    ],
    itemsZh: [
      '自动压缩设置拆分为空闲压缩与阈值压缩，并在对话时间线中展示触发记录（#417）。',
      '回复卡片渲染为整洁表格，ui gallery 图片卡片原生加载并支持在媒体查看器中浏览（#413、#416）。',
      'Bot 头像持久化到本地缓存，冷启动及离线时首帧即可正常显示（#414）。',
    ],
  },
  {
    version: '0.1.28',
    date: '2026-12',
    itemsEn: [
      'Model menus hide public context lengths that Codex overrides with its own window size (#410).',
      'Relay region preferences wait for a refreshed list instead of sending a stale serial, allow 64 KiB region payloads, and harness uninstall clears registered agents while reporting failures (#396).',
    ],
    itemsZh: [
      '模型菜单对 Codex 自行决定上下文长度的模型不再显示不生效的公共长度（#410）。',
      '中继区域偏好会等待刷新后的新列表而不再发送过期序号、支持最大 64 KiB 区域载荷，卸载智能体引擎时同步清理已注册智能体并提示失败原因（#396）。',
    ],
  },
  {
    version: '0.1.27',
    date: '2026-12',
    itemsEn: [
      'Sub-agents show their agent mark, model, reasoning effort, and running count badges across Home, projects, thread cards, bars, read-only info sheets, Sub-sessions, and Board (#360).',
      'LaTeX formulas render through a shared off-screen host without freezing multi-equation views, scale with system text size, sync on live theme switches, and preserve user-bubble widths (#378, #379, thanks @CZR-TS).',
      'Requests pause newly shown or expanded answer buttons, keep requests open with localized errors when answers fail, and deduplicate forwarded Bot and workflow Needs you items (#361, #389, #391, thanks @qq01-hub).',
      'Bot settings and pause banners update live, offline controls stay disabled, action errors roll back switches with clear wording, and seen or previous-day failures clear from Bot rows (#364, #366, #368, #372, #390, thanks @qybgh).',
      'Running panel terminals confirm before closing and keep recent lines on keyboard resize, and focused inline question inputs stay visible above the keyboard (#359, #368, #376).',
      'Wide Settings splits stay in Settings when opening a computer, title bars keep clear of the back button, and same-account discovery pairing decompresses large welcome payloads (#374, thanks @nianlee-official).',
      'Turn notices follow host attention events, slides scale proportionally, file saves and routine prompts preserve edits, timed-out relays cool down, and No project workflow tasks appear on Home (#370, #371, #377, #386, #390, #392, #394, #395, thanks @qq01-hub).',
    ],
    itemsZh: [
      '子智能体展示智能体图标、模型、思考强度与运行计数角标，覆盖首页、项目行、对话卡片、底栏、只读信息页、子会话与看板（#360）。',
      'LaTeX 公式改用共享离屏渲染避免多公式卡死，随系统字号与实时深浅色同步缩放变色，并保持用户气泡公式宽度（#378、#379，感谢 @CZR-TS）。',
      '待确认请求在新出现或展开完整命令时会短暂停顿防误点，作答失败时保留请求并给出本地化提示，并去除转发的 Bot 与工作流重复待办（#361、#389、#391，感谢 @qq01-hub）。',
      'Bot 设置与暂停状态实时更新、离线时禁用写入控件、操作失败时回滚开关并提示原因，已查看或跨日的失败标记自动清除（#364、#366、#368、#372、#390，感谢 @qybgh）。',
      '关闭运行中的面板终端前先确认且呼出键盘时保留最新输出行，对话内提问输入框在键盘弹起时保持可见（#359、#368、#376）。',
      '宽屏设置点进电脑不再退回首页，标题栏返回按钮不再与电脑名重叠，并支持解压超过 1 KiB 的同账号发现配对欢迎消息（#374，感谢 @nianlee-official）。',
      '轮次通知遵循电脑端 attention 事件，演示文稿按比例缩放，文件保存与定时任务保留更新，超时中继自动冷却轮换，首页正确归类无项目工作流任务（#370、#371、#377、#386、#390、#392、#394、#395，感谢 @qq01-hub）。',
    ],
  },
  {
    version: '0.1.26',
    date: '2026-12',
    itemsEn: [
      'Home adds a cross-computer Pinned section with three pin places: in project, on this computer, and globally (#336).',
      'Choose from 19 home-screen app icons, including four Curled Fox designs by @yepyeel on HarmonyOS 7 and later (#331).',
      'Open the terminals of a Bot chat on the phone, and fix menus not opening in Bot settings (#313, #354).',
      'Model names and sources follow one shared rule across pickers and sessions, and Account no longer shows a plan name (#346, #353).',
      'Requests wait briefly before accepting taps, show only the active request, and clear stale notifications after a restart (#275, #301, #310, #312).',
      'Session timers, countdowns, and reply auto-follow stay accurate across clock differences, and new terminals draw their first output once (#286, #299, #321, #322).',
      'Usage checks each limit pool independently, Swarm panels follow the active session, and computer settings, SSH, remote access, and cloud sync match the host protocol (#268, #270, #271, #272, #273, #283, #325).',
    ],
    itemsZh: [
      '首页新增跨电脑「置顶」区块，支持固定到项目内、固定到此电脑和全局固定（#336）。',
      '支持更换 19 款主屏应用图标，包含 @yepyeel 设计的四款卷尾狐图标（需 HarmonyOS 7 及以上）（#331）。',
      '支持在手机上打开 Bot 对话的终端，并修复 Bot 设置页菜单点不开的问题（#313、#354）。',
      '各处模型名称与来源统一按同一规则显示，账号页不再显示方案名称（#346、#353）。',
      '待确认请求刚出现时会短暂停顿以防误触，仅显示当前等待的请求，并在重启后清理失效通知（#275、#301、#310、#312）。',
      '手机与电脑时钟不同时运行时间与倒计时依然准确，发送消息后保持跟随回复，新终端不再重复绘制首屏输出（#286、#299、#321、#322）。',
      '用量按独立配额池判断，Swarm 面板跟随当前会话，电脑设置、SSH、远程访问与云同步对齐宿主机协议（#268、#270、#271、#272、#273、#283、#325）。',
    ],
  },
  {
    version: '0.1.25',
    date: '2026-12',
    itemsEn: [
      'With the app lock on, what you tap in a notification or a link goes on only after you unlock. If you cancel, nothing is sent (#330).',
      'In a session, when the computer doesn’t answer, your message stays with a note that it may have arrived, and sending it again doesn’t run it twice (#198).',
      'A pairing that can’t be read no longer hides your other computers. The app says so, and you choose whether to remove it (#316).',
      'An MCP server changed in another app’s own file keeps that version unless you choose Kettu’s (#195).',
    ],
    itemsZh: [
      '开启应用锁后，点通知或链接要做的事，会先等你解锁再继续；取消解锁，就什么都不会发出（#330）。',
      '在会话里发消息，电脑没有回应时，内容会留着，并说明可能已经送到；再发一次也不会重复执行（#198）。',
      '有一条配对读不出来时，其他电脑照常显示；应用会说明，由你决定要不要移除（#316）。',
      'MCP 服务器在别的应用自己的文件里改过时，默认保留那边的版本，除非你选 Kettu 的（#195）。',
    ],
  },
  {
    version: '0.1.24',
    date: '2026-12',
    itemsEn: [
      'Allow, Deny and a reply from a notification act only on the request the notification was made for. When it no longer waits, the session opens and what you typed is kept (#317).',
      'A page that starts with many comments no longer freezes the app (#302).',
    ],
    itemsZh: [
      '在通知里允许、拒绝或回复，只会作用于这条通知对应的请求；它不再等待时会打开会话，并保留你打的字（#317）。',
      '打开开头注释很多的页面时，应用不再卡死（#302）。',
    ],
  },
  {
    version: '0.1.23',
    date: '2026-12',
    itemsEn: [
      'What you allow is always the request on the screen, and it shows the command itself, not the agent’s description of it. When not all of it can be shown, open the request to read it first (#259, #233, #288).',
      'A turn with work still running in the background is no longer called finished, and one that ends with nothing says so and offers Retry (#210, #220).',
      'Changes made on the computer, such as names, avatars and tasks, show on the phone at once (#214, #239, #240).',
    ],
    itemsZh: [
      '点「允许」放行的一定是屏幕上的那条请求，而且显示的是命令本身，不是智能体写的说明；显示不全时，要先打开看完整内容（#259、#233、#288）。',
      '后台还有任务在跑时，不再提示已完成；一轮结束却没有任何内容时会说明，并可以重试（#210、#220）。',
      '在电脑上改的名字、头像和任务，手机上马上就能看到（#214、#239、#240）。',
    ],
  },
  {
    version: '0.1.22',
    date: '2026-12',
    itemsEn: [
      'Choose on a provider’s page which agents use it, one by one or all at once. Changes on the Model providers page are saved again (#201).',
      'A session or Bot request named in a reply shows its title and status, and opens with a tap (#186).',
      'The review card stays on its step when another step is answered elsewhere (#185).',
    ],
    itemsZh: [
      '在供应商页面选择哪些智能体使用它，可以逐个开关，也可以一次全开或全关；「模型供应商」页的修改又能保存了（#201）。',
      '回复里提到的会话或 Bot 请求会显示标题和状态，点一下就能打开（#186）。',
      '在别处处理了其他步骤后，审阅卡片仍停在当前步骤（#185）。',
    ],
  },
  {
    version: '0.1.21',
    date: '2026-12',
    itemsEn: [
      'Integrated the agentInbox protocol and rebuilt Overview into a three-view workbench (Needs review, Panorama, and Resolved) with blocking-only badge semantics (#160, #178).',
      'Upgraded Themes with all 121 official value tokens, Format 2 declarative theme options with per-theme offline persistence, expanded palette and 5-scenario notification sound coverage, localized plugin settings, and Check for updates across all installed item detail pages (#175).',
    ],
    itemsZh: [
      '接入 agentInbox 协议并将「总览」重构为「待评审 / 全景 / 已处理」三视角工作台，统一仅统计阻塞项的角标语义（#160、#178）。',
      '升级主题系统：对齐全部 121 项官方值令牌、支持 Format 2 声明式主题选项与离线持久化、补全调色板与五场景提示音路由、支持插件设置多语言，并为全部已安装详情页新增「检查更新」（#175）。',
    ],
  },
  {
    version: '0.1.20',
    date: '2026-12',
    itemsEn: [
      'Fixed rendering of inline and display LaTeX formulas, escaped pipes in Markdown tables, and scrolling in tall diagrams (#152).',
      'You can now choose a model offered by the host before sending the first message in a new Codex session (#150).',
      'Aligned the composer with messages in split view and rounded the New Session button. Reasoning effort and device names now use the available width. Chinese labels for Routines are consistent across the app (#150).',
    ],
    itemsZh: [
      '修复行内和独立成行的 LaTeX 公式显示问题，修正 Markdown 表格中的转义竖线，并支持滚动查看长图表（#152）。',
      '新建 Codex 会话时，可在发送首条消息前选择主机提供的模型（#150）。',
      '双栏模式下输入框与消息对齐，「新建会话」按钮改用圆角。思考强度和设备名称有足够空间时会完整显示，「定时任务」译名已统一（#150）。',
    ],
  },
  {
    version: '0.1.19',
    date: '2026-12',
    itemsEn: [
      'Added pluggable memoryBackend provider switching, per-layer routing, uninstall guard, and Bot source indicator (#161).',
    ],
    itemsZh: [
      '新增可插拔 Memory 后端切换、分层路由、卸载保护及 Bot 来源标识（#161）。',
    ],
  },
  {
    version: '0.1.18',
    date: '2026-12',
    itemsEn: [
      'Added three-tier relay combinations (Official Relay, Community Pool, and multiple Self-Hosted relays) with priority failover, Pairing v5, and AssetStoreKit isolated credentials (#155).',
      'Synced AgentProvidersConfig, added the bound Model API picker, and respected per-agent officialDisabled to hide official models (#153).',
      'Added online HarmonyOS release update checks, persisted reactive device name edits (#156), and watched host device lists only while shown (#140).',
    ],
    itemsZh: [
      '新增三层中继自由组合（官方中继、社区赞助池与多个自建中继）、优先级故障转移、Pairing v5 与基于 AssetStoreKit 的多自建凭据隔离存储（#155）。',
      '同步 AgentProvidersConfig、新增已绑定模型 API 选择器，并支持按智能体 officialDisabled 隐藏官方模型（#153）。',
      '支持在线检查 HarmonyOS 新版本、修复设备名称持久化（#156），并改为仅在展示设备列表时监听宿主设备状态（#140）。',
    ],
  },
  {
    version: '0.1.17',
    date: '2026-12',
    itemsEn: [
      'Redesigned Swarm panel with unified member lanes over a shared message board (#147).',
      'Added ArkTS (.ets) language detection and decorator syntax highlighting (#145).',
      'Added Kettu theme package support (#135), replaced unsupported mobile content placeholders (#138), and unified tablet & foldable layouts into a single sidebar (#142).',
    ],
    itemsZh: [
      '重做 Swarm 面板，提供成员泳道与共享消息板统一视图（#147）。',
      '新增 ArkTS（.ets）文件识别与装饰器语法高亮支持（#145）。',
      '支持加载 Kettu 主题包（#135）、消除移动端未支持内容占位（#138），并统一平板与折叠屏单侧边栏布局（#142）。',
    ],
  },
  {
    version: '0.1.16',
    date: '2026-12',
    itemsEn: [
      'Support unlimited device quota (maxDevices = null) in account plan display and device limit checks.',
      'Resolve inherited boolean defaultValue accurately on SessionConfig options.',
    ],
    itemsZh: [
      '账号套餐展示与设备数上限检查支持不限设备配额（maxDevices = null）。',
      '修复 SessionConfig 布尔配置项未正确继承 defaultValue 默认值的问题。',
    ],
  },
  {
    version: '0.1.15',
    date: '2026-12',
    itemsEn: [
      'Aligned Home, block-based New Session, Visual Decision comparison, 13-tile Session Workbench, Swarm, monospace File Editor, Bots A·V profile & single-page settings, and 6-range Usage dashboard with Desktop, iOS, and Android.',
      'Fixed the floating bottom navigation dock height and RequestBar scroll clearance (#121), added system notification setup and workspace controls (#64), and shipped dynamic Themes, Model Providers, Managed SSH, and Cloud Sync management.',
      'Added adaptive wide/foldable split layout with localized navigation rail, slide-over sidebar drawer, and floating Workbench card.',
    ],
    itemsZh: [
      '全面对齐桌面端、iOS 与 Android 完整高保真体验：首页与分块式新建会话、可视化方案对比、13 磁贴工作台、Swarm、等宽文件编辑器、Bot 资料与单页 8 分区设置及 6 档单行用量仪表盘。',
      '修复悬浮底栏高度与 RequestBar 遮挡（#121），补齐系统通知引导与工作区管理（#64），新增动态主题库、模型供应商、托管 SSH 与云同步管理。',
      '新增折叠屏/平板自适应分栏布局，支持中文导航轨、侧滑会话抽屉、零双首页空态与悬浮工作台卡片。',
    ],
  },
  {
    version: '0.1.14',
    date: '2026-12',
    itemsEn: [
      'Remote connections pick steadier relay paths, back off from failing regions for a while, and keep busy requests alive longer.',
    ],
    itemsZh: [
      '远程连接会选更稳定的中继线路，连续出错的区域会暂时避开，请求进行中保活时间更长。',
    ],
  },
  {
    version: '0.1.13',
    date: '2026-12',
    itemsEn: [
      'Added remote file downloads, host file browser, port tunnels, and Cloud & Sync settings.',
      'Brought Bot v3 navigation, webhook auth modes, MCP tool grants, and Bot work approvals to parity with Desktop.',
      'Added Marketplace per-server terminal switch, host browser OAuth sign-in, smoother space switching, and hardened socket/WebSocket close handling.',
    ],
    itemsZh: [
      '新增远端文件下载、宿主机文件浏览、端口隧道与云同步设置。',
      'Bot v3 全面对齐桌面端，支持新版导航、Webhook 多种认证方式、MCP 工具授权与 Bot 工作审批。',
      '市场新增按服务终端开关、宿主机浏览器 OAuth 登录并优化空间切换动效，同时加固了 Socket 与 WebSocket 断连处理。',
    ],
  },
  {
    version: '0.1.12',
    date: '2026-12',
    itemsEn: [
      'Open the sub-session list from a session and start a child on the same computer, project and branch by sending its first message.',
      'Subagent icons now match the desktop app. Fixed a home screen crash when the last pending request disappears.',
      'Page backgrounds now extend behind the bottom navigation bar.',
    ],
    itemsZh: [
      '从会话中打开子会话列表，发送第一条消息即可在同一台电脑、同一项目和分支上创建子会话。',
      '子智能体图标已与桌面端对齐，修复了最后一条待处理请求消失时首页崩溃的问题。',
      '页面背景现在延伸至底部导航栏下方。',
    ],
  },
  {
    version: '0.1.11',
    date: '2026-12',
    itemsEn: [
      'Replicated the iOS You account card and dedicated Account detail view with profile info, plan badge, credit/relay usage, and account management.',
      'Fixed Liquid Glass floating bar and capsule sizing across ProjectPage, TabTopBar, and detail views so overlays no longer block headers or push actions off-screen.',
      'Stabilized HostsView live load updates and overflow menu interactions, separated host selection from settings gear in ComputerPicker, and improved solid button text contrast across 31 views.',
    ],
    itemsZh: [
      '复刻 iOS 版「你」账号卡片与独立账号详情页，完整呈现个人资料、套餐徽章、额度/中继用量与账号管理入口。',
      '修复项目页、顶部导航栏与详情页的液态玻璃浮层与胶囊尺寸异常，避免遮挡标题或挤出操作按钮。',
      '优化电脑列表实时负载刷新与更多菜单交互，拆分电脑选择器中的选中行与设置齿轮点击区，并统一提升 31 个页面的实心按钮文字对比度。',
    ],
  },
  {
    version: '0.1.10',
    date: '2026-12',
    itemsEn: [
      'Rebuilt Marketplace with Discover & Installed spaces, unified item pages, OAuth/bundle/plugin install flows, Your Page, and a 3-step Publish wizard.',
      'Added Overview Inbox to answer permissions, questions, and plans in place with batch actions, "It just said" context, and destructive approval styling.',
      'Aligned inter-session and Kettu input cards to the right edge and added Show Bots toggle, Agent detail shortcuts, and account-free self-hosted relay discovery.',
      'Fixed cross-region bare-IP official relay metadata, relay region sheet scrolling, and large attachment UTF-8 decoding.',
    ],
    itemsZh: [
      '全面重设计市场：全新「发现」与「已安装」双空间、统一详情页、OAuth/Bundle/插件安装流、创作者主页与三步发布向导。',
      '新增总览收件箱，支持就地处理授权、提问与计划、批量审批、「它刚才说」上下文及破坏性授权样式。',
      '跨会话与 Kettu 输入卡片统一靠右对齐，新增显示 Bots 开关、用量页直达智能体详情与免账号自建中继发现。',
      '修复跨区官方裸 IP 中继元数据识别、中继区域弹层滚动与大附件 UTF-8 解码问题。',
    ],
  },
  {
    version: '0.1.9',
    date: '2026-12',
    itemsEn: [
      'Unified Usage Token composition five-color palette across Desktop, iOS, Android, and HarmonyOS.',
      'Tap to copy account email in Agent detail with inline checkmark feedback and toast.',
    ],
    itemsZh: [
      '用量页 Token 构成统一为四端一致的五色配色方案（浅色与深色主题同步适配）。',
      '智能体详情页支持点击账号邮箱一键复制，提供图标勾号切换、轻触反馈与提示。',
    ],
  },
  {
    version: '0.1.8',
    date: '2026-12',
    itemsEn: [
      'Full Bots v2 hub with 12 animated origami avatars, unlimited default limits, and Managed SSH cards.',
      'Marketplace v2 three-space hub, Host Admin Suite, Git & Files write actions, VT100 Terminal, and Artifacts runtime.',
      'Host-grouped Home projects, drag reorder, and dual-mode Project list / Expandable tree switching.',
      'Offline KaTeX inline math, GitHub Alerts, bare inline SVG rendering, unified app version, and sign-out fixes.',
    ],
    itemsZh: [
      'Bots v2 全量体验：12 款折纸动态头像、默认无限制限额、托管 SSH 卡片与完整管理。',
      '市场 v2 三空间、宿主机管理套件、Git 与文件写操作、VT100 终端与产物运行时。',
      '首页按电脑分组项目、自定义拖拽排序，支持项目列表与展开树双模式切换。',
      '离屏 KaTeX 行内公式、GitHub Alerts 与裸 SVG 渲染，并修复应用版本号展示与退出登录确认。',
    ],
  },
  {
    version: '0.1.7',
    date: '2026-12',
    itemsEn: [
      'Inline next-message suggestion with quick accept pill and host toggle.',
      'Floating Liquid Glass plan capsule, waiting-elsewhere back badge, and deferred turn ChangesCard.',
      'Edit from here, Put back, agent takeover handover, and desktop-aligned message queue.',
      'Device-local input settings, Used / Left plan-limit display, and 3×3 TurnDots everywhere.',
    ],
    itemsZh: [
      '空输入框支持下一条消息建议快捷采纳胶囊，并可在电脑详情中开关。',
      '顶部悬浮液态玻璃计划胶囊、返回键等待角标与每轮改动摘要卡片。',
      '支持从任意消息重编回退、放回原处、智能体接手与桌面同款排队栈。',
      '新增本机输入设置、套餐额度已用/剩余切换，并全面升级为 3×3 九点阵动效。',
    ],
  },
  {
    version: '0.1.6',
    date: '2026-12',
    itemsEn: [
      'Kettu Bots multi-chat hub, channel pairing, and workspace browser.',
      'Dual-relay route preference and same-account host discovery approval.',
    ],
    itemsZh: [
      '支持 Kettu Bots 多对话总览、外部消息渠道配对与工作区文件查看。',
      '支持官方/自建双中继偏好设置与同账号设备连接审批。',
    ],
  },
  {
    version: '0.1.5',
    date: '2026-11',
    itemsEn: [
      'Session side chat, worktree inspection and removal, and model request inspector.',
      'Usage dashboard with plan-limit rings and per-agent breakdowns.',
    ],
    itemsZh: [
      '新增会话侧聊、工作树检查与清理、模型请求详情查看。',
      '新增用量看板、套餐额度环与各智能体统计。',
    ],
  },
];

const KETTU_GITHUB_URL: string = 'https://github.com/KettuAI/Kettu';
const KETTU_GITHUB_ISSUES_URL: string = 'https://github.com/KettuAI/Kettu/issues';
const KETTU_GITHUB_RELEASES_URL: string = HARMONY_GITHUB_RELEASES_URL;
const KETTU_WEBSITE_URL: string = 'https://www.kettu.sh';
const KETTU_DOCS_URL: string = 'https://www.kettu.sh/docs/';
const KETTU_PRIVACY_URL: string = 'https://www.kettu.sh/privacy/';

interface LicenseEntry {
  name: string;
  license: string;
}

type StoragePart = 'sessions' | 'artifacts' | 'icons';

interface StorageSizes {
  sessions: number;
  artifacts: number;
  icons: number;
}

// Kettu for iOS Palette.series: a breakdown's parts, the same in both modes.
interface StorageColors {
  sessions: string;
  artifacts: string;
  icons: string;
}

const STORAGE_COLORS: StorageColors = {
  sessions: '#2F6BFF',
  artifacts: '#14B8A6',
  icons: '#F59E0B',
};

@Component
export struct SettingsPage {
  @StorageLink(ACCOUNT_STATE_KEY) account: AccountViewState = initialAccountState();
  @StorageLink(SYSTEM_FONT_SCALE_KEY) @Watch('placeSlider') systemFontScale: number = 1;
  @StorageLink(RELAY_REGION_STATE_KEY) relaySnapshot: RelayRegionSnapshot = emptyRelaySnapshot();
  @StorageLink(SECURITY_LOCK_STATE_KEY) security: SecurityLockSnapshot = emptySecuritySnapshot();
  @StorageLink(APP_UPDATE_STATE_KEY) appUpdate: HarmonyUpdateSnapshot = emptyHarmonyUpdateSnapshot(getAppVersionName());
  @StorageLink(THEME_REVISION_KEY) themeRev: number = 0;
  @StorageLink(THEME_SELECTED_ID_KEY) selectedThemeId: string = KETTU_THEME_BUILTIN_ID;
  @StorageLink(THEME_SELECTED_NAME_KEY) selectedThemeName: string = 'Kettu';
  @StorageLink(THEME_PINNED_MODE_KEY) themePinnedMode: string = '';
  @StorageLink(THEME_BROKEN_NAME_KEY) themeBrokenName: string = '';
  @StorageProp(BOTTOM_INSET_KEY) bottomInset: number = 0;
  @ObjectLink store: AppStore;
  @Prop palette: ThemePalette;
  @Prop isDark: boolean = false;
  @Prop strings: KettuStrings;
  onBack: () => void = () => {};
  onSelectSubPage?: () => void;
  onOpenHosts: () => void = () => {};
  onOpenHost: (hostId: string) => void = () => {};
  onAddComputer: () => void = () => {};
  onOpenBots?: () => void;
  onOpenWorkflows?: () => void;
  onOpenMarketplace?: (space: MarketplaceSpace, category: MarketplaceCategory) => void;
  @Link @Watch('onSubPageChanged') subPage: YouSubPage;
  // The pages under the one that shows; back walks up it.
  @Link trail: YouSubPage[];
  // The computer whose notifications page shows.
  @Link notifHostId: string;
  scroll: SettingsScroll<YouSubPage> = new SettingsScroll<YouSubPage>();
  @Prop splitRole: 'full' | 'sidebar' | 'detail' = 'full';
  @State editingDeviceName: boolean = false;
  @State deviceNameDraft: string = '';
  @State showingLicenses: boolean = false;
  // Mirrors the iOS "已 Star" state after the user taps the star row.
  @State starred: boolean = false;
  @State storageSizes: StorageSizes = { sessions: -1, artifacts: -1, icons: -1 };
  @State storageClearing: string = '';
  // The text size slider thumb while it is dragged or waiting to be applied on release (iOS does
  // the same: the whole interface redraws at a new size, so it waits for the drag to end).
  @State sliderPos: number = 2;
  // Pull-to-refresh state of the Connection sub page's speed test.
  @State refreshingConnection: boolean = false;
  // Measured vp width of a color mode preview, for the System one's diagonal clip path.
  @State previewWidth: number = 0;
  @State installedThemes: InstalledTheme[] = [];
  @State readingFont: ReadingFontChoice = 'system';
  @State selectedAppIcon: AppIconOption = APP_ICON_CATALOG[0];
  @State expandedFaqId: string = 'offline';
  @State diagCopied: boolean = false;
  @State reinstallingBrokenTheme: boolean = false;

  private readonly scrollers: Map<YouSubPage, Scroller> = new Map();

  /** The slider stands at the size the app shows, also when the system's changes while the page is open. */
  placeSlider(): void {
    this.sliderPos = this.store.textSizeFollowsSystem ?
      systemScaleStepIndex(this.systemFontScale) : this.store.textSizeIndex;
  }

  aboutToAppear(): void {
    themeStore.initialize();
    this.installedThemes = themeStore.installed.slice();
    this.readingFont = normalizeReadingFontChoice(loadStoredStringPref(APPEARANCE_KEY_READING_FONT, 'system'));
    void currentAppIcon().then((icon: AppIconOption): void => {
      this.selectedAppIcon = icon;
    });
    void themeStore.refresh(this.store).then((): void => {
      this.installedThemes = themeStore.installed.slice();
    }).catch((): void => {});
    void refreshAccount(this.isZh() ? 'zh-CN' : 'en');
    this.measureStorage();
    this.placeSlider();
    if (this.effectiveSubPage() === 'about') {
      void appUpdateStore.checkForUpdates(false, true);
    }
  }

  onSubPageChanged(): void {
    if (this.effectiveSubPage() === 'about') {
      void appUpdateStore.checkForUpdates(false, true);
    }
  }

  private isProtectedSubPage(): boolean {
    return this.subPage === 'account' || this.subPage === 'security';
  }

  private surfacePalette(): ThemePalette {
    return this.isProtectedSubPage() ? resolveProtectedPalette(this.isDark) : this.livePalette();
  }

  private livePalette(): ThemePalette {
    if (this.themeRev >= 0) {
      return resolvePalette(this.isDark);
    }
    return this.palette;
  }

  private selectReadingFont(choice: ReadingFontChoice): void {
    this.readingFont = choice;
    setActiveReadingFont(choice);
    writeAppearancePref(APPEARANCE_KEY_READING_FONT, choice);
  }

  private async selectAppIcon(icon: AppIconOption): Promise<void> {
    if (!canChangeAppIcon() || icon.id === this.selectedAppIcon.id) return;
    try {
      await changeAppIcon(icon);
      this.selectedAppIcon = icon;
      this.toast(this.isZh() ? icon.nameZh : icon.nameEn);
    } catch {
      this.toast(providersThemesStrings(this.strings.language).appIconFailed);
    }
  }

  private appIconGroupTitle(group: AppIconGroup): string {
    const copy = providersThemesStrings(this.strings.language);
    if (group === 'classic') return copy.appIconClassicSection;
    return group === 'origami' ? copy.appIconOrigamiSection : copy.appIconCurledSection;
  }

  private isZh(): boolean {
    return this.strings.youTitle === '你';
  }

  private effectiveSubPage(): YouSubPage {
    if (this.splitRole === 'sidebar') {
      return 'none';
    }
    if (this.splitRole === 'detail' && this.subPage === 'none') {
      return 'account';
    }
    return this.subPage;
  }

  private title(): string {
    const active = this.effectiveSubPage();
    if (active === 'account') {
      return this.strings.accountTitle;
    }
    if (active === 'appearance') {
      return this.strings.settingsAppearance;
    }
    if (active === 'language') {
      return this.strings.settingsLanguage;
    }
    if (active === 'about') {
      return this.strings.aboutTitle;
    }
    if (active === 'storage') {
      return this.strings.youStorage;
    }
    if (active === 'help') {
      return this.strings.helpTitle;
    }
    if (active === 'connection') {
      return this.strings.youConnection;
    }
    if (active === 'security') {
      return this.strings.youSecurity;
    }
    if (active === 'input') {
      return this.strings.youInput;
    }
    if (active === 'whatsNew') {
      return this.strings.youWhatsNew;
    }
    if (active === 'notifications') {
      return providersThemesStrings(this.strings.language).youNotificationsTitle;
    }
    if (active === 'themeLibrary') {
      return providersThemesStrings(this.strings.language).themeLibraryTitle;
    }
    if (active === 'appIcon') {
      return providersThemesStrings(this.strings.language).appIconTitle;
    }
    if (active === 'report') {
      return providersThemesStrings(this.strings.language).reportProblemRow;
    }
    return this.strings.youTitle;
  }

  private async handleStarTap(): Promise<void> {
    if (this.store.starBusy) return;
    const hostStarred = await this.store.starViaHost();
    if (hostStarred) {
      this.starred = true;
      showAppToast(this.strings.starThanks, 'star-filled');
      return;
    }
    this.starred = true;
    this.store.markStarOpened();
    this.openExternal(KETTU_GITHUB_URL);
  }

  private toast(message: string): void {
    try {
      this.getUIContext().getPromptAction().showToast({ message: message });
    } catch (e) {
      // A toast that cannot show is not worth surfacing.
    }
  }

  private comingSoon(): void {
    this.toast(this.isZh() ? '鸿蒙版暂未支持' : 'Not available on HarmonyOS yet');
  }

  private openExternal(url: string): void {
    const ctx = this.getUIContext().getHostContext() as common.UIAbilityContext;
    void ctx.openLink(url).catch(() => {});
  }

  // The factory model name, the fallback shown in the field and to paired computers.
  private defaultDeviceName(): string {
    return this.store.defaultDeviceName();
  }

  private effectiveDeviceName(): string {
    return resolveEffectiveDeviceName(this.store.chosenDeviceName, this.defaultDeviceName());
  }

  private async triggerManualUpdateCheck(): Promise<void> {
    const next = await appUpdateStore.checkForUpdates(true, true);
    if (next.status === 'upToDate') {
      this.toast(this.strings.aboutUpToDate);
    }
  }

  private availableReleaseVersion(): string {
    return this.appUpdate.release !== null ? this.appUpdate.release.version : '';
  }

  private availableReleaseDownloadUrl(): string {
    return this.appUpdate.release !== null ? this.appUpdate.release.downloadUrl : '';
  }

  private availableReleaseUrl(): string {
    if (this.appUpdate.release !== null && this.appUpdate.release.releaseUrl.length > 0) {
      return this.appUpdate.release.releaseUrl;
    }
    return KETTU_GITHUB_RELEASES_URL;
  }

  private availableReleaseHighlights(): string[] {
    if (this.appUpdate.release === null) {
      return [];
    }
    return extractReleaseSummary(this.appUpdate.release.notes, this.isZh(), 3);
  }

  private updateErrorMessage(): string {
    if (this.appUpdate.errorKind === 'rateLimited') {
      return this.strings.aboutUpdateFailedRateLimited;
    }
    if (this.appUpdate.errorKind === 'invalidResponse') {
      return this.strings.aboutUpdateFailedInvalid;
    }
    if (this.appUpdate.errorKind === 'http' && this.appUpdate.errorDetail.length > 0) {
      return this.strings.aboutUpdateFailedHttp.replace('%s', this.appUpdate.errorDetail);
    }
    return this.strings.aboutUpdateFailedNetwork;
  }

  private themeLabel(pref: ThemePreference): string {
    if (pref === 'light') {
      return this.strings.themeLight;
    }
    if (pref === 'dark') {
      return this.strings.themeDark;
    }
    return this.strings.themeSystem;
  }

  private languageLabel(pref: LanguagePreference): string {
    if (pref === 'zh-CN') {
      return '简体中文';
    }
    if (pref === 'en') {
      return 'English';
    }
    return this.strings.languageSystem;
  }

  private appearanceKey(): string {
    if (this.store.themePreference === 'light') {
      return 'light';
    }
    if (this.store.themePreference === 'dark') {
      return 'dark';
    }
    return 'system';
  }

  private abi(): string {
    const list = deviceInfo.abiList;
    if (list === undefined || list.length === 0) {
      return 'unknown';
    }
    return list.split(',')[0].trim();
  }

  // Android AboutSettingsSubScreen buildDiagnosticsSummary: version & device facts, never secrets.
  private diagnosticsSummary(): string {
    const lines: string[] = [];
    lines.push(`Kettu for HarmonyOS v${getAppVersionName()} (${getAppVersionCode()})`);
    lines.push(`Device: ${deviceInfo.manufacture} ${deviceInfo.productModel}`);
    lines.push(`OS: ${deviceInfo.osFullName} (API ${deviceInfo.sdkApiVersion})`);
    lines.push(`ABI: ${this.abi()}`);
    lines.push(`Language: ${this.store.languagePreference} | Appearance: ${this.appearanceKey()}`);
    lines.push(`Theme: ${this.selectedThemeName} (${this.selectedThemeId}) | Reading font: ${this.readingFont}`);
    lines.push(`Local mode: ${this.account.status !== 'signedIn'} | Relay enabled: ${this.relaySnapshot.relayOn}`);
    lines.push(`Signed in: ${this.account.status === 'signedIn'}`);
    lines.push(`Paired computers: ${this.store.hosts.length}`);
    return lines.join('\n');
  }

  private copyDiagnostics(): void {
    try {
      const board = pasteboard.getSystemPasteboard();
      const data = pasteboard.createData(pasteboard.MIMETYPE_TEXT_PLAIN, this.diagnosticsSummary());
      board.setData(data).then(() => {
        this.diagCopied = true;
        this.toast(this.strings.actionCopied);
        setTimeout(() => { this.diagCopied = false; }, 1600);
      }).catch(() => {});
    } catch (e) {
      // Clipboard unavailable; nothing to copy.
    }
  }

  /** Opens another page of You over the one that shows; beside the list, the list's own rows start over. */
  private openSub(next: YouSubPage): void {
    const beside = this.splitRole === 'sidebar';
    if (beside && this.onSelectSubPage !== undefined) {
      this.onSelectSubPage();
    }
    this.trail = settingsForward<YouSubPage>(beside ? [] : this.trail, beside ? 'none' : this.subPage);
    this.scroll.opened(next);
    this.subPage = next;
  }

  /** To the page this one was opened from; false when that is outside You. Index does the same for the system back. */
  private stepBack(): boolean {
    const place = settingsBack<YouSubPage>(this.trail, this.splitRole === 'detail');
    if (place === undefined) return false;
    this.trail = place.trail;
    this.subPage = place.page;
    return true;
  }

  private goBack(): void {
    if (this.splitRole === 'sidebar' || !this.stepBack()) this.onBack();
  }

  /** The arrow of a page that fills the detail side: beside the list it was opened from, it only closes that page. */
  private closeSub(): void {
    if (this.stepBack()) return;
    if (this.splitRole === 'detail' && this.trail.length > 0) {
      this.trail = [];
      this.subPage = 'none';
    } else {
      this.onBack();
    }
  }

  private showDetailBackButton(): boolean {
    return this.splitRole !== 'detail' || settingsBack<YouSubPage>(this.trail, true) !== undefined;
  }

  private scrollerOf(page: YouSubPage): Scroller {
    const known = this.scrollers.get(page);
    if (known !== undefined) return known;
    const scroller = new Scroller();
    this.scrollers.set(page, scroller);
    return scroller;
  }

  build() {
    if (this.splitRole !== 'sidebar' && this.effectiveSubPage() === 'themeLibrary') {
      ThemeLibraryPage({
        store: this.store,
        palette: this.livePalette(),
        lang: this.strings.language,
        isDark: this.isDark,
        textScaleIndex: this.store.textSizeIndex,
        onBack: (): void => {
          this.installedThemes = themeStore.installed.slice();
          this.closeSub();
        },
        onThemeChanged: (): void => {
          this.installedThemes = themeStore.installed.slice();
        },
      });
    } else if (this.splitRole !== 'sidebar' && this.effectiveSubPage() === 'report') {
      HostReportPage({
        store: this.store,
        hostId: '',
        palette: this.livePalette(),
        isDark: this.isDark,
        strings: this.strings,
        onBack: (): void => this.closeSub(),
      });
    } else if (this.splitRole !== 'sidebar' && this.effectiveSubPage() === 'hostNotifications') {
      HostNotificationsSettingsPage({
        store: this.store,
        hostId: this.notifHostId,
        palette: this.livePalette(),
        isDark: this.isDark,
        strings: this.strings,
        onBack: (): void => this.closeSub(),
      });
    } else {
    Stack() {
      Column() {
        PageTitleBar({
          title: this.title(),
          backLabel: this.splitRole === 'sidebar'
            ? (this.isZh() ? '首页' : 'Home')
            : this.strings.back,
          palette: this.surfacePalette(),
          isDark: this.isDark,
          textStep: this.store.textSizeIndex,
          showBackButton: this.showDetailBackButton(),
          registerSystemBack: this.splitRole !== 'sidebar',
          onBack: () => this.goBack(),
        });
        if (this.effectiveSubPage() === 'account') {
          AccountPage({
            store: this.store,
            palette: resolveProtectedPalette(this.isDark),
            isDark: this.isDark,
            strings: this.strings,
            onDismiss: (): void => {
              if (this.subPage === 'account') {
                this.closeSub();
              }
            },
          });
        } else if (this.effectiveSubPage() === 'connection') {
          // The connection page pulls to refresh, which runs a full speed test.
          Refresh({ refreshing: $$this.refreshingConnection }) {
            Scroll() {
              Column({ space: 20 }) {
                this.ConnectionContent();
              }
              .width('100%')
              .padding({ left: 16, right: 16, top: 14, bottom: 36 + this.bottomInset });
            }
            .layoutWeight(1)
            .width('100%')
            .align(Alignment.Top)
            .scrollBar(BarState.Off)
            .edgeEffect(EdgeEffect.Spring);
          }
          .layoutWeight(1)
          .width('100%')
          .onRefreshing(() => {
            void relayRegions.measureAll().finally((): void => {
              this.refreshingConnection = false;
            });
          });
        } else {
          // Each page scrolls on its own: one shared by them all would open the next where the last was left.
          ForEach([this.effectiveSubPage()], (page: YouSubPage) => {
            Scroll(this.scrollerOf(page)) {
              Column({ space: 20 }) {
                if (page === 'appearance') {
                  this.AppearanceContent();
                } else if (page === 'language') {
                  this.LanguageContent();
                } else if (page === 'about') {
                  this.AboutContent();
                } else if (page === 'storage') {
                  this.StorageContent();
                } else if (page === 'help') {
                  this.HelpContent();
                } else if (page === 'security') {
                  this.SecurityContent();
                } else if (page === 'input') {
                  this.InputContent();
                } else if (page === 'whatsNew') {
                  this.WhatsNewContent();
                } else if (page === 'notifications') {
                  this.NotificationsContent();
                } else if (page === 'appIcon') {
                  this.AppIconCatalogContent();
                } else {
                  this.YouContent();
                }
              }
              .width('100%')
              .padding({ left: 16, right: 16, top: 14, bottom: 36 + this.bottomInset });
            }
            .layoutWeight(1)
            .width('100%')
            .align(Alignment.Top)
            .scrollBar(BarState.Off)
            .edgeEffect(EdgeEffect.Spring)
            .initialOffset({ xOffset: 0, yOffset: this.scroll.offsetOf(page) })
            .onDidScroll((): void => this.scroll.moved(page, this.scrollerOf(page).currentOffset().yOffset));
          }, (page: YouSubPage): string => page);
        }
      }
      .width('100%')
      .height('100%');

      if (this.editingDeviceName) {
        this.DeviceNameDialog();
      }
      if (this.showingLicenses) {
        this.LicensesDialog();
      }
    }
    .width('100%')
    .height('100%')
    .backgroundColor(this.surfacePalette().desk);
    }
  }

  @Builder
  private YouContent() {
    Column({ space: 12 }) {
      this.SignInCard();
      if (!this.store.starDismissed && !this.store.isStarred()) {
        this.StarCard();
      }
    }
    .width('100%');

    // Computers
    Column() {
      SettingsGroupHeader({
        text: this.strings.youComputers,
        palette: this.livePalette(),
        textSizeIndex: this.store.textSizeIndex,
      });
      Column() {
          this.ComputersRows();
      }
      .groupCard();
    }
    .width('100%');

    // Workspace tools: Bots & Workflows
    if (this.onOpenBots !== undefined || this.onOpenWorkflows !== undefined) {
      Column() {
        Column() {
          if (this.onOpenBots !== undefined) {
            SettingsCardRow({
              icon: 'bot',
              title: this.strings.tabBots,
              value: this.store.bots.length > 0 ? `${this.store.bots.length}` : '',
              palette: this.livePalette(),
              textSizeIndex: this.store.textSizeIndex,
              onTap: (): void => { if (this.onOpenBots !== undefined) this.onOpenBots(); },
            });
            if (this.onOpenWorkflows !== undefined) {
              this.RowDivider();
            }
          }
          if (this.onOpenWorkflows !== undefined) {
            SettingsCardRow({
              icon: 'flowchart',
              title: this.strings.youWorkflows,
              value: this.store.workflows.length > 0 ? `${this.store.workflows.length}` : '',
              palette: this.livePalette(),
              textSizeIndex: this.store.textSizeIndex,
              onTap: (): void => { if (this.onOpenWorkflows !== undefined) this.onOpenWorkflows(); },
            });
          }
        }
        .groupCard();
      }
      .width('100%');
    }

    // This device
    Column() {
      SettingsGroupHeader({
        text: this.strings.youThisDevice,
        palette: this.livePalette(),
        textSizeIndex: this.store.textSizeIndex,
      });
      Column() {
          this.DeviceRows();
      }
      .groupCard();
    }
    .width('100%');

    // Connection
    Column() {
      SettingsGroupHeader({
        text: this.strings.youConnection,
        palette: this.livePalette(),
        textSizeIndex: this.store.textSizeIndex,
      });
      Column() {
        SettingsCardRow({
          icon: 'relay',
          title: this.strings.youRelay,
          value: ConnectionSettings.summaryOf(this.account, this.relaySnapshot, this.store.hosts, this.strings),
          palette: this.livePalette(),
          textSizeIndex: this.store.textSizeIndex,
          onTap: (): void => {
            this.openSub('connection');
          },
        });
      }
      .groupCard();
    }
    .width('100%');

    // About & Support
    Column() {
      SettingsGroupHeader({
        text: this.strings.youAboutSupport,
        palette: this.livePalette(),
        textSizeIndex: this.store.textSizeIndex,
      });
      Column() {
        SettingsCardRow({
          icon: 'help',
          title: this.strings.youHelp,
          palette: this.livePalette(),
          textSizeIndex: this.store.textSizeIndex,
          onTap: (): void => {
            this.openSub('help');
          },
        });
        this.RowDivider();
        SettingsCardRow({
          icon: 'bug',
          title: providersThemesStrings(this.strings.language).reportProblemRow,
          palette: this.livePalette(),
          textSizeIndex: this.store.textSizeIndex,
          onTap: (): void => {
            this.openSub('report');
          },
        });
        this.RowDivider();
        SettingsCardRow({
          icon: 'sparkles',
          title: this.strings.youWhatsNew,
          value: getAppVersionName(),
          palette: this.livePalette(),
          textSizeIndex: this.store.textSizeIndex,
          onTap: (): void => {
            this.openSub('whatsNew');
          },
        });
        this.RowDivider();
        SettingsCardRow({
          icon: 'info',
          title: this.strings.youAbout,
          value: getAppVersionName(),
          palette: this.livePalette(),
          textSizeIndex: this.store.textSizeIndex,
          onTap: (): void => {
            this.openSub('about');
          },
        });
      }
      .groupCard();
    }
    .width('100%');

    if (this.account.status === 'signedIn') {
      Column() {
        Row() {
          Text(this.strings.accountSignOut)
            .fontSize(scaledFont(16, this.store.textSizeIndex))
            .fontWeight(FontWeight.Medium)
            .fontColor(this.palette.dangerStrong)
            .textAlign(TextAlign.Center)
            .width('100%');
        }
        .width('100%')
        .padding({ left: 14, right: 14, top: 14, bottom: 14 })
        .stateStyles({
          pressed: {
            .backgroundColor(this.palette.hover)
          },
          normal: {
            .backgroundColor(Color.Transparent)
          },
        })
        .onClick(() => {
          void confirmAccountSignOut(this.getUIContext(), this.isZh()).catch(() => {
            this.toast(this.isZh() ? '无法弹出退出确认框，请重试' : 'Could not open sign-out confirmation');
          });
        });
      }
      .groupCard();
    }
  }

  @Builder
  private ComputersRows() {
    ForEach(this.store.hosts, (host: HostSummary) => {
      Row({ space: 12 }) {
        Stack() {
          HostIcon({
            platform: host.platform,
            iconSize: 20,
            tint: host.connection === 'offline' ? this.livePalette().ink3 : this.livePalette().ink,
          });
        }
        .width(24);
        Text(host.name)
          .fontSize(scaledFont(16, this.store.textSizeIndex))
          .fontColor(this.livePalette().ink)
          .maxLines(1)
          .textOverflow({ overflow: TextOverflow.Ellipsis })
          .layoutWeight(1);
        Column()
          .width(7)
          .height(7)
          .borderRadius(7 / 2)
          .backgroundColor(host.connection === 'offline' ? this.livePalette().faint : this.livePalette().online);
        Text(host.connection === 'offline' ? this.strings.connectionOffline
          : host.connection === 'relay' ? this.strings.youRelay : providersThemesStrings(this.strings.language).localNetworkLabel)
          .fontSize(scaledFont(KettuType.facts.size, this.store.textSizeIndex))
          .fontColor(this.livePalette().ink2)
          .maxLines(1);
        KettuIcon({ icon: 'chevron-right', iconSize: 16, tint: this.livePalette().faint });
      }
      .width('100%')
      .padding({ left: 14, right: 14, top: 13, bottom: 13 })
      .onClick(() => {
        this.onOpenHost(host.id);
      });
      this.RowDivider();
    }, (host: HostSummary) => host.id);

    if (this.store.hosts.length > 0) {
      SettingsCardRow({
        icon: 'computer',
        title: this.strings.allComputers,
        value: `${this.store.hosts.length}`,
        palette: this.livePalette(),
        textSizeIndex: this.store.textSizeIndex,
        onTap: (): void => {
          this.onOpenHosts();
        },
      });
      this.RowDivider();
    }

    Row({ space: 12 }) {
      Stack() {
        KettuIcon({ icon: 'plus', iconSize: 20, tint: this.palette.control });
      }
      .width(24);
      Text(this.strings.youAddComputer)
        .fontSize(scaledFont(16, this.store.textSizeIndex))
        .fontColor(this.palette.control)
        .layoutWeight(1);
      KettuIcon({ icon: 'chevron-right', iconSize: 16, tint: this.palette.faint });
    }
    .width('100%')
    .padding({ left: 14, right: 14, top: 13, bottom: 13 })
    .onClick(() => {
      this.onAddComputer();
    });
  }

  @Builder
  private DeviceRows() {
    SettingsCardRow({
      icon: 'phone',
      title: this.strings.youName,
      expandValue: true,
      value: resolveEffectiveDeviceName(this.store.chosenDeviceName, this.defaultDeviceName()),
      palette: this.livePalette(),
      textSizeIndex: this.store.textSizeIndex,
      onTap: (): void => {
        this.deviceNameDraft = this.effectiveDeviceName();
        this.editingDeviceName = true;
      },
    });
    this.RowDivider();
    SettingsCardRow({
      icon: 'bell',
      title: this.strings.youNotifications,
      value: this.store.hosts.length > 0 ? `${this.store.hosts.length}` : '',
      palette: this.livePalette(),
      textSizeIndex: this.store.textSizeIndex,
      onTap: (): void => {
        this.openSub('notifications');
      },
    });
    this.RowDivider();
    SettingsCardRow({
      icon: 'appearance',
      title: this.strings.settingsAppearance,
      value: this.themeLabel(this.store.themePreference),
      palette: this.livePalette(),
      textSizeIndex: this.store.textSizeIndex,
      onTap: (): void => {
        this.openSub('appearance');
      },
    });
    this.RowDivider();
    SettingsCardRow({
      icon: 'keyboard',
      title: this.strings.youInput,
      value: this.store.runningSendMode === 'steer' ? this.strings.inputModeSteer : this.strings.inputModeQueue,
      palette: this.livePalette(),
      textSizeIndex: this.store.textSizeIndex,
      onTap: (): void => {
        this.openSub('input');
      },
    });
    this.RowDivider();
    this.AppIconRow();
    this.RowDivider();
    SettingsCardRow({
      icon: 'language',
      title: this.strings.settingsLanguage,
      value: this.languageLabel(this.store.languagePreference),
      palette: this.livePalette(),
      textSizeIndex: this.store.textSizeIndex,
      onTap: (): void => {
        this.openSub('language');
      },
    });
    this.RowDivider();
    SettingsCardRow({
      icon: 'lock',
      title: this.strings.youSecurity,
      value: this.security.enabled ? this.strings.youOn : this.strings.youOff,
      palette: this.livePalette(),
      textSizeIndex: this.store.textSizeIndex,
      onTap: (): void => {
        this.openSub('security');
      },
    });
    this.RowDivider();
    SettingsCardRow({
      icon: 'database',
      title: this.strings.youStorage,
      value: formatBytes(this.storageTotal()),
      palette: this.livePalette(),
      textSizeIndex: this.store.textSizeIndex,
      onTap: (): void => {
        this.measureStorage();
        this.openSub('storage');
      },
    });
  }

  // ============================================================================
  // Storage sub page (Kettu for iOS StorageView): what this device keeps as one figure and a bar
  // by use, then a row per use with its size and Clear. -1 is "not measured yet".
  // ============================================================================

  private measureStorage(): void {
    // Debounced writes still waiting would land after the scan; flush first so sizes are current.
    deviceCache()?.flush();
    this.storageSizes = {
      sessions: deviceCache()?.size() ?? 0,
      artifacts: folderSize(artifactCacheRoot()),
      icons: folderSize(linkIconCacheRoot()),
    };
  }

  private storageTotal(): number {
    let total = 0;
    if (this.storageSizes.sessions > 0) total += this.storageSizes.sessions;
    if (this.storageSizes.artifacts > 0) total += this.storageSizes.artifacts;
    if (this.storageSizes.icons > 0) total += this.storageSizes.icons;
    return total;
  }

  private storagePartSize(part: StoragePart): number {
    return part === 'sessions' ? this.storageSizes.sessions : part === 'artifacts' ? this.storageSizes.artifacts :
      this.storageSizes.icons;
  }

  private storageColor(part: StoragePart): string {
    return part === 'sessions' ? STORAGE_COLORS.sessions : part === 'artifacts' ? STORAGE_COLORS.artifacts :
      STORAGE_COLORS.icons;
  }

  private storagePercent(part: StoragePart): string {
    const total = this.storageTotal();
    const size = this.storagePartSize(part);
    return `${Math.max(2, size * 100 / Math.max(total, 1))}%`;
  }

  private clearStoragePart(part: StoragePart): void {
    if (this.storageClearing.length > 0 || this.storagePartSize(part) <= 0) return;
    this.storageClearing = part;
    try {
      if (part === 'sessions') {
        deviceCache()?.removeAll();
        // The app saves again as it reads from the computers, as on iOS.
        this.store.resaveCache();
        deviceCache()?.flush();
      } else if (part === 'artifacts') {
        removeFolder(artifactCacheRoot());
      } else {
        removeFolder(linkIconCacheRoot());
      }
    } catch {
      this.toast(this.strings.storageClearFailed);
    }
    this.measureStorage();
    this.storageClearing = '';
  }

  @Builder
  private StorageContent() {
    // One figure and a bar by use, as iOS StorageView's first section.
    Column({ space: 10 }) {
      Row({ space: 6 }) {
        Text(formatBytes(this.storageTotal()))
          .fontSize(scaledFont(22, this.store.textSizeIndex))
          .fontWeight(FontWeight.Medium)
          .fontColor(this.palette.ink)
          .fontFamily(MONO_FONT_FAMILY);
        Text(this.strings.storageKeptOnDevice)
          .fontSize(scaledFont(14, this.store.textSizeIndex))
          .fontColor(this.palette.ink3)
          .padding({ top: 4 });
      }
      .width('100%')
      .alignItems(VerticalAlign.Bottom);

      Stack({ alignContent: Alignment.Start }) {
        Row()
          .width('100%')
          .height(10)
          .borderRadius(5)
          .backgroundColor(this.palette.ringTrack);
        Row({ space: 2 }) {
          if (this.storageSizes.sessions > 0) {
            this.StorageBarSegment('sessions');
          }
          if (this.storageSizes.artifacts > 0) {
            this.StorageBarSegment('artifacts');
          }
          if (this.storageSizes.icons > 0) {
            this.StorageBarSegment('icons');
          }
        }
        .width('100%')
        .clip(true);
      }
      .width('100%')
      .height(10);

      Row({ space: 14 }) {
        this.StorageLegend('sessions', this.strings.storageSessionCache);
        this.StorageLegend('artifacts', this.strings.storageArtifacts);
        this.StorageLegend('icons', this.strings.storageLinkIcons);
      }
      .width('100%');
    }
    .width('100%')
    .padding(14)
    .groupCard();

    // A row per use with its size and Clear.
    Column() {
      Column() {
        this.StorageRow('sessions', this.strings.storageSessionCache, this.strings.storageSessionCacheNote);
        this.RowDivider(34);
        this.StorageRow('artifacts', this.strings.storageArtifacts, this.strings.storageArtifactsNote);
        this.RowDivider(34);
        this.StorageRow('icons', this.strings.storageLinkIcons, this.strings.storageLinkIconsNote);
      }
      .groupCard();
      SettingsGroupFooter({
        text: this.strings.storageClearNote,
        palette: this.livePalette(),
        textSizeIndex: this.store.textSizeIndex,
      });
    }
    .width('100%');
  }

  @Builder
  private StorageBarSegment(part: StoragePart) {
    Row()
      .width(this.storagePercent(part))
      .height(10)
      .constraintSize({ minWidth: 5 })
      .backgroundColor(this.storageColor(part));
  }

  @Builder
  private StorageLegend(part: StoragePart, title: string) {
    Row({ space: 5 }) {
      Row()
        .width(8)
        .height(8)
        .borderRadius(2.5)
        .backgroundColor(this.storageColor(part));
      Text(title)
        .fontSize(scaledFont(12.5, this.store.textSizeIndex))
        .fontColor(this.palette.ink3)
        .maxLines(1);
    }
  }

  @Builder
  private StorageRow(part: StoragePart, title: string, note: string) {
    Row({ space: 12 }) {
      Row()
        .width(8)
        .height(8)
        .borderRadius(2.5)
        .backgroundColor(this.storageColor(part));
      Column({ space: 1 }) {
        Text(title)
          .fontSize(scaledFont(16, this.store.textSizeIndex))
          .fontColor(this.palette.ink)
          .maxLines(1)
          .textOverflow({ overflow: TextOverflow.Ellipsis });
        Text(note)
          .fontSize(scaledFont(12.5, this.store.textSizeIndex))
          .fontColor(this.palette.ink3)
          .maxLines(1)
          .textOverflow({ overflow: TextOverflow.Ellipsis });
      }
      .alignItems(HorizontalAlign.Start)
      .layoutWeight(1);
      if (this.storagePartSize(part) >= 0) {
        Text(formatBytes(this.storagePartSize(part)))
          .fontSize(scaledFont(14, this.store.textSizeIndex))
          .fontColor(this.palette.ink2)
          .maxLines(1);
      }
      Text(this.storageClearing === part ? this.strings.storageClearing : this.strings.storageClear)
        .fontSize(scaledFont(13, this.store.textSizeIndex))
        .fontColor(this.storagePartSize(part) > 0 && this.storageClearing.length === 0 ? this.palette.ink : this.palette.disabled)
        .padding({ left: 12, right: 12, top: 6, bottom: 6 })
        .borderRadius(8)
        .backgroundColor(this.palette.subtle)
        .onClick(() => {
          this.clearStoragePart(part);
        });
    }
    .width('100%')
    .padding({ left: 14, right: 10, top: 11, bottom: 11 });
  }

  // ============================================================================
  // Connection sub page (Kettu for iOS ConnectionView): the component carries
  // the relay toggle, node list, per-computer reach and privacy pair.
  // ============================================================================

  @Builder
  private ConnectionContent() {
    ConnectionSettings({
      store: this.store,
      palette: this.palette,
      strings: this.strings,
    });
  }

  @Builder
  private SecurityContent() {
    SecuritySettings({
      store: this.store,
      palette: resolveProtectedPalette(this.isDark),
      strings: this.strings,
    });
  }

  // ============================================================================
  // Help sub page (Kettu for iOS HelpView): Documentation / What's new group,
  // Report / GitHub star group, and a note footer. Reporting and starring have
  // no account or host CLI transport on HarmonyOS, so they open GitHub instead.
  // ============================================================================

  @Builder
  private HelpContent() {
    // 5-item collapsible FAQ
    Column() {
      SettingsGroupHeader({
        text: providersThemesStrings(this.strings.language).helpFaqSection,
        palette: this.livePalette(),
        textSizeIndex: this.store.textSizeIndex,
      });
      Column() {
        ForEach(HELP_FAQ_ITEMS, (faq: HelpFaqItem, idx: number) => {
          if (idx > 0) {
            this.RowDivider(14);
          }
          Column({ space: 6 }) {
            Row({ space: 10 }) {
              Text(this.isZh() ? faq.questionZh : faq.questionEn)
                .fontSize(scaledFont(15, this.store.textSizeIndex))
                .fontWeight(FontWeight.Medium)
                .fontColor(this.livePalette().ink)
                .layoutWeight(1);
              KettuIcon({
                icon: this.expandedFaqId === faq.id ? 'chevron-up' : 'chevron-down',
                iconSize: 14,
                tint: this.livePalette().ink3,
              });
            }
            .width('100%')
            .onClick((): void => {
              this.expandedFaqId = this.expandedFaqId === faq.id ? '' : faq.id;
            });

            if (this.expandedFaqId === faq.id) {
              Text(this.isZh() ? faq.answerZh : faq.answerEn)
                .fontSize(scaledFont(13.5, this.store.textSizeIndex))
                .lineHeight(scaledFont(20, this.store.textSizeIndex))
                .fontColor(this.livePalette().ink2)
                .width('100%');
            }
          }
          .width('100%')
          .padding({ left: 14, right: 14, top: 12, bottom: 12 });
        }, (faq: HelpFaqItem): string => faq.id);
      }
      .groupCard();
    }
    .width('100%');

    Column() {
      SettingsGroupHeader({
        text: providersThemesStrings(this.strings.language).helpDocsSection,
        palette: this.livePalette(),
        textSizeIndex: this.store.textSizeIndex,
      });
      Column() {
        SettingsCardRow({
          icon: 'doc',
          title: this.strings.helpDocs,
          value: 'kettu.sh',
          tail: 'external',
          palette: this.livePalette(),
          textSizeIndex: this.store.textSizeIndex,
          onTap: (): void => {
            this.openExternal(KETTU_DOCS_URL);
          },
        });
        this.RowDivider();
        SettingsCardRow({
          icon: 'sparkles',
          title: this.strings.youWhatsNew,
          value: getAppVersionName(),
          palette: this.livePalette(),
          textSizeIndex: this.store.textSizeIndex,
          onTap: (): void => {
            this.openSub('whatsNew');
          },
        });
      }
      .groupCard();
    }
    .width('100%');

    Column() {
      SettingsGroupHeader({
        text: providersThemesStrings(this.strings.language).helpSupportSection,
        palette: this.livePalette(),
        textSizeIndex: this.store.textSizeIndex,
      });
      Column() {
        SettingsCardRow({
          icon: 'bug',
          title: this.strings.youReport,
          palette: this.livePalette(),
          textSizeIndex: this.store.textSizeIndex,
          onTap: (): void => {
            this.openSub('report');
          },
        });
        this.RowDivider();
        this.StarRow();
      }
      .groupCard();
      Text(this.strings.helpReportNote)
        .fontSize(scaledFont(12, this.store.textSizeIndex))
        .lineHeight(scaledFont(17, this.store.textSizeIndex))
        .fontColor(this.livePalette().faint)
        .padding({ left: 12, right: 12, top: 8 })
        .width('100%');
    }
    .width('100%');
  }

  // The star row of the iOS Help screen: a filled fox-orange star that stays
  // "Starred" once tapped. HarmonyOS cannot reach the desktop GitHub CLI, so
  // the tap opens the repository where a signed-in user can star it.
  @Builder
  private StarRow() {
    Row({ space: 12 }) {
      Stack() {
        KettuIcon({ icon: 'star-filled', iconSize: 20, tint: this.palette.fox });
      }
      .width(24);
      Column({ space: 1 }) {
        Text(this.strings.youStarButton)
          .fontSize(scaledFont(16, this.store.textSizeIndex))
          .fontColor(this.palette.ink)
          .maxLines(1)
          .textOverflow({ overflow: TextOverflow.Ellipsis });
        if (this.store.starHostViaAccount().length > 0 && !this.store.isStarred()) {
          Text(this.strings.starViaAccount.replace('{account}', this.store.starHostViaAccount()))
            .fontSize(scaledFont(12, this.store.textSizeIndex))
            .fontColor(this.palette.ink3)
            .maxLines(1);
        }
      }
      .alignItems(HorizontalAlign.Start)
      .layoutWeight(1);
      if (this.store.starBusy) {
        TurnDots({ color: this.palette.fox, dotGridSize: 16, phase: 'fetch', reduceMotion: this.store.reduceMotion });
      } else if (this.starred || this.store.isStarred()) {
        Text(this.strings.helpStarred)
          .fontSize(scaledFont(14, this.store.textSizeIndex))
          .fontColor(this.palette.ink2)
          .maxLines(1);
      } else {
        KettuIcon({ icon: 'chevron-right', iconSize: 16, tint: this.palette.faint });
      }
    }
    .width('100%')
    .padding({ left: 14, right: 14, top: 13, bottom: 13 })
    .stateStyles({
      pressed: {
        .backgroundColor(this.palette.hover)
      },
      normal: {
        .backgroundColor(Color.Transparent)
      },
    })
    .onClick(() => {
      void this.handleStarTap();
    });
  }

  // ============================================================================
  // About sub page (Android AboutSettingsSubScreen): brand hero, software update,
  // website/GitHub/privacy/licenses links, diagnostics copy card.
  // ============================================================================

  @Builder
  private AboutContent() {
    // 1. Brand hero: app icon, name, version/build and OS line.
    Column() {
      Image($r('app.media.startIcon'))
        .width(88)
        .height(88)
        .borderRadius(22)
        .shadow({ radius: 18, color: '#26000000', offsetY: 7 });
      Text(this.strings.aboutAppLine)
        .fontSize(scaledFont(21, this.store.textSizeIndex))
        .fontWeight(FontWeight.Medium)
        .fontColor(this.palette.ink)
        .margin({ top: 14 });
      Text(`v${getAppVersionName()} (${getAppVersionCode()})`)
        .fontSize(scaledFont(14, this.store.textSizeIndex))
        .fontFamily(MONO_FONT_FAMILY)
        .fontColor(this.palette.ink3)
        .margin({ top: 3 });
      Text(`${deviceInfo.osFullName} · API ${deviceInfo.sdkApiVersion}`)
        .fontSize(scaledFont(KettuType.facts.size, this.store.textSizeIndex))
        .fontColor(this.palette.faint)
        .margin({ top: 2 });
    }
    .width('100%')
    .padding({ top: 10, bottom: 10 });

    // 1.5 Software update card: checks download.kettu.sh/harmonyos/latest.json with
    // graceful fallback to GitHub Releases (KettuAI/harmonyos) and SemVer comparison.
    Column() {
      SettingsGroupHeader({
        text: this.strings.aboutSoftwareUpdate,
        palette: this.livePalette(),
        textSizeIndex: this.store.textSizeIndex,
      });
      Column() {
        this.SoftwareUpdateCard();
      }
      .groupCard();
    }
    .width('100%');

    // 2. Website, GitHub, privacy and open source licenses.
    Column() {
      Column() {
        SettingsCardRow({
          icon: 'globe',
          title: this.strings.aboutWebsite,
          subtitle: 'kettu.sh',
          tail: 'external',
          palette: this.livePalette(),
          textSizeIndex: this.store.textSizeIndex,
          onTap: (): void => {
            this.openExternal(KETTU_WEBSITE_URL);
          },
        });
        this.RowDivider();
        SettingsCardRow({
          icon: 'github',
          title: 'GitHub',
          subtitle: 'KettuAI/Kettu',
          tail: 'external',
          palette: this.livePalette(),
          textSizeIndex: this.store.textSizeIndex,
          onTap: (): void => {
            this.openExternal(KETTU_GITHUB_URL);
          },
        });
        this.RowDivider();
        SettingsCardRow({
          icon: 'shield',
          title: this.strings.aboutPrivacy,
          tail: 'external',
          palette: this.livePalette(),
          textSizeIndex: this.store.textSizeIndex,
          onTap: (): void => {
            this.openExternal(KETTU_PRIVACY_URL);
          },
        });
        this.RowDivider();
        SettingsCardRow({
          icon: 'doc',
          title: this.strings.aboutLicenses,
          tail: 'chevron',
          palette: this.livePalette(),
          textSizeIndex: this.store.textSizeIndex,
          onTap: (): void => {
            this.showingLicenses = true;
          },
        });
      }
      .groupCard();
      SettingsGroupFooter({
        text: '© 2026 Kettu',
        palette: this.livePalette(),
        textSizeIndex: this.store.textSizeIndex,
      });
    }
    .width('100%');

    // 3. Diagnostics card with a copy-to-clipboard button.
    Column() {
      SettingsGroupHeader({
        text: this.strings.aboutDiagnostics,
        palette: this.livePalette(),
        textSizeIndex: this.store.textSizeIndex,
      });
      Column() {
        Text(this.diagnosticsSummary())
          .fontSize(scaledFont(12, this.store.textSizeIndex))
          .lineHeight(scaledFont(18, this.store.textSizeIndex))
          .fontFamily(MONO_FONT_FAMILY)
          .fontColor(this.palette.ink2)
          .width('100%')
          .padding(10)
          .borderRadius(10)
          .backgroundColor(this.palette.codeBlock)
          .border({ width: 0.5, color: this.palette.line });
        KettuButton({
          text: this.diagCopied ? providersThemesStrings(this.strings.language).copied : this.strings.aboutCopyDiagnostics,
          icon: this.diagCopied ? 'check' : 'copy',
          palette: this.livePalette(),
          textSizeIndex: this.store.textSizeIndex,
          onTap: () => {
            this.copyDiagnostics();
          },
        })
          .margin({ top: 12 });
      }
      .padding(14)
      .groupCard();
      SettingsGroupFooter({
        text: this.strings.aboutDiagnosticsNote,
        palette: this.livePalette(),
        textSizeIndex: this.store.textSizeIndex,
      });
    }
    .width('100%');
  }

  @Builder
  private SoftwareUpdateCard() {
    if (this.appUpdate.status === 'checking') {
      Row({ space: 12 }) {
        Stack() {
          KettuIcon({ icon: 'refresh', iconSize: 20, tint: this.livePalette().iconInk });
        }
        .width(24);
        Column({ space: 2 }) {
          Text(this.strings.aboutUpdateChecking)
            .fontSize(scaledFont(16, this.store.textSizeIndex))
            .fontColor(this.livePalette().ink)
            .maxLines(1)
            .textOverflow({ overflow: TextOverflow.Ellipsis });
          Text(this.strings.aboutUpdateCheckingHint)
            .fontSize(scaledFont(12.5, this.store.textSizeIndex))
            .lineHeight(scaledFont(17, this.store.textSizeIndex))
            .fontColor(this.livePalette().ink3)
            .maxLines(2)
            .textOverflow({ overflow: TextOverflow.Ellipsis });
        }
        .alignItems(HorizontalAlign.Start)
        .layoutWeight(1);
        TurnDots({
          phase: 'fetch',
          color: this.livePalette().control,
          dotGridSize: 16,
          reduceMotion: this.store.reduceMotion,
        });
      }
      .width('100%')
      .padding({ left: 14, right: 14, top: 13, bottom: 13 });
    } else if (this.appUpdate.status === 'available' && this.appUpdate.release !== null) {
      Column() {
        Row({ space: 12 }) {
          Stack() {
            KettuIcon({ icon: 'download', iconSize: 20, tint: this.livePalette().primaryInk });
          }
          .width(24);
          Column({ space: 2 }) {
            Text(this.strings.aboutUpdateAvailable.replace('%s', `v${this.availableReleaseVersion()}`))
              .fontSize(scaledFont(16, this.store.textSizeIndex))
              .fontWeight(FontWeight.Medium)
              .fontColor(this.livePalette().ink)
              .maxLines(1)
              .textOverflow({ overflow: TextOverflow.Ellipsis });
            Text(this.strings.aboutUpdateAvailableHint.replace('%s', `v${getAppVersionName()}`))
              .fontSize(scaledFont(12.5, this.store.textSizeIndex))
              .lineHeight(scaledFont(17, this.store.textSizeIndex))
              .fontColor(this.livePalette().ink3)
              .maxLines(2)
              .textOverflow({ overflow: TextOverflow.Ellipsis });
          }
          .alignItems(HorizontalAlign.Start)
          .layoutWeight(1);
          Text(`v${this.availableReleaseVersion()}`)
            .fontSize(scaledFont(12, this.store.textSizeIndex))
            .fontWeight(FontWeight.Medium)
            .fontColor(this.livePalette().primaryInk)
            .padding({ left: 8, right: 8, top: 3, bottom: 3 })
            .borderRadius(6)
            .backgroundColor(this.livePalette().primaryBg);
        }
        .width('100%')
        .padding({ left: 14, right: 14, top: 13, bottom: 10 })
        .onClick(() => {
          void this.triggerManualUpdateCheck();
        });

        if (this.availableReleaseHighlights().length > 0) {
          this.RowDivider(14);
          Column({ space: 5 }) {
            ForEach(this.availableReleaseHighlights(), (line: string, index: number) => {
              Row({ space: 8 }) {
                Text('•')
                  .fontSize(scaledFont(13.5, this.store.textSizeIndex))
                  .fontColor(this.livePalette().ink3);
                Text(line)
                  .fontSize(scaledFont(13.5, this.store.textSizeIndex))
                  .lineHeight(scaledFont(19, this.store.textSizeIndex))
                  .fontColor(this.livePalette().ink2)
                  .maxLines(2)
                  .textOverflow({ overflow: TextOverflow.Ellipsis })
                  .layoutWeight(1);
              }
              .width('100%')
              .alignItems(VerticalAlign.Top);
            }, (line: string, index: number) => `${this.availableReleaseVersion()}:${index}:${line}`);
          }
          .width('100%')
          .padding({ left: 14, right: 14, top: 10, bottom: 8 });
        }

        Row({ space: 10 }) {
          if (this.availableReleaseDownloadUrl().length > 0) {
            Column() {
              KettuButton({
                text: this.strings.aboutUpdateDownloadHap,
                icon: 'download',
                buttonStyle: 'primary',
                compact: true,
                palette: this.livePalette(),
                textSizeIndex: this.store.textSizeIndex,
                onTap: (): void => {
                  this.openExternal(this.availableReleaseDownloadUrl());
                },
              });
            }
            .layoutWeight(1);
            Column() {
              KettuButton({
                text: this.strings.aboutUpdateOpenRelease,
                icon: 'external',
                buttonStyle: 'subtle',
                compact: true,
                palette: this.livePalette(),
                textSizeIndex: this.store.textSizeIndex,
                onTap: (): void => {
                  this.openExternal(this.availableReleaseUrl());
                },
              });
            }
            .layoutWeight(1);
          } else {
            Column() {
              KettuButton({
                text: this.strings.aboutUpdateOpenRelease,
                icon: 'external',
                buttonStyle: 'primary',
                compact: true,
                palette: this.livePalette(),
                textSizeIndex: this.store.textSizeIndex,
                onTap: (): void => {
                  this.openExternal(this.availableReleaseUrl());
                },
              });
            }
            .layoutWeight(1);
            Column() {
              KettuButton({
                text: this.strings.aboutUpdateRecheck,
                icon: 'refresh',
                buttonStyle: 'subtle',
                compact: true,
                palette: this.livePalette(),
                textSizeIndex: this.store.textSizeIndex,
                onTap: (): void => {
                  void this.triggerManualUpdateCheck();
                },
              });
            }
            .layoutWeight(1);
          }
        }
        .width('100%')
        .padding({ left: 14, right: 14, top: 4, bottom: 14 });
      }
      .width('100%');
    } else if (this.appUpdate.status === 'upToDate') {
      SettingsCardRow({
        icon: 'refresh',
        title: this.strings.aboutUpToDate,
        subtitle: this.strings.aboutUpToDateHint.replace('%s', `v${getAppVersionName()}`),
        tail: 'chevron',
        palette: this.livePalette(),
        textSizeIndex: this.store.textSizeIndex,
        onTap: (): void => {
          void this.triggerManualUpdateCheck();
        },
      });
    } else if (this.appUpdate.status === 'error') {
      SettingsCardRow({
        icon: 'alert',
        iconTint: this.livePalette().dangerStrong,
        title: this.strings.aboutUpdateFailed,
        subtitle: this.updateErrorMessage(),
        tail: 'chevron',
        palette: this.livePalette(),
        textSizeIndex: this.store.textSizeIndex,
        onTap: (): void => {
          void this.triggerManualUpdateCheck();
        },
      });
    } else {
      SettingsCardRow({
        icon: 'refresh',
        title: this.strings.aboutUpdateCheck,
        subtitle: this.strings.aboutUpdateCheckHint,
        tail: 'chevron',
        palette: this.livePalette(),
        textSizeIndex: this.store.textSizeIndex,
        onTap: (): void => {
          void this.triggerManualUpdateCheck();
        },
      });
    }
  }

  // ============================================================================
  // Dialogs
  // ============================================================================

  // Android EditDeviceNameDialog: title, hint, rounded text field, Cancel / Save.
  @Builder
  private DeviceNameDialog() {
    Stack() {
      Scrim({ tint: this.palette.scrim, onBack: () => {
          this.editingDeviceName = false;
        } });
      Column({ space: 10 }) {
        Text(this.strings.deviceNameDialogTitle)
          .fontSize(scaledFont(18, this.store.textSizeIndex))
          .fontWeight(FontWeight.Medium)
          .fontColor(this.palette.ink)
          .width('100%');
        Text(this.strings.deviceNameDialogHint)
          .fontSize(scaledFont(KettuType.facts.size, this.store.textSizeIndex))
          .lineHeight(scaledFont(KettuType.facts.lineHeight, this.store.textSizeIndex))
          .fontColor(this.palette.ink3)
          .width('100%');
        TextInput({ placeholder: this.defaultDeviceName(), text: this.deviceNameDraft })
          .width('100%')
          .height(44)
          .fontSize(scaledFont(16, this.store.textSizeIndex))
          .fontColor(this.palette.ink)
          .placeholderColor(this.palette.faint)
          .backgroundColor(this.palette.subtle)
          .borderRadius(10)
          .border({ width: 0.5, color: this.palette.line })
          .padding({ left: 12, right: 12 })
          .maxLength(64)
          .margin({ top: 4 })
          .onChange((val: string) => {
            this.deviceNameDraft = val;
          });
        Row() {
          Blank();
          Text(this.strings.actionCancel)
            .fontSize(scaledFont(15, this.store.textSizeIndex))
            .fontColor(this.palette.ink2)
            .padding({ left: 16, right: 16, top: 10, bottom: 10 })
            .onClick(() => {
              this.editingDeviceName = false;
            });
          Text(this.strings.actionSave)
            .fontSize(scaledFont(15, this.store.textSizeIndex))
            .fontWeight(FontWeight.Medium)
            .fontColor(this.palette.control)
            .padding({ left: 16, right: 4, top: 10, bottom: 10 })
            .onClick(() => {
              this.store.setChosenDeviceName(this.deviceNameDraft);
              this.editingDeviceName = false;
              this.toast(this.strings.deviceNameUpdated);
            });
        }
        .width('100%')
        .margin({ top: 8 });
      }
      .width('86%')
      .constraintSize({ maxWidth: 340 })
      .padding({ left: 20, right: 20, top: 20, bottom: 12 })
      .borderRadius(24)
      .backgroundColor(this.palette.card)
      .shadow({ radius: 24, color: '#33000000', offsetY: 8 })
      .onClick(() => {
        // Swallow taps so they never reach the scrim dismiss layer.
      });
    }
    .width('100%')
    .height('100%');
  }

  // Android licenses AlertDialog: library / license rows plus the trademark note.
  @Builder
  private LicensesDialog() {
    Stack() {
      Scrim({ tint: this.palette.scrim, onBack: () => {
          this.showingLicenses = false;
        } });
      Column({ space: 9 }) {
        Text(this.strings.aboutLicenses)
          .fontSize(scaledFont(18, this.store.textSizeIndex))
          .fontWeight(FontWeight.Medium)
          .fontColor(this.palette.ink)
          .width('100%')
          .margin({ bottom: 4 });
        ForEach(this.licenseEntries(), (entry: LicenseEntry) => {
          Row() {
            Text(entry.name)
              .fontSize(scaledFont(KettuType.facts.size, this.store.textSizeIndex))
              .fontWeight(FontWeight.Medium)
              .fontColor(this.palette.ink)
              .layoutWeight(1)
              .maxLines(1)
              .textOverflow({ overflow: TextOverflow.Ellipsis });
            Text(entry.license)
              .fontSize(scaledFont(12, this.store.textSizeIndex))
              .fontFamily(MONO_FONT_FAMILY)
              .fontColor(this.palette.ink3);
          }
          .width('100%');
        }, (entry: LicenseEntry) => entry.name);
        Text(this.strings.aboutTrademarkNote)
          .fontSize(scaledFont(KettuType.tag.size, this.store.textSizeIndex))
          .fontColor(this.palette.faint)
          .width('100%')
          .margin({ top: 4 });
        Row() {
          Blank();
          Text(this.strings.actionDone)
            .fontSize(scaledFont(15, this.store.textSizeIndex))
            .fontWeight(FontWeight.Medium)
            .fontColor(this.palette.control)
            .padding({ left: 16, right: 4, top: 10, bottom: 10 })
            .onClick(() => {
              this.showingLicenses = false;
            });
        }
        .width('100%')
        .margin({ top: 6 });
      }
      .width('86%')
      .constraintSize({ maxWidth: 340 })
      .padding({ left: 20, right: 20, top: 20, bottom: 12 })
      .borderRadius(24)
      .backgroundColor(this.palette.card)
      .shadow({ radius: 24, color: '#33000000', offsetY: 8 })
      .onClick(() => {
        // Swallow taps so they never reach the scrim dismiss layer.
      });
    }
    .width('100%')
    .height('100%');
  }

  private licenseEntries(): LicenseEntry[] {
    return [
      { name: 'OpenHarmony SDK', license: 'Apache-2.0' },
      { name: 'JetBrains Mono & Source Serif 4', license: 'OFL-1.1' },
      { name: 'Hugeicons', license: 'MIT' },
    ];
  }

  private accountLimits(): AccountLimitSummary | null {
    return computeAccountLimits(this.account.reading?.plan, this.account.reading?.usage, this.isZh());
  }

  @Builder
  private SignInCard() {
    if (this.account.status === 'signedIn' && this.account.reading !== null) {
      Column({ space: 14 }) {
        Row({ space: 12 }) {
          AccountAvatar({
            name: accountDisplayName(this.account.reading.account),
            url: this.account.reading.account.avatarUrl ?? '',
            avatarSize: 56,
          });
          Column({ space: 2 }) {
            Text(accountDisplayName(this.account.reading.account))
              .fontSize(scaledFont(18, this.store.textSizeIndex))
              .fontWeight(FontWeight.Bold)
              .fontColor(this.palette.ink)
              .maxLines(1)
              .textOverflow({ overflow: TextOverflow.Ellipsis });

            if (accountHasDistinctName(this.account.reading.account)) {
              Text(this.account.reading.account.email)
                .fontSize(scaledFont(14, this.store.textSizeIndex))
                .fontColor(this.palette.ink3)
                .maxLines(1)
                .textOverflow({ overflow: TextOverflow.Ellipsis });
            }
          }
          .layoutWeight(1)
          .alignItems(HorizontalAlign.Start);

          KettuIcon({ icon: 'chevron-right', iconSize: 16, tint: this.palette.faint });
        }
        .width('100%')
        .alignItems(VerticalAlign.Center);

        if (this.accountLimits() !== null) {
          Row({ space: 16 }) {
            Column() {
              AccountLimitBar({
                title: this.strings.accountDevicesLimit,
                value: this.accountLimits()!.devicesCount,
                fraction: this.accountLimits()!.devicesFraction,
                tone: this.accountLimits()!.devicesTone,
                large: false,
                palette: this.palette,
                textSizeIndex: this.store.textSizeIndex,
              });
            }
            .layoutWeight(1);

            Column() {
              AccountLimitBar({
                title: this.strings.accountCloudStorageLimit,
                value: this.accountLimits()!.storageText,
                fraction: this.accountLimits()!.storageFraction,
                tone: this.accountLimits()!.storageTone,
                large: false,
                palette: this.palette,
                textSizeIndex: this.store.textSizeIndex,
              });
            }
            .layoutWeight(1);
          }
          .width('100%')
          .alignItems(VerticalAlign.Top);
        }

        if (this.account.error.length > 0 && accountMessage(this.account, this.isZh()).length > 0) {
          Text(accountMessage(this.account, this.isZh()))
            .fontSize(scaledFont(KettuType.facts.size, this.store.textSizeIndex))
            .fontColor(this.palette.dangerStrong)
            .width('100%');
        }
        if (this.account.error === 'storage') {
          KettuButton({
            text: this.isZh() ? '清除本机登录信息' : 'Clear saved sign-in',
            buttonStyle: 'subtle', palette: this.palette, textSizeIndex: this.store.textSizeIndex,
            onTap: () => { void accountSession.signOut(); },
          });
        }
      }
      .width('100%')
      .padding(14)
      .borderRadius(16)
      .backgroundColor(this.palette.card)
      .border({ width: 0.5, color: this.palette.line })
      .stateStyles({
        pressed: {
          .backgroundColor(this.palette.hover)
        },
        normal: {
          .backgroundColor(this.palette.card)
        },
      })
      .onClick(() => {
        this.openSub('account');
      });
    } else {
      Column({ space: 12 }) {
        Row({ space: 12 }) {
          Image($r('app.media.startIcon'))
            .width(52)
            .height(52)
            .borderRadius(13);
          Column({ space: 2 }) {
            Text(this.strings.youSignInTitle)
              .fontSize(scaledFont(18, this.store.textSizeIndex))
              .fontWeight(FontWeight.Bold)
              .fontColor(this.palette.ink)
              .maxLines(1)
              .textOverflow({ overflow: TextOverflow.Ellipsis });
            Text(this.strings.youSignInBody)
              .fontSize(scaledFont(14, this.store.textSizeIndex))
              .lineHeight(scaledFont(19.5, this.store.textSizeIndex))
              .fontColor(this.palette.ink3);
          }
          .layoutWeight(1)
          .alignItems(HorizontalAlign.Start);

          KettuIcon({ icon: 'chevron-right', iconSize: 16, tint: this.palette.faint });
        }
        .width('100%')
        .alignItems(VerticalAlign.Center);

        if (accountMessage(this.account, this.isZh()).length > 0) {
          Text(accountMessage(this.account, this.isZh()))
            .fontSize(scaledFont(KettuType.facts.size, this.store.textSizeIndex))
            .fontColor(this.account.error.length > 0 ? this.palette.dangerStrong : this.palette.ink2)
            .width('100%');
        }
        if (this.account.status === 'signingIn') {
          KettuButton({
            text: this.strings.actionCancel,
            buttonStyle: 'subtle', palette: this.palette, textSizeIndex: this.store.textSizeIndex,
            onTap: () => {
              accountSession.cancel();
            },
          });
        }
        if (this.account.error === 'storage') {
          KettuButton({
            text: this.isZh() ? '清除本机登录信息' : 'Clear saved sign-in',
            buttonStyle: 'subtle', palette: this.palette, textSizeIndex: this.store.textSizeIndex,
            onTap: () => { void accountSession.signOut(); },
          });
        }
        if (this.account.error === 'device_limit' || this.account.error === 'revocation') {
          KettuButton({
            text: this.isZh() ? '在 kettu.sh 管理设备' : 'Manage devices on kettu.sh',
            buttonStyle: 'subtle', palette: this.palette, textSizeIndex: this.store.textSizeIndex,
            onTap: () => {
              void openAccountDevices(this.getUIContext().getHostContext(), this.isZh())
                .catch(() => this.toast(this.isZh() ? '无法打开账号网页' : 'Could not open the account page'));
            },
          });
        }
      }
      .width('100%')
      .padding(14)
      .borderRadius(16)
      .backgroundColor(this.palette.card)
      .border({ width: 0.5, color: this.palette.line })
      .stateStyles({
        pressed: {
          .backgroundColor(this.palette.hover)
        },
        normal: {
          .backgroundColor(this.palette.card)
        },
      })
      .onClick(() => {
        if (this.account.status !== 'signingIn') {
          void signInAccount(this.getUIContext().getHostContext(), this.isZh() ? 'zh-CN' : 'en', this.store.chosenDeviceName);
        }
      });
    }
  }

  // GitHub star card with a soft fox-orange radial glow, as YouGitHubStarCard.
  @Builder
  private StarCard() {
    Column({ space: 10 }) {
      Row({ space: 8 }) {
        KettuIcon({ icon: 'github', iconSize: 18, tint: this.palette.ink });
        Text('KettuAI/Kettu')
          .fontSize(scaledFont(KettuType.buttonSmall.size, this.store.textSizeIndex))
          .fontWeight(FontWeight.Medium)
          .fontColor(this.palette.ink)
          .layoutWeight(1);
        Stack() {
          KettuIcon({ icon: 'close', iconSize: 13, tint: this.palette.ink3 });
        }
        .width(26)
        .height(26)
        .borderRadius(13)
        .backgroundColor(this.palette.subtle)
        .onClick(() => {
          this.store.dismissStarPrompt();
        });
      }
      .width('100%');

      Text() {
        Span(this.strings.youStarLead);
        Span(this.strings.youStarAccent).fontColor(this.palette.fox).fontWeight(FontWeight.Medium);
      }
      .width('100%')
      .fontSize(scaledFont(KettuType.body.size, this.store.textSizeIndex))
      .lineHeight(scaledFont(KettuType.body.lineHeight, this.store.textSizeIndex))
      .fontColor(this.palette.ink);

      if (this.store.starHostViaAccount().length > 0) {
        Text(this.strings.starViaAccount.replace('{account}', this.store.starHostViaAccount()))
          .fontSize(scaledFont(12, this.store.textSizeIndex))
          .fontColor(this.palette.ink3)
          .width('100%');
      }

      KettuButton({
        text: this.store.starBusy ? this.strings.starStarring : this.strings.youStarButton,
        icon: 'star',
        palette: this.palette,
        textSizeIndex: this.store.textSizeIndex,
        enabledState: !this.store.starBusy,
        onTap: () => {
          void this.handleStarTap();
        },
      });
    }
    .width('100%')
    .padding(14)
    .borderRadius(16)
    .backgroundColor(this.palette.card)
    .radialGradient({
      center: ['70%', '85%'],
      radius: '75%',
      colors: [['#24FA5615', 0], ['#00FA5615', 1]],
    })
    .border({ width: 0.5, color: this.palette.line });
  }

  // ============================================================================
  // Appearance sub page (Kettu for iOS AppearanceView): color mode as three small phones, text
  // size with a live sample, then reduce motion, the app icon and the language.
  // ============================================================================

  private openThemesPicker(): void {
    if (this.store.hosts.length > 0 && this.onOpenMarketplace !== undefined) {
      this.onOpenMarketplace('installed', 'theme');
      return;
    }
    this.openSub('themeLibrary');
  }

  private async reinstallBrokenActiveTheme(): Promise<void> {
    const notice = themeStore.brokenActiveTheme;
    if (notice === null || notice.marketplace === undefined || this.reinstallingBrokenTheme) return;
    this.reinstallingBrokenTheme = true;
    try {
      const res = await themeStore.installFromMarketplace(this.store, '', notice.marketplace.listingId, true, true);
      if (res.status === 'installed') {
        this.installedThemes = themeStore.installed.slice();
        this.toast(marketplaceStrings(this.strings.language).themeInstalledToast.replace('{name}', notice.name));
      } else if (res.error !== undefined) {
        this.toast(res.error);
      }
    } finally {
      this.reinstallingBrokenTheme = false;
    }
  }

  @Builder
  private AppearanceContent() {
    // 0. Protected broken-theme recovery banner (always built-in Kettu palette)
    if (this.themeBrokenName.length > 0 && themeStore.brokenActiveTheme !== null) {
      ThemeBrokenRecoveryBanner({
        notice: themeStore.brokenActiveTheme,
        isDark: this.isDark,
        lang: this.strings.language,
        textSizeIndex: this.store.textSizeIndex,
        reinstalling: this.reinstallingBrokenTheme,
        onUseKettu: (): void => {
          themeStore.resetToDefault();
          this.installedThemes = themeStore.installed.slice();
        },
        onReinstall: themeStore.brokenActiveTheme.marketplace !== undefined &&
          themeStore.pickConnectedHost(this.store) !== undefined
          ? (): void => { void this.reinstallBrokenActiveTheme(); }
          : undefined,
      });
    }

    // 1. Single streamlined Theme row navigating straight to Marketplace > Installed > Themes
    //    (falling back to offline local installed themes when unpaired).
    Column() {
      SettingsGroupHeader({
        text: providersThemesStrings(this.strings.language).themesSectionTitle,
        palette: this.livePalette(),
        textSizeIndex: this.store.textSizeIndex,
      });
      Column() {
        Row({ space: 12 }) {
          ThemeSwatchPreview({
            light: themeStore.activeTheme() !== null
              ? resolveInstalledThemePreview(themeStore.activeTheme() as InstalledTheme, false)
              : kettuThemePreview(false),
            dark: themeStore.activeTheme() !== null
              ? resolveInstalledThemePreview(themeStore.activeTheme() as InstalledTheme, true)
              : kettuThemePreview(true),
            pinnedMode: this.themePinnedMode,
            swatchWidth: 44,
            swatchHeight: 34,
            cornerRadius: 9,
            frameColor: this.livePalette().line,
            active: false,
          });

          Column({ space: 2 }) {
            Text(providersThemesStrings(this.strings.language).themesSectionTitle)
              .fontSize(scaledFont(KettuType.body.size, this.store.textSizeIndex))
              .fontColor(this.livePalette().ink);
            if (this.themePinnedMode === 'light' || this.themePinnedMode === 'dark') {
              Text(this.themePinnedMode === 'light'
                ? marketplaceStrings(this.strings.language).themeLightOnly
                : marketplaceStrings(this.strings.language).themeDarkOnly)
                .fontSize(scaledFont(12, this.store.textSizeIndex))
                .fontColor(this.livePalette().ink3);
            }
          }
          .alignItems(HorizontalAlign.Start)
          .layoutWeight(1);

          Text(this.selectedThemeName.length > 0
            ? this.selectedThemeName
            : providersThemesStrings(this.strings.language).themeBuiltinName)
            .fontSize(scaledFont(KettuType.body.size, this.store.textSizeIndex))
            .fontColor(this.livePalette().ink3)
            .maxLines(1)
            .textOverflow({ overflow: TextOverflow.Ellipsis })
            .constraintSize({ maxWidth: '42%' });

          KettuIcon({ icon: 'chevron-right', iconSize: 16, tint: this.livePalette().faint });
        }
        .width('100%')
        .padding({ left: 14, right: 14, top: 12, bottom: 12 })
        .alignItems(VerticalAlign.Center)
        .onClick((): void => this.openThemesPicker());
      }
      .groupCard();
    }
    .width('100%');

    // 2. Color mode sketches (theme-aware; clearly labeled when single-mode theme pins the mode)
    Column() {
      Row() {
        Text(this.strings.youColorMode)
          .fontSize(scaledFont(KettuType.section.size + 0.5, this.store.textSizeIndex))
          .fontColor(this.livePalette().ink3)
          .layoutWeight(1);
        if (this.themePinnedMode === 'light' || this.themePinnedMode === 'dark') {
          Text(this.themePinnedMode === 'light'
            ? marketplaceStrings(this.strings.language).themeLightOnly
            : marketplaceStrings(this.strings.language).themeDarkOnly)
            .fontSize(scaledFont(11.5, this.store.textSizeIndex))
            .fontWeight(FontWeight.Medium)
            .fontColor(this.livePalette().ink2)
            .padding({ left: 8, right: 8, top: 2, bottom: 2 })
            .borderRadius(9)
            .backgroundColor(this.livePalette().subtle);
        }
      }
      .width('100%')
      .padding({ left: 6, right: 6, bottom: 7 })
      .alignItems(VerticalAlign.Center);

      Column() {
        Row({ space: 10 }) {
          this.ModeThumb('system');
          this.ModeThumb('light');
          this.ModeThumb('dark');
        }
        .width('100%')
        .padding({ left: 14, right: 14, top: 14, bottom: 12 })
        .opacity(this.themePinnedMode.length > 0 ? 0.65 : 1);
      }
      .groupCard();

      if (this.themePinnedMode === 'light' || this.themePinnedMode === 'dark') {
        SettingsGroupFooter({
          text: this.themePinnedMode === 'light'
          ? marketplaceStrings(this.strings.language).themePinnedLightNote
          : marketplaceStrings(this.strings.language).themePinnedDarkNote,
          palette: this.livePalette(),
          textSizeIndex: this.store.textSizeIndex,
        });
      }
    }
    .width('100%');

    // 3. Reading font preference
    Column() {
      SettingsGroupHeader({
        text: providersThemesStrings(this.strings.language).readingFontSection,
        palette: this.livePalette(),
        textSizeIndex: this.store.textSizeIndex,
      });
      Column({ space: 10 }) {
        Row({ space: 8 }) {
          ForEach(READING_FONT_CHOICES, (choice: ReadingFontChoice) => {
            Button(choice === 'system'
              ? providersThemesStrings(this.strings.language).readingFontSystem
              : choice === 'serif'
                ? providersThemesStrings(this.strings.language).readingFontSerif
                : providersThemesStrings(this.strings.language).readingFontMono)
              .layoutWeight(1)
              .height(36)
              .borderRadius(10)
              .fontSize(scaledFont(13.5, this.store.textSizeIndex))
              .fontFamily(readingFontFamily(choice))
              .fontColor(this.readingFont === choice ? '#FFFFFF' : this.livePalette().ink)
              .backgroundColor(this.readingFont === choice ? this.livePalette().control : this.livePalette().subtle)
              .onClick((): void => this.selectReadingFont(choice));
          }, (choice: ReadingFontChoice): string => choice);
        }
        .width('100%');

        Text(this.strings.textSizeSampleReply)
          .fontSize(scaledFont(14, this.store.textSizeIndex))
          .fontFamily(readingFontFamily(this.readingFont))
          .fontColor(this.livePalette().ink2)
          .width('100%')
          .padding(10)
          .borderRadius(10)
          .backgroundColor(this.livePalette().subtle);
      }
      .padding(12)
      .groupCard();
      SettingsGroupFooter({
        text: providersThemesStrings(this.strings.language).readingFontFooter,
        palette: this.livePalette(),
        textSizeIndex: this.store.textSizeIndex,
      });
    }
    .width('100%');

    Column() {
      this.TextSizeHeader();
      Column({ space: 12 }) {
        this.TextSizeSample();
        this.TextSizeSlider();
      }
      .padding(12)
      .groupCard();
      this.TextSizeFooter();
    }
    .width('100%');

    Column() {
      Column() {
        this.PlanLimitDisplayRow();
        this.RowDivider();
        this.ReduceMotionRow();
        this.RowDivider();
        this.AppIconRow();
        this.RowDivider();
        this.LanguageRow();
      }
      .groupCard();
    }
    .width('100%');
  }

  // Notifications hub (per-computer notification choices + visible Unmute inside each computer)
  @Builder
  private NotificationsContent() {
    Column() {
      SettingsGroupHeader({
        text: providersThemesStrings(this.strings.language).youNotificationsComputersSection,
        palette: this.livePalette(),
        textSizeIndex: this.store.textSizeIndex,
      });
      Column() {
        if (this.store.hosts.length === 0) {
          Text(this.isZh() ? '还没有已配对的电脑' : 'No paired computers yet')
            .fontSize(scaledFont(14, this.store.textSizeIndex))
            .fontColor(this.livePalette().ink3)
            .padding(14)
            .width('100%');
        } else {
          ForEach(this.store.hosts, (host: HostSummary, idx: number) => {
            if (idx > 0) {
              this.RowDivider();
            }
            Row({ space: 12 }) {
              Stack() {
                HostIcon({
                  platform: host.platform,
                  iconSize: 20,
                  tint: host.connection === 'offline' ? this.livePalette().ink3 : this.livePalette().ink,
                });
              }
              .width(24);
              Text(host.name)
                .fontSize(scaledFont(16, this.store.textSizeIndex))
                .fontColor(this.livePalette().ink)
                .layoutWeight(1)
                .maxLines(1)
                .textOverflow({ overflow: TextOverflow.Ellipsis });
              Text(host.connection === 'offline' ? this.strings.connectionOffline : this.strings.youOn)
                .fontSize(scaledFont(13.5, this.store.textSizeIndex))
                .fontColor(this.livePalette().ink3);
              KettuIcon({ icon: 'chevron-right', iconSize: 16, tint: this.livePalette().faint });
            }
            .width('100%')
            .padding({ left: 14, right: 14, top: 13, bottom: 13 })
            .onClick((): void => {
              this.notifHostId = host.id;
              this.openSub('hostNotifications');
            });
          }, (host: HostSummary): string => `notif-${host.id}`);
        }
      }
      .groupCard();
    }
    .width('100%');
  }

  @Builder
  private AppIconCatalogContent() {
    ForEach(APP_ICON_GROUPS, (groupKey: AppIconGroup) => {
      Column() {
        SettingsGroupHeader({
          text: this.appIconGroupTitle(groupKey),
          palette: this.livePalette(),
          textSizeIndex: this.store.textSizeIndex,
        });
        Column() {
          Flex({ wrap: FlexWrap.Wrap, justifyContent: FlexAlign.Start }) {
            ForEach(APP_ICON_CATALOG.filter((opt: AppIconOption): boolean => opt.group === groupKey),
              (opt: AppIconOption) => {
                Column({ space: 6 }) {
                  Stack({ alignContent: Alignment.TopEnd }) {
                    Image(opt.preview)
                      .width(56)
                      .height(56)
                      .borderRadius(14)
                      .border({
                        width: this.selectedAppIcon.id === opt.id ? 2 : 0.75,
                        color: this.selectedAppIcon.id === opt.id ? this.livePalette().control : this.livePalette().line,
                      });

                    if (this.selectedAppIcon.id === opt.id) {
                      Stack() {
                        KettuIcon({ icon: 'check', iconSize: 10, tint: '#FFFFFF' });
                      }
                      .width(18)
                      .height(18)
                      .borderRadius(9)
                      .backgroundColor(this.livePalette().control)
                      .margin({ top: -4, right: -4 });
                    }
                  }
                  .width(56)
                  .height(56);

                  Text(this.isZh() ? opt.nameZh : opt.nameEn)
                    .fontSize(scaledFont(12, this.store.textSizeIndex))
                    .fontWeight(this.selectedAppIcon.id === opt.id ? 600 : FontWeight.Normal)
                    .fontColor(this.livePalette().ink)
                    .maxLines(1)
                    .textOverflow({ overflow: TextOverflow.Ellipsis });
                }
                .width(groupKey === 'curled' ? '50%' : '33.3%')
                .alignItems(HorizontalAlign.Center)
                .padding({ top: 10, bottom: 10 })
                .onClick((): void => {
                  void this.selectAppIcon(opt);
                });
              }, (opt: AppIconOption): string => opt.id);
          }
          .width('100%');
        }
        .padding({ left: 8, right: 8, top: 6, bottom: 6 })
        .groupCard();
      }
      .width('100%');
    }, (groupKey: string): string => groupKey);

    SettingsGroupFooter({
      text: canChangeAppIcon()
        ? providersThemesStrings(this.strings.language).appIconNote
        : providersThemesStrings(this.strings.language).appIconNeedsUpdate,
      palette: this.livePalette(),
      textSizeIndex: this.store.textSizeIndex,
    });
  }

  @Builder
  private PlanLimitDisplayRow() {
    Row({ space: 12 }) {
      Stack() {
        KettuIcon({ icon: 'usage', iconSize: 20, tint: this.palette.iconInk });
      }
      .width(24);
      Text(this.strings.youPlanLimitDisplay)
        .fontSize(scaledFont(16, this.store.textSizeIndex))
        .fontColor(this.palette.ink)
        .maxLines(1)
        .textOverflow({ overflow: TextOverflow.Ellipsis })
        .layoutWeight(1);
      Row({ space: 2 }) {
        this.PlanLimitModeChip('used', this.strings.planLimitUsed);
        this.PlanLimitModeChip('left', this.strings.planLimitLeft);
      }
      .padding(2)
      .borderRadius(9)
      .backgroundColor(this.palette.subtle);
    }
    .width('100%')
    .padding({ left: 14, right: 14, top: 11, bottom: 11 });
  }

  @Builder
  private PlanLimitModeChip(mode: PlanLimitDisplayMode, label: string) {
    Text(label)
      .fontSize(scaledFont(12.5, this.store.textSizeIndex))
      .fontWeight(this.store.planLimitDisplayMode === mode ? FontWeight.Medium : FontWeight.Regular)
      .fontColor(this.store.planLimitDisplayMode === mode ? this.palette.ink : this.palette.ink3)
      .padding({ left: 10, right: 10, top: 5, bottom: 5 })
      .borderRadius(7)
      .backgroundColor(this.store.planLimitDisplayMode === mode ? this.palette.card : Color.Transparent)
      .onClick(() => {
        this.store.setPlanLimitDisplayMode(mode);
      });
  }

  // ============================================================================
  // Input preferences sub page (Kettu for iOS InputSettingsView)
  // ============================================================================

  @Builder
  private InputContent() {
    Column() {
      Column() {
        Row({ space: 12 }) {
          Column({ space: 2 }) {
            Text(this.strings.inputReturnToSend)
              .fontSize(scaledFont(16, this.store.textSizeIndex))
              .fontColor(this.palette.ink);
            Text(this.strings.inputReturnToSendNote)
              .fontSize(scaledFont(12.5, this.store.textSizeIndex))
              .lineHeight(scaledFont(17, this.store.textSizeIndex))
              .fontColor(this.palette.ink3);
          }
          .alignItems(HorizontalAlign.Start)
          .layoutWeight(1);
          Toggle({ type: ToggleType.Switch, isOn: this.store.returnToSend })
            .selectedColor(this.palette.switchOn)
            .onChange((on: boolean) => {
              this.store.setReturnToSend(on);
            });
        }
        .width('100%')
        .padding({ left: 14, right: 14, top: 13, bottom: 13 });
      }
      .groupCard();
    }
    .width('100%');

    Column() {
      SettingsGroupHeader({
        text: this.strings.inputWhileRunningHeader,
        palette: this.livePalette(),
        textSizeIndex: this.store.textSizeIndex,
      });
      Column() {
        SettingsChoiceRow({
          title: this.strings.inputModeQueue,
          subtitle: this.strings.inputModeQueueSub,
          selected: this.store.runningSendMode === 'queue',
          palette: this.livePalette(),
          textSizeIndex: this.store.textSizeIndex,
          onTap: (): void => { this.store.setRunningSendMode('queue'); },
        });
        this.RowDivider(14);
        SettingsChoiceRow({
          title: this.strings.inputModeSteer,
          subtitle: this.strings.inputModeSteerSub,
          selected: this.store.runningSendMode === 'steer',
          palette: this.livePalette(),
          textSizeIndex: this.store.textSizeIndex,
          onTap: (): void => { this.store.setRunningSendMode('steer'); },
        });
      }
      .groupCard();
      SettingsGroupFooter({
        text: this.strings.inputDeviceLocalFooter,
        palette: this.livePalette(),
        textSizeIndex: this.store.textSizeIndex,
      });
    }
    .width('100%');

    Column() {
      SettingsGroupHeader({
        text: this.strings.repliesPicturesHeader,
        palette: this.livePalette(),
        textSizeIndex: this.store.textSizeIndex,
      });
      Column() {
        Row({ space: 12 }) {
          Text(this.strings.repliesShowRisky)
            .fontSize(scaledFont(16, this.store.textSizeIndex))
            .fontColor(this.palette.ink)
            .layoutWeight(1);
          Toggle({ type: ToggleType.Switch, isOn: this.store.showsRiskyPictures })
            .selectedColor(this.palette.switchOn)
            .onChange((on: boolean) => {
              this.store.setShowsRiskyPictures(on);
            });
        }
        .width('100%')
        .padding({ left: 14, right: 14, top: 13, bottom: 13 });
      }
      .groupCard();
      SettingsGroupFooter({
        text: this.strings.repliesShowRiskyFooter,
        palette: this.livePalette(),
        textSizeIndex: this.store.textSizeIndex,
      });
    }
    .width('100%');
  }

  // ============================================================================
  // What's New sub page (Kettu for iOS WhatsNewView)
  // ============================================================================

  @Builder
  private WhatsNewContent() {
    ForEach(HARMONY_RELEASES, (release: ReleaseNoteEntry) => {
      Column({ space: 10 }) {
        Row({ space: 8 }) {
          Text(`v${release.version}`)
            .fontSize(scaledFont(16.5, this.store.textSizeIndex))
            .fontWeight(FontWeight.Medium)
            .fontFamily(MONO_FONT_FAMILY)
            .fontColor(this.palette.ink);
          if (release.version === getAppVersionName()) {
            Text(this.strings.whatsNewThisVersion)
              .fontSize(scaledFont(11.5, this.store.textSizeIndex))
              .fontWeight(FontWeight.Medium)
              .fontColor(this.palette.control)
              .padding({ left: 7, right: 7, top: 2, bottom: 2 })
              .borderRadius(6)
              .backgroundColor(this.palette.controlTint);
          }
          Blank();
          Text(release.date)
            .fontSize(scaledFont(12.5, this.store.textSizeIndex))
            .fontColor(this.palette.ink3);
        }
        .width('100%');

        Column({ space: 6 }) {
          ForEach(this.isZh() ? release.itemsZh : release.itemsEn, (bullet: string) => {
            Row({ space: 8 }) {
              Text('•')
                .fontSize(scaledFont(14, this.store.textSizeIndex))
                .fontColor(this.palette.ink3);
              Text(bullet)
                .fontSize(scaledFont(14, this.store.textSizeIndex))
                .lineHeight(scaledFont(20, this.store.textSizeIndex))
                .fontColor(this.palette.ink2)
                .layoutWeight(1);
            }
            .width('100%')
            .alignItems(VerticalAlign.Top);
          }, (bullet: string) => `${release.version}:${bullet}`);
        }
        .width('100%');
      }
      .width('100%')
      .padding(14)
      .groupCard();
    }, (release: ReleaseNoteEntry) => release.version);

    Column() {
      Column() {
        SettingsCardRow({
          icon: 'github',
          title: this.strings.whatsNewEveryRelease,
          value: 'GitHub',
          tail: 'external',
          palette: this.livePalette(),
          textSizeIndex: this.store.textSizeIndex,
          onTap: (): void => {
            this.openExternal(KETTU_GITHUB_RELEASES_URL);
          },
        });
      }
      .groupCard();
    }
    .width('100%');
  }

  // The section title with what the size follows on the trailing side, or the way back to it.
  @Builder
  private TextSizeHeader() {
    Row() {
      Text(this.strings.settingsTextSize)
        .fontSize(scaledFont(KettuType.section.size + 0.5, this.store.textSizeIndex))
        .fontColor(this.palette.ink3)
        .layoutWeight(1);
      if (this.store.textSizeFollowsSystem) {
        Text(this.strings.textSizeAsInSystem.replace('%s', textSizeStepName(this.strings.language, systemScaleStepIndex(this.systemFontScale))))
          .fontSize(scaledFont(KettuType.section.size + 0.5, this.store.textSizeIndex))
          .fontColor(this.palette.ink3);
      } else {
        Text(this.strings.textSizeUseSystem)
          .fontSize(scaledFont(KettuType.section.size + 0.5, this.store.textSizeIndex))
          .fontColor(this.palette.control)
          .onClick(() => {
            this.store.followSystemTextSize();
            this.placeSlider();
          });
      }
    }
    .width('100%')
    .padding({ left: 6, right: 6, bottom: 7 });
  }

  @Builder
  private TextSizeFooter() {
    Text(this.strings.textSizeFooter)
      .fontSize(scaledFont(12, this.store.textSizeIndex))
      .lineHeight(scaledFont(17, this.store.textSizeIndex))
      .fontColor(this.palette.faint)
      .padding({ left: 12, right: 12, top: 8 })
      .width('100%');
  }

  // A sent message and a reply at the size Kettu shows them now, as TextSizeSample on iOS.
  @Builder
  private TextSizeSample() {
    Column({ space: 9 }) {
      Row() {
        Blank();
        Column() {
          MarkdownText({
            blocks: parseMarkdown(this.strings.textSizeSampleUser),
            user: true,
            palette: this.palette,
            language: this.strings.language,
            textSizeIndex: this.store.textSizeIndex,
          });
        }
        .padding({ left: 12, right: 12, top: 7, bottom: 7 })
        .borderRadius(18)
        .backgroundColor(this.palette.card)
        .border({ width: 0.5, color: this.palette.line });
      }
      .width('100%');
      MarkdownText({
        blocks: parseMarkdown(this.strings.textSizeSampleReply),
        palette: this.palette,
        language: this.strings.language,
        textSizeIndex: this.store.textSizeIndex,
      });
    }
    .width('100%')
    .alignItems(HorizontalAlign.Start)
    .padding(12)
    .borderRadius(12)
    .backgroundColor(this.palette.subtle);
  }

  @Builder
  private TextSizeSlider() {
    Row({ space: 12 }) {
      Text('A')
        .fontSize(13)
        .fontColor(this.palette.ink3);
      Slider({ value: this.sliderPos, min: 0, max: TEXT_SCALE_STEPS.length - 1, step: 1 })
        .layoutWeight(1)
        .selectedColor(this.palette.control)
        .onChange((val: number, mode: SliderChangeMode) => {
          this.sliderPos = Math.round(val);
          if (mode === SliderChangeMode.End || mode === SliderChangeMode.Click) {
            this.store.pinTextSize(Math.round(val));
          }
        });
      Text('A')
        .fontSize(20)
        .fontColor(this.palette.ink3);
    }
    .width('100%')
    .padding({ left: 4, right: 4 });
  }

  // HarmonyOS has no system reduce-motion switch an app can read, so this one is the app's own.
  @Builder
  private ReduceMotionRow() {
    Row({ space: 12 }) {
      Stack() {
        KettuIcon({ icon: 'activity', iconSize: 20, tint: this.palette.iconInk });
      }
      .width(24);
      Text(this.strings.reduceMotion)
        .fontSize(scaledFont(16, this.store.textSizeIndex))
        .fontColor(this.palette.ink)
        .maxLines(1)
        .textOverflow({ overflow: TextOverflow.Ellipsis })
        .layoutWeight(1);
      Toggle({ type: ToggleType.Switch, isOn: this.store.reduceMotion })
        .selectedColor(this.palette.switchOn)
        .onChange((on: boolean) => {
          this.store.setReduceMotion(on);
        });
    }
    .width('100%')
    .padding({ left: 14, right: 14, top: 13, bottom: 13 });
  }

  @Builder
  private AppIconRow() {
    Row({ space: 12 }) {
      Stack() {
        KettuIcon({ icon: 'apps', iconSize: 20, tint: this.livePalette().iconInk });
      }
      .width(24);
      Text(this.strings.youAppIcon)
        .fontSize(scaledFont(16, this.store.textSizeIndex))
        .fontColor(this.livePalette().ink)
        .layoutWeight(1);
      Image(this.selectedAppIcon.preview)
        .width(22)
        .height(22)
        .borderRadius(6)
        .border({ width: 0.5, color: this.livePalette().line });
      Text(this.isZh() ? this.selectedAppIcon.nameZh : this.selectedAppIcon.nameEn)
        .fontSize(scaledFont(14, this.store.textSizeIndex))
        .fontColor(this.livePalette().ink2);
      KettuIcon({ icon: 'chevron-right', iconSize: 16, tint: this.livePalette().faint });
    }
    .width('100%')
    .padding({ left: 14, right: 14, top: 13, bottom: 13 })
    .stateStyles({
      pressed: {
        .backgroundColor(this.livePalette().hover)
      },
      normal: {
        .backgroundColor(Color.Transparent)
      },
    })
    .onClick(() => {
      this.openSub('appIcon');
    });
  }

  @Builder
  private LanguageRow() {
    Row({ space: 12 }) {
      Stack() {
        KettuIcon({ icon: 'language', iconSize: 20, tint: this.palette.iconInk });
      }
      .width(24);
      Text(this.strings.settingsLanguage)
        .fontSize(scaledFont(16, this.store.textSizeIndex))
        .fontColor(this.palette.ink)
        .layoutWeight(1);
      Text(this.languageLabel(this.store.languagePreference))
        .fontSize(scaledFont(14, this.store.textSizeIndex))
        .fontColor(this.palette.ink2)
        .maxLines(1);
      KettuIcon({ icon: 'chevron-right', iconSize: 16, tint: this.palette.faint });
    }
    .width('100%')
    .padding({ left: 14, right: 14, top: 13, bottom: 13 })
    .stateStyles({
      pressed: {
        .backgroundColor(this.palette.hover)
      },
      normal: {
        .backgroundColor(Color.Transparent)
      },
    })
    .onClick(() => {
      this.openSub('language');
    });
  }

  // ============================================================================
  // Color mode previews (iOS AppearanceView.mode + PhonePreview): a small sketch of Home in each
  // mode, System split diagonally into light and dark, the chosen one ringed and checked.
  // ============================================================================

  @Builder
  private ModeThumb(kind: ThemePreference) {
    Column({ space: 9 }) {
      Column() {
        Column() {
          Column() {
            this.PhonePreviewContent(kind);
          }
          .width('100%')
          .aspectRatio(0.82)
          .borderRadius(13)
          .clip(true)
          .border({ width: 0.5, color: this.palette.lineStrong })
          .onAreaChange((_oldArea, newArea) => {
            if (typeof newArea.width === 'number' && kind === 'system') {
              this.previewWidth = newArea.width as number;
            }
          });
        }
        .padding(1.5)
        .borderRadius(15)
        .border({ width: 2, color: this.store.themePreference === kind ? this.palette.control : Color.Transparent });
      }
      .width('100%')
      .padding(5)
      .borderRadius(22)
      .backgroundColor(this.store.themePreference === kind ? this.palette.controlTint : Color.Transparent);

      Row({ space: 4 }) {
        if (this.store.themePreference === kind) {
          KettuIcon({ icon: 'check', iconSize: 15, tint: this.palette.control });
        }
        Text(this.themeLabel(kind))
          .fontSize(scaledFont(14, this.store.textSizeIndex))
          .fontWeight(FontWeight.Medium)
          .fontColor(this.store.themePreference === kind ? this.palette.ink : this.palette.ink2);
      }
      .height(20);
    }
    .layoutWeight(1)
    .onClick(() => {
      this.store.setThemePreference(kind);
    });
  }

  @Builder
  private PhonePreviewContent(kind: ThemePreference) {
    if (kind === 'system') {
      Stack() {
        this.PhoneSketch(false);
        // System: the lower-right triangle of the diagonal from the top right corner is dark.
        Column() {
          this.PhoneSketch(true);
        }
        .width('100%')
        .height('100%')
        .clipShape(new PathShape({ commands: this.diagonalPath() }));
      }
      .width('100%')
      .height('100%');
    } else {
      this.PhoneSketch(kind === 'dark');
    }
  }

  // The triangle commands. PathShape coordinates land in px, so the measured vp box scales by
  // the display density (height follows the fixed aspect ratio of width/0.82).
  private diagonalPath(): string {
    let density = 1;
    try {
      density = Math.max(1, display.getDefaultDisplaySync().densityPixels);
    } catch {
      density = 1;
    }
    const w = Math.max(1, this.previewWidth) * density;
    const h = w / 0.82;
    return `M ${w} 0 L ${w} ${h} L 0 ${h} Z`;
  }

  @Builder
  private PhoneSketch(dark: boolean) {
    Stack({ alignContent: Alignment.Bottom }) {
      Column() {
        Row({ space: 4 }) {
          Column()
            .width(11)
            .height(11)
            .borderRadius(6)
            .backgroundColor(resolvePalette(dark).ink);
          Row()
            .width(34)
            .height(11)
            .borderRadius(6)
            .backgroundColor(resolvePalette(dark).subtle);
        }
        Row()
          .width('62%')
          .height(6)
          .borderRadius(3)
          .backgroundColor(resolvePalette(dark).ink)
          .margin({ top: 10 });
        ForEach([0, 1, 2], (index: number) => {
          Row({ space: 5 }) {
            Column()
              .width(10)
              .height(10)
              .borderRadius(5)
              .backgroundColor(index === 0 ? resolvePalette(dark).fox : resolvePalette(dark).subtle);
            Column({ space: 4 }) {
              Row()
                .width('100%')
                .height(4)
                .borderRadius(2)
                .backgroundColor(resolvePalette(dark).ink3);
              Row()
                .width('100%')
                .height(3)
                .borderRadius(2)
                .backgroundColor(resolvePalette(dark).subtle);
            }
            .width(index === 2 ? '52%' : '86%')
            .alignItems(HorizontalAlign.Start);
          }
          .width('100%')
          .margin({ top: 8 });
        }, (index: number) => `${index}${dark ? 'd' : 'l'}:${this.themeRev}`);
      }
      .width('100%')
      .height('100%')
      .alignItems(HorizontalAlign.Start)
      .padding({ left: 10, right: 10, top: 11, bottom: 30 })
      .backgroundColor(resolvePalette(dark).app);

      Row({ space: 9 }) {
        Row()
          .layoutWeight(1)
          .height(15)
          .borderRadius(8)
          .backgroundColor(resolvePalette(dark).card)
          .border({ width: 0.5, color: resolvePalette(dark).line });
        Column()
          .width(15)
          .height(15)
          .borderRadius(8)
          .backgroundColor(resolvePalette(dark).control);
      }
      .width('100%')
      .padding({ left: 10, right: 10, bottom: 9 });
    }
    .width('100%')
    .height('100%')
    .clip(true);
  }

  @Builder
  private LanguageContent() {
    Column() {
      Column() {
        SettingsChoiceRow({
          title: this.strings.languageSystem,
          selected: this.store.languagePreference === 'system',
          palette: this.livePalette(),
          textSizeIndex: this.store.textSizeIndex,
          onTap: (): void => {
            this.store.setLanguagePreference('system');
          },
        });
        this.RowDivider(14);
        SettingsChoiceRow({
          title: '简体中文',
          selected: this.store.languagePreference === 'zh-CN',
          palette: this.livePalette(),
          textSizeIndex: this.store.textSizeIndex,
          onTap: (): void => {
            this.store.setLanguagePreference('zh-CN');
          },
        });
        this.RowDivider(14);
        SettingsChoiceRow({
          title: 'English',
          selected: this.store.languagePreference === 'en',
          palette: this.livePalette(),
          textSizeIndex: this.store.textSizeIndex,
          onTap: (): void => {
            this.store.setLanguagePreference('en');
          },
        });
      }
      .groupCard();
      SettingsGroupFooter({
        text: this.strings.languageFooter,
        palette: this.livePalette(),
        textSizeIndex: this.store.textSizeIndex,
      });
    }
    .width('100%');
  }

  @Styles
  groupCard() {
    .width('100%')
    .borderRadius(15)
    .backgroundColor(this.palette.card)
    .border({ width: 0.5, color: this.palette.line })
    .clip(true)
  }

  @Builder
  private RowDivider(indent: number = 48) {
    Divider()
      .color(this.palette.lineSubtle)
      .strokeWidth(0.5)
      .margin({ left: indent });
  }
}

// Section header over a rounded hairline card. A component, not a builder: a builder draws the text it was first
// called with and keeps it when the language changes.
@Component
struct SettingsGroupHeader {
  @Prop text: string = '';
  @Prop palette: ThemePalette;
  @Prop textSizeIndex: number = 2;

  build() {
    Text(this.text)
      .fontSize(scaledFont(KettuType.section.size + 0.5, this.textSizeIndex))
      .fontColor(this.palette.ink3)
      .padding({ left: 6, right: 6, bottom: 7 })
      .width('100%');
  }
}

// Small note centered under the card.
@Component
struct SettingsGroupFooter {
  @Prop text: string = '';
  @Prop palette: ThemePalette;
  @Prop textSizeIndex: number = 2;

  build() {
    Text(this.text)
      .fontSize(scaledFont(12, this.textSizeIndex))
      .lineHeight(scaledFont(17, this.textSizeIndex))
      .fontColor(this.palette.faint)
      .textAlign(TextAlign.Center)
      .padding({ left: 12, right: 12, top: 8 })
      .width('100%');
  }
}

// Reactive settings row component (replaces pass-by-value @Builder rows so @Observed / @StorageLink
// updates such as device name changes redraw immediately while the parent stays mounted).
@Component
struct SettingsCardRow {
  @Prop icon: string = '';
  @Prop iconTint: string = '';
  @Prop title: string = '';
  @Prop subtitle: string = '';
  @Prop value: string = '';
  @Prop expandValue: boolean = false;
  @Prop tail: 'chevron' | 'external' | 'none' = 'chevron';
  @Prop palette: ThemePalette;
  @Prop textSizeIndex: number = 2;
  onTap: () => void = () => {};

  build() {
    Row({ space: 12 }) {
      Stack() {
        KettuIcon({
          icon: this.icon,
          iconSize: 20,
          tint: this.iconTint.length > 0 ? this.iconTint : this.palette.iconInk,
        });
      }
      .width(24);
      Column({ space: 2 }) {
        Text(this.title)
          .fontSize(scaledFont(16, this.textSizeIndex))
          .fontColor(this.palette.ink)
          .maxLines(1)
          .textOverflow({ overflow: TextOverflow.Ellipsis });
        if (this.subtitle.length > 0) {
          Text(this.subtitle)
            .fontSize(scaledFont(12.5, this.textSizeIndex))
            .lineHeight(scaledFont(17, this.textSizeIndex))
            .fontColor(this.palette.ink3)
            .maxLines(2)
            .textOverflow({ overflow: TextOverflow.Ellipsis });
        }
      }
      .alignItems(HorizontalAlign.Start)
      .layoutWeight(this.expandValue ? 0 : 1);
      if (this.value.length > 0) {
        Text(this.value)
          .fontSize(scaledFont(14, this.textSizeIndex))
          .fontColor(this.palette.ink2)
          .maxLines(1)
          .textOverflow({ overflow: TextOverflow.Ellipsis })
          .textAlign(TextAlign.End)
          .layoutWeight(this.expandValue ? 1 : 0)
          .constraintSize({ maxWidth: this.expandValue ? '100%' : '40%' });
      }
      if (this.tail === 'chevron') {
        KettuIcon({ icon: 'chevron-right', iconSize: 16, tint: this.palette.faint });
      } else if (this.tail === 'external') {
        KettuIcon({ icon: 'external', iconSize: 14, tint: this.palette.faint });
      }
    }
    .width('100%')
    .padding({ left: 14, right: 14, top: 13, bottom: 13 })
    .stateStyles({
      pressed: {
        .backgroundColor(this.palette.hover)
      },
      normal: {
        .backgroundColor(Color.Transparent)
      },
    })
    .onClick(() => {
      this.onTap();
    });
  }
}

@Component
struct SettingsChoiceRow {
  @Prop title: string = '';
  @Prop subtitle: string = '';
  @Prop selected: boolean = false;
  @Prop palette: ThemePalette;
  @Prop textSizeIndex: number = 2;
  onTap: () => void = () => {};

  build() {
    Row({ space: 12 }) {
      Column({ space: 2 }) {
        Text(this.title)
          .fontSize(scaledFont(16, this.textSizeIndex))
          .fontColor(this.palette.ink);
        if (this.subtitle.length > 0) {
          Text(this.subtitle)
            .fontSize(scaledFont(12.5, this.textSizeIndex))
            .lineHeight(scaledFont(17, this.textSizeIndex))
            .fontColor(this.palette.ink3);
        }
      }
      .alignItems(HorizontalAlign.Start)
      .layoutWeight(1);
      if (this.selected) {
        KettuIcon({ icon: 'check', iconSize: 18, tint: this.palette.control });
      }
    }
    .width('100%')
    .padding({ left: 14, right: 14, top: this.subtitle.length > 0 ? 13 : 14, bottom: this.subtitle.length > 0 ? 13 : 14 })
    .onClick(() => {
      this.onTap();
    });
  }
}
