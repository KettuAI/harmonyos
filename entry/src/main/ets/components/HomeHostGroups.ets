// 首页按电脑分组头（H1）、展示配置菜单（M1）、空项目提示与双模式编辑排序行组件，
// 1:1 同步自 iOS HomeHostGroups.swift。

import type {
  HomeHostProjectGroup,
  HomeProjectLayout,
  HomeProjectRowModel,
  HomeProjectSort,
  HomeProjectStyle,
  HostSignal,
  HostSummary,
} from '@kettu/kit';
import type { AppStore } from '../state/AppStore';
import type { ThemePalette } from '../theme/Palette';
import { projectStrings } from '../theme/ProjectStrings';
import type { AppLanguage, KettuStrings } from '../theme/Strings';
import { scaledFont } from '../theme/Typography';
import { ComputerDot, hostNeedsKettuUpdate } from './ComputerPicker';
import { HostIcon } from './HostIcon';
import { KettuIcon } from './KettuIcon';
import { ProjectTile } from './ProjectIconMark';
import { TurnDots } from './TurnDots';

/** 按电脑分组模式下进入「编辑排序」时的顶部编辑分段。 */
export type HomeOrderTab = 'projects' | 'computers';

function hostSignalOf(host: HostSummary): HostSignal {
  return host.signal ?? (host.connection !== 'offline' ? 'connected' : 'offline');
}

function formatCompactRelative(sinceMs: number, strings: KettuStrings, nowMs: number): string {
  const diffSec = Math.max(0, Math.floor((nowMs - sinceMs) / 1000));
  if (diffSec < 60) return strings.homeNow;
  if (diffSec < 3600) return strings.homeMinutes.replace('%d', String(Math.floor(diffSec / 60)));
  if (diffSec < 86400) return strings.homeHoursAgo.replace('%d', String(Math.floor(diffSec / 3600)));
  return strings.homeDays.replace('%d', String(Math.floor(diffSec / 86400)));
}

/** 首页电脑分组头与电脑排序行右侧使用的超简短连接状态文案，防止挤压长电脑名。 */
export function compactHeaderConnection(
  host: HostSummary,
  offlineSince: number | undefined,
  strings: KettuStrings,
  nowMs: number = Date.now(),
): string {
  const ps = projectStrings(strings.language);
  if (hostNeedsKettuUpdate(host)) {
    return strings.homeUpdateNeeded;
  }
  const sig = hostSignalOf(host);
  if (sig === 'connected') {
    if (host.connection === 'direct') {
      return ps.sameNetwork;
    }
    if (host.connection === 'relay') {
      // Rely solely on the connection-layer relay ownership flag so official bare-IP nodes are never misclassified.
      if (host.relayIsOwn === true) {
        return ps.yourRelay;
      }
      return strings.homeHeaderRelay;
    }
    return ps.sameNetwork;
  }
  if (sig === 'connecting') {
    return ps.connectingDots;
  }
  if (sig === 'reconnecting') {
    return ps.reconnectingDots;
  }
  if (sig === 'unreachable') {
    return ps.cantConnect;
  }
  if (offlineSince !== undefined && offlineSince > 0) {
    const rel = formatCompactRelative(offlineSince, strings, nowMs);
    return strings.homeHeaderOfflineSince.replace('{when}', rel);
  }
  return ps.offline;
}

/** 格式化项目数量复数文案（如 `1 project` / `3 projects` / `3 个项目`）。 */
export function formatProjectCountLabel(count: number, strings: KettuStrings): string {
  if (count === 1) {
    return strings.homeProjectCountOne;
  }
  return strings.homeProjectCountMany.replace('{n}', String(count));
}

/**
 * 首页 `Projects` 区域标题栏：
 * 展示项目计数、非默认排序/隐藏空项目状态胶囊，以及右侧 M1 原生配置菜单或编辑态蓝色 `Done`。
 */
@Component
export struct HomeProjectsSectionBar {
  @ObjectLink store: AppStore;
  @Prop count: number = 0;
  @Prop several: boolean = false;
  @Prop grouped: boolean = false;
  @Prop editing: boolean = false;
  /** 当前首页 Bots 区块展示开关状态（结合显式偏好与当前是否有 Bot 解析）。 */
  @Prop showBots: boolean = false;
  @Prop hiddenEmptyCount: number = 0;
  @Prop allCollapsed: boolean = false;
  @Prop hasExpandableProjects: boolean = false;
  @Prop allProjectsCollapsed: boolean = false;
  @Prop hosts: HostSummary[] = [];
  @Prop palette: ThemePalette;
  @Prop strings: KettuStrings;
  onSelectStyle: (style: HomeProjectStyle) => void = () => {};
  onSelectLayout: (layout: HomeProjectLayout) => void = () => {};
  onSelectSort: (sort: HomeProjectSort) => void = () => {};
  onToggleShowEmpty: () => void = () => {};
  onToggleShowBots: () => void = () => {};
  onToggleCollapseAll: () => void = () => {};
  onToggleCollapseAllProjects: () => void = () => {};
  onEnterEditOrder: () => void = () => {};
  onDoneEditing: () => void = () => {};
  onOpenArchived: (hostId: string | null) => void = () => {};

  private lang(): AppLanguage {
    return this.strings.language;
  }

  private sortSubtitle(): string {
    if (this.store.homeProjectSort === 'recent') return this.strings.homeSortRecentActivity;
    if (this.store.homeProjectSort === 'name') return this.strings.homeSortName;
    return this.strings.homeSortCustom;
  }

  @Builder
  private SortSubMenu() {
    Menu() {
      MenuItem({ content: this.strings.homeSortCustom })
        .selected(this.store.homeProjectSort === 'custom')
        .selectIcon(true)
        .contentFontColor(this.palette.ink)
        .onClick((): void => this.onSelectSort('custom'));
      MenuItem({ content: this.strings.homeSortRecentActivity })
        .selected(this.store.homeProjectSort === 'recent')
        .selectIcon(true)
        .contentFontColor(this.palette.ink)
        .onClick((): void => this.onSelectSort('recent'));
      MenuItem({ content: this.strings.homeSortName })
        .selected(this.store.homeProjectSort === 'name')
        .selectIcon(true)
        .contentFontColor(this.palette.ink)
        .onClick((): void => this.onSelectSort('name'));
    }
  }

  @Builder
  private ArchivedHostsSubMenu() {
    Menu() {
      ForEach(this.hosts, (host: HostSummary) => {
        MenuItem({ content: host.name })
          .contentFontColor(this.palette.ink)
          .onClick((): void => this.onOpenArchived(host.id));
      }, (host: HostSummary): string => host.id);
    }
  }

  @Builder
  private DisplayOptionsMenu() {
    Menu() {
      // 分节 1：展示模式切换（单机与多机均常驻显示：两层项目列表 ↔ 桌面同款展开树）
      MenuItemGroup() {
        MenuItem({ content: this.strings.homeStyleProjectList })
          .selected(this.store.homeProjectStyle === 'drilldown')
          .selectIcon(true)
          .contentFontColor(this.palette.ink)
          .onClick((): void => this.onSelectStyle('drilldown'));
        MenuItem({ content: this.strings.homeStyleExpandableTree })
          .selected(this.store.homeProjectStyle === 'tree')
          .selectIcon(true)
          .contentFontColor(this.palette.ink)
          .onClick((): void => this.onSelectStyle('tree'));
      }

      // 分节 2：布局切换（仅多台电脑且范围为 All 时展示，与展示模式正交生效）
      if (this.several) {
        MenuItemGroup() {
          MenuItem({ content: this.strings.homeLayoutByComputer })
            .selected(this.store.homeProjectLayout === 'computer')
            .selectIcon(true)
            .contentFontColor(this.palette.ink)
            .onClick((): void => this.onSelectLayout('computer'));
          MenuItem({ content: this.strings.homeLayoutFlatList })
            .selected(this.store.homeProjectLayout === 'flat')
            .selectIcon(true)
            .contentFontColor(this.palette.ink)
            .onClick((): void => this.onSelectLayout('flat'));
        }
      }

      // 分节 3：排序方式、空项目显示开关、批量折叠/展开
      MenuItemGroup() {
        MenuItem({
          content: this.strings.homeSortBy,
          labelInfo: `${this.sortSubtitle()} ›`,
          builder: (): void => { this.SortSubMenu(); },
        })
          .contentFontColor(this.palette.ink);

        MenuItem({ content: this.strings.homeShowEmptyProjects })
          .selected(this.store.homeShowEmptyProjects)
          .selectIcon(true)
          .contentFontColor(this.palette.ink)
          .onClick((): void => this.onToggleShowEmpty());

        MenuItem({ content: this.strings.homeShowBots })
          .selected(this.showBots)
          .selectIcon(true)
          .contentFontColor(this.palette.ink)
          .onClick((): void => this.onToggleShowBots());

        if (this.store.homeProjectStyle === 'tree' && this.hasExpandableProjects) {
          MenuItem({
            content: this.allProjectsCollapsed
              ? this.strings.homeExpandAllProjects
              : this.strings.homeCollapseAllProjects,
          })
            .contentFontColor(this.palette.ink)
            .onClick((): void => this.onToggleCollapseAllProjects());
        } else if (this.store.homeProjectStyle === 'drilldown' && this.grouped && this.hosts.length > 1) {
          MenuItem({
            content: this.allCollapsed ? this.strings.homeExpandAll : this.strings.homeCollapseAll,
          })
            .contentFontColor(this.palette.ink)
            .onClick((): void => this.onToggleCollapseAll());
        }
      }

      // 分节 4：编辑排序与已归档会话
      MenuItemGroup() {
        MenuItem({ content: projectStrings(this.lang()).editOrder })
          .contentFontColor(this.palette.ink)
          .onClick((): void => this.onEnterEditOrder());

        if (this.hosts.length === 1) {
          MenuItem({ content: projectStrings(this.lang()).archivedSessions })
            .contentFontColor(this.palette.ink)
            .onClick((): void => this.onOpenArchived(this.hosts[0].id));
        } else if (this.hosts.length > 1) {
          MenuItem({
            content: projectStrings(this.lang()).archivedSessions,
            labelInfo: '›',
            builder: (): void => { this.ArchivedHostsSubMenu(); },
          })
            .contentFontColor(this.palette.ink);
        }
      }
    }
  }

  @Builder
  private StatusPill(iconName: string, label: string) {
    Row({ space: 3 }) {
      if (iconName.length > 0) {
        KettuIcon({ icon: iconName, iconSize: 11, tint: this.palette.ink3 });
      }
      Text(label)
        .fontSize(scaledFont(11.5, this.store.textSizeIndex))
        .fontWeight(FontWeight.Medium)
        .fontColor(this.palette.ink3)
        .maxLines(1);
    }
    .padding({ left: 7, right: 7, top: 2, bottom: 2 })
    .borderRadius(999)
    .backgroundColor(this.palette.subtle)
    .alignItems(VerticalAlign.Center);
  }

  build() {
    Row({ space: 6 }) {
      Text(projectStrings(this.lang()).projectsTitle)
        .fontSize(scaledFont(13.5, this.store.textSizeIndex))
        .fontWeight(FontWeight.Medium)
        .fontColor(this.palette.ink3)
        .maxLines(1);

      Text(String(this.count))
        .fontSize(scaledFont(13, this.store.textSizeIndex))
        .fontColor(this.palette.faint)
        .maxLines(1);

      if (!this.editing) {
        if (this.store.homeProjectSort !== 'custom') {
          this.StatusPill(
            this.store.homeProjectSort === 'recent' ? 'clock' : 'sort',
            this.store.homeProjectSort === 'recent'
              ? this.strings.homeSortRecentShort
              : this.strings.homeSortName,
          );
        }
        if (!this.store.homeShowEmptyProjects && this.hiddenEmptyCount > 0) {
          this.StatusPill(
            '',
            this.strings.homeEmptyHiddenPill.replace('{n}', String(this.hiddenEmptyCount)),
          );
        }
      }

      Blank();

      if (this.editing) {
        Button(projectStrings(this.lang()).done, { type: ButtonType.Normal })
          .fontSize(scaledFont(13.5, this.store.textSizeIndex))
          .fontWeight(FontWeight.Medium)
          .fontColor('#FFFFFF')
          .backgroundColor(this.palette.control)
          .borderRadius(999)
          .height(28)
          .padding({ left: 12, right: 12 })
          .onClick((): void => this.onDoneEditing());
      } else {
        Stack({ alignContent: Alignment.Center }) {
          KettuIcon({ icon: 'more', iconSize: 16, tint: this.palette.ink3 });
        }
        .width(32)
        .height(26)
        .borderRadius(13)
        .backgroundColor(this.palette.subtle)
        .accessibilityText(this.strings.homeProjectOptions)
        .bindMenu(this.DisplayOptionsMenu);
      }
    }
    .width('100%')
    .padding({ left: 18, right: 18, top: 8, bottom: 2 })
    .alignItems(VerticalAlign.Center);
  }
}

/**
 * 方案 H1：桌面同款轻分组头（36vp 紧凑无分隔线、OS 图标 + 电脑名 + 项目数 + 紧跟名字的折叠箭头 + 右侧状态摘要）。
 */
@Component
export struct HomeHostSectionHeader {
  @ObjectLink store: AppStore;
  @Prop group: HomeHostProjectGroup;
  @Prop isFirst: boolean = false;
  @Prop collapsed: boolean = false;
  @Prop nowMs: number = 0;
  @Prop palette: ThemePalette;
  @Prop strings: KettuStrings;
  onToggle: () => void = () => {};
  onShowOnly: () => void = () => {};
  onEditOrder: () => void = () => {};
  onOpenHost: () => void = () => {};

  private isOffline(): boolean {
    return !this.store.isHostConnected(this.group.host.id);
  }

  private connectionText(): string {
    const now = this.nowMs > 0 ? this.nowMs : Date.now();
    return compactHeaderConnection(
      this.group.host,
      this.store.hostOfflineSince[this.group.host.id],
      this.strings,
      now,
    );
  }

  @Builder
  private HostContextMenu() {
    Menu() {
      MenuItem({
        content: (this.collapsed ? this.strings.homeExpandHost : this.strings.homeCollapseHost)
          .replace('{host}', this.group.host.name),
      })
        .onClick((): void => this.onToggle());

      MenuItem({
        content: this.strings.homeShowOnlyHost.replace('{host}', this.group.host.name),
      })
        .onClick((): void => this.onShowOnly());

      MenuItemGroup() {
        MenuItem({ content: projectStrings(this.strings.language).editOrder })
          .onClick((): void => this.onEditOrder());
        MenuItem({ content: this.strings.homeComputerSettings })
          .onClick((): void => this.onOpenHost());
      }
    }
  }

  build() {
    Row({ space: 6 }) {
      HostIcon({
        platform: this.group.host.platform,
        iconSize: 13,
        tint: this.palette.ink2,
      })
        .opacity(this.isOffline() ? 0.48 : 1);

      Text(this.group.host.name)
        .fontSize(scaledFont(13.5, this.store.textSizeIndex))
        .fontWeight(FontWeight.Medium)
        .fontColor(this.palette.ink2)
        .opacity(this.isOffline() ? 0.48 : 1)
        .maxLines(1)
        .textOverflow({ overflow: TextOverflow.Ellipsis })
        .flexShrink(1);

      Text(String(this.group.visibleProjectCount))
        .fontSize(scaledFont(12.5, this.store.textSizeIndex))
        .fontColor(this.palette.faint)
        .maxLines(1)
        .flexShrink(0);

      KettuIcon({
        icon: this.collapsed ? 'chevron-right' : 'chevron-down',
        iconSize: 12,
        tint: this.palette.faint,
      });

      Blank()
        .layoutWeight(1)
        .constraintSize({ minWidth: 8 });

      // 折叠时优先呈现待审批或运行中摘要，避免收起电脑后遗漏活跃任务；展开或空闲时展示简洁连接态
      if (this.collapsed && this.group.waitingCount > 0) {
        Row({ space: 5 }) {
          Column()
            .width(6.5)
            .height(6.5)
            .borderRadius(3.25)
            .backgroundColor(this.palette.att);
          Text(this.strings.homeWaitingCount.replace('{n}', String(this.group.waitingCount)))
            .fontSize(scaledFont(12.5, this.store.textSizeIndex))
            .fontWeight(FontWeight.Medium)
            .fontColor(this.palette.att)
            .maxLines(1);
        }
        .alignItems(VerticalAlign.Center)
        .flexShrink(0);
      } else if (this.collapsed && this.group.runningCount > 0) {
        Row({ space: 5 }) {
          TurnDots({
            phase: 'chase',
            color: this.isOffline() ? this.palette.ink3 : this.palette.fox,
            dotGridSize: 10,
            reduceMotion: this.store.reduceMotion,
          });
          Text(this.strings.homeRunningCount.replace('{n}', String(this.group.runningCount)))
            .fontSize(scaledFont(12.5, this.store.textSizeIndex))
            .fontWeight(FontWeight.Medium)
            .fontColor(this.palette.ink2)
            .maxLines(1);
        }
        .alignItems(VerticalAlign.Center)
        .flexShrink(0);
      } else {
        Row({ space: 5 }) {
          ComputerDot({
            host: this.group.host,
            palette: this.palette,
            dotSize: 6.5,
          });
          Text(this.connectionText())
            .fontSize(scaledFont(12.5, this.store.textSizeIndex))
            .fontColor(hostNeedsKettuUpdate(this.group.host) ? this.palette.warning : this.palette.ink3)
            .maxLines(1)
            .textOverflow({ overflow: TextOverflow.Ellipsis })
            .constraintSize({ maxWidth: 132 });
        }
        .alignItems(VerticalAlign.Center)
        .flexShrink(0);
      }
    }
    .width('100%')
    .constraintSize({ minHeight: 36 })
    .padding({
      left: 18,
      right: 18,
      top: this.isFirst ? 2 : 12,
      bottom: 2,
    })
    .alignItems(VerticalAlign.Center)
    .accessibilityText(
      `${this.group.host.name}, ${formatProjectCountLabel(this.group.visibleProjectCount, this.strings)}, ${
        this.collapsed ? this.strings.homeDoubleTapExpand : this.strings.homeDoubleTapCollapse
      }`,
    )
    .onClick((): void => this.onToggle())
    .bindContextMenu(this.HostContextMenu, ResponseType.LongPress);
  }
}

/** 关闭「显示空项目」后某台电脑下无可见项目时的轻提示行，支持一键恢复显示。 */
@Component
export struct HomeHostEmptyProjectsNote {
  @Prop hiddenCount: number = 0;
  @Prop palette: ThemePalette;
  @Prop strings: KettuStrings;
  @Prop textSizeIndex: number = 2;
  onShowAll: () => void = () => {};

  private noteText(): string {
    if (this.hiddenCount === 1) {
      return this.strings.homeEmptyProjectsOne;
    }
    return this.strings.homeEmptyProjectsMany.replace('{n}', String(this.hiddenCount));
  }

  build() {
    Row({ space: 8 }) {
      Text(this.noteText())
        .fontSize(scaledFont(13.5, this.textSizeIndex))
        .fontColor(this.palette.ink3)
        .maxLines(1)
        .textOverflow({ overflow: TextOverflow.Ellipsis })
        .layoutWeight(1);

      Text(this.strings.homeShowAction)
        .fontSize(scaledFont(13.5, this.textSizeIndex))
        .fontWeight(FontWeight.Medium)
        .fontColor(this.palette.primaryInk)
        .padding({ left: 6, top: 4, bottom: 4 })
        .onClick((): void => this.onShowAll());
    }
    .width('100%')
    .padding({ left: 20, right: 20, top: 8, bottom: 8 })
    .alignItems(VerticalAlign.Center);
  }
}

/** 某台在线或离线电脑下确实没有任何项目（非空项目过滤）时的轻提示行。 */
@Component
export struct HomeHostNoProjectsHint {
  @Prop hostName: string = '';
  @Prop online: boolean = true;
  @Prop palette: ThemePalette;
  @Prop strings: KettuStrings;
  @Prop textSizeIndex: number = 2;

  build() {
    Text(
      this.online
        ? this.strings.homeNoProjectsYet
        : projectStrings(this.strings.language).hostIsOffline.replace('{host}', this.hostName),
    )
      .fontSize(scaledFont(13.5, this.textSizeIndex))
      .fontColor(this.palette.faint)
      .width('100%')
      .padding({ left: 20, right: 20, top: 8, bottom: 8 });
  }
}

/** 按电脑分组编辑排序态下每台电脑的小标题（含离线/旧版不可重排提示与右侧「与桌面同步」提示）。 */
@Component
export struct HomeOrderHeading {
  @Prop host: HostSummary;
  @Prop online: boolean = true;
  @Prop movable: boolean = true;
  @Prop showSyncNote: boolean = false;
  @Prop palette: ThemePalette;
  @Prop strings: KettuStrings;
  @Prop textSizeIndex: number = 2;

  build() {
    Row({ space: 6 }) {
      HostIcon({
        platform: this.host.platform,
        iconSize: 12.5,
        tint: this.palette.ink3,
      });

      Text(this.host.name)
        .fontSize(scaledFont(13, this.textSizeIndex))
        .fontWeight(FontWeight.Medium)
        .fontColor(this.palette.ink3)
        .maxLines(1)
        .textOverflow({ overflow: TextOverflow.Ellipsis })
        .flexShrink(1);

      if (!this.online) {
        Text(`· ${projectStrings(this.strings.language).offlineCantReorder}`)
          .fontSize(scaledFont(12.5, this.textSizeIndex))
          .fontColor(this.palette.ink3)
          .maxLines(1)
          .textOverflow({ overflow: TextOverflow.Ellipsis })
          .flexShrink(1);
      } else if (!this.movable) {
        Text(`· ${projectStrings(this.strings.language).updateToReorder}`)
          .fontSize(scaledFont(12.5, this.textSizeIndex))
          .fontColor(this.palette.ink3)
          .maxLines(1)
          .textOverflow({ overflow: TextOverflow.Ellipsis })
          .flexShrink(1);
      }

      Blank()
        .layoutWeight(1)
        .constraintSize({ minWidth: 8 });

      if (this.showSyncNote && this.online && this.movable) {
        Text(this.strings.homeSyncedWithDesktop)
          .fontSize(scaledFont(12, this.textSizeIndex))
          .fontColor(this.palette.faint)
          .maxLines(1)
          .flexShrink(0);
      }
    }
    .width('100%')
    .padding({ left: 18, right: 18, top: 10, bottom: 4 })
    .alignItems(VerticalAlign.Center);
  }
}

/** 编辑排序态 `Computers` 分段下的单台电脑拖拽行（离线电脑同样可自由拖动排序）。 */
@Component
export struct HomeOrderComputerRow {
  @Prop host: HostSummary;
  @Prop projectCount: number = 0;
  @Prop online: boolean = true;
  @Prop offlineSince: number = 0;
  @Prop nowMs: number = 0;
  @Prop palette: ThemePalette;
  @Prop strings: KettuStrings;
  @Prop textSizeIndex: number = 2;

  private subtitle(): string {
    const now = this.nowMs > 0 ? this.nowMs : Date.now();
    const countLabel = formatProjectCountLabel(this.projectCount, this.strings);
    const since: number | undefined = this.offlineSince > 0 ? this.offlineSince : undefined;
    const conn = compactHeaderConnection(this.host, since, this.strings, now);
    return `${countLabel} · ${conn}`;
  }

  build() {
    Row({ space: 12 }) {
      Stack({ alignContent: Alignment.Center }) {
        HostIcon({
          platform: this.host.platform,
          iconSize: 17,
          tint: this.palette.ink,
        })
          .opacity(this.online ? 1 : 0.55);
      }
      .width(34)
      .height(34)
      .borderRadius(9)
      .backgroundColor(this.palette.subtle)
      .border({ width: 0.5, color: this.palette.line });

      Column({ space: 2 }) {
        Text(this.host.name)
          .fontSize(scaledFont(15, this.textSizeIndex))
          .fontWeight(FontWeight.Medium)
          .fontColor(this.palette.ink)
          .maxLines(1)
          .textOverflow({ overflow: TextOverflow.Ellipsis });

        Row({ space: 5 }) {
          ComputerDot({
            host: this.host,
            palette: this.palette,
            dotSize: 6,
          });
          Text(this.subtitle())
            .fontSize(scaledFont(12.5, this.textSizeIndex))
            .fontColor(this.palette.ink3)
            .maxLines(1)
            .textOverflow({ overflow: TextOverflow.Ellipsis })
            .layoutWeight(1);
        }
        .width('100%')
        .alignItems(VerticalAlign.Center);
      }
      .alignItems(HorizontalAlign.Start)
      .layoutWeight(1);

      KettuIcon({ icon: 'drag', iconSize: 16, tint: this.palette.faint });
    }
    .width('100%')
    .padding({ left: 14, right: 14, top: 10, bottom: 10 })
    .borderRadius(14)
    .backgroundColor(this.palette.card)
    .border({ width: 0.5, color: this.palette.line })
    .alignItems(VerticalAlign.Center);
  }
}

/** 平铺多机模式进入「编辑排序」时的跨电脑自由拖拽行，行尾附带轻量所属电脑标与拖拽抓手。 */
@Component
export struct HomeProjectFlatEditRow {
  @Prop item: HomeProjectRowModel;
  @Prop hostPlatform: string = 'linux';
  @Prop hostOnline: boolean = true;
  @Prop palette: ThemePalette;
  @Prop strings: KettuStrings;
  @Prop textSizeIndex: number = 2;

  private isNoProject(): boolean {
    return this.item.project === undefined;
  }

  private isRepo(): boolean {
    const p = this.item.project;
    if (p === undefined) return false;
    return p.isRepository === true || (p.repositories !== undefined && p.repositories.length > 0);
  }

  private title(): string {
    return this.item.project !== undefined
      ? this.item.project.name
      : projectStrings(this.strings.language).noProject;
  }

  build() {
    Row({ space: 10 }) {
      ProjectTile({
        icon: this.item.project?.icon,
        isNoProject: this.isNoProject(),
        repo: this.isRepo(),
        tileSize: 34,
        groundColor: this.palette.card,
        palette: this.palette,
      });

      Text(this.title())
        .fontSize(scaledFont(15, this.textSizeIndex))
        .fontWeight(FontWeight.Medium)
        .fontColor(this.palette.ink)
        .maxLines(1)
        .textOverflow({ overflow: TextOverflow.Ellipsis })
        .layoutWeight(1);

      Row({ space: 3.5 }) {
        HostIcon({
          platform: this.hostPlatform,
          iconSize: 10.5,
          tint: this.palette.ink3,
        });
        Text(this.item.hostName)
          .fontSize(scaledFont(12, this.textSizeIndex))
          .fontColor(this.palette.ink3)
          .maxLines(1)
          .textOverflow({ overflow: TextOverflow.Ellipsis })
          .constraintSize({ maxWidth: 96 });
      }
      .alignItems(VerticalAlign.Center)
      .flexShrink(0);

      KettuIcon({ icon: 'drag', iconSize: 16, tint: this.palette.faint });
    }
    .width('100%')
    .padding({ left: 14, right: 14, top: 10, bottom: 10 })
    .borderRadius(14)
    .backgroundColor(this.palette.card)
    .border({ width: 0.5, color: this.palette.line })
    .opacity(this.hostOnline ? 1 : 0.5)
    .alignItems(VerticalAlign.Center);
  }
}
