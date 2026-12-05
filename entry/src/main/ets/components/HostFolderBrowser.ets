import type { AppStore } from '../state/AppStore';
import type { LiveProject } from '../state/LiveSessions';
import { HostCallError } from '../state/HostSessions';
import { folderQuery, parentFolder } from '../state/HostFolderPath';
import type { ThemePalette } from '../theme/Palette';
import type { KettuStrings } from '../theme/Strings';
import { scaledFont } from '../theme/Typography';
import { KettuIcon } from './KettuIcon';
import { TurnDots } from './TurnDots';
import { ProjectFolderMark } from './ComposerParts';

@Component
export struct HostFolderBrowser {
  @ObjectLink store: AppStore;
  @Prop hostId: string;
  @Prop hostName: string;
  @Prop windows: boolean;
  @Prop palette: ThemePalette;
  @Prop strings: KettuStrings;
  @Prop textStep: number;
  onClose: () => void = () => {};
  onAdded: (hostId: string, project: LiveProject) => void = () => {};
  @State private path: string = '~';
  @State private home: string = '';
  @State private children: string[] = [];
  @State private picked: string = '';
  @State private reading: boolean = true;
  @State private opening: boolean = false;
  @State private readable: boolean = false;
  @State private failure: string = '';
  @State private drivesSupported: boolean = true;
  private generation: number = 0;

  aboutToAppear(): void { void this.load('~'); }
  aboutToDisappear(): void { this.generation++; }

  private async load(path: string): Promise<void> {
    const token = ++this.generation;
    const previous = this.path;
    this.path = path;
    this.children = [];
    this.picked = '';
    this.failure = '';
    this.readable = false;
    this.reading = true;
    try {
      if (!path) {
        const roots = await this.store.listDrives(this.hostId);
        if (token === this.generation) this.children = roots;
      } else {
        const listing = await this.store.listFolder(this.hostId, folderQuery(path, this.windows));
        if (token !== this.generation) return;
        this.path = listing.folder;
        if (path === '~') this.home = listing.folder;
        this.readable = listing.readable;
        this.children = listing.children;
        if (!listing.readable) this.failure = this.strings.nsFolderFailed;
      }
    } catch (error) {
      if (token !== this.generation) return;
      const message = (error as Error).message;
      if (!path && error instanceof HostCallError && error.code === 'unknown_method') {
        this.drivesSupported = false;
        void this.load(previous || '~');
      } else {
        this.failure = message || this.strings.nsFolderFailed;
      }
    } finally {
      if (token === this.generation) this.reading = false;
    }
  }

  private parent(): string | undefined {
    const path = parentFolder(this.path, this.windows);
    return path === '' && !this.drivesSupported ? undefined : path;
  }

  private child(name: string): string {
    return this.path ? folderQuery(this.path, this.windows) + name : name;
  }

  private async openFolder(): Promise<void> {
    if (!this.readable || this.opening) return;
    const token = this.generation;
    const host = this.hostId;
    this.opening = true;
    this.failure = '';
    try {
      const project = await this.store.addProject(host, this.picked || this.path);
      if (token === this.generation) this.onAdded(host, project);
    } catch (error) {
      if (token === this.generation) this.failure = (error as Error).message;
    } finally {
      if (token === this.generation) this.opening = false;
    }
  }

  @Builder
  private FolderRow(name: string) {
    Row() {
      Row({ space: 12 }) {
        ProjectFolderMark({ markSize: 20 });
        Text(name).fontSize(scaledFont(16, this.textStep)).fontColor(this.palette.ink)
          .maxLines(2).textOverflow({ overflow: TextOverflow.Ellipsis }).layoutWeight(1);
        if (this.picked === this.child(name)) {
          KettuIcon({ icon: 'check', iconSize: 16, tint: this.palette.control });
        }
      }
      .layoutWeight(1).constraintSize({ minHeight: 48 })
      .onClick(() => {
        if (!this.path) void this.load(name);
        else this.picked = this.picked === this.child(name) ? '' : this.child(name);
      });
      Button({ type: ButtonType.Normal }) {
        KettuIcon({ icon: 'chevron-right', iconSize: 16, tint: this.palette.iconInk });
      }
      .width(44).height(44).backgroundColor(Color.Transparent)
      .accessibilityText(this.strings.nsFolderOpen + ' ' + name)
      .onClick(() => { void this.load(this.child(name)); });
    }
    .width('100%').padding({ left: 16 })
    .backgroundColor(this.picked === this.child(name) ? this.palette.selected : this.palette.card);
  }

  build() {
    Column({ space: 12 }) {
      Row({ space: 8 }) {
        Button({ type: ButtonType.Circle }) {
          KettuIcon({ icon: 'close', iconSize: 18, tint: this.palette.ink });
        }
        .width(44).height(44).backgroundColor(this.palette.card)
        .accessibilityText(this.strings.nsFolderClose).onClick(this.onClose);
        Column({ space: 2 }) {
          Text(!this.path ? this.strings.nsFolderDrives :
            this.path === this.home || this.path === '~' ? this.strings.nsFolderHome :
              this.path.split(this.windows ? '\\' : '/').pop() || this.path)
            .fontWeight(FontWeight.Medium).fontSize(scaledFont(17, this.textStep)).fontColor(this.palette.ink)
            .maxLines(1).textOverflow({ overflow: TextOverflow.Ellipsis });
          Text(this.path === this.home ? '~' : this.path)
            .fontSize(scaledFont(12, this.textStep)).fontColor(this.palette.ink3)
            .maxLines(1).textOverflow({ overflow: TextOverflow.Ellipsis });
        }.layoutWeight(1);
        Button({ type: ButtonType.Circle }) {
          KettuIcon({ icon: 'chevron-up', iconSize: 18, tint: this.palette.ink });
        }
        .width(44).height(44).backgroundColor(this.palette.card)
        .enabled(this.parent() !== undefined && !this.opening).accessibilityText(this.strings.nsFolderUp)
        .onClick(() => { const parent = this.parent(); if (parent !== undefined) void this.load(parent); });
      }.width('100%');
      Text(this.strings.nsFolderNote.replace('{host}', this.hostName))
        .fontSize(scaledFont(14, this.textStep)).fontColor(this.palette.ink2).width('100%');
      if (this.reading) {
        TurnDots({ phase: 'read', color: this.palette.ink3, dotGridSize: 20 });
      } else if (this.failure) {
        Text(this.failure).fontColor(this.palette.danger);
        if (!this.readable) {
          Button(this.strings.retry).onClick(() => { void this.load(this.path); });
        }
      }
      if (!this.reading && !this.failure) {
        Text(this.strings.nsFolderCount + '  ' + this.children.length)
          .fontSize(scaledFont(14, this.textStep)).fontColor(this.palette.ink3).width('100%');
      }
      List() {
        ForEach(this.children, (name: string) => {
          ListItem() { this.FolderRow(name); }
        }, (name: string): string => name);
      }.width('100%').layoutWeight(1).borderRadius(14).enabled(!this.opening);
      if (this.readable) {
        Text(this.strings.nsFolderTarget + '  ' + (this.picked || (this.home === this.path ? '~' : this.path)))
          .width('100%').maxLines(2).textOverflow({ overflow: TextOverflow.Ellipsis })
          .fontSize(scaledFont(14, this.textStep)).fontColor(this.palette.ink2);
      }
      Button(this.strings.nsFolderOpen, { type: ButtonType.Normal })
        .width('100%').height(46).borderRadius(14).backgroundColor(this.palette.primaryBg)
        .fontColor(this.palette.primaryInk).enabled(this.readable && !this.opening)
        .onClick(() => { void this.openFolder(); });
    }
    .width('100%').height('100%').padding(16).backgroundColor(this.palette.app);
  }
}
