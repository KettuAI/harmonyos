// Instant English & Simplified Chinese localization table for Kettu for HarmonyOS.

export type AppLanguage = 'en' | 'zh-CN';

export interface KettuStrings {
  language: AppLanguage;
  // Tabs & Navigation
  tabSessions: string;
  tabBots: string;
  tabArtifacts: string;
  tabUsage: string;
  navHosts: string;
  navSettings: string;
  newSession: string;
  back: string;

  // Welcome & Pairing
  welcomeTagline: string;
  welcomeSubtitle: string;
  pairComputer: string;
  tryDemo: string;
  pairTitle: string;
  pairScanQr: string;
  pairPasteLink: string;
  pairLinkPlaceholder: string;
  pairConnect: string;
  pairInvalidLink: string;
  pairVerifying: string;
  pairCodeHint: string;
  pairDone: string;
  connecting: string;
  pairFailed: string;
  chatFailed: string;
  sendFailed: string;
  pendingOnHost: string;
  retry: string;
  agent: string;
  projectPath: string;
  noAgents: string;
  noOnlineHost: string;
  demoCreate: string;

  // Onboarding (Kettu for Android WelcomeScreen)
  onbWelcomeTitle: string;
  onbWelcomeSubtitle: string;
  onbAnyNetwork: string;
  onbEncrypted: string;
  onbSignIn: string;
  onbContinueLocal: string;
  onbFooter: string;
  onbGreeting: string;
  languageSystem: string;
  onbRemoteAccess: string;
  onbPairTitle: string;
  onbPairBody: string;
  onbScanCode: string;
  onbPasteLink: string;
  onbPaste: string;
  onbPairComputer: string;
  onbSkip: string;
  onbLocalNoPush: string;
  onbInvalidCode: string;

  // Inbox
  searchPlaceholder: string;
  allComputers: string;
  sectionNeedsYou: string;
  sectionRunning: string;
  sectionRecent: string;
  emptyInboxTitle: string;
  emptyInboxSubtitle: string;
  demoBanner: string;

  // Session Thread & Composer
  approvalAllow: string;
  approvalDeny: string;
  approvalResolved: string;
  questionSubmit: string;
  questionSubmitted: string;
  composerPlaceholder: string;
  composerSend: string;
  composerQueue: string;
  composerStop: string;
  queuedLabel: string;
  contextLabel: string;

  // Hosts
  hostsTitle: string;
  addComputer: string;
  connectionDirect: string;
  connectionRelay: string;
  connectionOffline: string;
  unpairHost: string;

  // Preview Tabs
  botsSubtitle: string;
  artifactsSubtitle: string;
  usageSubtitle: string;
  planLimitsHeader: string;
  resetsInPrefix: string;

  // Settings
  settingsAppearance: string;
  themeSystem: string;
  themeLight: string;
  themeDark: string;
  settingsLanguage: string;
  settingsTextSize: string;
  settingsConnection: string;
  settingsRelayUrl: string;
  settingsOfflineDemo: string;
  settingsAbout: string;
  settingsEncryptionNote: string;

  // Home shell & You screen (Kettu for Android HomeScreen / YouScreen)
  greetMorning: string;
  greetAfternoon: string;
  greetEvening: string;
  greetLate: string;
  homeNeedYou: string;
  homeRunning: string;
  homeReady: string;
  homeNothing: string;
  homeNoSessions: string;
  homeNoComputers: string;
  homeAllCount: string;
  homeNoProject: string;
  homeConnectFirst: string;
  homeConnectFirstBody: string;
  homeNow: string;
  homeMinutes: string;
  homeDays: string;
  homeHoursAgo: string;
  navOverview: string;
  navSearch: string;
  navAccount: string;

  // Overview screen (Kettu for Android OverviewScreen / iOS Overview): Inbox / Flow / Timeline modes
  ovModeInbox: string;
  ovModeFlow: string;
  ovModeTimeline: string;
  ovChipAll: string;
  ovNeedsYou: string;
  ovReady: string;
  ovRunning: string;
  ovStopped: string;
  ovAllDone: string;
  ovStepsSuffix: string;
  ovEarlierWindow: string;
  ovNow: string;
  ovHoursShort: string;
  ovMinutesShort: string;
  ovSecondsShort: string;
  ovCollapsedRunning: string;
  ovCollapsedStopped: string;
  ovCaughtUpTitle: string;
  ovCaughtUpBody: string;
  ovEmptyTitle: string;
  ovEmptyBody: string;
  ovMore: string;
  sessionActionFailed: string;
  youTitle: string;
  youSignInTitle: string;
  youSignInBody: string;
  youSignInButton: string;
  youLocalMode: string;
  youStarLead: string;
  youStarAccent: string;
  youStarButton: string;
  youComputers: string;
  youAddComputer: string;
  youThisDevice: string;
  youName: string;
  youNotifications: string;
  youAppIcon: string;
  youSecurity: string;
  youStorage: string;
  youConnection: string;
  youRelay: string;
  youNeedsAccount: string;
  youAboutSupport: string;
  youReport: string;
  youHelp: string;
  youWhatsNew: string;
  youAbout: string;
  youColorMode: string;
  youOn: string;
  youOff: string;

  // Device name dialog & About page (Kettu for Android EditDeviceNameDialog / AboutSettingsSubScreen)
  deviceNameDialogTitle: string;
  deviceNameDialogHint: string;
  deviceNameUpdated: string;
  actionSave: string;
  actionCancel: string;
  actionDone: string;
  actionCopied: string;
  aboutTitle: string;
  aboutAppLine: string;
  aboutSoftwareUpdate: string;
  aboutUpToDate: string;
  aboutUpToDateHint: string;
  aboutWebsite: string;
  aboutPrivacy: string;
  aboutLicenses: string;
  aboutTrademarkNote: string;
  aboutDiagnostics: string;
  aboutDiagnosticsNote: string;
  aboutCopyDiagnostics: string;

  // New session composer & menus (Kettu for iOS NewSessionView / ModelMenu / ModeMenu)
  nsDescribeTask: string;
  nsNoComputer: string;
  nsNoProject: string;
  nsLocal: string;
  nsPermissionMode: string;
  nsModel: string;
  nsSpeed: string;
  nsQuality: string;
  nsCost: string;
  nsMoreModels: string;
  nsSearchModels: string;
  nsNoModelsMatch: string;
  nsSwitchAgent: string;
  nsAgentsOn: string;
  nsVaries: string;
  nsStartSession: string;
  nsStartFailed: string;
  nsClose: string;
  nsGreetMorning: string;
  nsGreetAfternoon: string;
  nsGreetEvening: string;
  nsGreetLate: string;
  nsHiKettu: string;
  nsFrom: string;
}

const EN_STRINGS: KettuStrings = {
  tabSessions: 'Sessions',
  tabBots: 'Bots',
  tabArtifacts: 'Artifacts',
  tabUsage: 'Usage',
  navHosts: 'Computers',
  navSettings: 'Settings',
  newSession: 'New session',
  language: 'en',
  back: 'Back',

  welcomeTagline: 'Beauty is productivity.',
  welcomeSubtitle:
    'Reach Claude Code, Codex, OpenCode, Pi, and 44 more coding agents on your computers — end-to-end encrypted.',
  pairComputer: 'Pair a computer',
  tryDemo: 'Try offline demo',
  pairTitle: 'Add computer',
  pairScanQr: 'Scan QR code',
  pairPasteLink: 'Or paste a pairing link from Kettu › Settings › Remote access › Add device',
  pairLinkPlaceholder: 'https://kettu.sh/pair#...',
  pairConnect: 'Connect & verify',
  pairInvalidLink: 'Not a valid Kettu pairing link.',
  pairVerifying: 'Confirm this 6-digit code on your computer',
  pairCodeHint: 'Noise IKpsk1 handshake verified. Approve this HarmonyOS device on your computer to finish pairing.',
  pairDone: 'Codes match',
  connecting: 'Connecting…',
  pairFailed: 'Pairing failed. Check the computer and try a fresh pairing link.',
  chatFailed: 'Couldn’t load the conversation from the computer.',
  sendFailed: 'Delivery was not confirmed. Check the conversation before retrying.',
  pendingOnHost: 'This session needs your attention on the computer.',
  retry: 'Retry',
  agent: 'Agent',
  projectPath: 'Project directory (optional)',
  noAgents: 'No agents are available on this computer.',
  noOnlineHost: 'Connect a computer to start a session.',
  demoCreate: 'Open a demo session to try the composer.',
  onbWelcomeTitle: 'Welcome to Kettu',
  onbWelcomeSubtitle: 'Claude Code, Codex and the other agents on your computers, wherever you are.',
  onbAnyNetwork: 'Any network',
  onbEncrypted: 'End-to-end encrypted',
  onbSignIn: 'Sign in',
  onbContinueLocal: 'Continue without an account',
  onbFooter: 'Free and open source. Your code stays with you.',
  onbGreeting: "Hi, I'm Kettu",
  languageSystem: 'System',
  onbRemoteAccess: 'Settings › Remote access',
  onbPairTitle: 'Pair your computer',
  onbPairBody: 'Open Settings › Remote access › Add device on your computer (or run kettu pair on a server), then scan the QR code or paste the link.',
  onbScanCode: 'Scan code',
  onbPasteLink: 'Paste a pairing link',
  onbPaste: 'Paste',
  onbPairComputer: 'Pair computer',
  onbSkip: 'Skip for now',
  onbLocalNoPush: 'Without an account there are no push notifications; you see what needs you when you open Kettu.',
  onbInvalidCode: 'Not a valid Kettu pairing code',

  searchPlaceholder: 'Search sessions, projects, computers…',
  allComputers: 'All computers',
  sectionNeedsYou: 'Needs you',
  sectionRunning: 'Running',
  sectionRecent: 'Recent',
  emptyInboxTitle: 'No sessions yet',
  emptyInboxSubtitle: 'Pair a computer or turn on Offline Demo Mode in Settings.',
  demoBanner: 'Offline Demo Mode',

  approvalAllow: 'Allow',
  approvalDeny: 'Deny',
  approvalResolved: 'Responded',
  questionSubmit: 'Submit answer',
  questionSubmitted: 'Answered',
  composerPlaceholder: 'Message agent…',
  composerSend: 'Send',
  composerQueue: 'Queue',
  composerStop: 'Stop',
  queuedLabel: 'Queued',
  contextLabel: 'Context',

  hostsTitle: 'Computers',
  addComputer: 'Add computer',
  connectionDirect: 'Direct LAN',
  connectionRelay: 'Encrypted Relay',
  connectionOffline: 'Offline',
  unpairHost: 'Unpair',

  botsSubtitle: 'Autonomous coordinators & external channels across your computers.',
  artifactsSubtitle: 'Sandboxed interactive pages, documents, and canvases from your sessions.',
  usageSubtitle: 'Live subscription plan limits and token activity across connected hosts.',
  planLimitsHeader: 'Plan limits',
  resetsInPrefix: 'Resets in ',

  settingsAppearance: 'Appearance',
  themeSystem: 'System',
  themeLight: 'Light',
  themeDark: 'Dark',
  settingsLanguage: 'Language',
  settingsTextSize: 'Text size',
  settingsConnection: 'Connection & Privacy',
  settingsRelayUrl: 'Relay server',
  settingsOfflineDemo: 'Offline demo mode',
  settingsAbout: 'About Kettu for HarmonyOS',
  settingsEncryptionNote: 'Noise_IK / IKpsk1 end-to-end encryption · AGPL-3.0 open source',

  greetMorning: 'Good morning',
  greetAfternoon: 'Good afternoon',
  greetEvening: 'Good evening',
  greetLate: 'Up late',
  homeNeedYou: '%d need you',
  homeRunning: '%d running',
  homeReady: '%d ready',
  homeNothing: 'Nothing needs you here',
  homeNoSessions: 'No sessions yet',
  homeNoComputers: 'No computers yet',
  homeAllCount: 'All %d',
  homeNoProject: 'No project',
  homeConnectFirst: 'Connect your first computer',
  homeConnectFirstBody: 'Pair a Mac, Windows or Linux computer running Kettu.',
  homeNow: 'Now',
  homeMinutes: '%d min',
  homeDays: '%d d',
  homeHoursAgo: '%d h',
  navOverview: 'Overview',
  navSearch: 'Search',
  navAccount: 'Account',
  ovModeInbox: 'Inbox',
  ovModeFlow: 'Flow',
  ovModeTimeline: 'Timeline',
  ovChipAll: 'All',
  ovNeedsYou: 'Needs you',
  ovReady: 'Ready to deliver',
  ovRunning: 'Running',
  ovStopped: 'Stopped',
  ovAllDone: 'All steps done',
  ovStepsSuffix: 'steps',
  ovEarlierWindow: 'Earlier than this window',
  ovNow: 'Now',
  ovHoursShort: '%d h',
  ovMinutesShort: '%d min',
  ovSecondsShort: '%d s',
  ovCollapsedRunning: '%d running',
  ovCollapsedStopped: '%d stopped',
  ovCaughtUpTitle: 'All caught up',
  ovCaughtUpBody: 'No pending questions or deliveries waiting for review.',
  ovEmptyTitle: 'Nothing active across your computers',
  ovEmptyBody: 'Sessions and workflow tasks appear here as they run or finish.',
  ovMore: 'More',
  sessionActionFailed: 'The computer could not complete the request.',
  youTitle: 'You',
  youSignInTitle: 'Sign in to Kettu',
  youSignInBody: 'Sign in to connect to your paired computers through Kettu’s relay.',
  youSignInButton: 'Sign in with Kettu',
  youLocalMode: 'Local',
  youStarLead: 'If you like Kettu, ',
  youStarAccent: 'give it a star.',
  youStarButton: 'Star Kettu on GitHub',
  youComputers: 'Computers',
  youAddComputer: 'Add a computer…',
  youThisDevice: 'This device',
  youName: 'Name',
  youNotifications: 'Notifications',
  youAppIcon: 'App icon',
  youSecurity: 'Security',
  youStorage: 'Storage',
  youConnection: 'Connection',
  youRelay: 'Relay',
  youNeedsAccount: 'Needs an account',
  youAboutSupport: 'About & Support',
  youReport: 'Report a problem',
  youHelp: 'Help',
  youWhatsNew: "What's new",
  youAbout: 'About Kettu',
  youColorMode: 'Color mode',
  youOn: 'On',
  youOff: 'Off',

  deviceNameDialogTitle: 'Device name',
  deviceNameDialogHint: 'Computers you pair with from now on will display this name.',
  deviceNameUpdated: 'Device name updated',
  actionSave: 'Save',
  actionCancel: 'Cancel',
  actionDone: 'Done',
  actionCopied: 'Copied',
  aboutTitle: 'About',
  aboutAppLine: 'Kettu for HarmonyOS',
  aboutSoftwareUpdate: 'Software Update',
  aboutUpToDate: 'Up to date',
  aboutUpToDateHint: '%s is the latest release. Tap to recheck.',
  aboutWebsite: 'Website',
  aboutPrivacy: 'Privacy',
  aboutLicenses: 'Open source licenses',
  aboutTrademarkNote: 'Agent names and marks are trademarks of their respective owners.',
  aboutDiagnostics: 'Diagnostics',
  aboutDiagnosticsNote: 'Includes app version, device model, and connection mode only—never keys or session contents.',
  aboutCopyDiagnostics: 'Copy diagnostic info',

  nsDescribeTask: 'Describe a task…',
  nsNoComputer: 'No computer',
  nsNoProject: 'No project',
  nsLocal: 'Local',
  nsPermissionMode: 'Permission mode',
  nsModel: 'Model',
  nsSpeed: 'Speed',
  nsQuality: 'Quality',
  nsCost: 'Cost',
  nsMoreModels: 'More models',
  nsSearchModels: 'Search models',
  nsNoModelsMatch: 'No models match',
  nsSwitchAgent: 'Switch agent…',
  nsAgentsOn: 'Agents on {host}',
  nsVaries: 'Varies',
  nsStartSession: 'Start session',
  nsStartFailed: 'Couldn’t start the session',
  nsClose: 'Close',
  nsGreetMorning: 'Good morning',
  nsGreetAfternoon: 'Good afternoon',
  nsGreetEvening: 'Good evening',
  nsGreetLate: 'Up late',
  nsHiKettu: 'Hi, I’m Kettu',
  nsFrom: 'From {agent}',
};

const ZH_STRINGS: KettuStrings = {
  tabSessions: '会话',
  tabBots: 'Bots',
  tabArtifacts: '产物',
  tabUsage: '用量',
  navHosts: '电脑',
  navSettings: '设置',
  newSession: '新建会话',
  language: 'zh-CN',
  back: '返回',

  welcomeTagline: '颜值也是生产力。',
  welcomeSubtitle:
    '随时随地连接你电脑上的 Claude Code、Codex、OpenCode、Pi 等 48 款编码 Agent，全程端到端加密。',
  pairComputer: '配对电脑',
  tryDemo: '体验离线演示',
  pairTitle: '添加电脑',
  pairScanQr: '扫描二维码',
  pairPasteLink: '或粘贴来自电脑端 Kettu › 设置 › 远程访问 › 添加设备 的配对链接',
  pairLinkPlaceholder: 'https://kettu.sh/pair#...',
  pairConnect: '连接并校验',
  pairInvalidLink: '不是有效的 Kettu 配对链接。',
  pairVerifying: '请在电脑上核对 6 位校验码',
  pairCodeHint: '已完成 Noise IKpsk1 加密握手。请在电脑端确认放行这台鸿蒙设备。',
  pairDone: '校验码一致',
  connecting: '正在连接…',
  pairFailed: '配对失败。请检查电脑，并使用新的配对链接重试。',
  chatFailed: '无法从电脑加载会话。',
  sendFailed: '未收到发送确认，请先查看会话再重试。',
  pendingOnHost: '请在电脑上处理此会话的待办请求。',
  retry: '重试',
  agent: '智能体',
  projectPath: '项目目录（可选）',
  noAgents: '这台电脑上没有可用的智能体。',
  noOnlineHost: '请先连接电脑再新建会话。',
  demoCreate: '打开一条演示会话即可体验聊天。',
  onbWelcomeTitle: '欢迎使用 Kettu',
  onbWelcomeSubtitle: '你电脑上的 Claude Code、Codex 和别的智能体，在哪都能用。',
  onbAnyNetwork: '任何网络',
  onbEncrypted: '端到端加密',
  onbSignIn: '登录',
  onbContinueLocal: '不登录账号继续',
  onbFooter: '免费、开源，你的代码留在你那里。',
  onbGreeting: '你好，我是 Kettu',
  languageSystem: '跟随系统',
  onbRemoteAccess: '设置 › 远程访问',
  onbPairTitle: '配对你的电脑',
  onbPairBody: '在电脑上打开「设置 › 远程访问 › 添加设备」（或在服务器运行 kettu pair），然后扫描二维码或粘贴链接。',
  onbScanCode: '扫码',
  onbPasteLink: '粘贴配对链接',
  onbPaste: '粘贴',
  onbPairComputer: '配对电脑',
  onbSkip: '以后再说',
  onbLocalNoPush: '不登录账号时无法收到推送通知，打开 Kettu 后可查看待处理事项。',
  onbInvalidCode: '不是有效的 Kettu 配对码',

  searchPlaceholder: '搜索会话、项目或电脑…',
  allComputers: '所有电脑',
  sectionNeedsYou: '待你处理',
  sectionRunning: '运行中',
  sectionRecent: '最近',
  emptyInboxTitle: '暂无会话',
  emptyInboxSubtitle: '配对一台电脑，或在设置中开启离线演示模式。',
  demoBanner: '离线演示模式',

  approvalAllow: '允许',
  approvalDeny: '拒绝',
  approvalResolved: '已处理',
  questionSubmit: '提交回答',
  questionSubmitted: '已回答',
  composerPlaceholder: '给 Agent 发消息…',
  composerSend: '发送',
  composerQueue: '排队',
  composerStop: '停止',
  queuedLabel: '排队中',
  contextLabel: '上下文',

  hostsTitle: '电脑',
  addComputer: '添加电脑',
  connectionDirect: '局域网直连',
  connectionRelay: '端到端加密中继',
  connectionOffline: '离线',
  unpairHost: '解除配对',

  botsSubtitle: '跨电脑统筹的 Kettu Bots 与外部消息渠道。',
  artifactsSubtitle: '会话生成的沙箱交互页面、文档与画布。',
  usageSubtitle: '已连接电脑的实时套餐额度与 Token 消耗概览。',
  planLimitsHeader: '套餐额度',
  resetsInPrefix: '重置倒计时 ',

  settingsAppearance: '外观',
  themeSystem: '跟随系统',
  themeLight: '浅色',
  themeDark: '深色',
  settingsLanguage: '语言',
  settingsTextSize: '字体大小',
  settingsConnection: '连接与隐私',
  settingsRelayUrl: '中继服务器',
  settingsOfflineDemo: '离线演示模式',
  settingsAbout: '关于 Kettu 鸿蒙版',
  settingsEncryptionNote: 'Noise_IK / IKpsk1 端到端加密 · AGPL-3.0 开源',

  greetMorning: '早上好',
  greetAfternoon: '下午好',
  greetEvening: '晚上好',
  greetLate: '夜深了',
  homeNeedYou: '%d 个等你',
  homeRunning: '%d 个运行中',
  homeReady: '%d 个已就绪',
  homeNothing: '这里没有需要你处理的',
  homeNoSessions: '还没有会话',
  homeNoComputers: '还没有电脑',
  homeAllCount: '全部 %d',
  homeNoProject: '无项目',
  homeConnectFirst: '连接你的第一台电脑',
  homeConnectFirstBody: '配对一台运行 Kettu 的 Mac、Windows 或 Linux 电脑。',
  homeNow: '刚刚',
  homeMinutes: '%d 分钟',
  homeDays: '%d 天',
  homeHoursAgo: '%d 小时',
  navOverview: '总览',
  navSearch: '搜索',
  navAccount: '账号',
  ovModeInbox: 'Inbox',
  ovModeFlow: 'Flow',
  ovModeTimeline: 'Timeline',
  ovChipAll: '全部',
  ovNeedsYou: '等你处理',
  ovReady: '可交付',
  ovRunning: '正在运行',
  ovStopped: '已停止',
  ovAllDone: '全部完成',
  ovStepsSuffix: '步',
  ovEarlierWindow: '早于这段时间',
  ovNow: '刚刚',
  ovHoursShort: '%d 小时',
  ovMinutesShort: '%d 分钟',
  ovSecondsShort: '%d 秒',
  ovCollapsedRunning: '%d 个运行中',
  ovCollapsedStopped: '%d 个已停止',
  ovCaughtUpTitle: '全部处理完毕',
  ovCaughtUpBody: '目前没有待回复的问题或待审阅的交付内容。',
  ovEmptyTitle: '你的所有电脑目前均无活跃任务',
  ovEmptyBody: '运行中或已完成的会话和工作流任务会显示在这里。',
  ovMore: '更多',
  sessionActionFailed: '电脑未能完成请求。',
  youTitle: '你',
  youSignInTitle: '登录 Kettu 账号',
  youSignInBody: '登录后可通过 Kettu 中继连接已配对的电脑。',
  youSignInButton: '使用 Kettu 账号登录',
  youLocalMode: '本地模式',
  youStarLead: '如果你喜欢 Kettu，欢迎在 GitHub 上 ',
  youStarAccent: '点一颗 Star。',
  youStarButton: '在 GitHub 上 Star Kettu',
  youComputers: '电脑',
  youAddComputer: '添加电脑…',
  youThisDevice: '这台设备',
  youName: '名称',
  youNotifications: '通知',
  youAppIcon: 'App 图标',
  youSecurity: '安全与生物锁',
  youStorage: '存储',
  youConnection: '连接',
  youRelay: '中继',
  youNeedsAccount: '需要账号',
  youAboutSupport: '支持与关于',
  youReport: '报告问题',
  youHelp: '帮助',
  youWhatsNew: '新功能',
  youAbout: '关于 Kettu',
  youColorMode: '颜色模式',
  youOn: '开启',
  youOff: '关闭',

  deviceNameDialogTitle: '修改设备名称',
  deviceNameDialogHint: '新配对的电脑将在设备列表中显示此名称。',
  deviceNameUpdated: '设备名称已更新',
  actionSave: '保存',
  actionCancel: '取消',
  actionDone: '完成',
  actionCopied: '已复制',
  aboutTitle: '关于',
  aboutAppLine: 'Kettu 鸿蒙版',
  aboutSoftwareUpdate: '软件更新',
  aboutUpToDate: '已是最新版本',
  aboutUpToDateHint: '当前为最新正式版 %s，点击重新检查',
  aboutWebsite: '官方网站',
  aboutPrivacy: '隐私',
  aboutLicenses: '开源协议与致谢',
  aboutTrademarkNote: '各智能体品牌名称与商标归其各自所有者所有。',
  aboutDiagnostics: '诊断信息',
  aboutDiagnosticsNote: '仅包含应用版本、系统型号与连接模式摘要，不含任何密钥或聊天内容。',
  aboutCopyDiagnostics: '拷贝诊断信息',

  nsDescribeTask: '描述一个任务…',
  nsNoComputer: '无电脑',
  nsNoProject: '无项目',
  nsLocal: '本地',
  nsPermissionMode: '权限模式',
  nsModel: '模型',
  nsSpeed: '速度',
  nsQuality: '质量',
  nsCost: '费用',
  nsMoreModels: '更多模型',
  nsSearchModels: '搜索模型',
  nsNoModelsMatch: '没有匹配的模型',
  nsSwitchAgent: '换智能体…',
  nsAgentsOn: '{host} 上的智能体',
  nsVaries: '不定',
  nsStartSession: '开始会话',
  nsStartFailed: '无法开始会话',
  nsClose: '关闭',
  nsGreetMorning: '早上好',
  nsGreetAfternoon: '下午好',
  nsGreetEvening: '晚上好',
  nsGreetLate: '夜深了',
  nsHiKettu: '你好，我是 Kettu',
  nsFrom: '来自 {agent}',
};

export function stringsFor(lang: AppLanguage): KettuStrings {
  return lang === 'zh-CN' ? ZH_STRINGS : EN_STRINGS;
}
