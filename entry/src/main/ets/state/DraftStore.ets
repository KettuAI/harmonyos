import { common } from '@kit.AbilityKit';
import { preferences } from '@kit.ArkData';

export interface HeldMessage {
  id: string;
  text: string;
  sending?: boolean;
}

export interface SessionDraft {
  text: string;
  held: HeldMessage[];
}

let storage: preferences.Preferences | undefined;
let writes: Promise<void> = Promise.resolve();

export function initializeDrafts(context: common.Context): void {
  try {
    storage = preferences.getPreferencesSync(context, { name: 'kettu-session-drafts' });
  } catch {
    storage = undefined;
  }
}

export function readDraft(id: string): SessionDraft {
  const encoded = storage?.getSync(id, '');
  if (typeof encoded !== 'string' || encoded.length === 0) return { text: '', held: [] };
  const value = JSON.parse(encoded) as SessionDraft;
  if (typeof value.text !== 'string' || !Array.isArray(value.held) ||
    value.held.some((message: HeldMessage): boolean => message === null || typeof message !== 'object' ||
      typeof message.id !== 'string' || typeof message.text !== 'string' ||
      (message.sending !== undefined && typeof message.sending !== 'boolean'))) {
    throw new Error('Invalid session draft');
  }
  return value;
}

export function writeDraft(id: string, draft: SessionDraft): Promise<void> {
  const encoded = JSON.stringify(draft);
  const empty = draft.text.length === 0 && draft.held.length === 0;
  const write = writes.then(async (): Promise<void> => {
    if (storage === undefined) throw new Error('Session draft storage is unavailable');
    if (empty) storage.deleteSync(id);
    else storage.putSync(id, encoded);
    await storage.flush();
  });
  writes = write.catch((): void => {});
  return write;
}
