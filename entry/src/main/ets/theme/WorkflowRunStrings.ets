// Copy for a workflow in its conversation: the card of a run, the steps the user leaves out, and
// ending it early. The words are the ones Kettu uses on the computer.

import { formatToolShortName } from '@kettu/kit';
import type { StepDoing, ToolKind } from '@kettu/kit';
import type { AppLanguage } from './Strings';

export interface WorkflowRunCopy {
  // The card's title
  at: string;
  askAt: string;
  heldAt: string;
  badAt: string;
  doneOne: string;
  doneMany: string;
  doneEarly: string;
  dropped: string;
  stopped: string;
  stoppedOne: string;
  stoppedMany: string;
  // What a folded card says is going on
  asks: string;
  heldIn: string;
  doing: string;
  doingSeveral: string;
  // Its steps
  answer: string;
  answerField: string;
  send: string;
  openStep: string;
  openThis: string;
  leftOutNote: string;
  talkingNote: string;
  youStopped: string;
  unfinished: string;
  notRun: string;
  foldedDoneOne: string;
  foldedDoneMany: string;
  foldedNextOne: string;
  foldedNextMany: string;
  asksInSession: string;
  yourReview: string;
  yourTurn: string;
  stuck: string;
  starting: string;
  working: string;
  // Its result
  kept: string;
  keptUncommitted: string;
  halfwayOne: string;
  halfwayMany: string;
  halfwayUncommittedOne: string;
  halfwayUncommittedMany: string;
  moreFiles: string;
  uncommittedOne: string;
  uncommittedMany: string;
  seeSteps: string;
  viewChanges: string;
  saveAsMine: string;
  savedAsMine: string;
  // Screen reader
  expanded: string;
  collapsed: string;
  stateDone: string;
  stateRunning: string;
  stateNeedsYou: string;
  stateFailed: string;
  stateWaiting: string;
  stateStopped: string;
  // Leaving steps out
  leaveOut: string;
  leaveOutStep: string;
  leftOut: string;
  bringBack: string;
  bringBackStep: string;
  bringBackTitle: string;
  bringBackOne: string;
  bringBackMany: string;
  bringBackKept: string;
  skipThis: string;
  skipStep: string;
  skipTo: string;
  skipToEnd: string;
  finishEarly: string;
  finishEarlyHint: string;
  skippedTitle: string;
  undo: string;
  seeStep: string;
  openWorkflow: string;
  // Talking to the agent that started it
  changeablePlaceholder: string;
  // A step that waits for a reply in its session
  replyHere: string;
  waitingForYou: string;
  waitingForReply: string;
  openSessionToReply: string;
}

const EN_RUN: WorkflowRunCopy = {
  at: 'Step {at} of {total}',
  askAt: 'Step {at} is waiting for you',
  heldAt: 'Stopped at step {at}',
  badAt: 'Step {at} is stuck',
  doneOne: '{count} step done',
  doneMany: 'All {count} steps done',
  doneEarly: 'Finished at “{step}”',
  dropped: 'Not worth doing',
  stopped: 'Stopped',
  stoppedOne: 'Stopped · {count} step done',
  stoppedMany: 'Stopped · {count} steps done',
  asks: '“{step}” asks: {question}',
  heldIn: 'Stopped at “{step}”',
  doing: '{step}: {text}',
  doingSeveral: 'Working on {steps}',
  answer: 'Answer',
  answerField: 'Answer “{step}”…',
  send: 'Send',
  openStep: 'Open “{step}”',
  openThis: 'Open step',
  leftOutNote: 'You said to leave it out',
  talkingNote: 'Let it go on when you are done',
  youStopped: 'You stopped it',
  unfinished: 'Not finished',
  notRun: 'Not run',
  foldedDoneOne: 'First {count} step done',
  foldedDoneMany: 'First {count} steps done',
  foldedNextOne: '{count} more step',
  foldedNextMany: '{count} more steps',
  asksInSession: 'Waiting for you in its session',
  yourReview: 'Your review',
  yourTurn: 'Your turn',
  stuck: 'Stuck',
  starting: 'Starting',
  working: 'Working',
  kept: 'Every changed file is kept.',
  keptUncommitted: 'Every changed file is kept, not committed yet.',
  halfwayOne: '“{step}” was stopped halfway. The changed files are kept.',
  halfwayMany: '“{step}” were stopped halfway. The changed files are kept.',
  halfwayUncommittedOne: '“{step}” was stopped halfway. The changed files are kept, not committed yet.',
  halfwayUncommittedMany: '“{step}” were stopped halfway. The changed files are kept, not committed yet.',
  moreFiles: '{count} more',
  uncommittedOne: '{count} uncommitted file',
  uncommittedMany: '{count} uncommitted files',
  seeSteps: 'See each step',
  viewChanges: 'View changes',
  saveAsMine: 'Save as my workflow',
  savedAsMine: 'In my workflows',
  expanded: 'expanded',
  collapsed: 'collapsed',
  stateDone: 'done',
  stateRunning: 'running',
  stateNeedsYou: 'needs you',
  stateFailed: 'stuck',
  stateWaiting: 'not started',
  stateStopped: 'stopped',
  leaveOut: 'Leave this step out',
  leaveOutStep: 'Leave “{step}” out',
  leftOut: 'Left out',
  bringBack: 'Bring back',
  bringBackStep: 'Bring back “{step}”',
  bringBackTitle: 'Bring back “{step}”?',
  bringBackOne: '“{step}” stops, and the workflow goes on from “{target}”.',
  bringBackMany: '“{step}” stop, and the workflow goes on from “{target}”.',
  bringBackKept: 'The changed files and every step\'s session stay.',
  skipThis: 'Skip this step',
  skipStep: 'Skip “{step}”',
  skipTo: 'Go straight to “{next}”',
  skipToEnd: 'The last step, so the task is done',
  finishEarly: 'Good as it is',
  finishEarlyHint: 'Leave out the rest and count it as done',
  skippedTitle: 'Skipped “{step}”',
  undo: 'Undo',
  seeStep: 'See “{step}”',
  openWorkflow: 'Open the workflow',
  changeablePlaceholder: 'Ask how it goes, change what you need, or say stop',
  replyHere: 'Reply here and the step goes on.',
  waitingForYou: 'Waiting for you',
  waitingForReply: 'Waiting for you · {step}',
  openSessionToReply: 'Open session to reply',
};

const ZH_RUN: WorkflowRunCopy = {
  at: '第 {at} 步，共 {total} 步',
  askAt: '第 {at} 步在等你',
  heldAt: '停在第 {at} 步',
  badAt: '第 {at} 步卡住了',
  doneOne: '{count} 步都做完了',
  doneMany: '{count} 步都做完了',
  doneEarly: '做到「{step}」为止',
  dropped: '不值得做',
  stopped: '已停止',
  stoppedOne: '已停止 · 做完了 {count} 步',
  stoppedMany: '已停止 · 做完了 {count} 步',
  asks: '「{step}」在问你：{question}',
  heldIn: '停在「{step}」',
  doing: '{step}：{text}',
  doingSeveral: '正在做 {steps}',
  answer: '去回答',
  answerField: '回答「{step}」…',
  send: '发送',
  openStep: '打开「{step}」',
  openThis: '打开这一步',
  leftOutNote: '你说不用做',
  talkingNote: '说完了，就让它接着做',
  youStopped: '你让它停下了',
  unfinished: '没做完',
  notRun: '没做',
  foldedDoneOne: '前 {count} 步做完了',
  foldedDoneMany: '前 {count} 步做完了',
  foldedNextOne: '后面还有 {count} 步',
  foldedNextMany: '后面还有 {count} 步',
  asksInSession: '在它的会话里等你',
  yourReview: '等你审阅',
  yourTurn: '轮到你',
  stuck: '卡住了',
  starting: '正在启动',
  working: '正在处理',
  kept: '改好的文件都留着。',
  keptUncommitted: '改好的文件都留着，还没提交。',
  halfwayOne: '「{step}」做到一半，改好的文件都留着。',
  halfwayMany: '「{step}」做到一半，改好的文件都留着。',
  halfwayUncommittedOne: '「{step}」做到一半，改好的文件都留着，还没提交。',
  halfwayUncommittedMany: '「{step}」做到一半，改好的文件都留着，还没提交。',
  moreFiles: '还有 {count} 个',
  uncommittedOne: '{count} 个文件还没提交',
  uncommittedMany: '{count} 个文件还没提交',
  seeSteps: '看每一步',
  viewChanges: '看改动',
  saveAsMine: '存为我的工作流',
  savedAsMine: '已在我的工作流中',
  expanded: '已展开',
  collapsed: '已收起',
  stateDone: '做完了',
  stateRunning: '正在做',
  stateNeedsYou: '在等你',
  stateFailed: '卡住了',
  stateWaiting: '还没开始',
  stateStopped: '已停下',
  leaveOut: '不做这一步',
  leaveOutStep: '不做「{step}」',
  leftOut: '不做',
  bringBack: '恢复',
  bringBackStep: '恢复「{step}」',
  bringBackTitle: '恢复「{step}」？',
  bringBackOne: '正在做的「{step}」会停下，回到「{target}」重新往下走。',
  bringBackMany: '正在做的「{step}」会停下，回到「{target}」重新往下走。',
  bringBackKept: '改好的文件和每一步的会话都留着。',
  skipThis: '跳过这一步',
  skipStep: '跳过「{step}」',
  skipTo: '直接去做「{next}」',
  skipToEnd: '后面没有步骤了，算做完',
  finishEarly: '到这里就好',
  finishEarlyHint: '后面的不做，算做完',
  skippedTitle: '已跳过「{step}」',
  undo: '撤销',
  seeStep: '看「{step}」',
  openWorkflow: '打开工作流',
  changeablePlaceholder: '问进度、改要求，或者说停止',
  replyHere: '在这里回复后，这一步会接着做。',
  waitingForYou: '等你回复',
  waitingForReply: '等你回复 · {step}',
  openSessionToReply: '打开会话回复',
};

export function workflowRunCopy(lang: AppLanguage): WorkflowRunCopy {
  return lang === 'zh-CN' ? ZH_RUN : EN_RUN;
}

/** Fills a sentence that names a step; the name goes in last, since it can hold braces itself. */
export function withStep(text: string, step: string): string {
  return text.split('{step}').join(step);
}

/** Step names inside one pair of quotes: 「A」和「B」 once the sentence adds the outer ones. */
export function joinQuotedSteps(names: string[], lang: AppLanguage): string {
  return names.join(lang === 'zh-CN' ? '」和「' : '” and “');
}

export function joinSteps(names: string[], lang: AppLanguage): string {
  return names.join(lang === 'zh-CN' ? '、' : ', ');
}

/** How long something ran, to the minute once it passes one: "45 s", "4 m", "1 h 20 m". */
export function runningFor(ms: number, lang: AppLanguage): string {
  const zh = lang === 'zh-CN';
  const seconds = Math.max(0, Math.floor(ms / 1000));
  if (seconds < 60) return zh ? `${seconds} 秒` : `${seconds} s`;
  const minutes = Math.floor(seconds / 60);
  if (minutes < 60) return zh ? `${minutes} 分钟` : `${minutes} m`;
  const hours = Math.floor(minutes / 60);
  return zh ? `${hours} 小时 ${minutes % 60} 分` : `${hours} h ${minutes % 60} m`;
}

function toolVerb(kind: ToolKind | undefined, zh: boolean): string {
  switch (kind) {
    case 'execute': return zh ? '运行' : 'Run';
    case 'read': return zh ? '读取' : 'Read';
    case 'edit': return zh ? '编辑' : 'Edit';
    case 'delete': return zh ? '删除' : 'Delete';
    case 'move': return zh ? '移动' : 'Move';
    case 'search': return zh ? '搜索' : 'Search';
    case 'fetch': return zh ? '获取' : 'Fetch';
    default: return '';
  }
}

/** What a step is on, with its verb: "Read total.ts", "Run ./gradlew test". */
export function stepDoingText(doing: StepDoing, lang: AppLanguage): string {
  const copy = workflowRunCopy(lang);
  if (doing.kind === 'starting') return copy.starting;
  if (doing.kind === 'running' || doing.text.length === 0) return copy.working;
  // A tool with no kind of its own is known by its name, as the conversation writes it.
  if (doing.kind === 'tool' && doing.toolKind === undefined) {
    const name = formatToolShortName(doing.text, lang).name;
    return doing.target === undefined || name.includes(doing.target) ? name : `${name} ${doing.target}`;
  }
  const verb = doing.kind === 'tool' ? toolVerb(doing.toolKind, lang === 'zh-CN') : '';
  return verb.length > 0 ? `${verb} ${doing.text}` : doing.text;
}
