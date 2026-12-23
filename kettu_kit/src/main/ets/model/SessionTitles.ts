// What a session without a title of its own is called, and its own title where that is what counts.

import type { SessionSummary } from './DomainModels';

let untitledName: string = 'New session';

/** The word for a session without a title, in the app's language. True when it is another one than before. */
export function setUntitledSessionName(name: string): boolean {
  if (name.length === 0 || name === untitledName) return false;
  untitledName = name;
  return true;
}

export function untitledSessionName(): string {
  return untitledName;
}

/** Lists saved by an earlier version hold the project's or the agent's name in place of a title. */
function lacksTitle(session: SessionSummary): boolean {
  if (session.untitled === true) return true;
  return session.origin !== 'subagent' && session.rawTitle === undefined &&
    (session.title === session.projectName || session.title === session.agentId);
}

/** The session under today's word when it has no title; the same object when nothing is to change. */
export function namedSession(session: SessionSummary): SessionSummary {
  if (!lacksTitle(session) || (session.untitled === true && session.title === untitledName)) return session;
  return { ...session, title: untitledName, untitled: true };
}

/** The list with `namedSession` over it; the same list when nothing is to change. */
export function namedSessions(sessions: SessionSummary[]): SessionSummary[] {
  let changed = false;
  const named = sessions.map((session: SessionSummary): SessionSummary => {
    const next = namedSession(session);
    if (next !== session) changed = true;
    return next;
  });
  return changed ? named : sessions;
}

/** The title somebody or the agent gave it, empty without one: for renaming, for a Bot's chat and for matching. */
export function ownSessionTitle(session: SessionSummary | undefined): string {
  if (session === undefined || session.untitled === true) return '';
  return session.title;
}
