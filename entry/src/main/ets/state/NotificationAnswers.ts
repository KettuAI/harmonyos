// Which request each notification of the app shows, so that its buttons answer that one and no other.

import type { AgentQuestion, NotificationActionKind } from '../../../../../kettu_kit/src/main/ets/index';
import type { NeedItem } from './RequestStore';
export { evaluateAnswerOutcome } from './RequestAnswerFeedback';

/** What a notification with buttons shows. */
export interface NoticeSubject {
  /** Its id in the shade. */
  id: number;
  /** Full host-prefixed session id. */
  sessionId: string;
  /** Empty for a notification of a turn. */
  requestId: string;
  entryId: string;
  /** What its buttons offer. */
  actions: NotificationActionKind[];
  /** The choices of its question as they were shown, for the buttons that give one. */
  choices?: string[];
}

interface KeptNotice {
  key: string;
  subject: NoticeSubject;
}

/** A button of a notification that was pressed. */
export interface NoticePress {
  action: NotificationActionKind;
  sessionId: string;
  requestId: string;
  entryId: string;
  replyText: string;
  /** Which choice of the question, for the button of one. */
  optionIndex?: number;
  /** What that button said. */
  optionLabel?: string;
}

export interface PendingPressEnvelope {
  seq: number;
  press: NoticePress;
}

/** More than the shade holds; the oldest go first. */
const KEPT_NOTICES: number = 200;

export function noticeActionOf(raw: string | undefined): NotificationActionKind | undefined {
  return raw === 'open' || raw === 'allow' || raw === 'deny' || raw === 'reply' || raw === 'mute' ? raw : undefined;
}

/** What was typed into the reply field `name`: the system hands on the name as `key` and the text as `data`. */
export function typedReply(params: Record<string, string>, name: string): string {
  return ((params['key'] === name ? params['data'] : params[name]) ?? '').trim();
}

function savedNotice(raw: KeptNotice | null | undefined): boolean {
  const subject = raw?.subject;
  return typeof raw?.key === 'string' && raw.key.length > 0 && typeof subject?.id === 'number' &&
    typeof subject.sessionId === 'string' && typeof subject.requestId === 'string' &&
    typeof subject.entryId === 'string' && Array.isArray(subject.actions);
}

/** The notifications whose buttons were not pressed yet, kept across restarts. */
export class NoticeSubjects {
  private kept: KeptNotice[] = [];
  private readonly save: (text: string) => void;
  private readonly newKey: () => string;

  constructor(save: (text: string) => void, newKey: () => string) {
    this.save = save;
    this.newKey = newKey;
  }

  restore(text: string): void {
    try {
      const saved = JSON.parse(text) as KeptNotice[];
      this.kept = Array.isArray(saved) ? saved.filter((it: KeptNotice): boolean => savedNotice(it)) : [];
    } catch {
      this.kept = [];
    }
  }

  /** Keeps what the notification about to be posted shows, and returns the key its buttons carry. */
  keep(subject: NoticeSubject): string {
    // Posted again for the same thing, it keeps its key: buttons drawn before go on working. With
    // other choices it is another thing, as the button of one names it by its place.
    const before = this.kept.find((it: KeptNotice): boolean => it.subject.id === subject.id &&
      it.subject.sessionId === subject.sessionId && it.subject.requestId === subject.requestId &&
      JSON.stringify(it.subject.choices ?? []) === JSON.stringify(subject.choices ?? []));
    const key = before?.key ?? this.newKey();
    this.kept = this.kept.filter((it: KeptNotice): boolean => it.subject.id !== subject.id)
      .concat([{ key, subject }]).slice(-KEPT_NOTICES);
    this.store();
    return key;
  }

  /** What the notification with `key` shows, if its buttons offer `action`. A notification is acted on once. */
  take(key: string, action: NotificationActionKind | undefined): NoticeSubject | null {
    const found = this.kept.find((it: KeptNotice): boolean => it.key === key);
    if (found === undefined) return null;
    this.kept = this.kept.filter((it: KeptNotice): boolean => it.key !== key);
    this.store();
    return action !== undefined && found.subject.actions.includes(action) ? found.subject : null;
  }

  clear(): void {
    this.kept = [];
    this.store();
  }

  private store(): void {
    this.save(JSON.stringify(this.kept));
  }
}

/**
 * The item that asks what the notification asked, or none once that is gone. The session may ask
 * something else by now, which a button of the notification must not answer.
 */
export function noticedRequest(items: NeedItem[], sessionId: string, requestId: string): NeedItem | undefined {
  if (requestId.length === 0) return undefined;
  return items.find((item: NeedItem): boolean => item.sessionId === sessionId && (
    item.request?.entry?.permission?.requestId === requestId ||
    item.request?.entry?.question?.requestId === requestId));
}

/** The choice a button of the notification was labelled with, or none when `question` no longer offers it there. */
export function noticedChoice(question: AgentQuestion | undefined, press: NoticePress): number | undefined {
  const index = press.optionIndex;
  if (question === undefined || index === undefined || press.optionLabel === undefined) return undefined;
  if (question.multiSelect || (question.prompts?.length ?? 0) > 1) return undefined;
  return question.choices[index]?.label.trim() === press.optionLabel ? index : undefined;
}
