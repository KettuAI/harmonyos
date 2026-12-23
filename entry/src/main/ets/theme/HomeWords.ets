// The words of Home, the bars around it and the computer drawer.

import type { AppLanguage } from './Strings';

export interface HomeWords {
  bots: string;
  lan: string;
  projects: string;
  pinned: string;
  needsYou: string;
  working: string;
  done: string;
  paused: string;
  running: string;
  unread: string;
  all: string;
  limit: string;
  failed: string;
  now: string;
  minutes: string;
  hours: string;
  days: string;
  chats: string;
  mainChat: string;
  newChat: string;
  tasks: string;
  about: string;
  moveToTop: string;
  markRead: string;
  markUnread: string;
  pause: string;
  resume: string;
  showOnly: string;
  open: string;
  onComputer: string;
  addTo: string;
  add: string;
  newBot: string;
  openProjectMore: string;
  filter: string;
  clear: string;
  retry: string;
  reconnecting: string;
  updating: string;
  restartingForUpdate: string;
  asOf: string;
  allAway: string;
  oneAway: string;
  allOld: string;
  noNetwork: string;
  deviceOffline: string;
  phone: string;
  tablet: string;
  nothingHere: string;
  allCount: string;
  firstBot: string;
  firstBotNote: string;
  firstProject: string;
  connectTitle: string;
  connectNote: string;
  scanCode: string;
  otherWays: string;
  noProject: string;
  openProject: string;
  newSession: string;
  markAllRead: string;
  pinProject: string;
  unpinProject: string;
  sortBy: string;
  sortRecent: string;
  sortCreated: string;
  sortName: string;
  sortCustom: string;
  sortCustomOrder: string;
  sortPin: string;
  editProject: string;
  worktreeSettings: string;
  showArchived: string;
  showArchivedCount: string;
  files: string;
  changes: string;
  archiveProject: string;
  removeProject: string;
  pin: string;
  unpin: string;
  rename: string;
  mute: string;
  unmute: string;
  muted: string;
  fork: string;
  newSubSession: string;
  pullRequest: string;
  copyResume: string;
  archiveAll: string;
  archiveOnlyThis: string;
  archive: string;
  delete: string;
  deleteMore: string;
  stop: string;
  cancel: string;
  openBotChat: string;
  archiveFinished: string;
  moveBackPrivate: string;
  archivedSessionsToast: string;
  archivedToast: string;
  movedToast: string;
  moveFailed: string;
  undo: string;
  fromBot: string;
  aBot: string;
  sessionsCount: string;
  archiveProjectTitle: string;
  archiveProjectNote: string;
  deleteSessionTitle: string;
  deleteSessionNote: string;
  deleteTaskTitle: string;
  deleteTaskNote: string;
  removeProjectTitle: string;
  removeProjectNote: string;
  removeProjectRunning: string;
  removeProjectSessions: string;
  remove: string;
  projectStays: string;
  computers: string;
  allComputers: string;
  onlineOf: string;
  needYou: string;
  addComputer: string;
  addComputerMore: string;
  addAnother: string;
  moveUp: string;
  moveDown: string;
  viewOptions: string;
  byComputer: string;
  flat: string;
  sort: string;
  onlyShow: string;
  emptyProjects: string;
  expandAll: string;
  collapseAll: string;
  selectSessions: string;
  archivedSessions: string;
  cleanBots: string;
  offline: string;
  memory: string;
  disk: string;
  network: string;
  power: string;
  freeOf: string;
  runningCount: string;
  timeLeft: string;
  cores: string;
  home: string;
  library: string;
  routines: string;
  usage: string;
  search: string;
  you: string;
  overview: string;
  nextRequest: string;
  toLookAt: string;
  close: string;
  back: string;
  selected: string;
  selectAll: string;
  selectNone: string;
  deleteMany: string;
  deleteManyNote: string;
  marketplace: string;
  workflows: string;
  tryAgain: string;
  pairingWaits: string;
  review: string;
  idleHead: string;
  idleNote: string;
  deleteIdle: string;
  deleteIdleOne: string;
  keepAllIdle: string;
  cleanIdle: string;
  lastActive: string;
  neverActive: string;
  cleanFailed: string;
}

const EN: HomeWords = {
  bots: 'Bots',
  lan: 'LAN',
  projects: 'Projects',
  pinned: 'Pinned',
  needsYou: 'Needs you',
  working: 'Working',
  done: 'Done',
  paused: 'Paused',
  running: 'Running',
  unread: 'Unread',
  all: 'All',
  limit: 'Limit',
  failed: 'Failed',
  now: 'Now',
  minutes: '{n}m',
  hours: '{n}h',
  days: '{n}d',
  chats: '{n} chats',
  mainChat: 'Main chat',
  newChat: 'New chat',
  tasks: 'Tasks',
  about: 'About {name}',
  moveToTop: 'Move to top',
  markRead: 'Mark as read',
  markUnread: 'Mark as unread',
  pause: 'Pause',
  resume: 'Resume',
  showOnly: 'Show only {name}',
  open: 'Open {name}',
  onComputer: 'On {name}',
  addTo: 'Add to {name}',
  add: 'Add',
  newBot: 'New Bot…',
  openProjectMore: 'Open project…',
  filter: 'Filter: {name}',
  clear: 'Clear',
  retry: 'Retry',
  reconnecting: 'Reconnecting',
  updating: 'Updating…',
  restartingForUpdate: 'Restarting to install update…',
  asOf: 'As of {n}',
  allAway: 'No computer is connected. Open Kettu on your computer and its sessions show here.',
  oneAway: '{name} is not connected. Open Kettu on it and its sessions show here.',
  allOld: 'Kettu on your computer is too old. Update it there and its sessions show here.',
  noNetwork: 'Sessions show here once this device is back on a network.',
  deviceOffline: 'Your {device} is offline',
  phone: 'phone',
  tablet: 'tablet',
  nothingHere: 'Nothing here right now',
  allCount: 'All {n}',
  firstBot: 'Create your first Bot',
  firstBotNote: 'A role and a memory of its own',
  firstProject: 'Open a project on this computer',
  connectTitle: 'Connect your computer',
  connectNote: 'Agents run on your computer. Open Kettu there, then scan the code it shows.',
  scanCode: 'Scan the code',
  otherWays: 'Other ways to connect',
  noProject: 'No project',
  openProject: 'Open project',
  newSession: 'New session',
  markAllRead: 'Mark all as read',
  pinProject: 'Pin project',
  unpinProject: 'Unpin project',
  sortBy: 'Sort by',
  sortRecent: 'Recent',
  sortCreated: 'Created',
  sortName: 'Name',
  sortCustom: 'Custom',
  sortCustomOrder: 'Custom order',
  sortPin: 'Pin order',
  editProject: 'Edit project…',
  worktreeSettings: 'Worktree settings…',
  showArchived: 'Show archived',
  showArchivedCount: 'Show archived ({n})',
  files: 'Files',
  changes: 'Changes',
  archiveProject: 'Archive project…',
  removeProject: 'Remove project…',
  pin: 'Pin',
  unpin: 'Unpin',
  rename: 'Rename…',
  mute: 'Mute notifications',
  unmute: 'Unmute notifications',
  muted: 'Notifications muted',
  fork: 'Fork',
  newSubSession: 'New sub-session',
  pullRequest: 'Pull request #{n}',
  copyResume: 'Copy resume command',
  archiveAll: 'Archive all',
  archiveOnlyThis: 'Archive only this session',
  archive: 'Archive',
  delete: 'Delete',
  deleteMore: 'Delete…',
  stop: 'Stop',
  cancel: 'Cancel',
  openBotChat: 'Open Bot chat',
  archiveFinished: 'Archive {n} finished',
  moveBackPrivate: 'Move all back to Bot private',
  archivedSessionsToast: 'Archived {n} sessions',
  archivedToast: 'Archived “{name}”',
  movedToast: 'Moved {n} sessions back to Bot private',
  moveFailed: 'Couldn\'t change where some sessions show',
  undo: 'Undo',
  fromBot: 'From {name}',
  aBot: 'a Bot',
  sessionsCount: '{n} sessions',
  archiveProjectTitle: 'Archive “{name}”?',
  archiveProjectNote: 'Its sessions are archived and hidden from Home. The folder on {name} stays.',
  deleteSessionTitle: 'Delete this session?',
  deleteSessionNote: '“{name}” and its conversation are deleted on {m}.',
  deleteTaskTitle: 'Delete “{name}”?',
  deleteTaskNote: 'The task and its steps\' sessions can\'t be restored. Archive keeps them.',
  removeProjectTitle: 'Remove {name}?',
  removeProjectNote: 'The folder and its files stay on {name}.',
  removeProjectRunning: '{n} running sessions stop.',
  removeProjectSessions: 'Its {n} sessions leave Kettu.',
  remove: 'Remove',
  projectStays: 'The project stays on {name} and is not copied to this device; the agent reads and writes it there.',
  computers: 'Computers',
  allComputers: 'All computers',
  onlineOf: '{n} of {m} online',
  needYou: '{n} need you',
  addComputer: 'Add a computer',
  addComputerMore: 'Add a computer…',
  addAnother: 'Add another computer to see its sessions here too.',
  moveUp: 'Move up',
  moveDown: 'Move down',
  viewOptions: 'View options',
  byComputer: 'By computer',
  flat: 'Flat',
  sort: 'Sort',
  onlyShow: 'Only show',
  emptyProjects: 'Projects without sessions',
  expandAll: 'Expand all',
  collapseAll: 'Collapse all',
  selectSessions: 'Select sessions',
  archivedSessions: 'Archived sessions',
  cleanBots: 'Clean up unused Bots…',
  offline: 'Offline',
  memory: 'Memory',
  disk: 'Disk',
  network: 'Network',
  power: 'Power',
  freeOf: 'free of {n}',
  runningCount: '{n} running',
  timeLeft: '{n} left',
  cores: '{n} cores',
  home: 'Home',
  library: 'Library',
  routines: 'Routines',
  usage: 'Usage',
  search: 'Search',
  you: 'You',
  overview: 'Overview',
  nextRequest: 'Shows the next request',
  toLookAt: '{n} to look at',
  close: 'Close',
  back: 'Back',
  selected: '{n} selected',
  selectAll: 'Select all',
  selectNone: 'Select none',
  deleteMany: 'Delete {n} sessions?',
  deleteManyNote: 'They are deleted from the computer with everything in them. This cannot be undone.',
  marketplace: 'Marketplace',
  workflows: 'Workflows',
  tryAgain: 'That did not work. Try again.',
  pairingWaits: 'A device asks to pair',
  review: 'Review',
  idleHead: 'Idle for 30+ days',
  idleNote: 'Deleting removes the Bot and its workspace files while keeping historical work sessions.',
  deleteIdle: 'Delete {n} selected Bots',
  deleteIdleOne: 'Delete 1 selected Bot',
  keepAllIdle: 'Keep all & dismiss reminder',
  cleanIdle: 'Clean up idle Bots',
  lastActive: 'Last active {n}',
  neverActive: 'Never active',
  cleanFailed: 'Couldn\'t clean up Bots',
};

const ZH: HomeWords = {
  bots: 'Bots',
  lan: '内网',
  projects: '项目',
  pinned: '已置顶',
  needsYou: '等你处理',
  working: '正在工作',
  done: '完成',
  paused: '已暂停',
  running: '正在运行',
  unread: '未读',
  all: '全部',
  limit: '限额',
  failed: '失败',
  now: '刚刚',
  minutes: '{n} 分钟',
  hours: '{n} 小时',
  days: '{n} 天',
  chats: '{n} 个对话',
  mainChat: '主对话',
  newChat: '新对话',
  tasks: '任务',
  about: '关于 {name}',
  moveToTop: '置顶',
  markRead: '标为已读',
  markUnread: '标为未读',
  pause: '暂停',
  resume: '继续',
  showOnly: '仅显示 {name}',
  open: '打开 {name}',
  onComputer: '在 {name} 上',
  addTo: '添加到 {name}',
  add: '添加',
  newBot: '新建 Bot…',
  openProjectMore: '打开项目…',
  filter: '筛选：{name}',
  clear: '清除',
  retry: '重试',
  reconnecting: '正在重连',
  updating: '正在更新…',
  restartingForUpdate: '正在重启以安装更新…',
  asOf: '截至 {n}',
  allAway: '电脑都没连上。在电脑上打开 Kettu，连上后会话会显示在这里。',
  oneAway: '{name} 没连上。在那台电脑上打开 Kettu，连上后会话会显示在这里。',
  allOld: '电脑上的 Kettu 太旧了。在电脑上更新后，会话会显示在这里。',
  noNetwork: '这台设备连上网络后，会话会显示在这里。',
  deviceOffline: '你的{device}没有网络',
  phone: '手机',
  tablet: '平板',
  nothingHere: '这里暂时没有内容',
  allCount: '全部 {n}',
  firstBot: '创建第一个 Bot',
  firstBotNote: '有自己的角色和记忆',
  firstProject: '在这台电脑上打开一个项目',
  connectTitle: '连接你的电脑',
  connectNote: '智能体在你的电脑上运行。在电脑上打开 Kettu，再扫描它显示的二维码。',
  scanCode: '扫描二维码',
  otherWays: '其他连接方式',
  noProject: '无项目',
  openProject: '打开项目',
  newSession: '新建会话',
  markAllRead: '全部标为已读',
  pinProject: '置顶项目',
  unpinProject: '取消置顶项目',
  sortBy: '排序方式',
  sortRecent: '最近',
  sortCreated: '创建时间',
  sortName: '名称',
  sortCustom: '自定义',
  sortCustomOrder: '自定义顺序',
  sortPin: '置顶顺序',
  editProject: '编辑项目…',
  worktreeSettings: '工作树设置…',
  showArchived: '显示已归档',
  showArchivedCount: '显示已归档（{n}）',
  files: '文件',
  changes: '更改',
  archiveProject: '归档项目…',
  removeProject: '移除项目…',
  pin: '置顶',
  unpin: '取消置顶',
  rename: '重命名…',
  mute: '静音通知',
  unmute: '取消静音通知',
  muted: '通知已静音',
  fork: '复制为新会话',
  newSubSession: '新建子会话',
  pullRequest: 'Pull Request #{n}',
  copyResume: '复制恢复命令',
  archiveAll: '全部归档',
  archiveOnlyThis: '只归档这个会话',
  archive: '归档',
  delete: '删除',
  deleteMore: '删除…',
  stop: '停止',
  cancel: '取消',
  openBotChat: '打开 Bot 对话',
  archiveFinished: '归档做完的 {n} 段',
  moveBackPrivate: '全部收回 Bot 私有',
  archivedSessionsToast: '已归档 {n} 个会话',
  archivedToast: '已归档“{name}”',
  movedToast: '已把 {n} 段会话收回 Bot 私有',
  moveFailed: '部分会话的显示位置没有改成',
  undo: '撤销',
  fromBot: '来自 {name}',
  aBot: '某个 Bot',
  sessionsCount: '{n} 个会话',
  archiveProjectTitle: '归档“{name}”？',
  archiveProjectNote: '它的会话将被归档并从首页隐藏。{name} 上的文件夹会保留。',
  deleteSessionTitle: '删除这个会话？',
  deleteSessionNote: '“{name}”和它的对话会从 {m} 上删除。',
  deleteTaskTitle: '删除“{name}”？',
  deleteTaskNote: '需求和它各步骤的会话删除后无法恢复。归档会保留它们。',
  removeProjectTitle: '移除 {name}？',
  removeProjectNote: '文件夹和里面的文件留在 {name} 上。',
  removeProjectRunning: '{n} 个运行中的会话会停止。',
  removeProjectSessions: '它的 {n} 个会话会从 Kettu 里移除。',
  remove: '移除',
  projectStays: '项目留在 {name} 上，不会复制到这台设备；智能体直接在那里读写。',
  computers: '电脑',
  allComputers: '所有电脑',
  onlineOf: '{m} 台里 {n} 台在线',
  needYou: '{n} 个等你',
  addComputer: '添加电脑',
  addComputerMore: '添加电脑…',
  addAnother: '再添加一台电脑，它的会话也会显示在这里。',
  moveUp: '上移',
  moveDown: '下移',
  viewOptions: '显示选项',
  byComputer: '按电脑分组',
  flat: '平铺',
  sort: '排序',
  onlyShow: '只显示',
  emptyProjects: '没有会话的项目',
  expandAll: '全部展开',
  collapseAll: '全部折叠',
  selectSessions: '选择会话',
  archivedSessions: '已归档会话',
  cleanBots: '清理不用的 Bot…',
  offline: '离线',
  memory: '内存',
  disk: '磁盘',
  network: '网络',
  power: '功耗',
  freeOf: '共 {n}',
  runningCount: '{n} 个运行中',
  timeLeft: '剩余 {n}',
  cores: '{n} 核',
  home: '首页',
  library: '资料库',
  routines: '定时任务',
  usage: '用量',
  search: '搜索',
  you: '你',
  overview: '总览',
  nextRequest: '显示下一个请求',
  toLookAt: '{n} 件可以看看',
  close: '关闭',
  back: '返回',
  selected: '已选 {n} 项',
  selectAll: '全选',
  selectNone: '全不选',
  deleteMany: '删除 {n} 个会话？',
  deleteManyNote: '会话和其中的全部内容会从电脑上删除，无法撤销。',
  marketplace: '市场',
  workflows: '工作流',
  tryAgain: '没有改成，请重试。',
  pairingWaits: '有设备请求配对',
  review: '查看',
  idleHead: '已闲置 30 天以上',
  idleNote: '删除会移除该 Bot 及其工作区文件，同时保留历史工作会话。',
  deleteIdle: '删除已选的 {n} 个 Bot',
  deleteIdleOne: '删除已选的 1 个 Bot',
  keepAllIdle: '全部保留并忽略提醒',
  cleanIdle: '清理闲置 Bots',
  lastActive: '上次活跃 {n}',
  neverActive: '从未活跃',
  cleanFailed: '无法清理 Bots',
};

export function homeWords(lang: AppLanguage): HomeWords {
  return lang === 'zh-CN' ? ZH : EN;
}

/** `words` with {n}, {m} and {name} filled in. */
export function fillIn(words: string, value: string | number, second: string | number = ''): string {
  return words.replace(/\{(n|name|device)\}/, String(value)).replace('{m}', String(second));
}
