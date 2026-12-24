// Which waiting requests have their command in sight in the thread, so that the buttons at the bottom of
// the session need not open it first. A card that cannot tell, or is gone, counts as out of sight.

import type { ThreadEntry } from './DomainModels';
import { entryCommandText, permissionOpenKey } from './PermissionTarget';

/** More than this part of the command has to be on the screen. */
const MOST_OF_IT: number = 0.5;
/** The parts at which a card reports, for `onVisibleAreaChange`. */
export const SIGHT_STEPS: number[] = [0, 0.5, 0.55, 1];

const reporting: Set<TargetSight> = new Set<TargetSight>();

/** Held by one card, which reports how much of its command is on the screen and forgets it when it goes. */
export class TargetSight {
  key: string = '';
  part: number = 0;

  report(key: string, part: number): void {
    this.key = key;
    this.part = part;
    reporting.add(this);
  }

  forget(): void {
    reporting.delete(this);
  }
}

/** Names the command of a request by its text as well, so that other content is not taken for seen. */
export function targetSightKey(entry: ThreadEntry | undefined): string {
  if (entry === undefined) return '';
  if (entry.permission !== undefined) return permissionOpenKey(entry.permission);
  const command = entryCommandText(entry);
  if (command.length === 0) return '';
  const id = entry.sshExec?.id ?? entry.projectHooks?.id ?? entry.mcpChange?.id ?? entry.projectMcp?.id ?? entry.id;
  return `${id}\n${command}`;
}

export function targetInSight(key: string): boolean {
  if (key.length === 0) return false;
  let seen = false;
  reporting.forEach((sight: TargetSight): void => {
    if (sight.key === key && sight.part > MOST_OF_IT) seen = true;
  });
  return seen;
}
