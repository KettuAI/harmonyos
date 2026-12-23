// Search, opened with the keyboard up: the field and Cancel, what was opened and searched lately
// until something is typed, then Bots, sessions, projects, library items and settings together,
// each group under its title and the words marked. What was said is searched on each computer from
// 2 characters. A computer that is away is named at the end as not searched.

import type { ArtifactSummary, HostSummary } from '@kettu/kit';
import { glassOptions } from '../components/GlassParts';
import { HomeLook } from '../components/home/HomeLook';
import { KettuIcon } from '../components/KettuIcon';
import { PopEntry, PopMenu, popContextOptions } from '../components/PopMenu';
import { SearchReader, SearchResults, SearchSources, searchScopes } from '../components/search/SearchResults';
import type { Found, SearchScope } from '../components/search/SearchResults';
import { FoundRow, SearchTitle } from '../components/search/SearchRows';
import type { SettingEntry } from '../components/search/SearchSettings';
import { BOTTOM_INSET_KEY } from '../entryability/EntryAbility';
import type { AppStore } from '../state/AppStore';
import { ConversationLookup } from '../state/ConversationLookup';
import type { ConversationSearch, SearchHit, SearchRoutine } from '../state/LiveSessions';
import { conversationQueryReady } from '../state/SearchCatalog';
import { fillIn } from '../theme/HomeWords';
import { TypeSize } from '../theme/Metrics';
import type { ThemePalette } from '../theme/Palette';
import { searchWordsFor } from '../theme/SearchWords';
import type { SearchWords } from '../theme/SearchWords';
import type { KettuStrings } from '../theme/Strings';

PersistentStorage.persistProp('globalSearch.history', '[]');
PersistentStorage.persistProp('globalSearch.opened', '[]');

const FIELD_ID: string = 'global-search';
/** How many of a group All shows before its own chip has the rest. */
const SHOWN_IN_ALL: number = 5;
const KEPT_SEARCHES: number = 8;
const KEPT_OPENS: number = 12;

interface Opened {
  kind: string;
  hostId: string;
  id: string;
}

interface Notice {
  text: string;
  retry: boolean;
}

@Component
export struct GlobalSearchPage {
  @StorageProp(BOTTOM_INSET_KEY) bottomInset: number = 0;
  @ObjectLink @Watch('onStore') store: AppStore;
  @Prop @Watch('onLook') palette: ThemePalette;
  @Prop @Watch('onLook') strings: KettuStrings;
  @Prop @Watch('onLook') dark: boolean = false;
  onCancel: () => void = () => {};
  onSession: (id: string, entryId: string) => void = () => {};
  onBot: (hostId: string, botId: string, chatId: string) => void = () => {};
  onProject: (hostId: string, path: string) => void = () => {};
  onArtifact: (artifact: ArtifactSummary) => void = () => {};
  onRoutine: (hostId: string, routineId: string) => void = () => {};
  onSetting: (entry: SettingEntry) => void = () => {};

  @State private query: string = '';
  @State private scope: SearchScope = 'all';
  @State private results: SearchResults = new SearchResults();
  @State private lately: Found[] = [];
  /** Computers still being asked what was said. */
  @State private asking: number = 0;
  @State private failed: string[] = [];
  /** Computers too old to search what was said. */
  @State private older: string[] = [];
  @State private indexing: boolean = false;
  @State private look: HomeLook | null = null;
  @StorageLink('globalSearch.history') private history: string = '[]';
  @StorageLink('globalSearch.opened') private opened: string = '[]';
  private readonly lookup: ConversationLookup = new ConversationLookup();
  private sources: SearchSources = new SearchSources();
  private read: Object[] = [];
  private online: string = '';
  private generation: number = 0;
  private later: number = -1;
  private settled: number = -1;
  private active: boolean = false;

  aboutToAppear(): void {
    this.onLook();
    this.later = setTimeout((): void => this.refresh(), 0);
    // Once the page has come in: the computers' answers must not land while it is being drawn.
    this.settled = setTimeout((): void => {
      this.active = true;
      this.onStore();
      this.getUIContext().getFocusController().requestFocus(FIELD_ID);
    }, 300);
  }

  aboutToDisappear(): void {
    this.active = false;
    clearTimeout(this.later);
    clearTimeout(this.settled);
    this.generation++;
    this.lookup.cancel();
  }

  onLook(): void {
    this.look = new HomeLook(this.palette, this.dark, this.strings.language, this.store.textSizeIndex,
      this.store.reduceMotion);
  }

  private w(): SearchWords {
    return searchWordsFor(this.strings.language);
  }

  private text(): string {
    return this.query.trim();
  }

  private connected(): HostSummary[] {
    return this.store.hosts.filter((h: HostSummary): boolean => this.store.isHostConnected(h.id));
  }

  /** Any change of the store comes here; only the lists Search reads make it look again. */
  onStore(): void {
    if (!this.active) return;
    const now: Object[] = [this.store.hosts, this.store.sessions, this.store.botSessions, this.store.bots,
      this.store.artifacts, this.store.hostProjectsByHost];
    const online = this.connected().map((h: HostSummary): string => h.id).join('\n');
    const moved = online !== this.online || this.read.length === 0;
    if (!moved && now.every((value: Object, index: number): boolean => value === this.read[index])) return;
    this.read = now;
    // The store may be changing while the page is drawn.
    clearTimeout(this.later);
    this.later = setTimeout((): void => {
      this.refresh();
      if (!moved) return;
      this.online = online;
      this.loadLists();
      this.askComputers();
    }, 0);
  }

  private reader(): SearchReader {
    return new SearchReader(this.store, this.strings.language);
  }

  private refresh(): void {
    const reader = this.reader();
    this.results = reader.find(this.text(), this.sources);
    this.lately = this.recentItems(reader);
  }

  private loadLists(): void {
    const generation = ++this.generation;
    this.sources.routines = [];
    for (const host of this.connected()) {
      void this.store.refreshArtifacts(host.id);
      this.store.searchRoutines(host.id).then((rows: SearchRoutine[]): void => {
        if (generation !== this.generation) return;
        this.sources.routines = this.sources.routines.concat(rows);
        this.refresh();
      }).catch((): void => {});
    }
  }

  private askComputers(): void {
    const hosts = this.connected();
    const query = this.text();
    this.failed = [];
    this.older = [];
    this.indexing = false;
    this.sources.said = new Map<string, SearchHit>();
    this.asking = conversationQueryReady(query) ? hosts.length : 0;
    this.lookup.run(query, hosts.map((h: HostSummary): string => h.id),
      (id: string, words: string): Promise<ConversationSearch> => this.store.searchConversations(id, words),
      (id: string, found: ConversationSearch | null): void => {
        this.asking--;
        if (found === null) {
          this.failed = this.failed.concat(this.store.hostById(id)?.name ?? '');
          return;
        }
        for (const hit of found.hits) {
          if (!this.sources.said.has(hit.sessionId)) this.sources.said.set(hit.sessionId, hit);
        }
        if (found.indexing) this.indexing = true;
        if (found.unsupported === true) this.older = this.older.concat(this.store.hostById(id)?.name ?? '');
        this.refresh();
      });
  }

  private change(text: string): void {
    if (text === this.query) return;
    const before = this.text();
    this.query = text;
    if (this.text() === before) return;
    if (this.text().length === 0) this.scope = 'all';
    this.askComputers();
    this.refresh();
  }

  // What was opened and searched lately

  private searches(): string[] {
    try {
      const list = JSON.parse(this.history) as string[];
      return Array.isArray(list) ? list.filter((s: string): boolean => typeof s === 'string' && s.trim().length > 0)
        .slice(0, KEPT_SEARCHES) : [];
    } catch {
      return [];
    }
  }

  private remember(): void {
    const text = this.text();
    if (text.length === 0) return;
    this.history = JSON.stringify([text].concat(this.searches().filter((s: string): boolean => s !== text))
      .slice(0, KEPT_SEARCHES));
  }

  private forget(text: string): void {
    this.history = JSON.stringify(this.searches().filter((s: string): boolean => s !== text));
  }

  private opens(): Opened[] {
    try {
      const list = JSON.parse(this.opened) as Opened[];
      return Array.isArray(list) ? list.filter((o: Opened): boolean => typeof o?.id === 'string') : [];
    } catch {
      return [];
    }
  }

  private keep(row: Found): void {
    this.remember();
    if (row.kind !== 'session' && row.kind !== 'artifact' && row.kind !== 'routine') return;
    const item: Opened = { kind: row.kind, hostId: row.hostId, id: row.id };
    this.opened = JSON.stringify([item].concat(this.opens().filter((o: Opened): boolean =>
      o.kind !== item.kind || o.hostId !== item.hostId || o.id !== item.id)).slice(0, KEPT_OPENS));
  }

  /** What was opened from Search lately and is still there; the latest sessions before anything was. */
  private recentItems(reader: SearchReader): Found[] {
    const out: Found[] = [];
    for (const kept of this.opens()) {
      if (kept.kind === 'session') {
        const session = this.store.findSession(kept.id);
        if (session !== undefined && session.archivedAt === undefined) out.push(reader.session(session));
      } else if (kept.kind === 'artifact') {
        const artifact = this.store.artifacts.find((a: ArtifactSummary): boolean =>
          a.hostId === kept.hostId && a.id === kept.id && a.deletedAt === undefined);
        if (artifact !== undefined) out.push(reader.artifact(artifact));
      } else {
        const routine = this.sources.routines.find((r: SearchRoutine): boolean =>
          r.hostId === kept.hostId && r.id === kept.id);
        if (routine !== undefined) out.push(reader.routine(routine));
      }
    }
    return (out.length > 0 ? out : reader.latest(4)).slice(0, 6);
  }

  private open(row: Found): void {
    this.keep(row);
    this.getUIContext().getFocusController().clearFocus();
    if (row.kind === 'session') this.onSession(row.id, row.entryId);
    else if (row.kind === 'bot') this.onBot(row.hostId, row.id, row.chatId);
    else if (row.kind === 'project') this.onProject(row.hostId, row.path);
    else if (row.kind === 'artifact' && row.artifact !== undefined) this.onArtifact(row.artifact);
    else if (row.kind === 'routine') this.onRoutine(row.hostId, row.id);
    else if (row.setting !== undefined) this.onSetting(row.setting);
  }

  private pick(scope: SearchScope): void {
    this.getUIContext().animateTo({ duration: this.store.reduceMotion ? 0 : 200, curve: Curve.EaseOut }, (): void => {
      this.scope = scope;
    });
  }

  private label(scope: SearchScope): string {
    const w = this.w();
    switch (scope) {
      case 'sessions': return w.sessions;
      case 'bots': return w.bots;
      case 'projects': return w.projects;
      case 'library': return w.library;
      case 'settings': return w.settings;
      default: return w.all;
    }
  }

  private chips(): SearchScope[] {
    return searchScopes.filter((s: SearchScope): boolean =>
      s === 'all' || s === this.scope || this.results.count(s) > 0);
  }

  /** The groups shown now, in the page's own order. */
  private groups(): SearchScope[] {
    const order: SearchScope[] = ['bots', 'sessions', 'projects', 'library', 'settings'];
    return order.filter((s: SearchScope): boolean =>
      (this.scope === 'all' || this.scope === s) && this.results.count(s) > 0);
  }

  private rows(scope: SearchScope): Found[] {
    const all = this.results.of(scope);
    return this.scope === 'all' ? all.slice(0, SHOWN_IN_ALL) : all;
  }

  private notices(): Notice[] {
    const w = this.w();
    const out: Notice[] = this.store.hosts.filter((h: HostSummary): boolean => !this.store.isHostConnected(h.id))
      .map((h: HostSummary): Notice => {
        const notice: Notice = { text: fillIn(w.offline, h.name), retry: false };
        return notice;
      });
    for (const name of this.older) out.push({ text: fillIn(w.older, name), retry: false });
    if (this.failed.length > 0) out.push({ text: fillIn(w.failed, this.failed.join(', ')), retry: true });
    if (this.indexing) out.push({ text: w.indexing, retry: false });
    return out;
  }

  // The page

  @Builder
  private Bar() {
    Row({ space: 8 }) {
      Row({ space: 7 }) {
        KettuIcon({ icon: 'search', iconSize: 17, tint: this.palette.ink3 });
        TextInput({ text: this.query, placeholder: this.w().search })
          .id(FIELD_ID)
          .layoutWeight(1)
          .height(38)
          .padding(0)
          .maxLength(200)
          .fontSize(this.look!.font(TypeSize.row))
          .fontColor(this.palette.ink)
          .placeholderColor(this.palette.faint)
          .placeholderFont({ size: this.look!.font(TypeSize.row) })
          .caretColor(this.palette.control)
          .backgroundColor(Color.Transparent)
          .borderRadius(0)
          .enterKeyType(EnterKeyType.Search)
          .enableKeyboardOnFocus(true)
          .onChange((text: string): void => this.change(text))
          .onSubmit((): void => this.remember());
        if (this.query.length > 0) {
          Row() {
            KettuIcon({ icon: 'x-circle', iconSize: 16, tint: this.palette.faint });
          }
          .width(36)
          .height(38)
          .margin({ right: -11 })
          .justifyContent(FlexAlign.Center)
          .accessibilityText(this.w().clearText)
          .accessibilityRole(AccessibilityRoleType.BUTTON)
          .onClick((): void => this.change(''));
        }
      }
      .layoutWeight(1)
      .height(38)
      .padding({ left: 11, right: 11 })
      .borderRadius(12)
      .backgroundColor(this.palette.subtle);
      Text(this.w().cancel)
        .fontSize(this.look!.font(TypeSize.row))
        .fontWeight(FontWeight.Medium)
        .fontColor(this.palette.ink)
        .maxLines(1)
        .padding({ left: 15, right: 15 })
        .height(42)
        .borderRadius(21)
        .clip(true)
        .backgroundBlurStyle(BlurStyle.COMPONENT_REGULAR, glassOptions(this.palette, this.dark))
        .border({ width: 0.5, color: this.dark ? '#30FFFFFF' : this.palette.line })
        .accessibilityRole(AccessibilityRoleType.BUTTON)
        .onClick((): void => this.onCancel());
    }
    .width('100%')
    .height(52)
    .padding({ left: 16, right: 16 });
  }

  @Builder
  private Chips() {
    Scroll() {
      Row({ space: 8 }) {
        ForEach(this.chips(), (scope: SearchScope) => {
          Row() {
            Text(scope === 'all' ? this.label(scope) : `${this.label(scope)} ${this.results.count(scope)}`)
              .fontSize(this.look!.font(14))
              .fontWeight(FontWeight.Medium)
              .fontColor(this.scope === scope ? this.palette.onFill : this.palette.ink2)
              .backgroundColor(this.scope === scope ? this.palette.inkFill : this.palette.subtle)
              .padding({ left: 12, right: 12, top: 6, bottom: 6 })
              .constraintSize({ minHeight: 32 })
              .borderRadius(18);
          }
          .constraintSize({ minHeight: 44 })
          .accessibilitySelected(this.scope === scope)
          .onClick((): void => this.pick(scope));
        }, (scope: SearchScope): string => `${scope}:${this.scope === scope}:${this.results.count(scope)}:${this.look!.id}`);
      }
      .padding({ left: 16, right: 16 });
    }
    .width('100%')
    .align(Alignment.Start)
    .scrollable(ScrollDirection.Horizontal)
    .scrollBar(BarState.Off);
  }

  private rowKey(row: Found): string {
    return [row.key(), this.query, this.look!.id, row.bot === undefined ? '' :
      this.store.botAvatars[`${row.hostId}/${row.id}`] ?? ''].join('\n');
  }

  @Builder
  private Row(row: Found) {
    FoundRow({
      row,
      query: this.text(),
      look: this.look!,
      words: this.w(),
      image: row.bot === undefined ? '' : this.store.botAvatars[`${row.hostId}/${row.id}`] ?? '',
      projectIcon: row.kind === 'project' ? this.store.projectIconFor(row.hostId, row.path) : undefined,
      repo: row.kind === 'project' && this.store.projectIsRepo(row.hostId, row.path),
      onOpen: (): void => this.open(row),
    });
  }

  @Builder
  private PastMenu(text: string) {
    PopMenu({
      entries: (): PopEntry[] => {
        const remove = PopEntry.row(this.w().remove, 'trash', (): void => this.forget(text));
        remove.danger = true;
        return [remove];
      },
      palette: this.palette, isDark: this.dark, textSizeIndex: this.store.textSizeIndex,
    });
  }

  @Builder
  private Start() {
    if (this.lately.length > 0) {
      SearchTitle({ label: this.w().recent, look: this.look!, first: true });
      ForEach(this.lately, (row: Found) => { this.Row(row); }, (row: Found): string => this.rowKey(row));
    }
    if (this.searches().length > 0) {
      SearchTitle({
        label: this.w().recentSearches, action: this.w().clear, look: this.look!, first: this.lately.length === 0,
        onAction: (): void => { this.history = '[]'; },
      });
      ForEach(this.searches(), (text: string) => {
        Row({ space: 12 }) {
          Row() {
            KettuIcon({ icon: 'clock', iconSize: 18, tint: this.palette.ink3 });
          }
          .width(30)
          .justifyContent(FlexAlign.Center);
          Text(text)
            .fontSize(this.look!.font(TypeSize.row))
            .fontColor(this.palette.ink)
            .maxLines(1)
            .textOverflow({ overflow: TextOverflow.Ellipsis })
            .wordBreak(WordBreak.BREAK_ALL)
            .layoutWeight(1);
        }
        .width('100%')
        .constraintSize({ minHeight: 44 })
        .padding({ left: 20, right: 20 })
        .accessibilityRole(AccessibilityRoleType.BUTTON)
        .onClick((): void => {
          this.change(text);
          this.remember();
        })
        .bindContextMenu(this.PastMenu(text), ResponseType.LongPress, popContextOptions(this.palette, this.dark));
      }, (text: string): string => `${text}\n${this.look!.id}`);
    }
  }

  @Builder
  private FoundGroups() {
    if (this.results.count(this.scope) === 0) {
      if (this.asking > 0) {
        LoadingProgress().width(28).height(28).color(this.palette.ink3).margin({ top: 60 });
      } else {
        Column({ space: 14 }) {
          KettuIcon({ icon: 'search', iconSize: 40, tint: this.palette.faint });
          Text(fillIn(this.w().none, this.text()))
            .fontSize(this.look!.font(20))
            .fontWeight(FontWeight.Bold)
            .fontColor(this.palette.ink)
            .textAlign(TextAlign.Center);
        }
        .width('100%')
        .padding({ top: 64, left: 32, right: 32, bottom: 24 });
      }
    }
    ForEach(this.groups(), (scope: SearchScope, index: number) => {
      SearchTitle({
        label: this.label(scope),
        action: this.rows(scope).length < this.results.count(scope)
          ? fillIn(this.w().allCount, this.results.count(scope)) : '',
        look: this.look!,
        first: index === 0,
        onAction: (): void => this.pick(scope),
      });
      ForEach(this.rows(scope), (row: Found) => { this.Row(row); }, (row: Found): string => this.rowKey(row));
    }, (scope: SearchScope, index: number): string =>
      `${scope}:${index}:${this.scope}:${this.query}:${this.results.count(scope)}:${this.look!.id}:` +
        this.rows(scope).map((r: Found): string => r.key()).join('\n'));
    ForEach(this.notices(), (notice: Notice) => {
      Text(notice.text)
        .width('100%')
        .fontSize(this.look!.font(TypeSize.facts))
        .fontColor(this.palette.ink3)
        .padding({ left: 20, right: 20, top: 14, bottom: notice.retry ? 14 : 0 })
        .onClick((): void => {
          if (notice.retry) this.askComputers();
        });
    }, (notice: Notice): string => `${notice.text}\n${this.look!.id}`);
  }

  build() {
    Column() {
      this.Bar();
      if (this.text().length > 0) {
        this.Chips();
      }
      Scroll() {
        Column() {
          if (this.text().length === 0) {
            this.Start();
          } else {
            this.FoundGroups();
          }
        }
        .width('100%')
        .padding({ bottom: 30 + this.bottomInset });
      }
      .layoutWeight(1)
      .width('100%')
      .align(Alignment.Top)
      .scrollBar(BarState.Auto)
      .edgeEffect(EdgeEffect.Spring)
      .onScrollStart((): void => this.getUIContext().getFocusController().clearFocus());
    }
    .width('100%')
    .height('100%')
    .backgroundColor(this.palette.app);
  }
}
