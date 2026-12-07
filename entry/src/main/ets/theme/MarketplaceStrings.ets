// Bilingual copy table for the Marketplace spaces, item pages, installation sheets,
// installed management views, Your Page, publishing, and publisher profiles.
// English and Simplified Chinese keys stay strictly symmetric.

import type {
  DiscoverSectionId,
  MarketplaceCategory,
  MarketplaceItemKind,
  MarketplaceSpace,
} from '@kettu/kit';
import type { AppLanguage } from './Strings';

export interface MarketplaceStrings {
  pageTitle: string;
  spaceDiscover: string;
  spaceInstalled: string;
  spacePublished: string;
  searchDiscoverPlaceholder: string;
  searchInstalledPlaceholder: string;
  searchPublishedPlaceholder: string;
  catAll: string;
  catPlugins: string;
  catSkills: string;
  catMcp: string;
  catWorkflows: string;
  chooseHostTitle: string;
  hostOnline: string;
  hostOffline: string;
  publicReadOnlyBanner: string;
  discoverSignInRequired: string;
  discoverLoadFailed: string;
  discoverEmpty: string;
  discoverNoMatches: string;
  discoverRetry: string;
  loadMore: string;
  seeAll: string;
  // Use-based Discover sections
  secFeaturedTitle: string;
  secFeaturedSub: string;
  secDevelopmentTitle: string;
  secDevelopmentSub: string;
  secDesignTitle: string;
  secDesignSub: string;
  secDocumentsTitle: string;
  secDocumentsSub: string;
  secBotsTitle: string;
  secBotsSub: string;
  secFromKettuTitle: string;
  secFromKettuSub: string;
  secCommunityTitle: string;
  secCommunitySub: string;
  secMoreTitle: string;
  secMoreSub: string;
  workflowsExplainerTitle: string;
  workflowsExplainerBody: string;
  searchFooterPrompt: string;
  searchFooterAddManually: string;
  searchResultCountOne: string;
  searchResultCountMany: string;
  // Actions & states
  actionInstall: string;
  actionConnect: string;
  actionSetup: string;
  actionInstalled: string;
  actionInstalling: string;
  actionManage: string;
  actionOpen: string;
  actionDone: string;
  actionCancel: string;
  actionSave: string;
  actionConfirm: string;
  actionCopy: string;
  actionCopied: string;
  // Trust labels
  trustOfficial: string;
  trustVerified: string;
  trustCommunity: string;
  // Item page
  itemInstallsOn: string;
  itemChangeHost: string;
  itemFactKind: string;
  itemFactPublisher: string;
  itemFactSource: string;
  itemFactVersion: string;
  itemFactUpdated: string;
  itemFactLicense: string;
  itemFactSteps: string;
  itemFactRuns: string;
  itemFactSetup: string;
  itemBeforeYouInstall: string;
  itemWhatItAdds: string;
  itemCommandsAndRoles: string;
  itemCommandsSub: string;
  itemRolesSub: string;
  itemHowItRuns: string;
  itemSkillInstructions: string;
  itemSkillFiles: string;
  itemAbout: string;
  itemPublisherCard: string;
  itemWebsite: string;
  itemSourceCode: string;
  itemCopyLink: string;
  itemReportProblem: string;
  itemReportTitle: string;
  itemReportPlaceholder: string;
  itemReportSubmit: string;
  itemReportSent: string;
  itemUnavailableTitle: string;
  itemTakenDownBody: string;
  itemGoneBody: string;
  itemOpenInstalledPage: string;
  itemToastSkillInstalled: string;
  itemToastWorkflowInstalled: string;
  itemToastPluginInstalled: string;
  itemToastMcpInstalled: string;
  itemViewPublisher: string;
  itemSourceOfficial: string;
  itemSourceCommunity: string;
  itemSourceRegistry: string;
  itemSetupSignIn: string;
  itemSetupKeys: string;
  itemSetupNone: string;
  itemWorkflowWaits: string;
  itemWorkflowStepByYou: string;
  itemWorkflowStepFreshAgent: string;
  itemWorkflowStepAgent: string;
  // Install sheet
  installSheetTitlePrefix: string;
  installSheetWhoCanUse: string;
  installSheetAllAgents: string;
  installSheetAllAgentsSub: string;
  installSheetOnlySomeAgents: string;
  installSheetOnlySomeAgentsSub: string;
  installSheetInstallOn: string;
  installSheetKeysTitle: string;
  installSheetKeysFooter: string;
  installSheetRequiredHint: string;
  installSheetContinueOnHost: string;
  installSheetBrowserHint: string;
  installSheetDeviceTitle: string;
  installSheetDeviceBody: string;
  installSheetCopyCode: string;
  installSheetOpenVerification: string;
  installSheetWaitingTitle: string;
  installSheetWaitingBody: string;
  installSheetOpenAgain: string;
  installSheetCancelInstall: string;
  installSheetReadyTitle: string;
  installSheetReadyBody: string;
  installSheetTryInSession: string;
  installSheetPluginReviewTitle: string;
  installSheetPluginPermissions: string;
  installSheetPluginNoScript: string;
  installSheetPluginBlocked: string;
  installSheetPluginReplaces: string;
  installSheetPluginInstallCta: string;
  installSheetBundleTitle: string;
  installSheetBundleRuns: string;
  installSheetBundleInstallCta: string;
  installSheetNoAgents: string;
  // Installed space (including PR 1 compatibility & PR 2 expansion)
  installedEmpty: string;
  installedEmptyTitle: string;
  installedEmptyCategory: string;
  installedEmptyBrowseCta: string;
  installedEmptyImportCta: string;
  installedNeedsAttentionTitle: string;
  installedUpdatesTitle: string;
  installedUpdateAll: string;
  installedMoreInAgentsTitle: string;
  installedMoreInAgentsReview: string;
  installedBuiltInTitle: string;
  installedBuiltInSub: string;
  installedBuiltInBadge: string;
  installedExternalBadge: string;
  installedStatusReady: string;
  installedStatusRunning: string;
  installedStatusNeedsSetup: string;
  installedStatusNeedsSignIn: string;
  installedStatusNeedsReview: string;
  installedStatusUpdateAvailable: string;
  installedStatusError: string;
  installedStatusOff: string;
  installedStatusExternal: string;
  installedToolsSuffix: string;
  installedStepsSuffix: string;
  installedManageHint: string;
  installedAddMcp: string;
  installedAddGitHub: string;
  installedAddFolder: string;
  installedAddImport: string;
  // Installed item pages (PR 2)
  installedAlsoInTerminal: string;
  installedAlsoInTerminalSub: string;
  installedAccountSection: string;
  installedSignedIn: string;
  installedReconnect: string;
  installedSignOut: string;
  installedDetailsSection: string;
  installedTurnedOn: string;
  installedViewInDiscover: string;
  installedUninstall: string;
  installedUninstallConfirmTitle: string;
  installedUninstallConfirmBody: string;
  installedShowMoreTools: string;
  installedShowLessTools: string;
  installedLastUsed: string;
  installedMoreActions: string;
  // Your Page & Publishing (PR 1 compatibility & PR 3)
  youPageTitle: string;
  youNeedsYouTitle: string;
  youYourListingsTitle: string;
  youPublishAction: string;
  youEditProfile: string;
  youViewPublicPage: string;
  youFixInSession: string;
  youReviewAndPublish: string;
  youDiscardDraft: string;
  youSignInAction: string;
  publishedSignInTitle: string;
  publishedSignInBody: string;
  publishedBenefitPublic: string;
  publishedBenefitPrivate: string;
  publishedBenefitReview: string;
  publishedLoadFailed: string;
  publishedEmpty: string;
  publishedEmptyHint: string;
  publishedNoMatches: string;
  publishedCountLabel: string;
  publishedTotalInstalls: string;
  publishedWeekInstalls: string;
  publishedDraftBadge: string;
  publishedPrivateNote: string;
  publisherPageTitle: string;
  publisherSincePrefix: string;
  publisherEmpty: string;
  // Legacy / detail labels kept for compatibility
  detailAuthor: string;
  detailCategory: string;
  detailVersion: string;
  detailTrust: string;
  detailInstalls: string;
  detailLicense: string;
  detailSource: string;
  detailStatus: string;
  detailDescription: string;
  detailIncludes: string;
  detailWorkflowSteps: string;
  detailWaitingStep: string;
  detailAllowedTools: string;
  detailRuns: string;
  detailReviewReason: string;
  detailInstallGuideTitle: string;
  detailInstallGuideDiscover: string;
  detailInstallGuideInstalled: string;
  detailInstallGuideBuiltIn: string;
  detailInstallGuidePublished: string;
  detailSwitchToInstalled: string;
  detailClose: string;
  noHostPaired: string;
}

const EN: MarketplaceStrings = {
  pageTitle: 'Marketplace',
  spaceDiscover: 'Discover',
  spaceInstalled: 'Installed',
  spacePublished: 'Published',
  searchDiscoverPlaceholder: 'Search the Marketplace',
  searchInstalledPlaceholder: 'Filter installed capabilities',
  searchPublishedPlaceholder: 'Search your listings',
  catAll: 'All',
  catPlugins: 'Plugins',
  catSkills: 'Skills',
  catMcp: 'MCP servers',
  catWorkflows: 'Workflows',
  chooseHostTitle: 'Switch computer',
  hostOnline: 'Online',
  hostOffline: 'Offline',
  publicReadOnlyBanner: 'Browsing public listings. Sign in on this computer to sync private items and publish.',
  discoverSignInRequired: 'Sign in to Kettu on this computer and enable Kettu services to browse private items.',
  discoverLoadFailed: 'Could not load the Marketplace catalog. Try again.',
  discoverEmpty: 'No Marketplace items available yet.',
  discoverNoMatches: 'No items match your search.',
  discoverRetry: 'Try again',
  loadMore: 'Load more',
  seeAll: 'See all',
  secFeaturedTitle: 'Featured',
  secFeaturedSub: 'Highlights across MCP servers, plugins, skills, and workflows',
  secDevelopmentTitle: 'Development',
  secDevelopmentSub: 'Code review, issues, builds, and repositories',
  secDesignTitle: 'Design',
  secDesignSub: 'Design files, tokens, and interface handoff',
  secDocumentsTitle: 'Documents and data',
  secDocumentsSub: 'Notes, wikis, spreadsheets, and databases',
  secBotsTitle: 'Bots and alerts',
  secBotsSub: 'Messaging channels, notifications, and automations',
  secFromKettuTitle: 'From Kettu',
  secFromKettuSub: 'Official multi-step playbooks maintained by Kettu',
  secCommunityTitle: 'From the community',
  secCommunitySub: 'Published by developers and teams on Kettu',
  secMoreTitle: 'More',
  secMoreSub: 'Additional capabilities from the catalog',
  workflowsExplainerTitle: 'Run tasks in clear steps',
  workflowsExplainerBody: 'Workflows break a job into ordered stages and pause for your review before risky changes.',
  searchFooterPrompt: "Can't find what you need?",
  searchFooterAddManually: 'Add manually',
  searchResultCountOne: '1 result',
  searchResultCountMany: '{n} results',
  actionInstall: 'Install',
  actionConnect: 'Connect',
  actionSetup: 'Set up',
  actionInstalled: 'Installed',
  actionInstalling: 'Installing…',
  actionManage: 'Manage',
  actionOpen: 'Open',
  actionDone: 'Done',
  actionCancel: 'Cancel',
  actionSave: 'Save',
  actionConfirm: 'Confirm',
  actionCopy: 'Copy',
  actionCopied: 'Copied',
  trustOfficial: 'Official',
  trustVerified: 'Verified',
  trustCommunity: 'Community',
  itemInstallsOn: 'Installs on {host}',
  itemChangeHost: 'Change',
  itemFactKind: 'Type',
  itemFactPublisher: 'Publisher',
  itemFactSource: 'Source',
  itemFactVersion: 'Version',
  itemFactUpdated: 'Updated',
  itemFactLicense: 'License',
  itemFactSteps: 'Steps',
  itemFactRuns: 'Runs',
  itemFactSetup: 'Setup',
  itemBeforeYouInstall: 'Before you install',
  itemWhatItAdds: 'What it adds',
  itemCommandsAndRoles: 'Commands and roles',
  itemCommandsSub: 'Slash commands added to the composer',
  itemRolesSub: 'Named subagent roles available in sessions',
  itemHowItRuns: 'How it runs',
  itemSkillInstructions: 'Instructions (SKILL.md)',
  itemSkillFiles: 'Files',
  itemAbout: 'About',
  itemPublisherCard: 'Publisher',
  itemWebsite: 'Website',
  itemSourceCode: 'Source code',
  itemCopyLink: 'Copy link',
  itemReportProblem: 'Report a problem',
  itemReportTitle: 'Report a problem',
  itemReportPlaceholder: 'Describe what is broken, misleading, or unsafe…',
  itemReportSubmit: 'Send report',
  itemReportSent: 'Report sent',
  itemUnavailableTitle: 'Listing unavailable',
  itemTakenDownBody: 'This listing was taken down and is no longer available to install.',
  itemGoneBody: 'This listing is no longer available in the Marketplace.',
  itemOpenInstalledPage: 'Open installed settings',
  itemToastSkillInstalled: 'Installed {name} on {host}',
  itemToastWorkflowInstalled: 'Installed {name} on {host}',
  itemToastPluginInstalled: 'Installed {name} on {host}',
  itemToastMcpInstalled: 'Connected {name} on {host}',
  itemViewPublisher: 'View all by {publisher}',
  itemSourceOfficial: 'Official',
  itemSourceCommunity: 'Community',
  itemSourceRegistry: 'MCP Registry',
  itemSetupSignIn: 'Sign-in',
  itemSetupKeys: 'API key',
  itemSetupNone: 'None',
  itemWorkflowWaits: 'Waits for you',
  itemWorkflowStepByYou: 'You review',
  itemWorkflowStepFreshAgent: 'Fresh agent',
  itemWorkflowStepAgent: 'Agent step',
  installSheetTitlePrefix: 'Install {name}',
  installSheetWhoCanUse: 'Who can use it',
  installSheetAllAgents: 'All agents',
  installSheetAllAgentsSub: 'Every agent on {host} can use it',
  installSheetOnlySomeAgents: 'Only some agents',
  installSheetOnlySomeAgentsSub: 'Choose which agents can access it',
  installSheetInstallOn: 'Install on',
  installSheetKeysTitle: 'Configuration',
  installSheetKeysFooter: 'Saved encrypted on {host}. Agents never see your raw keys.',
  installSheetRequiredHint: 'Required',
  installSheetContinueOnHost: 'Continue on {host}',
  installSheetBrowserHint: 'Sign-in opens in the browser on {host}. This screen updates automatically when you finish.',
  installSheetDeviceTitle: 'Finish sign-in on your phone',
  installSheetDeviceBody: 'Copy this code and open the verification page to authorize {name}.',
  installSheetCopyCode: 'Copy code',
  installSheetOpenVerification: 'Open verification page',
  installSheetWaitingTitle: 'Finish signing in on {host}',
  installSheetWaitingBody: 'A browser tab opened on {host}. Complete sign-in there and Kettu will finish setup automatically.',
  installSheetOpenAgain: 'Open {domain} again',
  installSheetCancelInstall: 'Cancel install',
  installSheetReadyTitle: '{name} is ready on {host}',
  installSheetReadyBody: 'Your selected agents on {host} can now use {name}.',
  installSheetTryInSession: 'Try it in a new session',
  installSheetPluginReviewTitle: 'Review what {name} adds',
  installSheetPluginPermissions: 'Permissions',
  installSheetPluginNoScript: 'No background script — content only.',
  installSheetPluginBlocked: 'Blocked by policy',
  installSheetPluginReplaces: 'Replaces currently installed version {version}',
  installSheetPluginInstallCta: 'Install plugin',
  installSheetBundleTitle: 'Configure MCP bundle',
  installSheetBundleRuns: 'Runs',
  installSheetBundleInstallCta: 'Install on {host}',
  installSheetNoAgents: 'No agents reported by this computer yet.',
  installedEmpty: 'Nothing installed on this computer yet.',
  installedEmptyTitle: 'Nothing installed on {host} yet',
  installedEmptyCategory: 'No installed items in this category.',
  installedEmptyBrowseCta: 'Browse Discover',
  installedEmptyImportCta: 'Import from your agents',
  installedNeedsAttentionTitle: 'Needs attention',
  installedUpdatesTitle: 'Updates',
  installedUpdateAll: 'Update all',
  installedMoreInAgentsTitle: '{n} more in {agents}',
  installedMoreInAgentsReview: 'Review',
  installedBuiltInTitle: 'Built into Kettu',
  installedBuiltInSub: 'Built-in MCP tools and Kettu skills',
  installedBuiltInBadge: 'Built-in',
  installedExternalBadge: 'Found elsewhere',
  installedStatusReady: 'Ready',
  installedStatusRunning: 'Running',
  installedStatusNeedsSetup: 'Needs setup',
  installedStatusNeedsSignIn: 'Needs sign-in',
  installedStatusNeedsReview: 'Needs review',
  installedStatusUpdateAvailable: 'Update available',
  installedStatusError: 'Error',
  installedStatusOff: 'Off',
  installedStatusExternal: 'Found elsewhere',
  installedToolsSuffix: 'tools',
  installedStepsSuffix: 'steps',
  installedManageHint: 'Tap an item to manage agents, connection, tools, or uninstall.',
  installedAddMcp: 'An MCP server',
  installedAddGitHub: 'From a GitHub repository',
  installedAddFolder: 'From a folder on {host}',
  installedAddImport: 'Import what your agents set up',
  installedAlsoInTerminal: 'Also in the terminal',
  installedAlsoInTerminalSub: 'Sync into your terminal agents on {host}',
  installedAccountSection: 'Account',
  installedSignedIn: 'Signed in',
  installedReconnect: 'Reconnect',
  installedSignOut: 'Sign out',
  installedDetailsSection: 'Details',
  installedTurnedOn: 'Turned on',
  installedViewInDiscover: 'View in Discover',
  installedUninstall: 'Uninstall',
  installedUninstallConfirmTitle: 'Uninstall {name}?',
  installedUninstallConfirmBody: 'Removes {name} from {host}. You can install it again from Discover anytime.',
  installedShowMoreTools: 'Show {n} more',
  installedShowLessTools: 'Show less',
  installedLastUsed: 'Last used {time}',
  installedMoreActions: 'More actions',
  youPageTitle: 'Your Page',
  youNeedsYouTitle: 'Needs you',
  youYourListingsTitle: 'Your listings',
  youPublishAction: 'Publish',
  youEditProfile: 'Edit profile',
  youViewPublicPage: 'View public page',
  youFixInSession: 'Fix in a session',
  youReviewAndPublish: 'Review and publish',
  youDiscardDraft: 'Discard draft',
  youSignInAction: 'Sign in',
  publishedSignInTitle: 'Publish to Kettu Marketplace',
  publishedSignInBody: 'Sign in to Kettu to publish plugins, skills, MCP servers, and workflows, and sync private items across your computers.',
  publishedBenefitPublic: 'Public listings are free and do not count toward cloud storage.',
  publishedBenefitPrivate: 'Only-you listings sync securely across your own signed-in computers.',
  publishedBenefitReview: 'Public submissions go through safety review with clear feedback.',
  publishedLoadFailed: 'Could not load your listings. Try again.',
  publishedEmpty: 'You have not published anything yet.',
  publishedEmptyHint: 'Publish a folder from your computer to share with everyone or keep privately synced.',
  publishedNoMatches: 'No listings match your search.',
  publishedCountLabel: 'Listings',
  publishedTotalInstalls: 'Total installs',
  publishedWeekInstalls: '7-day',
  publishedDraftBadge: 'Draft',
  publishedPrivateNote: 'Only you',
  publisherPageTitle: 'Publisher',
  publisherSincePrefix: 'Since {date}',
  publisherEmpty: 'No public listings yet.',
  detailAuthor: 'Publisher',
  detailCategory: 'Category',
  detailVersion: 'Version',
  detailTrust: 'Trust',
  detailInstalls: 'Installs',
  detailLicense: 'License',
  detailSource: 'Source',
  detailStatus: 'Status',
  detailDescription: 'Overview',
  detailIncludes: 'Includes',
  detailWorkflowSteps: 'Workflow steps',
  detailWaitingStep: 'Waits for you',
  detailAllowedTools: 'Allowed tools',
  detailRuns: 'Runs / Endpoint',
  detailReviewReason: 'Review note',
  detailInstallGuideTitle: 'Install & manage',
  detailInstallGuideDiscover: 'Install directly onto your selected computer from this page.',
  detailInstallGuideInstalled: 'Already installed on the selected computer.',
  detailInstallGuideBuiltIn: 'Built into Kettu and available to enabled agents on this computer.',
  detailInstallGuidePublished: 'Manage versions, visibility, or resubmit from Your Page.',
  detailSwitchToInstalled: 'View in Installed',
  detailClose: 'Close',
  noHostPaired: 'Pair a computer to browse Marketplace.',
};

const ZH: MarketplaceStrings = {
  pageTitle: 'Marketplace',
  spaceDiscover: '发现',
  spaceInstalled: '已安装',
  spacePublished: '已发布',
  searchDiscoverPlaceholder: '搜索 Marketplace',
  searchInstalledPlaceholder: '筛选已安装能力',
  searchPublishedPlaceholder: '搜索你的发布条目',
  catAll: '全部',
  catPlugins: '插件',
  catSkills: 'Skills',
  catMcp: 'MCP 服务器',
  catWorkflows: 'Workflows',
  chooseHostTitle: '切换电脑',
  hostOnline: '在线',
  hostOffline: '离线',
  publicReadOnlyBanner: '当前为公开目录浏览。登录账号后可同步私有条目并发布内容。',
  discoverSignInRequired: '请在这台电脑上登录 Kettu 并开启 Kettu 服务，以浏览私有条目。',
  discoverLoadFailed: '未能加载市场目录，请重试。',
  discoverEmpty: '暂无市场条目。',
  discoverNoMatches: '没有符合搜索条件的条目。',
  discoverRetry: '重试',
  loadMore: '加载更多',
  seeAll: '查看全部',
  secFeaturedTitle: '精选推荐',
  secFeaturedSub: '精选 MCP 服务器、插件、Skills 与 Workflows',
  secDevelopmentTitle: '开发与代码',
  secDevelopmentSub: '代码审查、工单、构建与仓库协作',
  secDesignTitle: '设计协作',
  secDesignSub: '设计稿、设计规范与界面交付',
  secDocumentsTitle: '文档与数据',
  secDocumentsSub: '笔记、知识库、表格与数据库',
  secBotsTitle: '机器人与通知',
  secBotsSub: '消息渠道、告警通知与自动化',
  secFromKettuTitle: '来自 Kettu 官方',
  secFromKettuSub: '由 Kettu 维护的多步骤官方工作流',
  secCommunityTitle: '来自社区',
  secCommunitySub: '由开发者和团队发布到 Kettu 社区',
  secMoreTitle: '更多能力',
  secMoreSub: '目录中的其他扩展能力',
  workflowsExplainerTitle: '按清晰步骤推进任务',
  workflowsExplainerBody: '工作流将复杂任务拆为有序阶段，并在关键改动前暂停等待你确认。',
  searchFooterPrompt: '没有找到想要的？',
  searchFooterAddManually: '手动添加',
  searchResultCountOne: '1 条结果',
  searchResultCountMany: '{n} 条结果',
  actionInstall: '安装',
  actionConnect: '连接',
  actionSetup: '配置',
  actionInstalled: '已安装',
  actionInstalling: '安装中…',
  actionManage: '管理',
  actionOpen: '打开',
  actionDone: '完成',
  actionCancel: '取消',
  actionSave: '保存',
  actionConfirm: '确认',
  actionCopy: '复制',
  actionCopied: '已复制',
  trustOfficial: '官方',
  trustVerified: '已认证',
  trustCommunity: '社区',
  itemInstallsOn: '安装到 {host}',
  itemChangeHost: '切换',
  itemFactKind: '类型',
  itemFactPublisher: '发布者',
  itemFactSource: '来源',
  itemFactVersion: '版本',
  itemFactUpdated: '更新',
  itemFactLicense: '许可证',
  itemFactSteps: '步骤',
  itemFactRuns: '运行方式',
  itemFactSetup: '配置要求',
  itemBeforeYouInstall: '安装前须知',
  itemWhatItAdds: '包含内容',
  itemCommandsAndRoles: '命令与角色',
  itemCommandsSub: '添加到输入框的斜杠命令',
  itemRolesSub: '会话中可委派的子智能体角色',
  itemHowItRuns: '运行流程',
  itemSkillInstructions: '提示指令 (SKILL.md)',
  itemSkillFiles: '包含文件',
  itemAbout: '详细介绍',
  itemPublisherCard: '发布者',
  itemWebsite: '官方网站',
  itemSourceCode: '源代码',
  itemCopyLink: '复制链接',
  itemReportProblem: '举报问题',
  itemReportTitle: '举报问题',
  itemReportPlaceholder: '请描述异常、误导或不安全之处…',
  itemReportSubmit: '提交举报',
  itemReportSent: '已提交举报',
  itemUnavailableTitle: '条目不可用',
  itemTakenDownBody: '此条目已被下架，无法继续安装。',
  itemGoneBody: '此条目已从 Marketplace 移除。',
  itemOpenInstalledPage: '打开已安装设置',
  itemToastSkillInstalled: '已在 {host} 安装 {name}',
  itemToastWorkflowInstalled: '已在 {host} 安装 {name}',
  itemToastPluginInstalled: '已在 {host} 安装 {name}',
  itemToastMcpInstalled: '已在 {host} 连接 {name}',
  itemViewPublisher: '查看 {publisher} 的全部条目',
  itemSourceOfficial: '官方',
  itemSourceCommunity: '社区',
  itemSourceRegistry: 'MCP 目录',
  itemSetupSignIn: '需登录',
  itemSetupKeys: '需密钥',
  itemSetupNone: '免配置',
  itemWorkflowWaits: '等你确认',
  itemWorkflowStepByYou: '由你审批',
  itemWorkflowStepFreshAgent: '独立智能体',
  itemWorkflowStepAgent: '智能体执行',
  installSheetTitlePrefix: '安装 {name}',
  installSheetWhoCanUse: '哪些智能体可用',
  installSheetAllAgents: '所有智能体',
  installSheetAllAgentsSub: '{host} 上的所有智能体均可使用',
  installSheetOnlySomeAgents: '仅部分智能体',
  installSheetOnlySomeAgentsSub: '自行选择允许使用的智能体',
  installSheetInstallOn: '安装到电脑',
  installSheetKeysTitle: '配置参数',
  installSheetKeysFooter: '将加密保存在 {host} 上，智能体无法看到原始密钥。',
  installSheetRequiredHint: '必填',
  installSheetContinueOnHost: '在 {host} 上继续',
  installSheetBrowserHint: '将在 {host} 的浏览器中打开登录页；完成后此界面会自动更新。',
  installSheetDeviceTitle: '在手机上完成登录',
  installSheetDeviceBody: '复制下方验证码并打开验证页面，即可授权 {name}。',
  installSheetCopyCode: '复制验证码',
  installSheetOpenVerification: '打开验证页面',
  installSheetWaitingTitle: '请在 {host} 上完成登录',
  installSheetWaitingBody: '已在 {host} 打开浏览器标签页。完成授权后 Kettu 会自动完成配置。',
  installSheetOpenAgain: '重新打开 {domain}',
  installSheetCancelInstall: '取消安装',
  installSheetReadyTitle: '{name} 已在 {host} 就绪',
  installSheetReadyBody: '{host} 上已选中的智能体立即可使用 {name}。',
  installSheetTryInSession: '在新会话中试用',
  installSheetPluginReviewTitle: '确认 {name} 将添加的内容',
  installSheetPluginPermissions: '申请权限',
  installSheetPluginNoScript: '无后台脚本，仅包含声明式内容。',
  installSheetPluginBlocked: '已被安全策略拦截',
  installSheetPluginReplaces: '将替换当前已安装版本 {version}',
  installSheetPluginInstallCta: '确认安装插件',
  installSheetBundleTitle: '配置 MCP 扩展包',
  installSheetBundleRuns: '运行方式',
  installSheetBundleInstallCta: '安装到 {host}',
  installSheetNoAgents: '这台电脑暂未上报可用智能体。',
  installedEmpty: '这台电脑暂未安装任何扩展能力。',
  installedEmptyTitle: '{host} 暂未安装任何扩展',
  installedEmptyCategory: '当前分类下暂无已安装项。',
  installedEmptyBrowseCta: '去发现页看看',
  installedEmptyImportCta: '从现有智能体导入',
  installedNeedsAttentionTitle: '需要处理',
  installedUpdatesTitle: '有可用更新',
  installedUpdateAll: '全部更新',
  installedMoreInAgentsTitle: '在 {agents} 中另有 {n} 项',
  installedMoreInAgentsReview: '查看导入',
  installedBuiltInTitle: 'Kettu 内置能力',
  installedBuiltInSub: '内置 MCP 工具与 Kettu 官方技能',
  installedBuiltInBadge: '内置',
  installedExternalBadge: '在别处发现',
  installedStatusReady: '可用',
  installedStatusRunning: '运行中',
  installedStatusNeedsSetup: '需要配置',
  installedStatusNeedsSignIn: '需要登录',
  installedStatusNeedsReview: '等待审核',
  installedStatusUpdateAvailable: '有新版本',
  installedStatusError: '异常',
  installedStatusOff: '已关闭',
  installedStatusExternal: '外部发现',
  installedToolsSuffix: '个工具',
  installedStepsSuffix: '步',
  installedManageHint: '点击条目可管理智能体权限、连接状态、工具与卸载。',
  installedAddMcp: '添加 MCP 服务器',
  installedAddGitHub: '从 GitHub 仓库添加',
  installedAddFolder: '从 {host} 上的文件夹添加',
  installedAddImport: '导入智能体已配置项',
  installedAlsoInTerminal: '同时同步到终端',
  installedAlsoInTerminalSub: '写入 {host} 上终端智能体的配置',
  installedAccountSection: '账号连接',
  installedSignedIn: '已登录',
  installedReconnect: '重新连接',
  installedSignOut: '断开登录',
  installedDetailsSection: '详情',
  installedTurnedOn: '已开启',
  installedViewInDiscover: '在发现页查看',
  installedUninstall: '卸载',
  installedUninstallConfirmTitle: '卸载 {name}？',
  installedUninstallConfirmBody: '将从 {host} 移除 {name}。随时可在发现页重新安装。',
  installedShowMoreTools: '展开其余 {n} 个',
  installedShowLessTools: '收起',
  installedLastUsed: '最近使用 {time}',
  installedMoreActions: '更多操作',
  youPageTitle: '我的发布',
  youNeedsYouTitle: '待你处理',
  youYourListingsTitle: '你的条目',
  youPublishAction: '发布',
  youEditProfile: '编辑资料',
  youViewPublicPage: '查看公开主页',
  youFixInSession: '在会话中修复',
  youReviewAndPublish: '检查并发布',
  youDiscardDraft: '丢弃草稿',
  youSignInAction: '登录',
  publishedSignInTitle: '发布到 Kettu Marketplace',
  publishedSignInBody: '登录 Kettu 账号即可发布插件、Skills、MCP 服务器与工作流，并在多台电脑间同步私有条目。',
  publishedBenefitPublic: '公开条目免费发布，不占用个人云端存储额度。',
  publishedBenefitPrivate: '“仅自己”私有条目可在你登录的电脑间安全同步。',
  publishedBenefitReview: '公开提交走安全审核流程，审核状态与意见清晰可查。',
  publishedLoadFailed: '未能加载你的发布条目，请重试。',
  publishedEmpty: '你还没有发布过任何条目。',
  publishedEmptyHint: '从电脑选择文件夹即可公开发布，或作为私有条目在多台电脑间同步。',
  publishedNoMatches: '没有匹配的发布条目。',
  publishedCountLabel: '已发布',
  publishedTotalInstalls: '总安装',
  publishedWeekInstalls: '近 7 天',
  publishedDraftBadge: '草稿',
  publishedPrivateNote: '仅自己',
  publisherPageTitle: '发布者主页',
  publisherSincePrefix: '加入于 {date}',
  publisherEmpty: '暂无公开条目。',
  detailAuthor: '发布者',
  detailCategory: '分类',
  detailVersion: '版本',
  detailTrust: '信任级别',
  detailInstalls: '安装数',
  detailLicense: '许可证',
  detailSource: '来源',
  detailStatus: '状态',
  detailDescription: '简介',
  detailIncludes: '包含内容',
  detailWorkflowSteps: '工作流步骤',
  detailWaitingStep: '等你确认',
  detailAllowedTools: '允许工具',
  detailRuns: '运行方式 / 地址',
  detailReviewReason: '审核说明',
  detailInstallGuideTitle: '安装与管理',
  detailInstallGuideDiscover: '可在此页面直接安装到当前所选电脑。',
  detailInstallGuideInstalled: '此条目已安装到当前所选电脑。',
  detailInstallGuideBuiltIn: '由 Kettu 内置提供，自动随已启用的智能体生效。',
  detailInstallGuidePublished: '可在“我的发布”页面管理版本、可见性或重新提交。',
  detailSwitchToInstalled: '前往已安装查看',
  detailClose: '关闭',
  noHostPaired: '请先配对一台电脑后再浏览市场。',
};

/** Returns the localized Marketplace string table. */
export function marketplaceStrings(language: AppLanguage): MarketplaceStrings {
  return language === 'zh-CN' ? ZH : EN;
}

/** Returns the top-level space label. */
export function marketplaceSpaceLabel(space: MarketplaceSpace, ms: MarketplaceStrings): string {
  if (space === 'discover') return ms.spaceDiscover;
  if (space === 'installed') return ms.spaceInstalled;
  return ms.spacePublished;
}

/** Returns the category filter chip label. */
export function marketplaceCategoryLabel(category: MarketplaceCategory, ms: MarketplaceStrings): string {
  if (category === 'all') return ms.catAll;
  if (category === 'plugin') return ms.catPlugins;
  if (category === 'skill') return ms.catSkills;
  if (category === 'mcp') return ms.catMcp;
  return ms.catWorkflows;
}

/** Returns the use-based Discover section heading. */
export function discoverSectionTitle(id: DiscoverSectionId, ms: MarketplaceStrings): string {
  if (id === 'featured') return ms.secFeaturedTitle;
  if (id === 'development') return ms.secDevelopmentTitle;
  if (id === 'design') return ms.secDesignTitle;
  if (id === 'documents') return ms.secDocumentsTitle;
  if (id === 'bots') return ms.secBotsTitle;
  if (id === 'from_kettu') return ms.secFromKettuTitle;
  if (id === 'community') return ms.secCommunityTitle;
  return ms.secMoreTitle;
}

/** Returns the use-based Discover section subtitle. */
export function discoverSectionSubtitle(id: DiscoverSectionId, ms: MarketplaceStrings): string {
  if (id === 'featured') return ms.secFeaturedSub;
  if (id === 'development') return ms.secDevelopmentSub;
  if (id === 'design') return ms.secDesignSub;
  if (id === 'documents') return ms.secDocumentsSub;
  if (id === 'bots') return ms.secBotsSub;
  if (id === 'from_kettu') return ms.secFromKettuSub;
  if (id === 'community') return ms.secCommunitySub;
  return ms.secMoreSub;
}

/** Returns a valid KettuIcon key for an item kind. */
export function marketplaceKindIcon(kind: MarketplaceItemKind): string {
  if (kind === 'plugin') return 'apps';
  if (kind === 'skill') return 'sparkles';
  if (kind === 'mcp') return 'database';
  return 'branch';
}
