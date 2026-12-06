import type { ArtifactSummary, HostSummary } from '@kettu/kit';
import type { AppStore } from '../state/AppStore';
import type { ThemePalette } from '../theme/Palette';
import type { KettuStrings } from '../theme/Strings';
import { scaledFont } from '../theme/Typography';
import { ArtifactPreview } from '../components/ArtifactPreview';
import { ArtifactViewerPage } from './ArtifactViewerPage';
import { RecentlyDeletedArtifactsPage } from './RecentlyDeletedArtifactsPage';
import { KettuIcon } from '../components/KettuIcon';
import { ProjectIconMark } from '../components/ProjectIconMark';
import { TurnDots } from '../components/TurnDots';
import { agentMarkMedia } from '../components/AgentMark';

const KINDS: string[] = ['all', 'document', 'slides', 'page', 'canvas'];
const ZH: string[] = ['全部', '文档', '幻灯片', '页面', '画布'];
const EN: string[] = ['All', 'Docs', 'Slides', 'Pages', 'Canvases'];
PersistentStorage.persistProp('artifacts.sort', 'recent');
PersistentStorage.persistProp('artifacts.grouped', false);
PersistentStorage.persistProp('artifacts.opened', '{}');

interface Group {
  key: string;
  items: ArtifactSummary[];
}

@Component
export struct ArtifactsTabView {
  @ObjectLink store: AppStore;
  @Prop palette: ThemePalette;
  @Prop strings: KettuStrings;
  @Prop dark: boolean = false;
  @Prop bottomSpace: number = 96;
  onDockScroll: (delta: number, atTop: boolean) => void = () => {};
  private scroller: Scroller = new Scroller();
  @State private kind: string = 'all';
  @State private agents: string[] = [];
  @State private projects: string[] = [];
  @StorageLink('artifacts.sort') sortOrder: string = 'recent';
  @StorageLink('artifacts.grouped') grouped: boolean = false;
  @StorageLink('artifacts.opened') openTimes: string = '{}';
  @State private opened: Record<string, number> = {};
  @State private deleted: boolean = false;
  @State private recentlyDeletedOpen: boolean = false;
  @State private titleQuery: string = '';
  @State private viewing: boolean = false;
  @State private selected: ArtifactSummary | undefined = undefined;
  @State private renaming: boolean = false;
  @State private newTitle: string = '';

  aboutToAppear(): void {
    try { this.opened = JSON.parse(this.openTimes) as Record<string, number>; } catch { this.opened = {}; }
  }

  private word(zh: string, en: string): string { return this.strings.language === 'zh-CN' ? zh : en; }
  private label(kind: string): string { return (this.strings.language === 'zh-CN' ? ZH : EN)[KINDS.indexOf(kind)]; }
  private artifactKey(a: ArtifactSummary): string { return a.hostId + '/' + a.id; }
  private project(a: ArtifactSummary): string { return a.hostId + '\n' + a.project; }
  private projectName(a: ArtifactSummary): string { return a.project.split(/[/\\]/).pop() || this.strings.homeNoProject; }
  private agent(a: ArtifactSummary): string { return this.store.findSession(a.hostId + '/' + a.sessionId)?.agentId ?? ''; }
  private online(a: ArtifactSummary): boolean {
    return this.store.hosts.some(h => h.id === a.hostId && h.connection !== 'offline');
  }
  private inScope(hostId: string): boolean { return this.store.selectedHostId === null || this.store.selectedHostId === hostId; }
  private scope(): ArtifactSummary[] {
    return (this.deleted ? this.store.deletedArtifacts : this.store.artifacts).filter(a => this.inScope(a.hostId));
  }
  private recent(a: ArtifactSummary): number { return Math.max(a.updatedAt, this.opened[this.artifactKey(a)] ?? 0); }
  private groupedItems(): Group[] {
    const q = this.titleQuery.trim().toLowerCase();
    const items = this.scope().filter((a: ArtifactSummary): boolean => (this.kind === 'all' || this.kind === a.kind) &&
      (q.length === 0 || a.title.toLowerCase().includes(q)) &&
      (!this.agents.length || this.agents.includes(this.agent(a))) &&
      (!this.projects.length || this.projects.includes(this.project(a))));
    items.sort((a, b) => this.sortOrder === 'name' ? a.title.localeCompare(b.title) :
      this.sortOrder === 'updated' ? b.updatedAt - a.updatedAt : this.recent(b) - this.recent(a));
    const groups: Group[] = [];
    for (const a of items) {
      const key = this.grouped ? this.project(a) : '';
      const last = groups.find(g => g.key === key);
      if (last) last.items.push(a);
      else groups.push({ key, items: [a] });
    }
    return groups;
  }
  private sharedIcon(a: ArtifactSummary): string {
    if (!this.store.isHostCloudEnabled(a.hostId)) return '';
    const mark = this.online(a) ? this.store.publishedArtifacts.get(a.hostId)?.find(m => m.id === a.id) : undefined;
    return mark ? mark.access === 'code' ? 'lock' : 'globe' : '';
  }
  private time(a: ArtifactSummary): string {
    const date = new Date(this.sortOrder === 'updated' ? a.updatedAt : this.recent(a));
    const now = new Date();
    if (now.getTime() - date.getTime() < 60000) return this.word('刚刚', 'now');
    if (now.toDateString() === date.toDateString()) return date.getHours().toString().padStart(2, '0') + ':' + date.getMinutes().toString().padStart(2, '0');
    now.setDate(now.getDate() - 1);
    if (now.toDateString() === date.toDateString()) return this.word('昨天', 'yesterday');
    return Date.now() - date.getTime() < 6 * 86400000 ? date.toLocaleDateString(this.strings.language, { weekday: 'short' }) :
      date.toLocaleDateString(this.strings.language, { month: 'short', day: 'numeric' });
  }
  private filterMenu(): MenuElement[] {
    const items: MenuElement[] = [{ value: this.word('清除筛选', 'Clear filters'), action: () => {
      this.agents = []; this.projects = []; this.kind = 'all';
    } }];
    const scope = this.scope();
    Array.from(new Set(scope.map(a => this.agent(a)))).filter(id => !!id).forEach((id: string) => {
      items.push({ value: (this.agents.includes(id) ? '✓ ' : '') + id, action: () => {
        this.agents = this.agents.includes(id) ? this.agents.filter(v => v !== id) : this.agents.concat(id);
      } });
    });
    const seen = new Set<string>();
    for (const a of scope) {
      const key = this.project(a);
      if (seen.has(key)) continue;
      seen.add(key);
      items.push({ value: (this.projects.includes(key) ? '✓ ' : '') + this.projectName(a) + ' · ' + a.hostName, action: () => {
        this.projects = this.projects.includes(key) ? this.projects.filter(v => v !== key) : this.projects.concat(key);
      } });
    }
    return items;
  }
  private sortMenu(): MenuElement[] {
    const labels = [this.word('最近打开', 'Recently opened'), this.word('最近更新', 'Last updated'), this.word('名称', 'Name')];
    const items = ['recent', 'updated', 'name'].map((order: string, i: number): MenuElement => ({
      value: (order === this.sortOrder ? '✓ ' : '') + labels[i], action: () => { this.sortOrder = order; }
    }));
    items.push({ value: (this.grouped ? '✓ ' : '') + this.word('按项目分组', 'Group by project'), action: () => { this.grouped = !this.grouped; } });
    return items;
  }
  private open(a: ArtifactSummary): void {
    this.selected = a;
    const times: Record<string, number> = {};
    for (const id of Object.keys(this.opened)) times[id] = this.opened[id];
    times[this.artifactKey(a)] = Date.now();
    this.opened = times;
    this.openTimes = JSON.stringify(times);
    this.viewing = true;
  }
  private async change(a: ArtifactSummary, method: 'rename' | 'delete' | 'undelete', title?: string): Promise<void> {
    try { await this.store.changeArtifact(a, method, title); }
    catch { this.getUIContext().getPromptAction().showToast({ message: this.word('电脑未能完成操作', 'The computer could not complete the change') }); }
  }

  @Builder
  private Actions(a: ArtifactSummary) {
    Menu() {
      if (this.deleted) {
        MenuItem({ content: this.word('恢复', 'Restore') }).onClick(() => { void this.change(a, 'undelete'); });
      } else {
        MenuItem({ content: this.word('重命名', 'Rename') }).onClick(() => {
          this.selected = a; this.newTitle = a.title; this.renaming = true;
        });
        MenuItem({ content: this.word('移至最近删除', 'Move to recently deleted') }).onClick(() => { void this.change(a, 'delete'); });
      }
    }
  }

  @Builder
  private Card(a: ArtifactSummary) {
    Column() {
      Text(a.title).fontSize(scaledFont(14.5, this.store.textSizeIndex)).fontWeight(FontWeight.Medium)
        .fontColor(this.palette.ink).maxLines(1).textOverflow({ overflow: TextOverflow.Ellipsis });
      Row({ space: 4 }) {
        if (agentMarkMedia(this.agent(a), this.dark)) {
          Image(agentMarkMedia(this.agent(a), this.dark) as Resource).width(13).height(13).objectFit(ImageFit.Contain);
        }
        Text(this.label(a.kind) + ' · v' + a.version + ' · ' + this.time(a) +
          (this.store.selectedHostId === null && this.store.hosts.length > 1 ? ' · ' + a.hostName : ''))
          .fontSize(scaledFont(12, this.store.textSizeIndex)).fontColor(this.palette.ink3)
          .maxLines(1).textOverflow({ overflow: TextOverflow.Ellipsis }).layoutWeight(1);
        if (this.sharedIcon(a)) {
          KettuIcon({ icon: this.sharedIcon(a), iconSize: 13, tint: this.palette.ink3 });
        }
      }.width('100%').margin({ top: 2, bottom: 9 });
      Stack({ alignContent: Alignment.TopStart }) {
        ArtifactPreview({ store: this.store, art: a, palette: this.palette, dark: this.dark,
          offline: !this.online(a), zh: this.strings.language === 'zh-CN' }).hitTestBehavior(HitTestMode.None);
        if (a.writing && !this.deleted) {
          Text(this.word('写入中', 'Writing')).fontSize(11).fontColor(this.palette.ink).backgroundColor(this.palette.card)
            .padding(4).borderRadius(8).margin(6);
        }
      }
    }.width('100%').alignItems(HorizontalAlign.Start).padding(11)
    .backgroundColor(this.palette.card).borderRadius(16).border({ width: 0.6, color: this.palette.line })
    .opacity(this.online(a) ? 1 : 0.55).enabled(this.online(a))
    .accessibilityGroup(true).accessibilityText(a.title + ', ' + this.label(a.kind) + ', v' + a.version)
    .onClick(() => this.open(a)).bindContextMenu((): void => { this.Actions(a); }, ResponseType.LongPress);
  }

  @Builder
  private Tools() {
    Row({ space: 7 }) {
      List({ space: 5 }) {
        ForEach(KINDS, (kind: string) => {
          ListItem() {
            Text(this.label(kind)).fontSize(scaledFont(14, this.store.textSizeIndex)).fontWeight(FontWeight.Medium)
              .fontColor(this.kind === kind ? this.palette.onFill : this.palette.ink2)
              .height(32).padding({ left: 7, right: 7 }).borderRadius(20)
              .backgroundColor(this.kind === kind ? this.palette.inkFill : this.palette.subtle)
              .onClick(() => { this.kind = kind; });
          }
        })
      }.listDirection(Axis.Horizontal).scrollBar(BarState.Off).layoutWeight(1).height(34);
      Stack() {
        KettuIcon({ icon: 'filter', iconSize: 16, tint: this.agents.length || this.projects.length ? this.palette.control : this.palette.ink2 });
      }.width(32).height(32).borderRadius(16).backgroundColor(this.palette.subtle)
      .accessibilityText(this.word('筛选', 'Filter')).bindMenu(this.filterMenu());
      Text('↑↓').fontSize(16).fontColor(this.palette.ink2).width(32).height(32).textAlign(TextAlign.Center)
        .borderRadius(16).backgroundColor(this.palette.subtle).accessibilityText(this.word('排序和布局', 'Sort and layout'))
        .bindMenu(this.sortMenu());
    }.width('100%').padding({ left: 4 }).margin({ bottom: 14 });
  }

  @Builder
  private Detail() {
    if (this.selected !== undefined) {
      ArtifactViewerPage({
        store: this.store,
        art: this.selected,
        inTrash: this.deleted,
        palette: this.palette,
        language: this.strings.language,
        isDark: this.dark,
        onClose: (): void => { this.viewing = false; },
      });
    }
  }

  @Builder
  private RecentlyDeletedSheet() {
    RecentlyDeletedArtifactsPage({
      store: this.store,
      palette: this.palette,
      language: this.strings.language,
      isDark: this.dark,
      onBack: (): void => { this.recentlyDeletedOpen = false; },
    });
  }

  @Builder
  private Rename() {
    Column({ space: 16 }) {
      Text(this.word('重命名产物', 'Rename artifact')).fontSize(18).fontColor(this.palette.ink);
      Text(this.word('取消', 'Cancel')).fontColor(this.palette.control).onClick(() => { this.renaming = false; });
      TextInput({ text: this.newTitle }).onChange(value => { this.newTitle = value; });
      Button(this.word('保存', 'Save')).enabled(this.newTitle.trim().length > 0).onClick(() => {
        if (this.selected) void this.change(this.selected, 'rename', this.newTitle.trim());
        this.renaming = false;
      });
    }.padding(20).width('100%');
  }

  build() {
    Scroll(this.scroller) {
      Column() {
        Text(this.deleted ? this.word('最近删除', 'Recently deleted') : this.heading())
          .fontSize(scaledFont(26, this.store.textSizeIndex)).fontWeight(FontWeight.Bold).fontColor(this.palette.ink)
          .margin({ left: 4, top: 12, bottom: 16 });
        this.Tools();
        TextInput({ text: this.titleQuery, placeholder: this.word('按标题筛选', 'Filter by title') })
          .fontSize(13.5).fontColor(this.palette.ink).backgroundColor(this.palette.subtle)
          .borderRadius(12).padding({ left: 12, right: 12, top: 8, bottom: 8 })
          .margin({ bottom: 12 })
          .onChange((val: string): void => { this.titleQuery = val; });
        ForEach(this.groupedItems(), (group: Group) => {
          if (this.grouped) {
            Row({ space: 6 }) {
              ProjectIconMark({
                icon: this.store.projectIconFor(group.items[0].hostId, group.items[0].project),
                markSize: 15,
                fallbackKind: group.items[0].project.length > 0 ? 'folder' : 'dashed',
                repo: this.store.projectIsRepo(group.items[0].hostId, group.items[0].project),
                defaultIconTint: this.palette.ink2,
                palette: this.palette,
              });
              Text(this.projectName(group.items[0]) + ' · ' + group.items[0].hostName)
                .fontSize(15).fontWeight(FontWeight.Medium).fontColor(this.palette.ink2);
            }
            .alignItems(VerticalAlign.Center)
            .margin({ top: 8, bottom: 8 });
          }
          GridRow({ columns: 2, gutter: { x: 10, y: 10 } }) {
            ForEach(group.items, (a: ArtifactSummary) => {
              GridCol() { this.Card(a); }
            }, (a: ArtifactSummary): string => JSON.stringify([this.artifactKey(a), a.version, a.title, a.writing, this.online(a), this.dark]));
          }.width('100%');
        }, (group: Group) => group.key + JSON.stringify(group.items.map(a => [this.artifactKey(a), a.title, a.version, a.writing, this.online(a), this.dark, this.agent(a), this.time(a), this.sharedIcon(a)])));
        if (!this.groupedItems().length) {
          if (this.store.artifactLoading.some(id => this.inScope(id)) && !this.scope().length) {
            Column() {
              TurnDots({ phase: 'read', color: this.palette.ink3, dotGridSize: 20, reduceMotion: this.store.reduceMotion });
            }.alignSelf(ItemAlign.Center).margin(36);
          } else {
            Text(this.store.hosts.length === 0 ? this.strings.noOnlineHost : this.scope().length ?
              this.word('没有匹配的产物', 'No matching artifacts') : this.word('暂无产物', 'No artifacts yet'))
              .fontColor(this.palette.ink3).alignSelf(ItemAlign.Center).margin(36);
          }
        }
        ForEach(this.store.hosts.filter(h => this.inScope(h.id) && this.store.artifactFailures.includes(h.id)), (h: HostSummary) => {
          Text(h.name + ' · ' + this.word('读取失败，重试', 'Could not load · Retry')).fontColor(this.palette.control)
            .padding(10).onClick(() => { void this.store.refreshArtifacts(h.id); });
        })
        if (this.deleted || this.store.hosts.some(h => this.inScope(h.id) && h.connection !== 'offline')) {
          Text(this.deleted ? this.strings.back : this.word('最近删除', 'Recently deleted') + '  ·  ' +
            this.store.deletedArtifacts.filter(a => this.inScope(a.hostId)).length + '  ›')
            .fontSize(15).fontColor(this.palette.ink2).padding(12).margin({ top: 12 }).onClick(() => {
              this.recentlyDeletedOpen = true;
            });
        }
      }.alignItems(HorizontalAlign.Start).width('100%').padding({ left: 16, right: 16, bottom: this.bottomSpace });
    }.width('100%').height('100%').align(Alignment.Top).backgroundColor(this.palette.app)
    .onDidScroll((_x: number, y: number) => this.onDockScroll(y, this.scroller.currentOffset().yOffset <= 1))
    .bindSheet($$this.viewing, this.Detail, { height: SheetSize.LARGE, showClose: false })
    .bindSheet($$this.recentlyDeletedOpen, this.RecentlyDeletedSheet, { height: SheetSize.LARGE, showClose: false })
    .bindContentCover($$this.renaming, this.Rename, { onDisappear: () => { this.renaming = false; } });
  }

  private heading(): string {
    const total = this.scope().filter(a => this.kind === 'all' || this.kind === a.kind).length;
    if (!total && this.store.artifactLoading.some(id => this.inScope(id))) return this.strings.tabArtifacts;
    return total + this.word(' 个产物', total === 1 ? ' artifact' : ' artifacts');
  }
}
