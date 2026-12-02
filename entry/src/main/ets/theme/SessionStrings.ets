import type { ToolKind } from '@kettu/kit';
import type { AppLanguage } from './Strings';

interface SessionStrings {
  reply: string;
  swipeSuggestion: string;
  queueDraft: string;
  whenConnected: string;
  reconnecting: string;
  connecting: string;
  disconnected: string;
  away: string;
  terminalHeld: string;
  signInTitle: string;
  signInHistory: string;
  signInOnHost: string;
  unreachable: string;
  restored: string;
  removed: string;
  updateClient: string;
  updateHost: string;
  otherAccount: string;
  plan: string;
  thinking: string;
  working: string;
  writing: string;
  compacting: string;
  ask: string;
  approve: string;
  answerInstead: string;
  starting: string;
  sendNow: string;
  denyAndSend: string;
  mode: string;
  model: string;
  effort: string;
  auto: string;
  commands: string;
  noCommands: string;
  addAttachment: string;
  photos: string;
  camera: string;
  files: string;
  attachmentsUnavailable: string;
  attachmentAdding: string;
  attachmentFailed: string;
  attachmentBusy: string;
  attachmentExpired: string;
  attachmentConfirming: string;
  removeAttachment: string;
  previewAttachment: string;
  pasteAsText: string;
  pastedLine: string;
  pastedLines: string;
  betweenTurns: string;
  showMore: string;
  showLess: string;
  remove: string;
  edit: string;
  paused: string;
  resume: string;
  more: string;
  session: string;
  reload: string;
  bottom: string;
  history: string;
  loading: string;
  actionFailed: string;
  draftFailed: string;
  deliveryUnknown: string;
  compacted: string;
  unsupported: string;
  subagent: string;
  subagentOf: string;
  subSessionOf: string;
  itsSession: string;
  subagentRunning: string;
  subagentDone: string;
  subagentNeedsApproval: string;
  subagentReadOnly: string;
  subagentToolCalls: string;
  subagentToolCallOne: string;
  subagentSteps: string;
  subagentStepOne: string;
  startedPrefix: string;
  startedSessionFallback: string;
  subSessionsTitle: string;
  subSessionsEmpty: string;
  subSessionsEmptyDetail: string;
  subSessionsCount: string;
  subSessionsNeedsYou: string;
  subSessionsRunning: string;
  subSessionsDone: string;
  newSessionFallback: string;
  stopped: string;
  failed: string;
  steered: string;
  turnEnd: string;
  note: string;
  customAnswer: string;
  skip: string;
  errorRetry: string;
  // Session bar & dropdown menus (1:1 parity with iOS Localizable.xcstrings)
  sidePanel: string;
  panelFiles: string;
  panelChanges: string;
  panelArtifacts: string;
  panelSurfaces: string;
  panelBoard: string;
  panelSubSessions: string;
  panelRequests: string;
  noChanges: string;
  sideChat: string;
  findInSession: string;
  sessionInfo: string;
  renameAction: string;
  titlePlaceholder: string;
  pinAction: string;
  unpinAction: string;
  forkAction: string;
  newSubSession: string;
  markAsRead: string;
  markAsUnread: string;
  muteAction: string;
  unmuteAction: string;
  pullRequests: string;
  openPullRequest: string;
  stopAction: string;
  retryAction: string;
  copyResumeCommand: string;
  copySessionId: string;
  removeWorktreeAction: string;
  archiveAction: string;
  deleteAction: string;
  openBotChat: string;
  moveToRegularSession: string;
  movedToRegularSessions: string;
  backToParent: string;
  copiedSessionId: string;
  copiedResumeCommand: string;
  tokensSuffix: string;
  deleteConfirmTitle: string;
  deleteConfirmBody: string;
  deleteButton: string;
  cancelButton: string;
  openOnDevices: string;
  thisDevice: string;
  kettuOnComputer: string;
  webClient: string;
  aDevice: string;
  worktreeLabel: string;
  worktreeNoChanges: string;
  worktreeFilesChanged: string;
  earlierMatch: string;
  laterMatch: string;
  closeLabel: string;
  runningCount: string;
  needsYouCount: string;
  doneCount: string;
  // Remove worktree sheet
  removeWorktreeTitle: string;
  removeWorktreeNote: string;
  removeWorktreeAndBranch: string;
  removeWorktreeKeepBranch: string;
  removeWorktreeOnly: string;
  keepButton: string;
  checkingWorktree: string;
  checkAgain: string;
  worktreeConflict: string;
  worktreeReadError: string;
  worktreeOtherOne: string;
  worktreeOtherMany: string;
  worktreeStopOne: string;
  worktreeStopMany: string;
  worktreeUncommittedOne: string;
  worktreeUncommittedMany: string;
  worktreeAndMore: string;
  worktreeUnpushedOne: string;
  worktreeUnpushedMany: string;
  worktreeAlreadyMerged: string;
  worktreeNotMerged: string;
  worktreeRemovedBoth: string;
  worktreeRemovedKept: string;
  worktreeRemovedOnly: string;
  // Side chat sheet
  sideChatSub: string;
  sideChatOtherSub: string;
  sideChatClear: string;
  sideChatUndo: string;
  sideChatAskPlaceholder: string;
  sideChatFollowUpPlaceholder: string;
  sideChatAnswering: string;
  sideChatAnswerFailed: string;
  sideChatQuoteInComposer: string;
  sideChatCopy: string;
  sideChatCopied: string;
  sideChatIntroTitle: string;
  sideChatBullet1: string;
  sideChatBullet2: string;
  sideChatBullet3: string;
  sideChatUnsupportedTitle: string;
  sideChatUnsupportedBody: string;
  sideChatNoOtherAgent: string;
  sideChatAnswerWith: string;
  sideChatAskWith: string;
}

const EN: SessionStrings = {
  away: '{host} is not connected. You can send messages again once it is back.',
  terminalHeld: 'This session is open in a terminal. Exit it there with /exit, and its conversation shows up here.',
  signInTitle: 'Sign in to {agent} to continue',
  signInHistory: 'Your history stays here; the session picks up where it was.',
  signInOnHost: 'Sign in on {host}: open Kettu there and go to Settings › Agents › {agent}.',
  swipeSuggestion: 'Swipe left to accept',
  reply: 'Reply…', queueDraft: 'Queue a message', whenConnected: 'Sends when reconnected',
  reconnecting: 'Reconnecting to', connecting: 'Connecting to', disconnected: 'is disconnected', unreachable: 'Can’t reach',
  restored: 'Connection restored', removed: 'This device was removed from the computer.',
  updateClient: 'Update Kettu on this device to connect.', updateHost: 'Update Kettu on this computer to connect.',
  otherAccount: 'This computer is signed in to another account.',
  plan: 'Plan', thinking: 'Thinking', working: 'Working', writing: 'Writing', compacting: 'Compacting context',
  ask: 'Waiting for your answer', approve: 'Waiting for your approval', answerInstead: 'Tell {agent} what to do instead',
  starting: 'Starting {agent}…', sendNow: 'Send now', denyAndSend: 'Deny and send',
  mode: 'Permission mode', model: 'Model', effort: 'Reasoning effort', auto: 'Auto',
  commands: 'Commands', noCommands: 'No commands', betweenTurns: 'Can change between turns',
  addAttachment: 'Add', photos: 'Photos', camera: 'Take photo', files: 'Choose files',
  attachmentsUnavailable: 'Attachments are unavailable for this computer.',
  attachmentAdding: '{name}, adding', attachmentFailed: '“{name}” wasn’t added. {error}',
  attachmentBusy: 'The computer is busy. Try adding it again.',
  attachmentExpired: 'This attachment has expired. Add it again.',
  attachmentConfirming: '{name}, awaiting confirmation', removeAttachment: 'Remove {name}',
  previewAttachment: 'Preview', pasteAsText: 'Paste as text', pastedLine: '{count} line', pastedLines: '{count} lines',
  showMore: 'Show more', showLess: 'Show less', remove: 'Remove', edit: 'Edit',
  paused: 'Paused', resume: 'Resume', more: 'More', session: 'Session details', reload: 'Reload',
  bottom: 'Go to latest message', history: 'Load older messages', loading: 'Loading…',
  actionFailed: 'The computer couldn’t complete this action.', draftFailed: 'Couldn’t save the draft on this device.',
  deliveryUnknown: 'A previous send could not be confirmed. Check the conversation before sending the restored draft.',
  compacted: 'Context compacted', unsupported: 'Available in Kettu on your computer', subagent: 'Sub-agent',
  subagentOf: 'Sub-agent of {parent}', subSessionOf: 'Sub-session of {parent}', itsSession: 'its session',
  subagentRunning: 'Running', subagentDone: 'Done', subagentNeedsApproval: 'Needs approval',
  subagentReadOnly: 'Read-only', subagentToolCalls: '{count} tool calls', subagentToolCallOne: '1 tool call',
  subagentSteps: '{count} steps', subagentStepOne: '1 step',
  startedPrefix: 'Started', startedSessionFallback: 'Started a session',
  subSessionsTitle: 'Sub-sessions', subSessionsEmpty: 'No sub-sessions',
  subSessionsEmptyDetail: 'Sessions its agent starts and its sub-agents show here.',
  subSessionsCount: 'Sub-sessions ({count})', subSessionsNeedsYou: '{count} needs you',
  subSessionsRunning: '{count} running', subSessionsDone: '{count} done',
  newSessionFallback: 'New session',
  stopped: 'Stopped', failed: 'Failed', steered: 'Sent into the current turn', turnEnd: 'Worked for',
  note: 'Add a note…', customAnswer: 'Write an answer…', skip: 'Skip', errorRetry: 'Retry turn',
  sidePanel: 'Side panel',
  panelFiles: 'Files', panelChanges: 'Changes', panelArtifacts: 'Artifacts',
  panelSurfaces: 'Terminals and devices', panelBoard: 'Board', panelSubSessions: 'Sub-sessions',
  panelRequests: 'Requests', noChanges: 'No changes',
  sideChat: 'Side chat', findInSession: 'Find in session', sessionInfo: 'Session info',
  renameAction: 'Rename…', titlePlaceholder: 'Title',
  pinAction: 'Pin', unpinAction: 'Unpin', forkAction: 'Fork', newSubSession: 'New sub-session',
  markAsRead: 'Mark as read', markAsUnread: 'Mark as unread',
  muteAction: 'Mute', unmuteAction: 'Unmute',
  pullRequests: 'Pull requests', openPullRequest: 'Open pull request #{n}',
  stopAction: 'Stop', retryAction: 'Retry',
  copyResumeCommand: 'Copy resume command', copySessionId: 'Copy session ID',
  removeWorktreeAction: 'Remove worktree…', archiveAction: 'Archive', deleteAction: 'Delete…',
  openBotChat: 'Open Bot chat', moveToRegularSession: 'Move to regular session',
  movedToRegularSessions: 'Moved to regular sessions',
  backToParent: 'Back to {title}',
  copiedSessionId: 'Copied the session ID', copiedResumeCommand: 'Copied the resume command',
  tokensSuffix: '{count} tokens',
  deleteConfirmTitle: 'Delete this session?',
  deleteConfirmBody: '“{title}” and its conversation are deleted on {host}.',
  deleteButton: 'Delete', cancelButton: 'Cancel',
  openOnDevices: 'Open on {count} devices', thisDevice: 'This device',
  kettuOnComputer: 'Kettu on the computer itself', webClient: 'Web client', aDevice: 'A device',
  worktreeLabel: 'Worktree', worktreeNoChanges: 'Worktree · no changes',
  worktreeFilesChanged: 'Worktree · {count} files changed',
  earlierMatch: 'Earlier match', laterMatch: 'Later match', closeLabel: 'Close',
  runningCount: '{count} running', needsYouCount: '{count} needs you', doneCount: '{count} done',
  removeWorktreeTitle: 'Remove the worktree?',
  removeWorktreeNote: 'The conversation stays. While the branch is kept, the next message makes the worktree again.',
  removeWorktreeAndBranch: 'Remove worktree and branch',
  removeWorktreeKeepBranch: 'Remove worktree, keep branch',
  removeWorktreeOnly: 'Remove worktree',
  keepButton: 'Keep', checkingWorktree: 'Checking the worktree…', checkAgain: 'Check again',
  worktreeConflict: 'The worktree changed since you looked. Check again.',
  worktreeReadError: 'Couldn’t check the worktree: {error}',
  worktreeOtherOne: 'Another session still works in it.',
  worktreeOtherMany: '{count} other sessions still work in it.',
  worktreeStopOne: 'Stop it and remove the worktree anyway',
  worktreeStopMany: 'Stop them and remove the worktree anyway',
  worktreeUncommittedOne: '1 uncommitted file will be lost.',
  worktreeUncommittedMany: '{count} uncommitted files will be lost.',
  worktreeAndMore: 'and {count} more',
  worktreeUnpushedOne: '1 commit isn’t pushed. It stays on the branch, which is kept.',
  worktreeUnpushedMany: '{count} commits aren’t pushed. They stay on the branch, which is kept.',
  worktreeAlreadyMerged: 'Its changes are already in {base}.',
  worktreeNotMerged: 'Its changes aren’t in {base} yet, so the branch is kept.',
  worktreeRemovedBoth: 'Removed the worktree and the branch {branch}',
  worktreeRemovedKept: 'Removed the worktree. Kept the branch {branch}, since Git couldn’t confirm it was merged.',
  worktreeRemovedOnly: 'Removed the worktree of {title}',
  sideChatSub: 'Not in the conversation · no tools',
  sideChatOtherSub: 'Answered by another agent · temporary session',
  sideChatClear: 'Clear', sideChatUndo: 'Undo',
  sideChatAskPlaceholder: 'Ask a question…', sideChatFollowUpPlaceholder: 'Ask a follow-up…',
  sideChatAnswering: 'Answering…', sideChatAnswerFailed: 'The answer failed.',
  sideChatQuoteInComposer: 'Quote in composer', sideChatCopy: 'Copy', sideChatCopied: 'Copied',
  sideChatIntroTitle: 'Ask {agent}',
  sideChatBullet1: 'Sees this session’s whole conversation so far, the running turn included',
  sideChatBullet2: 'Does not interrupt it, and nothing enters the conversation',
  sideChatBullet3: 'No tools; to read files or run commands, ask in the main conversation',
  sideChatUnsupportedTitle: '{agent} cannot side chat yet',
  sideChatUnsupportedBody: 'It has no side question or fork of its own. Another agent on {host} can answer from a copy of the conversation.',
  sideChatNoOtherAgent: 'No other agent on this computer can answer.',
  sideChatAnswerWith: 'Answer with', sideChatAskWith: 'Ask with {agent}',
};

const ZH: SessionStrings = {
  away: '{host} 未连接。重新连接后即可发送消息。',
  terminalHeld: '此会话已在终端中打开。在终端输入 /exit 退出后，即可在这里继续对话。',
  signInTitle: '登录 {agent} 以继续',
  signInHistory: '聊天记录会保留在这里，登录后可以继续会话。',
  signInOnHost: '请在 {host} 上打开 Kettu，前往「设置 › 智能体 › {agent}」登录。',
  swipeSuggestion: '向左滑动采纳建议',
  reply: '回复…', queueDraft: '排队一条消息', whenConnected: '恢复连接后发送',
  reconnecting: '正在重连', connecting: '正在连接', disconnected: '未连接', unreachable: '无法连接',
  restored: '已恢复连接', removed: '这台电脑已移除此设备。',
  updateClient: '请更新此设备上的 Kettu 后连接。', updateHost: '请更新电脑上的 Kettu 后连接。',
  otherAccount: '这台电脑登录了另一个账号。',
  plan: '计划', thinking: '正在思考', working: '正在工作', writing: '正在写', compacting: '正在压缩上下文',
  ask: '等待你的回答', approve: '等待你的批准', answerInstead: '告诉 {agent} 改做什么',
  starting: '正在启动 {agent}…', sendNow: '立即发送', denyAndSend: '拒绝并发送',
  mode: '权限模式', model: '模型', effort: '推理强度', auto: '自动',
  commands: '命令', noCommands: '没有可用命令', betweenTurns: '在两轮之间才能改',
  addAttachment: '添加', photos: '照片', camera: '拍照', files: '选择文件',
  attachmentsUnavailable: '当前电脑无法添加附件。',
  attachmentAdding: '{name}，正在添加', attachmentFailed: '未能添加“{name}”。{error}',
  attachmentBusy: '电脑正忙，请重新添加。', attachmentExpired: '此附件已过期，请重新添加。',
  attachmentConfirming: '{name}，等待确认', removeAttachment: '移除 {name}',
  previewAttachment: '预览', pasteAsText: '粘贴为文本', pastedLine: '{count} 行', pastedLines: '{count} 行',
  showMore: '显示更多', showLess: '收起', remove: '移除', edit: '编辑',
  paused: '已暂停', resume: '继续', more: '更多', session: '会话信息', reload: '重新加载',
  bottom: '回到底部', history: '加载更早的消息', loading: '正在加载…',
  actionFailed: '电脑未能完成此操作。', draftFailed: '无法在此设备上保存草稿。',
  deliveryUnknown: '上次发送的结果尚未确认，请核对会话后再发送已恢复的草稿。',
  compacted: '上下文已压缩', unsupported: '可在电脑版 Kettu 上查看', subagent: '子智能体',
  subagentOf: '{parent} 的子智能体', subSessionOf: '{parent} 的子会话', itsSession: '主对话',
  subagentRunning: '运行中', subagentDone: '已完成', subagentNeedsApproval: '等待批准',
  subagentReadOnly: '只读', subagentToolCalls: '{count} 次工具调用', subagentToolCallOne: '1 次工具调用',
  subagentSteps: '{count} 步', subagentStepOne: '1 步',
  startedPrefix: '已启动', startedSessionFallback: '启动了会话',
  subSessionsTitle: '子会话', subSessionsEmpty: '暂无子会话',
  subSessionsEmptyDetail: '该会话启动的子会话与子智能体会显示在这里。',
  subSessionsCount: '子会话 ({count})', subSessionsNeedsYou: '{count} 个待处理',
  subSessionsRunning: '{count} 个运行中', subSessionsDone: '{count} 个已完成',
  newSessionFallback: '新会话',
  stopped: '已停止', failed: '失败', steered: '已插入当前对话', turnEnd: '用时',
  note: '添加说明…', customAnswer: '输入回答…', skip: '跳过', errorRetry: '重试这一轮',
  sidePanel: '侧边面板',
  panelFiles: '文件', panelChanges: '更改', panelArtifacts: '产物',
  panelSurfaces: '终端和设备', panelBoard: '看板', panelSubSessions: '子会话',
  panelRequests: '请求', noChanges: '没有改动',
  sideChat: '侧聊', findInSession: '在会话中查找', sessionInfo: '会话信息',
  renameAction: '重命名…', titlePlaceholder: '标题',
  pinAction: '置顶', unpinAction: '取消置顶', forkAction: '复制为新会话', newSubSession: '新建子会话',
  markAsRead: '标为已读', markAsUnread: '标为未读',
  muteAction: '静音', unmuteAction: '取消静音',
  pullRequests: '拉取请求', openPullRequest: '打开 Pull Request #{n}',
  stopAction: '停止', retryAction: '重试',
  copyResumeCommand: '复制恢复命令', copySessionId: '复制会话 ID',
  removeWorktreeAction: '删除工作树…', archiveAction: '归档', deleteAction: '删除…',
  openBotChat: '打开 Bot 对话', moveToRegularSession: '转为普通会话',
  movedToRegularSessions: '已转为普通会话',
  backToParent: '回到{title}',
  copiedSessionId: '已复制会话 ID', copiedResumeCommand: '已复制恢复命令',
  tokensSuffix: '{count} token',
  deleteConfirmTitle: '删除这个会话？',
  deleteConfirmBody: '“{title}”及其对话将从 {host} 上删除。',
  deleteButton: '删除', cancelButton: '取消',
  openOnDevices: '在 {count} 台设备上打开', thisDevice: '这台设备',
  kettuOnComputer: '电脑上的 Kettu', webClient: '网页客户端', aDevice: '一台设备',
  worktreeLabel: '工作树', worktreeNoChanges: '工作树 · 没有改动',
  worktreeFilesChanged: '工作树 · {count} 个文件有改动',
  earlierMatch: '上一个结果', laterMatch: '下一个结果', closeLabel: '关闭',
  runningCount: '{count} 个运行中', needsYouCount: '{count} 个等你处理', doneCount: '{count} 个已完成',
  removeWorktreeTitle: '删除这个工作树？',
  removeWorktreeNote: '对话会保留。只要分支还在，下一条消息会重新建出工作树。',
  removeWorktreeAndBranch: '删除工作树和分支',
  removeWorktreeKeepBranch: '删除工作树，保留分支',
  removeWorktreeOnly: '删除工作树',
  keepButton: '保留', checkingWorktree: '正在检查工作树…', checkAgain: '重新检查',
  worktreeConflict: '工作树自刚才查看后已变化，请重新检查。',
  worktreeReadError: '无法检查工作树：{error}',
  worktreeOtherOne: '还有另一个会话正在其中工作。',
  worktreeOtherMany: '还有 {count} 个其他会话正在其中工作。',
  worktreeStopOne: '停止它并继续删除工作树',
  worktreeStopMany: '停止它们并继续删除工作树',
  worktreeUncommittedOne: '1 个未提交的文件将会丢失。',
  worktreeUncommittedMany: '{count} 个未提交的文件将会丢失。',
  worktreeAndMore: '以及另外 {count} 个',
  worktreeUnpushedOne: '有 1 个提交尚未推送，它会留在被保留的分支上。',
  worktreeUnpushedMany: '有 {count} 个提交尚未推送，它们会留在被保留的分支上。',
  worktreeAlreadyMerged: '它的改动已经在 {base} 中了。',
  worktreeNotMerged: '它的改动尚未合入 {base}，因此会保留分支。',
  worktreeRemovedBoth: '已删除工作树及分支 {branch}',
  worktreeRemovedKept: '已删除工作树。由于 Git 无法确认已合并，保留了分支 {branch}。',
  worktreeRemovedOnly: '已删除 {title} 的工作树',
  sideChatSub: '不进入对话 · 不用工具',
  sideChatOtherSub: '由其他智能体回答 · 临时会话',
  sideChatClear: '清除', sideChatUndo: '撤销',
  sideChatAskPlaceholder: '提一个问题…', sideChatFollowUpPlaceholder: '继续追问…',
  sideChatAnswering: '正在回答…', sideChatAnswerFailed: '回答失败。',
  sideChatQuoteInComposer: '引用到输入框', sideChatCopy: '复制', sideChatCopied: '已复制',
  sideChatIntroTitle: '问问 {agent}',
  sideChatBullet1: '能看到此会话至今的全部对话，包括正在进行的这一轮',
  sideChatBullet2: '不会打断当前对话，也不会写入会话记录',
  sideChatBullet3: '不使用工具；如需读取文件或运行命令，请在主对话中提问',
  sideChatUnsupportedTitle: '{agent} 暂不支持侧聊',
  sideChatUnsupportedBody: '它暂不支持原生侧聊或分支。{host} 上的其他智能体可以根据对话副本回答。',
  sideChatNoOtherAgent: '这台电脑上没有其他可以回答的智能体。',
  sideChatAnswerWith: '使用此智能体回答', sideChatAskWith: '使用 {agent} 提问',
};

export function sessionStrings(language: AppLanguage): SessionStrings {
  return language === 'zh-CN' ? ZH : EN;
}

export function workCount(kind: ToolKind, count: number, language: AppLanguage): string {
  if (language === 'zh-CN') {
    switch (kind) {
      case 'edit': return `编辑了 ${count} 个文件`;
      case 'read': return `读取了 ${count} 个文件`;
      case 'search': return `搜索了 ${count} 次`;
      case 'execute': return `运行了 ${count} 条命令`;
      case 'fetch': return `获取了 ${count} 个页面`;
      case 'think': return '思考';
      default: return `用了 ${count} 个工具`;
    }
  }
  const singular = count === 1;
  switch (kind) {
    case 'edit': return `Edited ${count} ${singular ? 'file' : 'files'}`;
    case 'read': return `Read ${count} ${singular ? 'file' : 'files'}`;
    case 'search': return `Searched ${count} ${singular ? 'time' : 'times'}`;
    case 'execute': return `Ran ${count} ${singular ? 'command' : 'commands'}`;
    case 'fetch': return `Fetched ${count} ${singular ? 'page' : 'pages'}`;
    case 'think': return 'Thought';
    default: return `Used ${count} ${singular ? 'tool' : 'tools'}`;
  }
}

export function workVerb(kind: ToolKind, active: boolean, language: AppLanguage): string {
  if (language === 'zh-CN') {
    switch (kind) {
      case 'edit': return active ? '正在编辑' : '编辑了';
      case 'read': return active ? '正在读取' : '读取了';
      case 'delete': return active ? '正在删除' : '删除了';
      case 'move': return active ? '正在移动' : '移动了';
      case 'search': return active ? '正在搜索' : '搜索了';
      case 'execute': return active ? '正在运行' : '运行了';
      case 'fetch': return active ? '正在获取' : '获取了';
      case 'think': return active ? '正在思考' : '思考';
      default: return active ? '正在工作' : '使用了';
    }
  }
  switch (kind) {
    case 'edit': return active ? 'Editing' : 'Edited';
    case 'read': return active ? 'Reading' : 'Read';
    case 'delete': return active ? 'Deleting' : 'Deleted';
    case 'move': return active ? 'Moving' : 'Moved';
    case 'search': return active ? 'Searching' : 'Searched';
    case 'execute': return active ? 'Running' : 'Ran';
    case 'fetch': return active ? 'Fetching' : 'Fetched';
    case 'think': return active ? 'Thinking' : 'Thought';
    default: return active ? 'Working' : 'Used';
  }
}
