// Bilingual EN + zh-Hans copy for Custom Project Icons, Home Projects & Bots strip,
// Global RequestBar/RequestSheet, Computer Scope Picker, ProjectPage, ImportSessions,
// WorktreeSettings, and ArchivedSessions — matching Kettu for iOS copy 1:1.

import type { ProjectIconColor, ProjectIconName } from '@kettu/kit';
import type { AppLanguage } from './Strings';

export interface ProjectStrings {
  // Project icon picker
  customizeIcon: string;
  iconsTab: string;
  emojiTab: string;
  searchIcons: string;
  iconColor: string;
  noMatchingIcons: string;
  typeOrPasteEmoji: string;
  useEmoji: string;
  enterSingleEmoji: string;
  computerOffline: string;
  reset: string;
  save: string;
  saving: string;
  couldNotUpdateIcon: string;

  // Computer scope & picker
  all: string;
  allComputers: string;
  computersTitle: string;
  needsYouCount: string;
  runningCount: string;
  sameNetwork: string;
  yourRelay: string;
  kettuRelay: string;
  kettuRelayRegion: string;
  connectingDots: string;
  reconnectingDots: string;
  needsKettuUpdate: string;
  cantConnect: string;
  offline: string;
  offlineSince: string;
  addComputer: string;

  // Global RequestBar & RequestSheet
  readingRequest: string;
  waitingForYou: string;
  requestOfflineHost: string;
  openSession: string;
  openBotName: string;
  openRun: string;
  openTask: string;
  stepOf: string;

  retry: string;
  botsTitle: string;
  newBot: string;
  openBot: string;
  newChat: string;
  tasks: string;
  pause: string;
  resume: string;
  botSettings: string;
  noProject: string;
  done: string;
  archivedSessions: string;
  resetsAt: string;
  markAsRead: string;
  newSession: string;
  files: string;
  changes: string;
  artifacts: string;
  removeProjectEllipsis: string;
  removeProjectTitle: string;
  removeProjectAction: string;
  removeProjectRunningStop: string;
  removeProjectFolderStays: string;
  couldNotRemoveProject: string;

  searchSessionsPrompt: string;
  noSessionsOutsideProject: string;
  sessionsStartedInProject: string;
  pinned: string;
  today: string;
  yesterday: string;
  earlierThisWeek: string;
  sessionsGroup: string;
  sessionCountOne: string;
  sessionCountMany: string;
  newSessionInProject: string;
  importSessionsEllipsis: string;
  importSessionsTitle: string;
  worktreeSettingsEllipsis: string;
  worktreeSettingsTitle: string;
  botsWorkingHere: string;
  noBotsWorkingHere: string;
  viewWorkSession: string;
  moveUp: string;
  moveDown: string;

  noImportableAgents: string;
  selectAllN: string;
  selectNone: string;
  showOlderSessions: string;
  readingDots: string;
  noSessionsForFolder: string;
  untitledSession: string;
  importedLabel: string;
  cacheMinLeft: string;
  forkACopy: string;
  importAction: string;
  importNSessions: string;

  // WorktreeSettingsPage
  terminalPermissionRequired: string;
  branchNameHeading: string;
  branchNameHint: string;
  filesToCopyHeading: string;
  setupCommandHeading: string;
  firstMessageWaits: string;
  firstMessageWaitsHint: string;
  cleanupHint: string;
  worktreeSaved: string;
  worktreeCopyPlaceholder: string;
  worktreeSetupPlaceholder: string;

  // ArchivedSessionsPage & ArchivedBar
  searchArchivedPrompt: string;
  selectAction: string;
  cancel: string;
  noneSelect: string;
  nSelected: string;
  selectSessions: string;
  projectFilter: string;
  allProjectsCount: string;
  agentFilter: string;
  allAgentsCount: string;
  selectGroup: string;
  deselectGroup: string;
  openReadOnly: string;
  restore: string;
  deleteAction: string;
  deleteEllipsis: string;
  deleteSessionTitle: string;
  deleteSessionBody: string;
  deleteBatchTitle: string;
  deleteBatchBody: string;
  noArchivedSessions: string;
  noMatchingArchived: string;
  clearFiltersHint: string;
  clearFilters: string;
  restoredOneToast: string;
  restoredManyToast: string;
  undo: string;
  subSessionOf: string;
  archivedReadOnlyBar: string;
}

const EN_PROJECT_STRINGS: ProjectStrings = {
  customizeIcon: 'Customize icon',
  iconsTab: 'Icons',
  emojiTab: 'Emoji',
  searchIcons: 'Search icons…',
  iconColor: 'Icon color',
  noMatchingIcons: 'No matching icons.',
  typeOrPasteEmoji: 'Type or paste an emoji…',
  useEmoji: 'Use',
  enterSingleEmoji: 'Enter a single emoji.',
  computerOffline: 'This computer is offline.',
  reset: 'Reset',
  save: 'Save',
  saving: 'Saving…',
  couldNotUpdateIcon: 'Could not update project icon',

  all: 'All',
  allComputers: 'All computers',
  computersTitle: 'Computers',
  needsYouCount: '{n} needs you',
  runningCount: '{n} running',
  sameNetwork: 'Local network',
  yourRelay: 'Your relay',
  kettuRelay: 'Official relay',
  kettuRelayRegion: 'Official relay · {region}',
  connectingDots: 'Connecting…',
  reconnectingDots: 'Reconnecting…',
  needsKettuUpdate: 'Update Kettu to connect',
  cantConnect: 'Can’t connect',
  offline: 'Offline',
  offlineSince: 'Offline since {when}',
  addComputer: 'Add a computer',

  readingRequest: 'Reading the request…',
  waitingForYou: 'Waiting for you',
  requestOfflineHost: '{host} is offline — reconnect to answer',
  openSession: 'Open session',
  openBotName: 'Open {name}',
  openRun: 'Open run',
  openTask: 'Open task',
  stepOf: 'Step {at} of {total} · {words}',

  retry: 'Retry',
  botsTitle: 'Bots',
  newBot: 'New Bot',
  openBot: 'Open Bot',
  newChat: 'New chat',
  tasks: 'Tasks',
  pause: 'Pause',
  resume: 'Resume',
  botSettings: 'Bot settings',
  noProject: 'No project',
  done: 'Done',
  archivedSessions: 'Archived sessions',
  resetsAt: 'resets {time}',
  markAsRead: 'Mark as read',
  newSession: 'New session',
  files: 'Files',
  changes: 'Changes',
  artifacts: 'Artifacts',
  removeProjectEllipsis: 'Remove project…',
  removeProjectTitle: 'Remove {name}?',
  removeProjectAction: 'Remove',
  removeProjectRunningStop: '{n} running sessions stop.',
  removeProjectFolderStays: 'The folder and its files stay on {host}.',
  couldNotRemoveProject: 'Couldn’t remove the project',

  searchSessionsPrompt: 'Search {n} sessions',
  noSessionsOutsideProject: 'No sessions outside a project on {host}.',
  sessionsStartedInProject: 'Sessions started in {name} show here.',
  pinned: 'Pinned',
  today: 'Today',
  yesterday: 'Yesterday',
  earlierThisWeek: 'Earlier this week',
  sessionsGroup: 'Sessions',
  sessionCountOne: '1 session',
  sessionCountMany: '{n} sessions',
  newSessionInProject: 'New session in {name}',
  importSessionsEllipsis: 'Import sessions…',
  importSessionsTitle: 'Import sessions',
  worktreeSettingsEllipsis: 'Worktree settings…',
  worktreeSettingsTitle: 'Worktree settings',
  botsWorkingHere: 'Bots working here',
  noBotsWorkingHere: 'No Bots working here',
  viewWorkSession: 'View work session',
  moveUp: 'Move up',
  moveDown: 'Move down',

  noImportableAgents: 'No agent here can list its sessions.',
  selectAllN: 'Select all {n}',
  selectNone: 'Select none',
  showOlderSessions: 'Show older sessions',
  readingDots: 'Reading…',
  noSessionsForFolder: 'No sessions for this folder.',
  untitledSession: 'Untitled session',
  importedLabel: 'Imported',
  cacheMinLeft: 'Cache {min} min left',
  forkACopy: 'Fork a copy',
  importAction: 'Import',
  importNSessions: 'Import {n} sessions',

  terminalPermissionRequired: 'Only the owner of this host can change these from here, unless they let paired devices use its terminal.',
  branchNameHeading: 'Branch name',
  branchNameHint: '{slug} is generated from the first message, {type} is the kind of change, and {issue} is an issue number. Default: kettu/{slug}.',
  filesToCopyHeading: 'Files to copy',
  setupCommandHeading: 'Setup command',
  firstMessageWaits: 'First message waits for setup',
  firstMessageWaitsHint: 'The agent starts once files are copied and the command has finished.',
  cleanupHint: 'When the last session in a worktree is archived, Kettu asks whether to remove it. Worktrees you made yourself are never touched.',
  worktreeSaved: 'Worktree settings saved',
  worktreeCopyPlaceholder: '.env\n.env.local',
  worktreeSetupPlaceholder: 'pnpm install',

  searchArchivedPrompt: 'Search {n} archived',
  selectAction: 'Select',
  cancel: 'Cancel',
  noneSelect: 'None',
  nSelected: '{n} selected',
  selectSessions: 'Select sessions',
  projectFilter: 'Project',
  allProjectsCount: 'All projects ({n})',
  agentFilter: 'Agent',
  allAgentsCount: 'All agents ({n})',
  selectGroup: 'Select group',
  deselectGroup: 'Deselect group',
  openReadOnly: 'Open read-only',
  restore: 'Restore',
  deleteAction: 'Delete',
  deleteEllipsis: 'Delete…',
  deleteSessionTitle: 'Delete “{title}”?',
  deleteSessionBody: 'The conversation is deleted from {host}. This can’t be undone.',
  deleteBatchTitle: 'Delete {n} archived sessions?',
  deleteBatchBody: 'These conversations are permanently deleted from {host}. This can’t be undone.',
  noArchivedSessions: 'No archived sessions',
  noMatchingArchived: 'No matching archived sessions',
  clearFiltersHint: 'Try clearing the search or filter to see more archived sessions.',
  clearFilters: 'Clear filters',
  restoredOneToast: 'Restored “{title}”',
  restoredManyToast: 'Restored {n} sessions',
  undo: 'Undo',
  subSessionOf: 'Sub-session of “{parent}”',
  archivedReadOnlyBar: 'Archived · read-only',
};

const ZH_PROJECT_STRINGS: ProjectStrings = {
  customizeIcon: '自定义图标',
  iconsTab: '图标',
  emojiTab: '表情',
  searchIcons: '搜索图标…',
  iconColor: '图标颜色',
  noMatchingIcons: '没有匹配的图标。',
  typeOrPasteEmoji: '输入或粘贴一个表情…',
  useEmoji: '使用',
  enterSingleEmoji: '请输入单个有效表情。',
  computerOffline: '此电脑当前离线。',
  reset: '恢复默认',
  save: '保存',
  saving: '保存中…',
  couldNotUpdateIcon: '无法更新项目图标',

  all: '全部',
  allComputers: '全部电脑',
  computersTitle: '电脑',
  needsYouCount: '{n} 项待处理',
  runningCount: '{n} 运行中',
  sameNetwork: '局域网',
  yourRelay: '自建中继',
  kettuRelay: '官方中继',
  kettuRelayRegion: '官方中继 · {region}',
  connectingDots: '正在连接…',
  reconnectingDots: '重新连接中…',
  needsKettuUpdate: '更新 Kettu 以连接',
  cantConnect: '无法连接',
  offline: '离线',
  offlineSince: '{when} 起离线',
  addComputer: '添加电脑',

  readingRequest: '正在读取请求…',
  waitingForYou: '等待你处理',
  requestOfflineHost: '{host} 当前离线，重新连接后可回复',
  openSession: '打开会话',
  openBotName: '打开 {name}',
  openRun: '打开运行记录',
  openTask: '打开任务',
  stepOf: '第 {at}/{total} 步 · {words}',

  retry: '重试',
  botsTitle: 'Bots',
  newBot: '新建 Bot',
  openBot: '打开 Bot',
  newChat: '新建对话',
  tasks: '任务',
  pause: '暂停',
  resume: '恢复',
  botSettings: 'Bot 设置',
  noProject: '无项目',
  done: '完成',
  archivedSessions: '已归档会话',
  resetsAt: '{time} 重置',
  markAsRead: '标为已读',
  newSession: '新建会话',
  files: '文件',
  changes: '变更',
  artifacts: '作品',
  removeProjectEllipsis: '移除项目…',
  removeProjectTitle: '移除「{name}」？',
  removeProjectAction: '移除',
  removeProjectRunningStop: '{n} 个运行中的会话将停止。',
  removeProjectFolderStays: '{host} 上的文件夹和本地文件不会被删除。',
  couldNotRemoveProject: '无法移除项目',

  searchSessionsPrompt: '搜索 {n} 个会话',
  noSessionsOutsideProject: '{host} 上暂无无项目会话。',
  sessionsStartedInProject: '在 {name} 中发起的会话会显示在这里。',
  pinned: '置顶',
  today: '今天',
  yesterday: '昨天',
  earlierThisWeek: '本周更早',
  sessionsGroup: '会话',
  sessionCountOne: '1 个会话',
  sessionCountMany: '{n} 个会话',
  newSessionInProject: '在 {name} 中新建会话',
  importSessionsEllipsis: '导入会话…',
  importSessionsTitle: '导入会话',
  worktreeSettingsEllipsis: 'Worktree 设置…',
  worktreeSettingsTitle: 'Worktree 设置',
  botsWorkingHere: '在此工作的 Bot',
  noBotsWorkingHere: '当前没有在此工作的 Bot',
  viewWorkSession: '查看工作会话',
  moveUp: '上移',
  moveDown: '下移',

  noImportableAgents: '此电脑上没有支持列出历史会话的 Agent。',
  selectAllN: '全选 {n} 项',
  selectNone: '取消全选',
  showOlderSessions: '加载更早会话',
  readingDots: '读取中…',
  noSessionsForFolder: '该目录下没有可导入的会话。',
  untitledSession: '未命名会话',
  importedLabel: '已导入',
  cacheMinLeft: '缓存剩余 {min} 分钟',
  forkACopy: '复制副本',
  importAction: '导入',
  importNSessions: '导入 {n} 个会话',

  terminalPermissionRequired: '仅宿主机拥有者可在此修改这些设置，除非允许配对设备使用该电脑终端。',
  branchNameHeading: '分支名称模板',
  branchNameHint: '{slug} 由首条消息生成，{type} 为变更类型，{issue} 为关联议题号。默认：kettu/{slug}。',
  filesToCopyHeading: '需复制的文件',
  setupCommandHeading: '初始化命令',
  firstMessageWaits: '首条消息等待初始化完成',
  firstMessageWaitsHint: '等文件复制和初始化命令完成后再启动 Agent。',
  cleanupHint: '当某个 Worktree 的最后一个会话归档时，Kettu 会询问是否清理。你自己创建的 Worktree 不会被改动。',
  worktreeSaved: '已保存 Worktree 设置',
  worktreeCopyPlaceholder: '.env\n.env.local',
  worktreeSetupPlaceholder: 'pnpm install',

  searchArchivedPrompt: '搜索 {n} 个已归档会话',
  selectAction: '选择',
  cancel: '取消',
  noneSelect: '取消全选',
  nSelected: '已选 {n} 项',
  selectSessions: '选择会话',
  projectFilter: '项目',
  allProjectsCount: '全部项目 ({n})',
  agentFilter: 'Agent',
  allAgentsCount: '全部 Agent ({n})',
  selectGroup: '全选本组',
  deselectGroup: '取消本组',
  openReadOnly: '只读查看',
  restore: '恢复',
  deleteAction: '删除',
  deleteEllipsis: '删除…',
  deleteSessionTitle: '删除「{title}」？',
  deleteSessionBody: '将从 {host} 上永久删除此对话，无法撤销。',
  deleteBatchTitle: '删除 {n} 个已归档会话？',
  deleteBatchBody: '将从 {host} 上永久删除这些对话，无法撤销。',
  noArchivedSessions: '暂无已归档会话',
  noMatchingArchived: '没有匹配的已归档会话',
  clearFiltersHint: '试试清空搜索词或筛选条件查看更多已归档会话。',
  clearFilters: '清除筛选',
  restoredOneToast: '已恢复「{title}」',
  restoredManyToast: '已恢复 {n} 个会话',
  undo: '撤销',
  subSessionOf: '「{parent}」的子会话',
  archivedReadOnlyBar: '已归档 · 只读',
};

export function projectStrings(lang: AppLanguage): ProjectStrings {
  return lang === 'zh-CN' ? ZH_PROJECT_STRINGS : EN_PROJECT_STRINGS;
}

export function localizedProjectIconColorName(color: ProjectIconColor | null, lang: AppLanguage): string {
  const zh = lang === 'zh-CN';
  if (color === null) return zh ? '默认' : 'Default';
  switch (color) {
    case 'red': return zh ? '红色' : 'Red';
    case 'orange': return zh ? '橙色' : 'Orange';
    case 'yellow': return zh ? '黄色' : 'Yellow';
    case 'green': return zh ? '绿色' : 'Green';
    case 'blue': return zh ? '蓝色' : 'Blue';
    case 'purple': return zh ? '紫色' : 'Purple';
    case 'pink': return zh ? '粉色' : 'Pink';
    case 'slate': return zh ? '灰蓝' : 'Slate';
  }
}

export function localizedProjectIconName(name: ProjectIconName, lang: AppLanguage): string {
  const zh = lang === 'zh-CN';
  switch (name) {
    case 'folder': return zh ? '文件夹' : 'Folder';
    case 'code': return zh ? '代码' : 'Source code';
    case 'terminal': return zh ? '终端' : 'Terminal';
    case 'git-branch': return zh ? 'Git 分支' : 'Git branch';
    case 'bug': return zh ? '调试' : 'Bug';
    case 'wrench': return zh ? '工具' : 'Tools';
    case 'settings': return zh ? '设置' : 'Settings';
    case 'globe': return zh ? '网页' : 'Web';
    case 'server': return zh ? '服务器' : 'Server';
    case 'database': return zh ? '数据库' : 'Database';
    case 'cloud': return zh ? '云端' : 'Cloud';
    case 'cpu': return zh ? '芯片' : 'CPU';
    case 'smartphone': return zh ? '移动端' : 'Mobile';
    case 'laptop': return zh ? '桌面端' : 'Desktop';
    case 'sparkles': return zh ? '智能' : 'AI';
    case 'brain': return zh ? '大脑' : 'Brain';
    case 'robot': return zh ? '机器人' : 'Robot';
    case 'flask': return zh ? '实验' : 'Lab';
    case 'rocket': return zh ? '火箭' : 'Rocket';
    case 'bolt': return zh ? '闪电' : 'Bolt';
    case 'palette': return zh ? '设计' : 'Design';
    case 'layers': return zh ? '架构' : 'Layers';
    case 'cube': return zh ? '模块' : 'Module';
    case 'package': return zh ? '依赖包' : 'Package';
    case 'file': return zh ? '文档' : 'Document';
    case 'book': return zh ? '知识库' : 'Book';
    case 'notebook': return zh ? '笔记' : 'Notes';
    case 'briefcase': return zh ? '工作' : 'Work';
    case 'chart': return zh ? '图表' : 'Analytics';
    case 'shield': return zh ? '安全' : 'Security';
    case 'lock': return zh ? '私密' : 'Private';
    case 'compass': return zh ? '探索' : 'Explore';
    case 'home': return zh ? '主项目' : 'Home';
    case 'star': return zh ? '星标' : 'Favorite';
    case 'heart': return zh ? '喜欢' : 'Heart';
    case 'flame': return zh ? '核心' : 'Flame';
    case 'bulb': return zh ? '灵感' : 'Idea';
    case 'coffee': return zh ? '日常' : 'Coffee';
    case 'gamepad': return zh ? '游戏' : 'Game';
    case 'music': return zh ? '音乐' : 'Music';
    case 'camera': return zh ? '影像' : 'Media';
    case 'bookmark': return zh ? '书签' : 'Bookmark';
  }
}

export function formatMonthHeading(year: number, monthIndex: number, lang: AppLanguage, nowYear: number = new Date().getFullYear()): string {
  if (lang === 'zh-CN') {
    const m = monthIndex + 1;
    return year === nowYear ? `${m}月` : `${year}年${m}月`;
  }
  const months: string[] = [
    'January', 'February', 'March', 'April', 'May', 'June',
    'July', 'August', 'September', 'October', 'November', 'December',
  ];
  const label = months[monthIndex] ?? '';
  return year === nowYear ? label : `${label} ${year}`;
}
