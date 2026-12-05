// Bilingual localization table for Kettu Routines, aligned 1:1 with iOS Localizable.xcstrings.

import type { AppLanguage } from './Strings';

export interface RoutineStrings {
  language: AppLanguage;
  routines: string;
  routine: string;
  noRoutinesYet: string;
  noRoutinesOn: string;
  routinesOnCount: string;
  readingRoutines: string;
  emptyDescription: string;
  newRoutine: string;
  startFromExample: string;
  emptyFooter: string;
  useExample: string;

  // Examples
  exampleTriageName: string;
  exampleTriagePrompt: string;
  exampleTestsName: string;
  exampleTestsPrompt: string;
  exampleDepsName: string;
  exampleDepsPrompt: string;
  exampleReviewName: string;
  exampleReviewPrompt: string;

  // Sections & states
  nextPrefix: string;
  on: string;
  off: string;
  done: string;
  paused: string;
  runNow: string;
  turnOn: string;
  turnOff: string;
  duplicate: string;
  deleteEllipsis: string;
  deleteAction: string;
  cancelAction: string;
  renameEllipsis: string;
  renameTitle: string;
  renameAction: string;
  nameLabel: string;
  nameOptional: string;
  createAction: string;
  routinesFooter: string;
  readingOnHost: string;
  hostOfflineList: string;
  hostReadFailed: string;
  copySuffix: string;

  // Form sections
  promptPlaceholder: string;
  promptHeader: string;
  promptFooter: string;
  promptNewFooter: string;
  whereHeader: string;
  computerLabel: string;
  projectLabel: string;
  noProject: string;
  agentLabel: string;
  modelLabel: string;
  whereFooter: string;

  // Schedule
  scheduleHeader: string;
  nextThreeRuns: string;
  runsOnce: string;
  kindOnce: string;
  kindDaily: string;
  kindWeekly: string;
  kindEvery: string;
  kindCron: string;
  dateAndTime: string;
  dateLabel: string;
  everyLabel: string;
  countedFrom: string;
  timeLabel: string;
  cronExpression: string;
  cronPlaceholder: string;
  cronHelp: string;
  unknownSchedule: string;
  inHostTz: string;
  inLocalTz: string;
  missedSleepNote: string;
  offNothingRuns: string;
  notSavedLastValid: string;

  // Permissions & time limit
  permissionsHeader: string;
  levelRead: string;
  levelEdit: string;
  levelCommands: string;
  levelReadDetail: string;
  levelEditDetail: string;
  levelEditProjectDetail: string;
  levelCommandsDetail: string;
  useWeb: string;
  useWebDetail: string;
  timeLimit: string;
  permissionsFooter: string;
  permissionsNewFooter: string;

  // Runs & status
  runsHeader: string;
  nextScheduled: string;
  noRunsYet: string;
  stopAction: string;
  openRun: string;
  waitingForYou: string;
  waitingSince: string;
  starting: string;
  queued: string;
  running: string;
  runningFor: string;
  failed: string;
  failedWhy: string;
  pausedReached: string;
  pausedNear: string;
  lastRan: string;
  neverRun: string;
  catchUp: string;
  cancelled: string;
  interrupted: string;
  finishedNoAnswer: string;
  reachedTimeLimit: string;
  agentNearLimit: string;
  lastRunStillWorking: string;
  skippedTimes: string;
  skippedOnce: string;

  // Head status
  headWaiting: string;
  headRunning: string;
  headPausedUntil: string;
  headPaused: string;
  headDone: string;
  headOff: string;
  headNextRun: string;
  headNoRunComing: string;
  hostOffline: string;
  alreadyRunningWaiting: string;
  alreadyRunning: string;

  // Delete dialog
  deleteConfirmTitle: string;
  deleteNoSessions: string;
  deleteWithSessions: string;

  // Banner
  runBannerWithTime: string;
  runBannerNoTime: string;

  // Formatting words
  everyDayAt: string;
  weekdaysAt: string;
  sundayAt: string;
  mondayAt: string;
  tuesdayAt: string;
  wednesdayAt: string;
  thursdayAt: string;
  fridayAt: string;
  saturdayAt: string;
  listAt: string;
  dateAtOnce: string;
  everyHours: string;
  everyMinutes: string;
  countedFromSuffix: string;
  oneHour: string;
  nHours: string;
  nMinutes: string;
  scopeWithWeb: string;
  today: string;
  tomorrow: string;
  yesterday: string;
  inMinutes: string;
  inHours: string;
  inDays: string;
  minShort: string;
  hourShort: string;
  secShort: string;
  hourMinShort: string;
  runOfTime: string;
  runNowTime: string;

  // Schedule validation
  fieldDate: string;
  fieldTime: string;
  fieldEvery: string;
  fieldDays: string;
  fieldExpression: string;
  fieldMinute: string;
  fieldHour: string;
  fieldDayOfMonth: string;
  fieldMonth: string;
  fieldDayOfWeek: string;
  probRange: string;
  probPast: string;
  probNever: string;
  probFrequent: string;
  probEmpty: string;

  // Routine change cards (in-session confirmation)
  changeCreateTitle: string;
  changeUpdateTitle: string;
  changeDeleteTitle: string;
  changeRunTitle: string;
  changeCreateWho: string;
  changeUpdateWho: string;
  changeDeleteWho: string;
  changeRunWho: string;
  viewInRoutines: string;
  dontAction: string;
  changeAction: string;
  runAction: string;
  stateLabel: string;
  sessionPermModeLabel: string;
  subsessionsLabel: string;
  usesWeb: string;
  noWeb: string;
  allowed: string;
  notAllowed: string;
  followScope: string;
  modeAsk: string;
  modeAcceptEdits: string;
  modeAuto: string;
  modeFullAccess: string;
  showAll: string;
  showLess: string;
  openAction: string;
  runSlotNote: string;
  settledCreated: string;
  settledUpdated: string;
  settledDeleted: string;
  settledRun: string;
  settledNotCreated: string;
  settledNotUpdated: string;
  settledNotDeleted: string;
  settledNotRun: string;
  noteExpired: string;
  noteEnded: string;
  somethingWrong: string;
  okAction: string;
  approveAction: string;
  declineAction: string;
}

const EN_ROUTINE_STRINGS: RoutineStrings = {
  language: 'en',
  routines: 'Routines',
  routine: 'Routine',
  noRoutinesYet: 'No routines yet',
  noRoutinesOn: 'No routines on',
  routinesOnCount: '{count} routines on',
  readingRoutines: 'Reading the routines…',
  emptyDescription: 'A routine sends a prompt to an agent on a schedule, each run in a session of its own, while Kettu is open.',
  newRoutine: 'New routine',
  startFromExample: 'Start from an example',
  emptyFooter: 'Opens New routine with these filled in. Nothing runs until you create it.',
  useExample: 'Use',

  exampleTriageName: 'Morning triage',
  exampleTriagePrompt: 'Summarize the issues and pull requests opened or updated since the last run, and flag anything urgent.',
  exampleTestsName: 'Nightly test sweep',
  exampleTestsPrompt: 'Run the full test suite and explain each failure with its likely cause.',
  exampleDepsName: 'Dependency audit',
  exampleDepsPrompt: 'Check the dependencies for updates and known vulnerabilities, and say which ones matter.',
  exampleReviewName: 'Weekly review',
  exampleReviewPrompt: 'Summarize what changed in the project this week and what is still open.',

  nextPrefix: 'Next:',
  on: 'On',
  off: 'Off',
  done: 'Done',
  paused: 'Paused',
  runNow: 'Run now',
  turnOn: 'Turn on',
  turnOff: 'Turn off',
  duplicate: 'Duplicate',
  deleteEllipsis: 'Delete…',
  deleteAction: 'Delete',
  cancelAction: 'Cancel',
  renameEllipsis: 'Rename…',
  renameTitle: 'Rename the routine',
  renameAction: 'Rename',
  nameLabel: 'Name',
  nameOptional: 'Name (optional)',
  createAction: 'Create',
  routinesFooter: 'Routines run on your computers while Kettu is open there. A routine pauses when its agent is within 10% of a plan limit.',
  readingOnHost: 'Reading the routines on {host}…',
  hostOfflineList: '{host} is offline; its routines show when it is back.',
  hostReadFailed: '{host}: the routines could not be read: {error}',
  copySuffix: '{name} copy',

  promptPlaceholder: 'What should the agent do each time?',
  promptHeader: 'Prompt',
  promptFooter: 'Sent as written each time the routine runs.',
  promptNewFooter: 'Sent as written each time the routine runs. Without a name, the routine is named from its prompt.',
  whereHeader: 'Where',
  computerLabel: 'Computer',
  projectLabel: 'Project',
  noProject: 'No project',
  agentLabel: 'Agent',
  modelLabel: 'Model',
  whereFooter: 'A routine lives on its computer, so the computer can’t be changed.',

  scheduleHeader: 'Schedule',
  nextThreeRuns: 'Next three runs',
  runsOnce: 'Runs once',
  kindOnce: 'Once',
  kindDaily: 'Daily',
  kindWeekly: 'Weekly',
  kindEvery: 'Every…',
  kindCron: 'Cron',
  dateAndTime: 'Date and time',
  dateLabel: 'Date',
  everyLabel: 'Every',
  countedFrom: 'Counted from',
  timeLabel: 'Time',
  cronExpression: 'Cron expression',
  cronPlaceholder: '0 9 * * 1-5',
  cronHelp: 'minute hour day month weekday · * any · a-b range · a,b list · */n every n',
  unknownSchedule: 'This schedule’s kind is newer than the app.',
  inHostTz: 'In {host}’s time zone.',
  inLocalTz: 'In local time.',
  missedSleepNote: 'A run missed while the computer sleeps starts when it wakes.',
  offNothingRuns: 'It is off, so nothing runs.',
  notSavedLastValid: 'Not saved. The routine still runs on its last valid schedule: {schedule}',

  permissionsHeader: 'Permissions',
  levelRead: 'Read only',
  levelEdit: 'Edit the project',
  levelCommands: 'Edit and run commands',
  levelReadDetail: 'Read and search the project.',
  levelEditDetail: 'Also create, change, move and delete files inside the project folder.',
  levelEditProjectDetail: 'Also create, change, move and delete files in {project}.',
  levelCommandsDetail: 'Also run commands, which can do anything you can.',
  useWeb: 'Use the web',
  useWebDetail: 'Fetch pages and search the web.',
  timeLimit: 'Time limit',
  permissionsFooter: 'What its runs may do without asking. A run stops at the time limit, not counting the time it waits for you.',
  permissionsNewFooter: 'What its runs may do without asking. Nothing runs until you create the routine.',

  runsHeader: 'Runs',
  nextScheduled: 'Next · Scheduled',
  noRunsYet: 'No runs yet. Run now tries it.',
  stopAction: 'Stop',
  openRun: 'Open run',
  waitingForYou: 'Waiting for you',
  waitingSince: 'Waiting since {time}',
  starting: 'Starting',
  queued: 'Queued',
  running: 'Running',
  runningFor: 'Running · {elapsed}',
  failed: 'Failed',
  failedWhy: 'Failed · {why}',
  pausedReached: 'Paused · plan limit reached',
  pausedNear: 'Paused · near plan limit',
  lastRan: 'Last ran {when}',
  neverRun: 'Never run',
  catchUp: 'Catch-up',
  cancelled: 'Cancelled',
  interrupted: 'Interrupted',
  finishedNoAnswer: 'Finished with no answer.',
  reachedTimeLimit: 'it reached its time limit',
  agentNearLimit: '{agent} near the plan limit',
  lastRunStillWorking: 'The last run was still working',
  skippedTimes: 'Skipped {count} times: {why}',
  skippedOnce: 'Skipped: {why}',

  headWaiting: 'A run is waiting for you',
  headRunning: 'A run is going',
  headPausedUntil: 'Near the plan limit until {when}',
  headPaused: 'Near the plan limit',
  headDone: 'It ran once and won’t run again',
  headOff: 'Nothing runs while it is off',
  headNextRun: 'Next run {when} · {away}',
  headNoRunComing: 'No run coming',
  hostOffline: '{host} is offline.',
  alreadyRunningWaiting: 'A run is already going. Runs due meanwhile are skipped, and the time it waits doesn’t count toward its time limit.',
  alreadyRunning: 'A run is already going. Runs due meanwhile are skipped.',

  deleteConfirmTitle: 'Delete {name}?',
  deleteNoSessions: 'It has no run sessions.',
  deleteWithSessions: 'Its {count} run sessions are deleted with it.',

  runBannerWithTime: '{name} · run of {when} · {level}',
  runBannerNoTime: '{name} · {level}',

  everyDayAt: 'Every day at {time}',
  weekdaysAt: 'Weekdays at {time}',
  sundayAt: 'Sundays at {time}',
  mondayAt: 'Mondays at {time}',
  tuesdayAt: 'Tuesdays at {time}',
  wednesdayAt: 'Wednesdays at {time}',
  thursdayAt: 'Thursdays at {time}',
  fridayAt: 'Fridays at {time}',
  saturdayAt: 'Saturdays at {time}',
  listAt: '{days} at {time}',
  dateAtOnce: '{day} at {time}, once',
  everyHours: 'Every {n} hours',
  everyMinutes: 'Every {n} minutes',
  countedFromSuffix: '{every}, counted from {time}',
  oneHour: '1 hour',
  nHours: '{n} hours',
  nMinutes: '{n} minutes',
  scopeWithWeb: '{level} · web',
  today: 'Today',
  tomorrow: 'Tomorrow',
  yesterday: 'Yesterday',
  inMinutes: 'in {n} min',
  inHours: 'in {n} h',
  inDays: 'in {n} days',
  minShort: '{n} min',
  hourShort: '{n} h',
  secShort: '{n} s',
  hourMinShort: '{h} h {m} min',
  runOfTime: 'Run of {when}',
  runNowTime: 'Run now · {when}',

  fieldDate: 'Date',
  fieldTime: 'Time',
  fieldEvery: 'Every',
  fieldDays: 'Days',
  fieldExpression: 'Cron expression',
  fieldMinute: 'Minute',
  fieldHour: 'Hour',
  fieldDayOfMonth: 'Day of month',
  fieldMonth: 'Month',
  fieldDayOfWeek: 'Day of week',
  probRange: '{field}: {detail} is outside {min} to {max}.',
  probPast: '{field}: choose a time in the future.',
  probNever: '{field}: nothing matches in the next five years.',
  probFrequent: '{field}: runs must be at least 5 minutes apart.',
  probEmpty: '{field}: choose at least one day.',

  changeCreateTitle: 'New routine',
  changeUpdateTitle: 'Change routine',
  changeDeleteTitle: 'Delete routine',
  changeRunTitle: 'Run routine now',
  changeCreateWho: '{agent} wants to create a routine on {computer}',
  changeUpdateWho: '{agent} wants to change a routine on {computer}',
  changeDeleteWho: '{agent} wants to delete a routine on {computer}',
  changeRunWho: '{agent} wants to run a routine on {computer} now',
  viewInRoutines: 'View in Routines',
  dontAction: 'Don’t',
  changeAction: 'Change',
  runAction: 'Run',
  stateLabel: 'State',
  sessionPermModeLabel: 'Session permission mode',
  subsessionsLabel: 'Sub-sessions',
  usesWeb: 'uses the web',
  noWeb: 'no web',
  allowed: 'Allowed',
  notAllowed: 'Not allowed',
  followScope: 'Follow scope above',
  modeAsk: 'Ask',
  modeAcceptEdits: 'Accept edits',
  modeAuto: 'Auto',
  modeFullAccess: 'Full access',
  showAll: 'Show all',
  showLess: 'Show less',
  openAction: 'Open',
  runSlotNote: 'It takes one of the {slots} slots for runs that work at once.',
  settledCreated: 'Created the routine {name}',
  settledUpdated: 'Changed the routine {name}',
  settledDeleted: 'Deleted the routine {name}',
  settledRun: 'Started a run of {name}',
  settledNotCreated: 'Didn’t create the routine {name}',
  settledNotUpdated: 'Didn’t change the routine {name}',
  settledNotDeleted: 'Didn’t delete the routine {name}',
  settledNotRun: 'Didn’t run the routine {name}',
  noteExpired: 'no answer in time',
  noteEnded: 'the turn ended first',
  somethingWrong: 'Something went wrong',
  okAction: 'OK',
  approveAction: 'Allow',
  declineAction: 'Deny',
};

const ZH_ROUTINE_STRINGS: RoutineStrings = {
  language: 'zh-CN',
  routines: '定时任务',
  routine: '定时任务',
  noRoutinesYet: '还没有定时任务',
  noRoutinesOn: '没有开启的定时任务',
  routinesOnCount: '{count} 个定时任务已开启',
  readingRoutines: '正在读取定时任务…',
  emptyDescription: 'Kettu 开着时，定时任务按计划把提示词发给智能体，每次运行都在单独的会话里。',
  newRoutine: '新建定时任务',
  startFromExample: '从示例开始',
  emptyFooter: '打开新建定时任务并填好这些内容。创建之前什么都不会运行。',
  useExample: '使用',

  exampleTriageName: '早间梳理',
  exampleTriagePrompt: '总结上次运行以来新开或更新的 issue 和 PR，并标出紧急的。',
  exampleTestsName: '夜间测试巡检',
  exampleTestsPrompt: '运行全部测试，并说明每个失败可能的原因。',
  exampleDepsName: '依赖检查',
  exampleDepsPrompt: '检查依赖的更新和已知漏洞，说明哪些需要处理。',
  exampleReviewName: '每周回顾',
  exampleReviewPrompt: '总结项目这周的变化和还没完成的事。',

  nextPrefix: '下一个：',
  on: '开启',
  off: '关闭',
  done: '完成',
  paused: '已暂停',
  runNow: '立即运行',
  turnOn: '打开',
  turnOff: '停用',
  duplicate: '复制一份',
  deleteEllipsis: '删除…',
  deleteAction: '删除',
  cancelAction: '取消',
  renameEllipsis: '重命名…',
  renameTitle: '重命名定时任务',
  renameAction: '重命名',
  nameLabel: '名称',
  nameOptional: '名称（可选）',
  createAction: '创建',
  routinesFooter: '定时任务在开着 Kettu 的电脑上运行。智能体离套餐限额不到 10% 时，定时任务会暂停。',
  readingOnHost: '正在读取 {host} 上的定时任务…',
  hostOfflineList: '{host} 离线了，它重新上线后会显示它的定时任务。',
  hostReadFailed: '{host}：读不到定时任务：{error}',
  copySuffix: '{name} 副本',

  promptPlaceholder: '每次要智能体做什么？',
  promptHeader: '提示词',
  promptFooter: '每次运行时原样发送。',
  promptNewFooter: '每次运行时原样发送。不填名称时，用提示词给定时任务命名。',
  whereHeader: '运行位置',
  computerLabel: '电脑',
  projectLabel: '项目',
  noProject: '无项目',
  agentLabel: '智能体',
  modelLabel: '模型',
  whereFooter: '定时任务属于它所在的电脑，所以电脑不能更改。',

  scheduleHeader: '计划',
  nextThreeRuns: '接下来三次运行',
  runsOnce: '只运行一次',
  kindOnce: '一次',
  kindDaily: '每天',
  kindWeekly: '每周',
  kindEvery: '每隔…',
  kindCron: 'Cron',
  dateAndTime: '日期和时间',
  dateLabel: '日期',
  everyLabel: '每隔',
  countedFrom: '起算时间',
  timeLabel: '时间',
  cronExpression: 'Cron 表达式',
  cronPlaceholder: '0 9 * * 1-5',
  cronHelp: '分 时 日 月 星期 · * 任意 · a-b 范围 · a,b 列表 · */n 每隔 n',
  unknownSchedule: '这个计划的类型比当前版本更新。',
  inHostTz: '按 {host} 的时区。',
  inLocalTz: '按本地时间。',
  missedSleepNote: '电脑睡眠时错过的运行会在它醒来后开始。',
  offNothingRuns: '已关闭，所以不会运行。',
  notSavedLastValid: '未保存。定时任务仍按上一个合法的计划运行：{schedule}',

  permissionsHeader: '权限',
  levelRead: '只读',
  levelEdit: '可以改项目',
  levelCommands: '可以改项目并运行命令',
  levelReadDetail: '读取和搜索项目。',
  levelEditDetail: '还可以在项目文件夹里新建、修改、移动和删除文件。',
  levelEditProjectDetail: '还可以在 {project} 里新建、修改、移动和删除文件。',
  levelCommandsDetail: '还可以运行命令，命令能做你能做的任何事。',
  useWeb: '联网',
  useWebDetail: '抓取网页和搜索网络。',
  timeLimit: '时限',
  permissionsFooter: '它的运行不用问就能做的事。运行到时限就会停止，等你的时间不算在内。',
  permissionsNewFooter: '它的运行不用问就能做的事。创建定时任务之前什么都不会运行。',

  runsHeader: '运行记录',
  nextScheduled: '下一次 · 已排定',
  noRunsYet: '还没有运行。立即运行可以先试一次。',
  stopAction: '停止',
  openRun: '打开运行',
  waitingForYou: '等你授权',
  waitingSince: '{time} 起在等你',
  starting: '启动中',
  queued: '排队中',
  running: '正在运行',
  runningFor: '运行中 · {elapsed}',
  failed: '失败',
  failedWhy: '失败 · {why}',
  pausedReached: '已暂停 · 套餐限额已用完',
  pausedNear: '已暂停 · 接近套餐限额',
  lastRan: '上次运行 {when}',
  neverRun: '从未运行',
  catchUp: '补跑',
  cancelled: '已取消',
  interrupted: '已中断',
  finishedNoAnswer: '已结束，没有回答。',
  reachedTimeLimit: '到了时限',
  agentNearLimit: '{agent} 接近套餐限额',
  lastRunStillWorking: '上次运行还没结束',
  skippedTimes: '跳过 {count} 次：{why}',
  skippedOnce: '已跳过：{why}',

  headWaiting: '有一次运行在等你',
  headRunning: '有一次运行在进行',
  headPausedUntil: '接近套餐限额，{when} 恢复',
  headPaused: '接近套餐限额',
  headDone: '已运行过一次，不会再运行',
  headOff: '关闭期间不会运行',
  headNextRun: '下次运行 {when} · {away}',
  headNoRunComing: '没有即将到来的运行',
  hostOffline: '{host} 离线了。',
  alreadyRunningWaiting: '已经有一次运行在进行。期间到点的运行会跳过，它等你的时间不算进时限。',
  alreadyRunning: '已经有一次运行在进行。期间到点的运行会跳过。',

  deleteConfirmTitle: '删除 {name}？',
  deleteNoSessions: '它没有运行的会话。',
  deleteWithSessions: '它的 {count} 个运行的会话会一起删掉。',

  runBannerWithTime: '{name} · {when} 的运行 · {level}',
  runBannerNoTime: '{name} · {level}',

  everyDayAt: '每天 {time}',
  weekdaysAt: '每个工作日 {time}',
  sundayAt: '每周日 {time}',
  mondayAt: '每周一 {time}',
  tuesdayAt: '每周二 {time}',
  wednesdayAt: '每周三 {time}',
  thursdayAt: '每周四 {time}',
  fridayAt: '每周五 {time}',
  saturdayAt: '每周六 {time}',
  listAt: '{days} {time}',
  dateAtOnce: '{day} {time}，仅一次',
  everyHours: '每隔 {n} 小时',
  everyMinutes: '每隔 {n} 分钟',
  countedFromSuffix: '{every}，从 {time} 起算',
  oneHour: '1 小时',
  nHours: '{n} 小时',
  nMinutes: '{n} 分钟',
  scopeWithWeb: '{level} · 联网',
  today: '今天',
  tomorrow: '明天',
  yesterday: '昨天',
  inMinutes: '{n} 分钟后',
  inHours: '{n} 小时后',
  inDays: '{n} 天后',
  minShort: '{n} 分钟',
  hourShort: '{n} 小时',
  secShort: '{n} 秒',
  hourMinShort: '{h} 小时 {m} 分钟',
  runOfTime: '{when} 的运行',
  runNowTime: '立即运行 · {when}',

  fieldDate: '日期',
  fieldTime: '时间',
  fieldEvery: '每隔',
  fieldDays: '星期',
  fieldExpression: 'Cron 表达式',
  fieldMinute: '分钟',
  fieldHour: '小时',
  fieldDayOfMonth: '日期中的日',
  fieldMonth: '月份',
  fieldDayOfWeek: '星期几',
  probRange: '{field}：{detail} 超出 {min} 到 {max}。',
  probPast: '{field}：选择一个将来的时间。',
  probNever: '{field}：未来五年内不会运行。',
  probFrequent: '{field}：两次运行至少间隔 5 分钟。',
  probEmpty: '{field}：至少选择一天。',

  changeCreateTitle: '新建定时任务',
  changeUpdateTitle: '修改定时任务',
  changeDeleteTitle: '删除定时任务',
  changeRunTitle: '立即运行定时任务',
  changeCreateWho: '{agent} 想在 {computer} 上新建一个定时任务',
  changeUpdateWho: '{agent} 想修改 {computer} 上的一个定时任务',
  changeDeleteWho: '{agent} 想删除 {computer} 上的一个定时任务',
  changeRunWho: '{agent} 想立即运行 {computer} 上的一个定时任务',
  viewInRoutines: '在定时任务中查看',
  dontAction: '不做',
  changeAction: '更改',
  runAction: '运行',
  stateLabel: '状态',
  sessionPermModeLabel: '会话权限模式',
  subsessionsLabel: '子会话',
  usesWeb: '使用网络',
  noWeb: '不联网',
  allowed: '已允许',
  notAllowed: '未允许',
  followScope: '遵循上方权限范围',
  modeAsk: '询问',
  modeAcceptEdits: '接受编辑',
  modeAuto: '自动',
  modeFullAccess: '完全访问',
  showAll: '显示全部',
  showLess: '收起',
  openAction: '打开',
  runSlotNote: '会占用同时运行的 {slots} 个名额中的一个。',
  settledCreated: '已新建定时任务 {name}',
  settledUpdated: '已修改定时任务 {name}',
  settledDeleted: '已删除定时任务 {name}',
  settledRun: '已开始运行定时任务 {name}',
  settledNotCreated: '没有新建定时任务 {name}',
  settledNotUpdated: '没有修改定时任务 {name}',
  settledNotDeleted: '没有删除定时任务 {name}',
  settledNotRun: '没有运行定时任务 {name}',
  noteExpired: '没有及时回答',
  noteEnded: '这一轮先结束了',
  somethingWrong: '出了点问题',
  okAction: '好',
  approveAction: '允许',
  declineAction: '拒绝',
};

export function routineStrings(lang: AppLanguage): RoutineStrings {
  return lang === 'zh-CN' ? ZH_ROUTINE_STRINGS : EN_ROUTINE_STRINGS;
}

export interface RoutineFmtVars {
  count?: number;
  host?: string;
  error?: string;
  name?: string;
  project?: string;
  time?: string;
  elapsed?: string;
  why?: string;
  when?: string;
  away?: string;
  schedule?: string;
  agent?: string;
  computer?: string;
  slots?: number;
  day?: string;
  days?: string;
  every?: string;
  n?: number;
  h?: number;
  m?: number;
  level?: string;
  field?: string;
  detail?: string;
  min?: number;
  max?: number;
}

export function rFmt(template: string, vars: RoutineFmtVars): string {
  let out = template;
  if (vars.count !== undefined) out = out.split('{count}').join(String(vars.count));
  if (vars.host !== undefined) out = out.split('{host}').join(vars.host);
  if (vars.error !== undefined) out = out.split('{error}').join(vars.error);
  if (vars.name !== undefined) out = out.split('{name}').join(vars.name);
  if (vars.project !== undefined) out = out.split('{project}').join(vars.project);
  if (vars.time !== undefined) out = out.split('{time}').join(vars.time);
  if (vars.elapsed !== undefined) out = out.split('{elapsed}').join(vars.elapsed);
  if (vars.why !== undefined) out = out.split('{why}').join(vars.why);
  if (vars.when !== undefined) out = out.split('{when}').join(vars.when);
  if (vars.away !== undefined) out = out.split('{away}').join(vars.away);
  if (vars.schedule !== undefined) out = out.split('{schedule}').join(vars.schedule);
  if (vars.agent !== undefined) out = out.split('{agent}').join(vars.agent);
  if (vars.computer !== undefined) out = out.split('{computer}').join(vars.computer);
  if (vars.slots !== undefined) out = out.split('{slots}').join(String(vars.slots));
  if (vars.day !== undefined) out = out.split('{day}').join(vars.day);
  if (vars.days !== undefined) out = out.split('{days}').join(vars.days);
  if (vars.every !== undefined) out = out.split('{every}').join(vars.every);
  if (vars.n !== undefined) out = out.split('{n}').join(String(vars.n));
  if (vars.h !== undefined) out = out.split('{h}').join(String(vars.h));
  if (vars.m !== undefined) out = out.split('{m}').join(String(vars.m));
  if (vars.level !== undefined) out = out.split('{level}').join(vars.level);
  if (vars.field !== undefined) out = out.split('{field}').join(vars.field);
  if (vars.detail !== undefined) out = out.split('{detail}').join(vars.detail);
  if (vars.min !== undefined) out = out.split('{min}').join(String(vars.min));
  if (vars.max !== undefined) out = out.split('{max}').join(String(vars.max));
  return out;
}

export interface LocalizedRoutineExample {
  id: string;
  name: string;
  prompt: string;
  icon: string;
}

export function routineExampleCopy(id: string, lang: AppLanguage): LocalizedRoutineExample {
  const s = routineStrings(lang);
  if (id === 'triage') {
    return { id, name: s.exampleTriageName, prompt: s.exampleTriagePrompt, icon: 'sessions' };
  }
  if (id === 'tests') {
    return { id, name: s.exampleTestsName, prompt: s.exampleTestsPrompt, icon: 'flask' };
  }
  if (id === 'dependencies') {
    return { id, name: s.exampleDepsName, prompt: s.exampleDepsPrompt, icon: 'package' };
  }
  return { id, name: s.exampleReviewName, prompt: s.exampleReviewPrompt, icon: 'book' };
}
