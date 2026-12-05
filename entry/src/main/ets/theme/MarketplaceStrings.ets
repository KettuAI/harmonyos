// Marketplace v2 双语文案表，覆盖 Discover / Installed / Published 三空间与详情弹层。

import type { MarketplaceCategory, MarketplaceItemKind, MarketplaceSpace } from '@kettu/kit';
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
  loadMore: string;
  actionInstall: string;
  actionConnect: string;
  actionSetup: string;
  actionInstalled: string;
  trustOfficial: string;
  trustVerified: string;
  trustCommunity: string;
  installedEmpty: string;
  installedEmptyCategory: string;
  installedNeedsAttentionTitle: string;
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
  searchDiscoverPlaceholder: 'Search Marketplace',
  searchInstalledPlaceholder: 'Filter installed capabilities',
  searchPublishedPlaceholder: 'Search published items',
  catAll: 'All',
  catPlugins: 'Plugins',
  catSkills: 'Skills',
  catMcp: 'MCP',
  catWorkflows: 'Workflows',
  chooseHostTitle: 'Switch computer',
  hostOnline: 'Online',
  hostOffline: 'Offline',
  publicReadOnlyBanner: 'Browsing public catalog read-only. Sign in on this computer to sync private items and publish.',
  discoverSignInRequired: 'Sign in to Kettu on this computer and enable Kettu services to browse private items.',
  discoverLoadFailed: 'Could not load the Marketplace catalog. Try again.',
  discoverEmpty: 'No Marketplace items available yet.',
  discoverNoMatches: 'No items match your current filter.',
  loadMore: 'Load more',
  actionInstall: 'Install',
  actionConnect: 'Connect',
  actionSetup: 'Set up',
  actionInstalled: 'Installed',
  trustOfficial: 'Official',
  trustVerified: 'Verified',
  trustCommunity: 'Community',
  installedEmpty: 'Nothing installed on this computer yet.',
  installedEmptyCategory: 'No installed items in this category.',
  installedNeedsAttentionTitle: 'Needs attention',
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
  installedManageHint: 'Open Kettu on this computer to toggle, configure settings, import external items, or update.',
  publishedSignInTitle: 'Publish to Kettu Marketplace',
  publishedSignInBody: 'Sign in to your Kettu account on this computer and enable Kettu services to publish Plugins, Skills, MCP servers, and Workflows.',
  publishedBenefitPublic: 'Public listings are free and do not count toward cloud storage.',
  publishedBenefitPrivate: 'Only me listings sync securely across your own signed-in computers.',
  publishedBenefitReview: 'Public submissions go through safety review with clear status tracking.',
  publishedLoadFailed: 'Could not load your published items. Try again.',
  publishedEmpty: 'You have not published anything yet.',
  publishedEmptyHint: 'Publish a folder from Kettu on your computer or ask an agent via the built-in Marketplace tools.',
  publishedNoMatches: 'No published items match your search.',
  publishedCountLabel: 'Listings',
  publishedTotalInstalls: 'Total installs',
  publishedWeekInstalls: '7-day',
  publishedDraftBadge: 'Draft',
  publishedPrivateNote: 'Your computers',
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
  detailInstallGuideTitle: 'Install & open on computer',
  detailInstallGuideDiscover: 'Open Marketplace in Kettu on the selected computer to review permissions and install or connect this item.',
  detailInstallGuideInstalled: 'Already installed on the selected computer. Manage switches, secrets, or updates in Kettu on that computer.',
  detailInstallGuideBuiltIn: 'Built into Kettu and always available to enabled agents on this computer.',
  detailInstallGuidePublished: 'Manage versions, visibility, or resubmit reviews in Kettu on your computer.',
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
  searchPublishedPlaceholder: '搜索已发布条目',
  catAll: '全部',
  catPlugins: '插件',
  catSkills: 'Skills',
  catMcp: 'MCP',
  catWorkflows: 'Workflows',
  chooseHostTitle: '切换电脑',
  hostOnline: '在线',
  hostOffline: '离线',
  publicReadOnlyBanner: '当前为公开目录只读浏览。在这台电脑登录 Kettu 后可同步私有条目并发布。',
  discoverSignInRequired: '请在这台电脑上登录 Kettu 并开启 Kettu 服务，以浏览完整市场。',
  discoverLoadFailed: '未能完整加载市场目录，请重试。',
  discoverEmpty: '暂无市场条目。',
  discoverNoMatches: '没有符合当前筛选或搜索条件的条目。',
  loadMore: '加载更多',
  actionInstall: '安装',
  actionConnect: '连接',
  actionSetup: '设置',
  actionInstalled: '已安装',
  trustOfficial: '官方',
  trustVerified: '认证发布者',
  trustCommunity: '社区',
  installedEmpty: '这台电脑暂未安装任何扩展能力。',
  installedEmptyCategory: '当前分类下暂无已安装项。',
  installedNeedsAttentionTitle: '需要处理',
  installedBuiltInBadge: '内置',
  installedExternalBadge: '在别处发现',
  installedStatusReady: '可用',
  installedStatusRunning: '运行中',
  installedStatusNeedsSetup: '需要配置',
  installedStatusNeedsSignIn: '需要重新连接',
  installedStatusNeedsReview: '等待审核',
  installedStatusUpdateAvailable: '有新版本',
  installedStatusError: '异常',
  installedStatusOff: '已关闭',
  installedStatusExternal: '外部发现',
  installedToolsSuffix: '个工具',
  installedStepsSuffix: '步',
  installedManageHint: '请在所选电脑的 Kettu 客户端中管理开关、填写密钥、导入外部项或更新版本。',
  publishedSignInTitle: '发布到 Kettu Marketplace',
  publishedSignInBody: '在已配对的电脑上登录 Kettu 账号并开启 Kettu 服务，即可发布和管理自己的插件、Skills、MCP 与 Workflows。',
  publishedBenefitPublic: '公开条目免费发布，不占用个人云端存储额度。',
  publishedBenefitPrivate: '“仅自己”私有条目可在你登录同一账号的电脑间安全同步。',
  publishedBenefitReview: '公开提交走安全审核流程，审核进度与原因清晰可查。',
  publishedLoadFailed: '未能加载已发布列表，请重试。',
  publishedEmpty: '你还没有发布过任何条目。',
  publishedEmptyHint: '可在电脑端 Marketplace 选择文件夹发布，或通过内置工具让智能体协助发布。',
  publishedNoMatches: '没有匹配的已发布条目。',
  publishedCountLabel: '已发布',
  publishedTotalInstalls: '总安装',
  publishedWeekInstalls: '近 7 天',
  publishedDraftBadge: '草稿',
  publishedPrivateNote: '仅你的电脑',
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
  detailInstallGuideTitle: '安装与管理说明',
  detailInstallGuideDiscover: '请在当前所选电脑的 Kettu Marketplace 中查看权限并一键安装或连接此条目。',
  detailInstallGuideInstalled: '此条目已安装到当前所选电脑。可在电脑端 Kettu 中调整开关、密钥或检查更新。',
  detailInstallGuideBuiltIn: '由 Kettu 内置提供，自动随已启用的智能体生效，无需手动安装。',
  detailInstallGuidePublished: '可在电脑端 Kettu 的已发布页面发布新版本、修改可见性或查看完整审核记录。',
  detailSwitchToInstalled: '前往已安装查看',
  detailClose: '关闭',
  noHostPaired: '请先配对一台电脑后再浏览市场。',
};

/** 返回当前语言的 Marketplace v2 文案表 */
export function marketplaceStrings(language: AppLanguage): MarketplaceStrings {
  return language === 'zh-CN' ? ZH : EN;
}

/** 获取顶层空间标签 */
export function marketplaceSpaceLabel(space: MarketplaceSpace, ms: MarketplaceStrings): string {
  if (space === 'discover') return ms.spaceDiscover;
  if (space === 'installed') return ms.spaceInstalled;
  return ms.spacePublished;
}

/** 获取二级品类标签 */
export function marketplaceCategoryLabel(category: MarketplaceCategory, ms: MarketplaceStrings): string {
  if (category === 'all') return ms.catAll;
  if (category === 'plugin') return ms.catPlugins;
  if (category === 'skill') return ms.catSkills;
  if (category === 'mcp') return ms.catMcp;
  return ms.catWorkflows;
}

/** 返回品类对应的 KettuIcon 图标键名 */
export function marketplaceKindIcon(kind: MarketplaceItemKind): string {
  if (kind === 'plugin') return 'apps';
  if (kind === 'skill') return 'sparkles';
  if (kind === 'mcp') return 'database';
  return 'branch';
}
