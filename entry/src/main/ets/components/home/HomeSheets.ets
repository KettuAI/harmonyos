// What Home opens over itself: a session's new name, a project's settings, a computer's folders,
// the Bots nobody uses. One object says which is open, and one layer over the app draws it.

import type { BotView, Project, SessionSummary } from '@kettu/kit';
import type { AppStore } from '../../state/AppStore';
import type { LiveProject } from '../../state/LiveSessions';
import { fillIn, homeWords } from '../../theme/HomeWords';
import type { ThemePalette } from '../../theme/Palette';
import type { KettuStrings } from '../../theme/Strings';
import { EditProjectSheet } from '../EditProjectSheet';
import { HostFolderBrowser } from '../HostFolderBrowser';
import { ArchiveWithChildrenSheet, RenameSessionModal } from '../HomeTreeRows';
import type { ArchiveChildrenAsk } from '../HomeTreeRows';
import { IdleBotsCleanupSheet } from '../IdleBotsCleanupSheet';
import { ImportSessionsSheet } from '../ImportSessionsSheet';
import { idleBots } from './HomeData';

export interface HomeProjectOnHost {
  hostId: string;
  project: Project;
}

@Observed
export class HomeSheets {
  renaming: SessionSummary | null = null;
  archiving: ArchiveChildrenAsk | null = null;
  editing: HomeProjectOnHost | null = null;
  importing: HomeProjectOnHost | null = null;
  /** The computer whose folders are open to pick a project from. */
  folderHostId: string = '';
  cleaningBots: boolean = false;
  selecting: boolean = false;

  /** Puts the front one away; false when none is open. */
  putAway(): boolean {
    if (this.renaming !== null) this.renaming = null;
    else if (this.archiving !== null) this.archiving = null;
    else if (this.editing !== null) this.editing = null;
    else if (this.importing !== null) this.importing = null;
    else if (this.folderHostId.length > 0) this.folderHostId = '';
    else if (this.cleaningBots) this.cleaningBots = false;
    else if (this.selecting) this.selecting = false;
    else return false;
    return true;
  }
}

@Component
export struct HomeSheetLayer {
  @ObjectLink store: AppStore;
  @ObjectLink sheets: HomeSheets;
  @Prop palette: ThemePalette;
  @Prop strings: KettuStrings;
  @Prop isDark: boolean = false;
  onOpenSession: (sessionId: string) => void = () => {};
  onOpenBot: (hostId: string, botId: string) => void = () => {};
  onRemoveProject: (hostId: string, project: Project) => void = () => {};

  @Builder
  private Folders() {
    HostFolderBrowser({
      store: this.store,
      hostId: this.sheets.folderHostId,
      hostName: this.store.hostById(this.sheets.folderHostId)?.name ?? '',
      windows: this.store.hostById(this.sheets.folderHostId)?.platform === 'win32',
      palette: this.palette,
      strings: this.strings,
      textStep: this.store.textSizeIndex,
      noteText: fillIn(homeWords(this.strings.language).projectStays,
        this.store.hostById(this.sheets.folderHostId)?.name ?? ''),
      onClose: (): void => { this.sheets.folderHostId = ''; },
      onAdded: (_hostId: string, _project: LiveProject): void => { this.sheets.folderHostId = ''; },
    });
  }

  @Builder
  private IdleBots() {
    IdleBotsCleanupSheet({
      store: this.store,
      idleBots: this.idle(),
      palette: this.palette,
      lang: this.strings.language,
      isDark: this.isDark,
      onDismiss: (): void => { this.sheets.cleaningBots = false; },
      onOpenBot: (hostId: string, botId: string): void => {
        this.sheets.cleaningBots = false;
        this.onOpenBot(hostId, botId);
      },
    });
  }

  private idle(): BotView[] {
    return idleBots(this.store);
  }

  build() {
    Stack() {
      Column().width(0).height(0).bindSheet(this.sheets.folderHostId.length > 0, this.Folders, {
        height: SheetSize.LARGE,
        dragBar: true,
        backgroundColor: this.palette.desk,
        onDisappear: (): void => { this.sheets.folderHostId = ''; },
      });
      Column().width(0).height(0).bindSheet(this.sheets.cleaningBots, this.IdleBots, {
        height: SheetSize.MEDIUM,
        dragBar: true,
        backgroundColor: this.palette.desk,
        onDisappear: (): void => { this.sheets.cleaningBots = false; },
      });
      if (this.sheets.editing !== null) {
        EditProjectSheet({
          store: this.store,
          hostId: this.sheets.editing.hostId,
          project: this.sheets.editing.project,
          palette: this.palette,
          strings: this.strings,
          isDark: this.isDark,
          onDismiss: (): void => { this.sheets.editing = null; },
          onRequestRemove: (): void => {
            const target = this.sheets.editing;
            this.sheets.editing = null;
            if (target !== null) this.onRemoveProject(target.hostId, target.project);
          },
        });
      }
      if (this.sheets.importing !== null) {
        ImportSessionsSheet({
          store: this.store,
          hostId: this.sheets.importing.hostId,
          projectPath: this.sheets.importing.project.path,
          projectName: this.sheets.importing.project.name,
          palette: this.palette,
          lang: this.strings.language,
          textSizeIndex: this.store.textSizeIndex,
          isDark: this.isDark,
          onDismiss: (): void => { this.sheets.importing = null; },
          onImported: (sessionId: string | null, count: number): void => {
            if (count === 1 && sessionId !== null) this.onOpenSession(sessionId);
          },
        });
      }
      if (this.sheets.renaming !== null) {
        RenameSessionModal({
          store: this.store,
          summary: this.sheets.renaming,
          palette: this.palette,
          lang: this.strings.language,
          textSizeIndex: this.store.textSizeIndex,
          onDismiss: (): void => { this.sheets.renaming = null; },
        });
      }
      if (this.sheets.archiving !== null) {
        ArchiveWithChildrenSheet({
          store: this.store,
          ask: this.sheets.archiving,
          palette: this.palette,
          strings: this.strings,
          isDark: this.isDark,
          onDismiss: (): void => { this.sheets.archiving = null; },
        });
      }
    }
    .width('100%')
    .height('100%')
    .hitTestBehavior(this.sheets.editing !== null || this.sheets.importing !== null ||
      this.sheets.renaming !== null || this.sheets.archiving !== null ? HitTestMode.Default : HitTestMode.Transparent);
  }
}
