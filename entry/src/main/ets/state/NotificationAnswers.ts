// Which waiting request a button of a notification answers.

import type { NeedItem } from './RequestStore';

/**
 * The item that asks what the notification asked, or none once that is gone. The session may ask
 * something else by now, which a button of the old notification must not answer.
 */
export function noticedRequest(items: NeedItem[], sessionId: string, requestId: string | undefined): NeedItem | undefined {
  if (requestId === undefined || requestId.length === 0) return undefined;
  return items.find((item: NeedItem): boolean => item.sessionId === sessionId && (
    item.request?.id === requestId ||
    item.request?.entry?.permission?.requestId === requestId ||
    item.request?.entry?.question?.requestId === requestId));
}
