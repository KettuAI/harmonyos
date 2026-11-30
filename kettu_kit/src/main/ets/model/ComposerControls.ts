import type { QueuedMessage, SessionStatus, ThreadEntry } from './DomainModels';

export type ComposerAction = 'deny' | 'queue' | 'sendQueued' | 'stop' | 'send';

export interface ComposerControls {
  action: ComposerAction;
  enabled: boolean;
  separateStop: boolean;
  stopEnabled: boolean;
  item?: QueuedMessage;
}

export function waitingPermission(entries: ThreadEntry[]): boolean {
  return entries.some((entry: ThreadEntry): boolean => entry.permission !== undefined &&
    entry.permission.resolvedOptionId === undefined && entry.permission.options.some((option): boolean => option.tone === 'danger'));
}

export function composerControls(status: SessionStatus, waiting: boolean, hasDraft: boolean, canSend: boolean,
  online: boolean, queue: QueuedMessage[], paused: boolean, sending: boolean): ComposerControls {
  const running = status === 'running' || status === 'awaiting_permission';
  const draftReady = hasDraft && canSend;
  if (waiting && draftReady && online) {
    return { action: 'deny', enabled: true, separateStop: running, stopEnabled: running };
  }
  if (running && draftReady) {
    return { action: 'queue', enabled: true, separateStop: true, stopEnabled: online };
  }
  if (status === 'running' && !waiting && !hasDraft && !paused && online) {
    const head = queue.find((item: QueuedMessage): boolean => item.sendable !== false && item.text.length > 0);
    if (head !== undefined) return { action: 'sendQueued', enabled: !sending, separateStop: true, stopEnabled: true, item: head };
  }
  if (running) return { action: 'stop', enabled: online, separateStop: false, stopEnabled: online };
  return { action: 'send', enabled: draftReady, separateStop: false, stopEnabled: false };
}
