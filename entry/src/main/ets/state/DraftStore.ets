import { common } from '@kit.AbilityKit';
import { preferences } from '@kit.ArkData';

import type { DraftStorage } from './ComposerDrafts';

let storage: preferences.Preferences | undefined;
let writes: Promise<void> = Promise.resolve();

export function initializeDrafts(context: common.Context): void {
  try {
    storage = preferences.getPreferencesSync(context, { name: 'kettu-session-drafts' });
  } catch {
    storage = undefined;
  }
}

export class PreferencesDraftStorage implements DraftStorage {
  read(id: string): string {
    const encoded = storage?.getSync(id, '');
    return typeof encoded === 'string' ? encoded : '';
  }

  write(id: string, encoded: string | null): Promise<void> {
    const write = writes.then(async (): Promise<void> => {
      if (storage === undefined) throw new Error('Session draft storage is unavailable');
      if (encoded === null) storage.deleteSync(id);
      else storage.putSync(id, encoded);
      await storage.flush();
    });
    writes = write.catch((): void => {});
    return write;
  }
}
