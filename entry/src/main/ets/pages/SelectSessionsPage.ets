// Home's sessions with a circle before each, to pin, mark, archive or delete many at once.

import { buildHomeBoard, buildHomeGroups, homeNodeEnd, homeNodeTitle, orderProjectRows } from '@kettu/kit';
import type { HomeBoardGroup, HomeNode, HomeProjectRowModel, HomeRow, HostSummary, SessionSummary } from '@kettu/kit';
import { GlassButton, glassEdge, glassOptions, glassShadow } from '../components/GlassParts';
import { homeHosts } from '../components/home/HomeData';
import { HomeDeeds, HomeLinks } from '../components/home/HomeLinks';
import { endKey, endText, HomeLook } from '../components/home/HomeLook';
import { HomeNodeLabel, HomeProjectMark, HomeRowGround } from '../components/home/HomeRows';
import { HomeSheets } from '../components/home/HomeSheets';
import { HostIcon } from '../components/HostIcon';
import { KettuIcon } from '../components/KettuIcon';
import type { AppStore } from '../state/AppStore';
import { fillIn } from '../theme/HomeWords';
import { BarSize, HomeSize, TypeSize } from '../theme/Metrics';
import type { ThemePalette } from '../theme/Palette';
import type { KettuStrings } from '../theme/Strings';
import { BackStep } from '../components/BackStep';

/** What the round actions at the bottom take. */
const ACT_SIZE: number = 48;

type LineKind = 'host' | 'project' | 'session';

class SelectLine {
  readonly kind: LineKind;
  readonly id: string;
  readonly host: HostSummary;
  readonly project: HomeProjectRowModel | undefined;
  /** The sessions a tap takes in: a project's, or the one. */
  readonly nodes: HomeNode[];

  constructor(kind: LineKind, id: string, host: HostSummary, project: HomeProjectRowModel | undefined,
    nodes: HomeNode[]) {
    this.kind = kind;
    this.id = id;
    this.host = host;
    this.project = project;
    this.nodes = nodes;
  }
}

/** One of the actions at the page's bottom, on its own round of glass. */
@Component
struct SelectAct {
  @Prop icon: string = '';
  @Prop label: string = '';
  @Prop on: boolean = false;
  @Prop danger: boolean = false;
  @Prop palette: ThemePalette;
  @Prop isDark: boolean = false;
  act: () => void = () => {};

  build() {
    GlassButton({
      icon: this.icon, label: this.label, buttonSize: ACT_SIZE, iconSize: 21,
      tint: !this.on ? this.palette.faint : this.danger ? this.palette.danger : this.palette.ink,
      usable: this.on, palette: this.palette, isDark: this.isDark, onTap: (): void => this.act(),
    });
  }
}

@Component
export struct SelectSessionsPage {
  @ObjectLink store: AppStore;
  @Prop palette: ThemePalette;
  @Prop strings: KettuStrings;
  @Prop isDark: boolean = false;
  @Prop bottomInset: number = 0;
  onClose: () => void = () => {};
  @State private chosen: string[] = [];

  private look(): HomeLook {
    return new HomeLook(this.palette, this.isDark, this.strings.language, this.store.textSizeIndex,
      this.store.reduceMotion);
  }

  private deeds(): HomeDeeds {
    return new HomeDeeds(this.store, this.getUIContext(), this.look(), new HomeLinks(), new HomeSheets());
  }

  /** Every project's own sessions, on the computers that can take a change now. */
  private lines(): SelectLine[] {
    const hosts = homeHosts(this.store).filter((h: HostSummary): boolean => this.store.isHostConnected(h.id));
    const groups = buildHomeGroups(this.store.sessions.concat(this.store.subSessions), [], this.store.taskSessions,
      null);
    const board = buildHomeBoard({
      hosts, several: true, nodes: groups.needsYou.concat(groups.running).concat(groups.recent),
      projectsByHost: this.store.hostProjectsByHost, noProjectByHost: this.store.noProjectByHost,
      bots: [], requests: [], botSessions: [], botOrder: '', layout: 'computer', sort: this.store.homeProjectSort,
      showEmpty: false, flatOrder: [], only: 'all', pinnedInPlace: true,
    });
    const out: SelectLine[] = [];
    const filled = board.groups.map((g: HomeBoardGroup): SelectLine[] => this.groupLines(g))
      .filter((lines: SelectLine[]): boolean => lines.length > 0);
    for (let i = 0; i < filled.length; i++) {
      const host = filled[i][0].host;
      if (filled.length > 1) out.push(new SelectLine('host', `host:${host.id}`, host, undefined, []));
      for (let j = 0; j < filled[i].length; j++) out.push(filled[i][j]);
    }
    return out;
  }

  private groupLines(group: HomeBoardGroup): SelectLine[] {
    const named = group.projects.filter((p: HomeProjectRowModel): boolean => p.project !== undefined)
      .concat(group.projects.filter((p: HomeProjectRowModel): boolean => p.project === undefined));
    const out: SelectLine[] = [];
    for (let i = 0; i < named.length; i++) {
      const item = named[i];
      let nodes: HomeNode[] = [];
      orderProjectRows(item, this.store.noProjectByHost[item.hostId]).forEach((row: HomeRow): void => {
        nodes = nodes.concat(row.nodes);
      });
      nodes = nodes.filter((n: HomeNode): boolean => n.session !== undefined && n.session.origin !== 'bot_work');
      if (nodes.length === 0) continue;
      out.push(new SelectLine('project', `project:${item.id}`, group.host, item, nodes));
      for (let j = 0; j < nodes.length; j++) {
        out.push(new SelectLine('session', `session:${nodes[j].id}`, group.host, item, [nodes[j]]));
      }
    }
    return out;
  }

  private all(): HomeNode[] {
    return this.lines().filter((l: SelectLine): boolean => l.kind === 'session')
      .map((l: SelectLine): HomeNode => l.nodes[0]);
  }

  private picked(): SessionSummary[] {
    const out: SessionSummary[] = [];
    const all = this.all();
    for (let i = 0; i < all.length; i++) {
      const session = all[i].session;
      if (session !== undefined && this.chosen.includes(all[i].id)) out.push(session);
    }
    return out;
  }

  private whole(nodes: HomeNode[]): boolean {
    return nodes.length > 0 && nodes.every((n: HomeNode): boolean => this.chosen.includes(n.id));
  }

  private toggle(nodes: HomeNode[]): void {
    const ids = nodes.map((n: HomeNode): string => n.id);
    const rest = this.chosen.filter((id: string): boolean => !ids.includes(id));
    this.chosen = this.whole(nodes) ? rest : rest.concat(ids);
  }

  private lineKey(line: SelectLine): string {
    const look = this.look();
    const parts: string[] = [line.id, look.id, line.host.name, line.project?.project?.name ?? ''];
    parts.push(line.nodes.map((n: HomeNode): string => n.id).join(','));
    if (line.kind === 'session') {
      parts.push(homeNodeTitle(line.nodes[0]), endKey(homeNodeEnd(line.nodes[0]), Date.now(), look));
    }
    return parts.join('\u0001');
  }

  private done(act: (s: SessionSummary) => void): void {
    this.picked().forEach(act);
    this.onClose();
  }

  @Builder
  private Mark(node: HomeNode) {
    Stack({ alignContent: Alignment.Center }) {
      if (this.chosen.includes(node.id)) {
        Circle().width(22).height(22).fill(this.palette.control);
        KettuIcon({ icon: 'check', iconSize: 13, tint: '#FFFFFF' });
      } else {
        Circle().width(20.6).height(20.6).fill(Color.Transparent).stroke(this.palette.faint).strokeWidth(1.4);
      }
    }
    .width(22)
    .height(22);
  }

  @Builder
  private Session(line: SelectLine) {
    Row({ space: 12 }) {
      this.Mark(line.nodes[0]);
      Row() {
        HomeNodeLabel({
          node: line.nodes[0], end: homeNodeEnd(line.nodes[0]),
          endText: endText(homeNodeEnd(line.nodes[0]), Date.now(), this.look()), look: this.look(),
        });
      }
      .layoutWeight(1);
    }
    .width('100%')
    .accessibilitySelected(this.chosen.includes(line.nodes[0].id));
  }

  @Builder
  private Folder(line: SelectLine) {
    Row({ space: 10 }) {
      HomeProjectMark({
        item: line.project, look: this.look(),
        repo: line.project!.project !== undefined &&
          this.store.projectIsRepo(line.host.id, line.project!.project!.path),
      });
      Text(line.project!.project?.name ?? this.look().words.noProject)
        .fontSize(this.look().font(TypeSize.title))
        .fontColor(this.palette.ink)
        .maxLines(1)
        .textOverflow({ overflow: TextOverflow.Ellipsis })
        .wordBreak(WordBreak.BREAK_ALL)
        .layoutWeight(1);
    }
    .width('100%');
  }

  @Builder
  private Heading(line: SelectLine) {
    Row({ space: 10 }) {
      Row() {
        HostIcon({ platform: line.host.platform, iconSize: 18, tint: this.palette.ink });
      }
      .width(HomeSize.mark)
      .justifyContent(FlexAlign.Center);
      Text(line.host.name)
        .fontSize(this.look().font(TypeSize.row))
        .fontWeight(600)
        .fontColor(this.palette.ink)
        .maxLines(1)
        .textOverflow({ overflow: TextOverflow.Ellipsis })
        .wordBreak(WordBreak.BREAK_ALL)
        .layoutWeight(1);
    }
    .width('100%')
    .constraintSize({ minHeight: HomeSize.row })
    .padding({ left: HomeSize.edge, right: HomeSize.edge });
  }

  private pinned(): boolean {
    const picked = this.picked();
    return picked.length > 0 && picked.every((s: SessionSummary): boolean => s.pinnedAt !== undefined);
  }

  private archive(): void {
    this.deeds().archiveMany(this.picked());
    this.onClose();
  }

  private erase(): void {
    const words = this.look().words;
    const picked = this.picked();
    this.deeds().confirm(fillIn(words.deleteMany, picked.length), words.deleteManyNote, words.delete, (): void => {
      picked.forEach((s: SessionSummary): void => { void this.store.deleteSession(s.id); });
      this.onClose();
    });
  }

  build() {
    Column() {
      BackStep({ onBack: (): void => this.onClose() });
      Row({ space: 8 }) {
        GlassButton({
          icon: 'close', label: this.look().words.close, buttonSize: BarSize.button, palette: this.palette,
          isDark: this.isDark, onTap: (): void => this.onClose(),
        });
        Text(this.picked().length === 0 ? this.look().words.selectSessions
          : fillIn(this.look().words.selected, this.picked().length))
          .fontSize(this.look().font(TypeSize.navTitle))
          .fontWeight(600)
          .fontColor(this.palette.ink)
          .textAlign(TextAlign.Center)
          .maxLines(1)
          .textOverflow({ overflow: TextOverflow.Ellipsis })
          .wordBreak(WordBreak.BREAK_ALL)
          .layoutWeight(1);
        Text(this.whole(this.all()) ? this.look().words.selectNone : this.look().words.selectAll)
          .fontSize(this.look().font(TypeSize.row))
          .fontWeight(FontWeight.Medium)
          .fontColor(this.palette.ink)
          .maxLines(1)
          .height(BarSize.button)
          .padding({ left: 16, right: 16 })
          .borderRadius(BarSize.button / 2)
          .clip(true)
          .backgroundBlurStyle(BlurStyle.COMPONENT_REGULAR, glassOptions(this.palette, this.isDark))
          .border(glassEdge(this.palette, this.isDark))
          .shadow(glassShadow(this.isDark))
          .accessibilityRole(AccessibilityRoleType.BUTTON)
          .onClick((): void => {
            const all = this.all();
            this.chosen = this.whole(all) ? [] : all.map((n: HomeNode): string => n.id);
          });
      }
      .width('100%')
      .height(BarSize.top)
      .padding({ left: BarSize.edge, right: BarSize.edge });

      Stack({ alignContent: Alignment.Bottom }) {
        List() {
          ForEach(this.lines(), (line: SelectLine) => {
            ListItem() {
              if (line.kind === 'host') {
                this.Heading(line);
              } else {
                HomeRowGround({
                  look: this.look(), onTap: (): void => this.toggle(line.nodes),
                  content: (): void => {
                    if (line.kind === 'project') {
                      this.Folder(line);
                    } else {
                      this.Session(line);
                    }
                  },
                });
              }
            }
          }, (line: SelectLine): string => this.lineKey(line));
        }
        .width('100%')
        .height('100%')
        .contentEndOffset(ACT_SIZE + this.bottomInset + 24)
        .scrollBar(BarState.Off)
        .edgeEffect(EdgeEffect.Spring);

        Row() {
          SelectAct({
            icon: this.pinned() ? 'unpin' : 'pin', on: this.picked().length > 0,
            palette: this.palette, isDark: this.isDark,
            label: this.pinned() ? this.look().words.unpin : this.look().words.pin,
            act: (): void => {
              const pin = !this.pinned();
              this.done((s: SessionSummary): void => { void this.store.pinSession(s.id, pin); });
            },
          });
          SelectAct({
            icon: 'check-double', label: this.look().words.markRead, palette: this.palette, isDark: this.isDark,
            on: this.picked().some((s: SessionSummary): boolean => s.unread),
            act: (): void => this.done((s: SessionSummary): void => {
              if (s.unread) void this.store.markSessionUnread(s.id, false);
            }),
          });
          SelectAct({
            icon: 'archive-box', label: this.look().words.archive, on: this.picked().length > 0,
            palette: this.palette, isDark: this.isDark,
            act: (): void => this.archive(),
          });
          SelectAct({
            icon: 'trash', label: this.look().words.delete, on: this.picked().length > 0, danger: true,
            palette: this.palette, isDark: this.isDark, act: (): void => this.erase(),
          });
        }
        .width('100%')
        .justifyContent(FlexAlign.SpaceBetween)
        .padding({ left: 28, right: 28, bottom: this.bottomInset + 8 })
        .hitTestBehavior(HitTestMode.Transparent);
      }
      .width('100%')
      .layoutWeight(1);
    }
    .width('100%')
    .height('100%')
    .backgroundColor(this.palette.app);
  }
}
