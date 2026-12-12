// Bilingual EN / zh-CN copy for the 13-tile Session Workbench Sheet & Tablet Pane,
// Artifacts pane filters, Native Plugin Panels & Add Panel sheet, and Full Swarm UI.
// Owned exclusively by H3 (`Strings.ets` stays untouched).

import type { AppLanguage } from './Strings';

export interface WorkbenchSwarmCopy {
  // Workbench Sheet & Tablet Pane (D1)
  workbenchTitle: string;
  sessionFallback: string;
  tileFiles: string;
  tileChanges: string;
  tileTerminal: string;
  tileBrowser: string;
  tileDevices: string;
  tileComputer: string;
  tileBoard: string;
  tileSubSessions: string;
  tileRequests: string;
  tileArtifacts: string;
  tileSwarm: string;
  tileAddPanel: string;
  subAllFiles: string;
  subChangedCount: string;
  subNoChanges: string;
  subNoneOpen: string;
  subNoPage: string;
  subAgentUsing: string;
  subNotInUse: string;
  subIdle: string;
  subNone: string;
  subNeedsYou: string;
  subRunning: string;
  subMembers: string;
  subActiveRatio: string;
  subNeedsSetup: string;
  subFromPlugins: string;
  rowSideChat: string;
  rowOutline: string;
  rowTurnsCount: string;
  rowFindInSession: string;
  rowSessionInfo: string;
  backToWorkbench: string;
  // Artifacts pane filters
  artifactsThisSession: string;
  artifactsInProject: string;
  artifactsEmptySession: string;
  artifactsEmptyProject: string;
  artifactsEmptyDetail: string;
  // Plugin Panels & Add Panel Sheet
  addPanelTitle: string;
  addPanelFromHost: string;
  addPanelEmptyTitle: string;
  addPanelEmptyDetail: string;
  addPanelFootnote: string;
  findPluginsMarketplace: string;
  pluginOpenedBadge: string;
  pluginNeedsSetupBadge: string;
  pluginUpdatedAt: string;
  pluginFromFooter: string;
  pluginSettingsAction: string;
  pluginSetUpTitle: string;
  pluginSetUpNeeds: string;
  pluginSetUpFallback: string;
  pluginSetUpButton: string;
  pluginCouldNotLoad: string;
  pluginUnavailableHost: string;
  pluginViewMissing: string;
  pluginScriptStopped: string;
  pluginTimeout: string;
  pluginUnsupportedTitle: string;
  pluginUnsupportedDetail: string;
  pluginNothingToShow: string;
  pluginNoContent: string;
  pluginEmptyTitle: string;
  pluginEmptyDetail: string;
  pluginShowingFirst: string;
  pluginActionFailed: string;
  pluginConfirm: string;
  pluginRefresh: string;
  // Swarm UI (Live Dock, Board, Members, Graph, Member DM)
  swarmTitle: string;
  swarmDockPrefix: string;
  swarmActiveStandby: string;
  swarmDoneRatio: string;
  swarmLive: string;
  swarmDone: string;
  swarmIdle: string;
  swarmBrief: string;
  swarmStall: string;
  swarmTabBoard: string;
  swarmTabMembers: string;
  swarmTabGraph: string;
  swarmSearchBoard: string;
  swarmFollow: string;
  swarmAllChannels: string;
  swarmNewMessages: string;
  swarmNoMatchingPosts: string;
  swarmClearFilterHint: string;
  swarmSearchMembers: string;
  swarmSectionCoordinator: string;
  swarmSectionWorking: string;
  swarmSectionStandby: string;
  swarmSectionRemoved: string;
  swarmQuotaPaused: string;
  swarmLatestSeq: string;
  swarmActionOpenSession: string;
  swarmActionSwitchModel: string;
  swarmActionRemove: string;
  swarmActionsFootnote: string;
  swarmDraftedForCoordinator: string;
  swarmTapNodeHint: string;
  swarmEmptyTitle: string;
  swarmEmptyDetail: string;
  swarmRoleCoordinator: string;
  swarmRoleWorker: string;
  swarmRoleVerifier: string;
  swarmRoleMonitor: string;
  swarmWorkspaceInherit: string;
  swarmWorkspaceShare: string;
  swarmWorkspaceBranch: string;
  swarmWorkspaceShortInherit: string;
  swarmWorkspaceShortShare: string;
  swarmWorkspaceShortBranch: string;
  swarmDmBriefHeader: string;
  swarmDmBanner: string;
  swarmDmPrivateHint: string;
  swarmDmRequestSwitch: string;
  swarmDmPlaceholder: string;
  swarmDmWorking: string;
  swarmDmOnlySeesIt: string;
  swarmDmNoSessionYet: string;
  swarmRemovedSubtitle: string;
  swarmRemovedNotice: string;
  swarmBackToCoordinator: string;
  swarmTimeNow: string;
  reload: string;
  cancel: string;
  close: string;
}

const EN: WorkbenchSwarmCopy = {
  workbenchTitle: 'Workbench',
  sessionFallback: 'Session',
  tileFiles: 'Files',
  tileChanges: 'Changes',
  tileTerminal: 'Terminal',
  tileBrowser: 'Browser',
  tileDevices: 'Devices',
  tileComputer: 'Computer',
  tileBoard: 'Board',
  tileSubSessions: 'Sub-sessions',
  tileRequests: 'Requests',
  tileArtifacts: 'Artifacts',
  tileSwarm: 'Swarm',
  tileAddPanel: 'Add a panel',
  subAllFiles: 'All files',
  subChangedCount: '{count} changed',
  subNoChanges: 'No changes',
  subNoneOpen: 'None open',
  subNoPage: 'No page',
  subAgentUsing: 'Agent is using',
  subNotInUse: 'Not in use',
  subIdle: 'Idle',
  subNone: 'None',
  subNeedsYou: '{count} needs you',
  subRunning: '{count} running',
  subMembers: '{count} members',
  subActiveRatio: '{active}/{total} active',
  subNeedsSetup: 'Needs setup',
  subFromPlugins: 'From plugins',
  rowSideChat: 'Side chat',
  rowOutline: 'Outline',
  rowTurnsCount: '{count} turns',
  rowFindInSession: 'Find in session',
  rowSessionInfo: 'Session info',
  backToWorkbench: 'Workbench',
  artifactsThisSession: 'This session',
  artifactsInProject: 'In this project',
  artifactsEmptySession: 'No artifacts in this session',
  artifactsEmptyProject: 'No artifacts in this project',
  artifactsEmptyDetail: 'Pages, documents, and slides agents write for this work show here.',
  addPanelTitle: 'Add a panel',
  addPanelFromHost: 'From your plugins on {host}',
  addPanelEmptyTitle: 'No plugin panels installed',
  addPanelEmptyDetail: 'Install a plugin with a session panel from Marketplace to add it to your Workbench.',
  addPanelFootnote: "Only the views a plugin marks as panels are listed. A plugin's own status and tests stay on its page in Marketplace.",
  findPluginsMarketplace: 'Find plugins in Marketplace',
  pluginOpenedBadge: 'Opened',
  pluginNeedsSetupBadge: 'Needs setup',
  pluginUpdatedAt: 'Updated {time}',
  pluginFromFooter: 'From the {plugin} plugin',
  pluginSettingsAction: 'Plugin settings',
  pluginSetUpTitle: 'Set up {plugin} to see {view} here',
  pluginSetUpNeeds: "{plugin} needs {fields}, set once on the plugin's page.",
  pluginSetUpFallback: 'Finish setting up {plugin} on its plugin page.',
  pluginSetUpButton: 'Set up {plugin}',
  pluginCouldNotLoad: "Couldn't load {view}",
  pluginUnavailableHost: "The plugin host isn't running on {host}.",
  pluginViewMissing: "This view isn't available on {host}.",
  pluginScriptStopped: "{plugin}'s script stopped running.",
  pluginTimeout: '{plugin} took too long to answer.',
  pluginUnsupportedTitle: 'Update Kettu to view this panel',
  pluginUnsupportedDetail: 'This plugin view uses “{kind}”, which this version of Kettu doesn’t draw yet.',
  pluginNothingToShow: 'Nothing to show',
  pluginNoContent: 'This plugin view returned no content.',
  pluginEmptyTitle: 'Nothing here yet',
  pluginEmptyDetail: 'Refresh to check again.',
  pluginShowingFirst: 'Showing the first {count} items.',
  pluginActionFailed: 'Action failed.',
  pluginConfirm: 'Confirm',
  pluginRefresh: 'Refresh',
  swarmTitle: 'Swarm',
  swarmDockPrefix: 'Swarm · {title}',
  swarmActiveStandby: '{active} active · {standby} standby',
  swarmDoneRatio: '{done} / {total} done',
  swarmLive: 'Live',
  swarmDone: 'Done',
  swarmIdle: 'Idle',
  swarmBrief: 'Brief',
  swarmStall: 'Stall',
  swarmTabBoard: 'Board',
  swarmTabMembers: 'Members',
  swarmTabGraph: 'Graph',
  swarmSearchBoard: 'Search posts, @member or #seq…',
  swarmFollow: 'Follow',
  swarmAllChannels: 'All channels',
  swarmNewMessages: 'New messages',
  swarmNoMatchingPosts: 'No matching posts',
  swarmClearFilterHint: 'Clear the filter to see all posts on the shared board.',
  swarmSearchMembers: 'Search members, roles or models…',
  swarmSectionCoordinator: 'Coordinator',
  swarmSectionWorking: 'Working',
  swarmSectionStandby: 'Standby · idle at zero cost',
  swarmSectionRemoved: 'Removed',
  swarmQuotaPaused: 'Quota paused',
  swarmLatestSeq: 'Latest #{seq}',
  swarmActionOpenSession: 'Open session',
  swarmActionSwitchModel: 'Switch model…',
  swarmActionRemove: 'Remove',
  swarmActionsFootnote: 'Switch model and Remove go to @coordinator as a message you check before sending.',
  swarmDraftedForCoordinator: 'Drafted message for @coordinator',
  swarmTapNodeHint: 'Tap a node to focus its links',
  swarmEmptyTitle: 'No Swarm in this session',
  swarmEmptyDetail: 'Start a Swarm with /swarm to watch its shared board, members, and collaboration graph here.',
  swarmRoleCoordinator: 'Coordinator',
  swarmRoleWorker: 'Worker',
  swarmRoleVerifier: 'Verifier',
  swarmRoleMonitor: 'Monitor',
  swarmWorkspaceInherit: 'Shared workspace',
  swarmWorkspaceShare: 'Shared copy',
  swarmWorkspaceBranch: 'Isolated clone',
  swarmWorkspaceShortInherit: 'shared',
  swarmWorkspaceShortShare: 'share',
  swarmWorkspaceShortBranch: 'clone',
  swarmDmBriefHeader: 'Brief from @coordinator',
  swarmDmBanner: 'Direct message · @{name}',
  swarmDmPrivateHint: 'Only this member sees it, not the shared board',
  swarmDmRequestSwitch: 'Request model switch',
  swarmDmPlaceholder: 'Direct message @{name}…',
  swarmDmWorking: '@{name} is working…',
  swarmDmOnlySeesIt: 'Direct message · only @{name} sees it',
  swarmDmNoSessionYet: "@{name} doesn't have an active direct session yet.",
  swarmRemovedSubtitle: 'Removed',
  swarmRemovedNotice: '@{name} was permanently removed by the Coordinator and its workspace was cleaned up.',
  swarmBackToCoordinator: 'Back to Coordinator',
  swarmTimeNow: 'Now',
  reload: 'Reload',
  cancel: 'Cancel',
  close: 'Close',
};

const ZH: WorkbenchSwarmCopy = {
  workbenchTitle: '工作台',
  sessionFallback: '会话',
  tileFiles: '文件',
  tileChanges: '改动',
  tileTerminal: '终端',
  tileBrowser: '浏览器',
  tileDevices: '设备',
  tileComputer: '电脑',
  tileBoard: '看板',
  tileSubSessions: '子会话',
  tileRequests: '请求',
  tileArtifacts: '产物',
  tileSwarm: 'Swarm',
  tileAddPanel: '添加面板',
  subAllFiles: '全部文件',
  subChangedCount: '{count} 处改动',
  subNoChanges: '无改动',
  subNoneOpen: '未打开',
  subNoPage: '无页面',
  subAgentUsing: '智能体使用中',
  subNotInUse: '未使用',
  subIdle: '空闲',
  subNone: '暂无',
  subNeedsYou: '{count} 项待处理',
  subRunning: '{count} 运行中',
  subMembers: '{count} 位成员',
  subActiveRatio: '{active}/{total} 活跃',
  subNeedsSetup: '需要配置',
  subFromPlugins: '来自插件',
  rowSideChat: '旁白对话',
  rowOutline: '大纲',
  rowTurnsCount: '{count} 轮',
  rowFindInSession: '在会话中查找',
  rowSessionInfo: '会话信息',
  backToWorkbench: '工作台',
  artifactsThisSession: '本会话',
  artifactsInProject: '此项目',
  artifactsEmptySession: '此会话暂无产物',
  artifactsEmptyProject: '此项目暂无产物',
  artifactsEmptyDetail: '智能体为这项工作创建的页面、文档和幻灯片会显示在这里。',
  addPanelTitle: '添加面板',
  addPanelFromHost: '来自 {host} 上已安装的插件',
  addPanelEmptyTitle: '尚未安装插件面板',
  addPanelEmptyDetail: '从应用市场安装带会话面板的插件后，即可添加到工作台。',
  addPanelFootnote: '这里仅列出插件声明为会话面板的视图。插件自身的状态和测试仍在应用市场的插件详情页。',
  findPluginsMarketplace: '前往应用市场查找插件',
  pluginOpenedBadge: '已打开',
  pluginNeedsSetupBadge: '需要配置',
  pluginUpdatedAt: '更新于 {time}',
  pluginFromFooter: '来自 {plugin} 插件',
  pluginSettingsAction: '插件设置',
  pluginSetUpTitle: '先配置 {plugin} 以在此查看 {view}',
  pluginSetUpNeeds: '{plugin} 需要先填写 {fields}，在插件页面配置一次即可。',
  pluginSetUpFallback: '请前往 {plugin} 的插件页面完成配置。',
  pluginSetUpButton: '配置 {plugin}',
  pluginCouldNotLoad: '无法加载 {view}',
  pluginUnavailableHost: '{host} 上的插件宿主未运行。',
  pluginViewMissing: '此视图在 {host} 上不可用。',
  pluginScriptStopped: '{plugin} 的脚本已停止运行。',
  pluginTimeout: '{plugin} 响应超时。',
  pluginUnsupportedTitle: '请更新 Kettu 以查看此面板',
  pluginUnsupportedDetail: '此插件视图使用了 “{kind}”，当前版本的 Kettu 暂不支持渲染。',
  pluginNothingToShow: '暂无内容',
  pluginNoContent: '此插件视图未返回任何内容。',
  pluginEmptyTitle: '这里还没有内容',
  pluginEmptyDetail: '刷新以重新检查。',
  pluginShowingFirst: '仅显示前 {count} 项。',
  pluginActionFailed: '操作失败。',
  pluginConfirm: '确认',
  pluginRefresh: '刷新',
  swarmTitle: 'Swarm',
  swarmDockPrefix: 'Swarm · {title}',
  swarmActiveStandby: '{active} 运行中 · {standby} 待命',
  swarmDoneRatio: '已完成 {done} / {total}',
  swarmLive: '实时',
  swarmDone: '已完成',
  swarmIdle: '空闲',
  swarmBrief: '简报',
  swarmStall: '阻塞',
  swarmTabBoard: '留言板',
  swarmTabMembers: '成员',
  swarmTabGraph: '协作图',
  swarmSearchBoard: '搜索留言、@成员 或 #序号…',
  swarmFollow: '跟随',
  swarmAllChannels: '全部频道',
  swarmNewMessages: '新留言',
  swarmNoMatchingPosts: '没有匹配的留言',
  swarmClearFilterHint: '清除筛选条件即可查看共享留言板上的全部留言。',
  swarmSearchMembers: '搜索成员、角色或模型…',
  swarmSectionCoordinator: '协调者',
  swarmSectionWorking: '工作中',
  swarmSectionStandby: '待命 · 零开销休眠',
  swarmSectionRemoved: '已移除',
  swarmQuotaPaused: '额度暂停',
  swarmLatestSeq: '最新 #{seq}',
  swarmActionOpenSession: '打开私聊会话',
  swarmActionSwitchModel: '切换模型…',
  swarmActionRemove: '移除成员',
  swarmActionsFootnote: '切换模型与移除成员会先填入 @coordinator 的输入框，由你确认后再发送。',
  swarmDraftedForCoordinator: '已为 @coordinator 起草消息',
  swarmTapNodeHint: '点按节点可高亮其通信连线',
  swarmEmptyTitle: '此会话未开启 Swarm',
  swarmEmptyDetail: '使用 /swarm 启动多智能体协作后，即可在此查看共享留言板、成员状态与协作图。',
  swarmRoleCoordinator: '协调者',
  swarmRoleWorker: '协作者',
  swarmRoleVerifier: '验证者',
  swarmRoleMonitor: '监控者',
  swarmWorkspaceInherit: '共享工作区',
  swarmWorkspaceShare: '共享副本',
  swarmWorkspaceBranch: '独立克隆',
  swarmWorkspaceShortInherit: '共享',
  swarmWorkspaceShortShare: '副本',
  swarmWorkspaceShortBranch: '克隆',
  swarmDmBriefHeader: '来自 @coordinator 的任务简报',
  swarmDmBanner: '私聊 · @{name}',
  swarmDmPrivateHint: '仅此成员可见，不会发到共享留言板',
  swarmDmRequestSwitch: '请求切换模型',
  swarmDmPlaceholder: '私聊 @{name}…',
  swarmDmWorking: '@{name} 正在工作中…',
  swarmDmOnlySeesIt: '私聊 · 仅 @{name} 可见',
  swarmDmNoSessionYet: '@{name} 还没有活跃的私聊会话。',
  swarmRemovedSubtitle: '已移除',
  swarmRemovedNotice: '@{name} 已被协调者永久移除，其独立工作区已清理。',
  swarmBackToCoordinator: '返回协调者',
  swarmTimeNow: '刚刚',
  reload: '重新加载',
  cancel: '取消',
  close: '关闭',
};

export function workbenchSwarmCopy(language: AppLanguage): WorkbenchSwarmCopy {
  return language === 'zh-CN' ? ZH : EN;
}
