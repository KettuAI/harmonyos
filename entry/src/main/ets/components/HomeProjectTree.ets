// 首页展开树（B2 方案）核心行组件，1:1 还原高保真（art_01M95QQKDDQKYJTYXZR0CYSQ77 v2）：
// - HomeTreeProjectRow：单行紧凑项目头（去瓷砖框、20vp 图标、16fp 项目名 + 13vp 箭、展开极致纯净留白 / 折叠紧凑状态聚合）
// - HomeTreeSessionRow：50vp 缩进子会话行（18vp 彩色 Agent 图标或 Workflow 环、单行省略标题、行尾紧凑状态与子会话胶囊）
// - HomeTreeProjectFooterRow：B2 展开区底部内联脚标（左侧 + New session 与上方严格竖线对齐，右侧 All N › / Open project ›）

import { LengthMetricsUnit } from '@kit.ArkUI';
import { HOME_TREE_ROWS_SHOWN, effectiveSessionPinScope, homeNodeTitle, homeNodeUnseen } from '@kettu/kit';
import type { HomeNode, HomeProjectRowModel, SessionSummary, TaskStepSummary } from '@kettu/kit';
import type { AppStore } from '../state/AppStore';
import type { SwarmSidebarMember } from '../state/SwarmProtocol';
import type { ThemePalette } from '../theme/Palette';
import { projectStrings } from '../theme/ProjectStrings';
import type { AppLanguage, KettuStrings } from '../theme/Strings';
import { scaledFont } from '../theme/Typography';
import { AgentMark } from './AgentMark';
import { HostIcon } from './HostIcon';
import { KettuIcon } from './KettuIcon';
import { ProjectIconMark } from './ProjectIconMark';
import { SubagentCountBadge } from './SubagentRows';
import { SwarmSidebarMemberRows } from './SwarmMarks';
import { BackgroundWait } from './BackgroundWait';
import { TaskRing } from './TaskRing';
import { TurnDots } from './TurnDots';

/** 格式化展开树子会话行尾使用的紧凑相对时间（如 刚刚 / 4m / 1h / 2d / 5/12）。 */
function formatTreeSessionRelative(epochMs: number, nowMs: number, strings: KettuStrings): string {
  if (epochMs <= 0) return '';
  const diffSec = Math.max(0, Math.floor((nowMs - epochMs) / 1000));
  if (diffSec < 60) return strings.homeNow;
  if (diffSec < 3600) return strings.homeMinutes.replace('%d', String(Math.floor(diffSec / 60)));
  if (diffSec < 86400) return strings.homeHoursAgo.replace('%d', String(Math.floor(diffSec / 3600)));
  if (diffSec < 7 * 86400) return strings.homeDays.replace('%d', String(Math.floor(diffSec / 86400)));
  const d = new Date(epochMs);
  return `${d.getMonth() + 1}/${d.getDate()}`;
}

/** 判定单条会话节点是否因限额或失败停止。 */
function treeNodeStopKind(node: HomeNode): 'limit' | 'failed' | undefined {
  const s: SessionSummary | undefined = node.session;
  if (s !== undefined) {
    const reason = s.lastTurn?.reason ?? s.lastTurnReason;
    if (reason === 'limit') return 'limit';
    if (reason === 'failed' || s.phase === 'error' || s.status === 'failed') return 'failed';
  }
  if (node.failed) return 'failed';
  return undefined;
}

/** 将 Workflow 任务步骤状态拼接为 TaskRing 观测键。 */
function taskStepsStateKey(steps: TaskStepSummary[]): string {
  if (steps.length === 0) return '';
  const parts: string[] = [];
  for (let i = 0; i < steps.length; i++) {
    parts.push(steps[i].state);
  }
  return parts.join(',');
}

/** 展开树子会话行尾 Plan 进度使用的 13vp 迷你圆环（与高保真 `.tsr-plan svg.ring` 1:1 匹配）。 */
@Component
struct TreePlanMiniRing {
  @Prop @Watch('redraw') done: number = 0;
  @Prop @Watch('redraw') total: number = 1;
  @Prop @Watch('redraw') ringSize: number = 13;
  @Prop @Watch('redraw') trackColor: string = '#17000000';
  @Prop @Watch('redraw') progressColor: string = '#0060E2';

  private settings: RenderingContextSettings = new RenderingContextSettings(true);
  private ctx: CanvasRenderingContext2D = new CanvasRenderingContext2D(this.settings, LengthMetricsUnit.PX);
  private ready: boolean = false;

  redraw(): void {
    if (!this.ready) return;
    const ctx = this.ctx;
    const sizePx = this.getUIContext().vp2px(this.ringSize);
    const strokePx = this.getUIContext().vp2px(2);
    ctx.resetTransform();
    ctx.clearRect(0, 0, sizePx, sizePx);

    const center = sizePx / 2;
    const radius = Math.max(1, center - strokePx / 2);
    ctx.lineWidth = strokePx;
    ctx.lineCap = 'round';

    // 底轨圆环
    ctx.strokeStyle = this.trackColor;
    ctx.beginPath();
    ctx.arc(center, center, radius, 0, Math.PI * 2, false);
    ctx.stroke();

    // 进度弧（从顶部 -90° 顺时针绘制）
    const safeTotal = this.total > 0 ? this.total : 1;
    const ratio = Math.max(0, Math.min(1, this.done / safeTotal));
    if (ratio > 0) {
      const startAngle = -Math.PI / 2;
      const endAngle = startAngle + Math.PI * 2 * ratio;
      ctx.strokeStyle = this.progressColor;
      ctx.beginPath();
      ctx.arc(center, center, radius, startAngle, endAngle, false);
      ctx.stroke();
    }
  }

  build() {
    Canvas(this.ctx)
      .width(this.ringSize)
      .height(this.ringSize)
      .onReady((): void => {
        this.ready = true;
        this.redraw();
      })
      .accessibilityLevel('no');
  }
}

/** 多机平铺态项目行尾使用的轻量电脑胶囊。 */
@Component
struct TreeHostCapsule {
  @Prop hostPlatform: string = 'linux';
  @Prop hostName: string = '';
  @Prop palette: ThemePalette;
  @Prop textSizeIndex: number = 2;

  build() {
    Row({ space: 3 }) {
      HostIcon({
        platform: this.hostPlatform,
        iconSize: 10,
        tint: this.palette.ink3,
      });
      Text(this.hostName)
        .fontSize(scaledFont(11, this.textSizeIndex))
        .fontColor(this.palette.ink3)
        .maxLines(1)
        .textOverflow({ overflow: TextOverflow.Ellipsis })
        .constraintSize({ maxWidth: 94 });
    }
    .padding({ left: 6, right: 6, top: 2, bottom: 2 })
    .borderRadius(999)
    .backgroundColor(this.palette.subtle)
    .alignItems(VerticalAlign.Center)
    .flexShrink(0);
  }
}

/**
 * 方案 B2 展开树单行紧凑项目头（height ~42vp，左右 20vp padding）：
 * - 左侧 20vp 真实项目图标（无白底瓷砖框）+ 10vp 间距 + 项目名（16fp）+ 非空轻量折叠箭（13vp）；
 * - 展开态极致纯净留白（平铺态仅显轻量机器胶囊）；
 * - 折叠态行尾优先展示待审批 / 运行中 / 未读 / 总数聚合；
 * - 空项目不画箭头、行尾显示淡灰 `Empty`，点击直达 ProjectPage；
 * - 长按弹出原生菜单，首项为 `Open project`。
 */
@Component
export struct HomeTreeProjectRow {
  @ObjectLink store: AppStore;
  @Prop item: HomeProjectRowModel;
  @Prop expanded: boolean = false;
  /** 多机平铺态为 true，行尾展示轻量所属电脑胶囊；分组或单机态为 false。 */
  @Prop showHostPill: boolean = false;
  @Prop palette: ThemePalette;
  @Prop strings: KettuStrings;
  onToggle: () => void = () => {};
  onOpenProject: () => void = () => {};
  onNewSession: () => void = () => {};
  onMarkAllRead: () => void = () => {};
  onOpenPanel: (panel: 'files' | 'changes' | 'artifacts') => void = () => {};
  onCustomizeIcon: () => void = () => {};
  onRemoveProject: () => void = () => {};

  private lang(): AppLanguage {
    return this.strings.language;
  }

  private isNoProject(): boolean {
    return this.item.project === undefined;
  }

  private isEmpty(): boolean {
    return this.item.nodes.length === 0;
  }

  private isRepo(): boolean {
    const p = this.item.project;
    if (p === undefined) return false;
    return p.isRepository === true || (p.repositories !== undefined && p.repositories.length > 0);
  }

  private displayName(): string {
    return this.item.project !== undefined
      ? this.item.project.name
      : projectStrings(this.lang()).noProject;
  }

  private hostPlatform(): string {
    return this.store.hostById(this.item.hostId)?.platform ?? 'linux';
  }

  private hostOnline(): boolean {
    return this.store.isHostConnected(this.item.hostId);
  }

  /** 统计该项目下待审批请求数（供折叠态行尾聚合）。 */
  private collapsedWaitingCount(): number {
    let total = 0;
    for (let i = 0; i < this.item.nodes.length; i++) {
      const n = this.item.nodes[i];
      if (n.needsYou) {
        total += n.requests > 1 ? n.requests : 1;
      }
    }
    return total;
  }

  /** 统计该项目下正在运行（且非待审批）的会话或任务数（供折叠态行尾聚合）。 */
  private collapsedRunningCount(): number {
    let total = 0;
    for (let i = 0; i < this.item.nodes.length; i++) {
      const n = this.item.nodes[i];
      if (!n.needsYou && (n.running || n.group === 'running')) {
        total++;
      }
    }
    return total;
  }

  private rowOpacity(): number {
    if (!this.hostOnline()) return 0.5;
    if (this.item.project?.missing === true) return 0.6;
    return 1;
  }

  @Builder
  private ProjectContextMenu() {
    Menu() {
      // 首项：任何状态均可直达项目详情页
      MenuItem({ content: this.strings.homeTreeOpenProject })
        .contentFontColor(this.palette.ink)
        .onClick((): void => this.onOpenProject());

      MenuItem({ content: projectStrings(this.lang()).newSession })
        .contentFontColor(this.palette.ink)
        .onClick((): void => this.onNewSession());

      if (this.item.hasUnread) {
        MenuItem({ content: projectStrings(this.lang()).markAllAsRead })
          .contentFontColor(this.palette.ink)
          .onClick((): void => this.onMarkAllRead());
      }

      if (this.item.project !== undefined) {
        MenuItemGroup() {
          MenuItem({ content: projectStrings(this.lang()).files })
            .contentFontColor(this.palette.ink)
            .onClick((): void => this.onOpenPanel('files'));
          MenuItem({ content: projectStrings(this.lang()).changes })
            .contentFontColor(this.palette.ink)
            .onClick((): void => this.onOpenPanel('changes'));
          MenuItem({ content: projectStrings(this.lang()).artifacts })
            .contentFontColor(this.palette.ink)
            .onClick((): void => this.onOpenPanel('artifacts'));
        }
        MenuItemGroup() {
          MenuItem({ content: projectStrings(this.lang()).customizeIconAction })
            .contentFontColor(this.palette.ink)
            .onClick((): void => this.onCustomizeIcon());
          MenuItem({ content: projectStrings(this.lang()).removeProjectEllipsis })
            .contentFontColor(this.palette.dangerStrong)
            .onClick((): void => this.onRemoveProject());
        }
      }
    }
  }

  build() {
    Row({ space: 10 }) {
      // 左侧 20vp 真实项目图标（去除白底瓷砖框）
      Stack({ alignContent: Alignment.Center }) {
        ProjectIconMark({
          icon: this.isNoProject() ? undefined : this.item.project?.icon,
          markSize: 20,
          fallbackKind: this.isNoProject() ? 'dashed' : 'folder',
          repo: this.isRepo(),
          defaultIconTint: this.isNoProject() ? this.palette.ink3 : this.palette.ink2,
          palette: this.palette,
        });
      }
      .width(20)
      .height(20)
      .flexShrink(0);

      // 中间项目名 + 非空项目紧跟轻量折叠箭头
      Text(this.displayName())
        .fontSize(scaledFont(16, this.store.textSizeIndex))
        .fontWeight(!this.expanded && this.item.hasUnread ? 600 : FontWeight.Medium)
        .fontColor(this.palette.ink)
        .maxLines(1)
        .textOverflow({ overflow: TextOverflow.Ellipsis })
        .flexShrink(1);

      if (!this.isEmpty()) {
        KettuIcon({
          icon: this.expanded ? 'chevron-down' : 'chevron-right',
          iconSize: 13,
          tint: this.palette.faint,
        })
          .margin({ left: -4 })
          .flexShrink(0);
      }

      Blank()
        .layoutWeight(1)
        .constraintSize({ minWidth: 8 });

      // 行尾：空项目显示淡灰 Empty；展开态彻底留白（平铺态仅机器胶囊）；折叠态显示紧凑状态聚合
      Row({ space: 6 }) {
        if (this.isEmpty()) {
          Text(this.strings.homeTreeEmpty)
            .fontSize(scaledFont(12.5, this.store.textSizeIndex))
            .fontColor(this.palette.faint)
            .maxLines(1);
        } else if (!this.expanded) {
          if (this.collapsedWaitingCount() > 0 && this.collapsedRunningCount() > 0) {
            Row({ space: 4 }) {
              Column()
                .width(7)
                .height(7)
                .borderRadius(3.5)
                .backgroundColor(this.palette.attDot);
              Text(String(this.collapsedWaitingCount()))
                .fontSize(scaledFont(12.5, this.store.textSizeIndex))
                .fontWeight(FontWeight.Medium)
                .fontColor(this.palette.att)
                .maxLines(1);
              Text('·')
                .fontSize(scaledFont(12.5, this.store.textSizeIndex))
                .fontColor(this.palette.faint)
                .maxLines(1);
              TurnDots({
                phase: 'chase',
                color: this.hostOnline() ? this.palette.fox : this.palette.faint,
                dotGridSize: 11,
                reduceMotion: !this.hostOnline() || this.store.reduceMotion,
              });
              Text(String(this.collapsedRunningCount()))
                .fontSize(scaledFont(12.5, this.store.textSizeIndex))
                .fontWeight(FontWeight.Medium)
                .fontColor(this.palette.att)
                .maxLines(1);
            }
            .alignItems(VerticalAlign.Center);
          } else if (this.collapsedWaitingCount() > 0) {
            Row({ space: 4 }) {
              Column()
                .width(7)
                .height(7)
                .borderRadius(3.5)
                .backgroundColor(this.palette.attDot);
              Text(String(this.collapsedWaitingCount()))
                .fontSize(scaledFont(12.5, this.store.textSizeIndex))
                .fontWeight(FontWeight.Medium)
                .fontColor(this.palette.att)
                .maxLines(1);
            }
            .alignItems(VerticalAlign.Center);
          } else if (this.collapsedRunningCount() > 0) {
            Row({ space: 4 }) {
              TurnDots({
                phase: 'chase',
                color: this.hostOnline() ? this.palette.fox : this.palette.faint,
                dotGridSize: 11,
                reduceMotion: !this.hostOnline() || this.store.reduceMotion,
              });
              Text(String(this.collapsedRunningCount()))
                .fontSize(scaledFont(12.5, this.store.textSizeIndex))
                .fontWeight(FontWeight.Medium)
                .fontColor(this.palette.ink3)
                .maxLines(1);
            }
            .alignItems(VerticalAlign.Center);
          } else if (this.item.hasUnread) {
            Row({ space: 5 }) {
              Column()
                .width(6.5)
                .height(6.5)
                .borderRadius(3.25)
                .backgroundColor(this.palette.control);
              Text(String(this.item.nodes.length))
                .fontSize(scaledFont(12.5, this.store.textSizeIndex))
                .fontColor(this.palette.faint)
                .maxLines(1);
            }
            .alignItems(VerticalAlign.Center);
          } else {
            Text(String(this.item.nodes.length))
              .fontSize(scaledFont(12.5, this.store.textSizeIndex))
              .fontColor(this.palette.faint)
              .maxLines(1);
          }
        }

        if (this.showHostPill) {
          TreeHostCapsule({
            hostPlatform: this.hostPlatform(),
            hostName: this.item.hostName,
            palette: this.palette,
            textSizeIndex: this.store.textSizeIndex,
          });
        }
      }
      .alignItems(VerticalAlign.Center)
      .flexShrink(0);
    }
    .width('100%')
    .constraintSize({ minHeight: 42 })
    .padding({ left: 20, right: 20, top: 6, bottom: 6 })
    .alignItems(VerticalAlign.Center)
    .opacity(this.rowOpacity())
    .backgroundColor(Color.Transparent)
    .stateStyles({
      pressed: {
        .backgroundColor(this.palette.hover)
      },
    })
    .accessibilityText(
      this.isEmpty()
        ? `${this.displayName()}, ${this.strings.homeTreeEmpty}`
        : `${this.displayName()}, ${
          this.expanded ? this.strings.homeDoubleTapCollapse : this.strings.homeDoubleTapExpand
        }`,
    )
    .onClick((): void => {
      if (this.isEmpty()) {
        this.onOpenProject();
      } else {
        this.onToggle();
      }
    })
    .bindContextMenu(this.ProjectContextMenu, ResponseType.LongPress);
  }
}

/**
 * 首页展开树项目下的单行紧凑子会话 / Workflow 任务行（height ~40vp，左侧 50vp 精准对齐项目名首字母）：
 * - 18vp 彩色 Agent 品牌图标（无多余白圆壳）或 Workflow 分段进度环 + 10vp 间距 + 单行标题（15fp）；
 * - 行尾紧凑状态：子会话胶囊（↳ N）+ 待审批 / 运行中（含可选 Plan 迷你环）/ 出错限额红标 / 未读蓝点+时间 / 常规相对时间；
 * - 支持点击一步直达、长按原生菜单与外层 ListItem 左右滑手势。
 */
@Component
export struct HomeTreeSessionRow {
  @ObjectLink store: AppStore;
  @Prop node: HomeNode;
  @Prop hostOnline: boolean = true;
  @Prop nowMs: number = 0;
  @Prop palette: ThemePalette;
  @Prop strings: KettuStrings;
  @Prop isDark: boolean = false;
  onOpenSession: (sessionId: string) => void = () => {};
  onOpenTask: (hostId: string, taskId: string) => void = () => {};
  onTogglePin: () => void = () => {};
  onToggleUnread: () => void = () => {};
  onArchive: () => void = () => {};
  onDelete: () => void = () => {};

  private lang(): AppLanguage {
    return this.strings.language;
  }

  private title(): string {
    return homeNodeTitle(this.node);
  }

  private isUnread(): boolean {
    return homeNodeUnseen(this.node);
  }

  private isRunning(): boolean {
    return !this.node.needsYou && (this.node.running || this.node.group === 'running');
  }

  private relativeTime(): string {
    const now = this.nowMs > 0 ? this.nowMs : Date.now();
    return formatTreeSessionRelative(this.node.updatedAt, now, this.strings);
  }

  private sessionAgentInitial(): string {
    const s = this.node.session;
    const raw = s !== undefined ? (s.agentName.length > 0 ? s.agentName : s.agentId) : '?';
    return raw.length > 0 ? raw.substring(0, 1).toUpperCase() : '?';
  }

  private isTaskNode(): boolean {
    return this.node.kind === 'task' && this.node.task !== undefined;
  }

  private taskStepsKey(): string {
    const t = this.node.task;
    return t !== undefined ? taskStepsStateKey(t.steps) : '';
  }

  private taskEnded(): boolean {
    const t = this.node.task;
    return t !== undefined && (t.status === 'dropped' || t.status === 'cancelled');
  }

  private sessionAgentMedia(): Resource | null {
    const s = this.node.session;
    if (s === undefined) return null;
    return agentMarkMedia(s.agentId, this.isDark);
  }

  private hasPlanProgress(): boolean {
    const plan = this.node.session?.plan;
    return plan !== undefined && plan.total > 0;
  }

  private planDone(): number {
    return this.node.session?.plan?.done ?? 0;
  }

  private planTotal(): number {
    return this.node.session?.plan?.total ?? 1;
  }

  private isSelectedSession(): boolean {
    const s = this.node.session;
    return s !== undefined && this.store.activeSessionId === s.id;
  }

  private swarmMembers(): SwarmSidebarMember[] {
    const s = this.node.session;
    if (s === undefined || this.store.swarmRevision < 0) return [];
    return this.store.swarmSidebarMembersFor(s.id);
  }

  @Builder
  private SessionContextMenu() {
    Menu() {
      MenuItem({
        content: this.strings.homeSessionPin,
        labelInfo: '›',
      })
        .contentFontColor(this.palette.ink)
        .onClick((): void => this.onTogglePin());

      MenuItem({
        content: this.isUnread()
          ? projectStrings(this.lang()).markAsRead
          : this.strings.homeSessionMarkUnread,
      })
        .contentFontColor(this.palette.ink)
        .onClick((): void => this.onToggleUnread());

      MenuItem({ content: this.strings.homeSessionArchive })
        .contentFontColor(this.palette.ink)
        .onClick((): void => this.onArchive());

      MenuItem({ content: projectStrings(this.lang()).deleteAction })
        .contentFontColor(this.palette.dangerStrong)
        .onClick((): void => this.onDelete());
    }
  }

  build() {
    Column({ space: 0 }) {
      Row({ space: 10 }) {
      // 左侧 20vp 图标槽居中放置 18vp 彩色 Agent 图标或 Workflow 进度环（无白圆壳）
      Stack({ alignContent: Alignment.Center }) {
        if (this.isTaskNode()) {
          TaskRing({
            statesKey: this.taskStepsKey(),
            ended: this.taskEnded(),
            ringSize: 18,
            strokeWidth: 2.2,
            okColor: this.palette.ok,
            foxColor: this.palette.fox,
            amberColor: this.palette.limitWarn,
            dangerColor: this.palette.dangerStrong,
            trackColor: this.palette.ringTrack,
            offColor: this.palette.lineSubtle,
            reduceMotion: !this.hostOnline || this.store.reduceMotion,
          });
        } else if (this.node.session !== undefined) {
          AgentMark({
            agentId: this.node.session.agentId,
            agentName: this.node.session.agentName,
            isDark: this.isDark,
            ink: this.palette.ink,
            markSize: 18,
            accountColor: this.store.agentDotColor(this.node.session.hostId, this.node.session.agentId),
            dotRingColor: this.isSelectedSession() ? this.palette.selected : this.palette.app,
          });
        }
      }
      .width(20)
      .height(20)
      .flexShrink(0);

      // 中间单行标题（未读加粗，置顶带轻量图钉标）
      Row({ space: 5 }) {
        Text(this.title())
          .fontSize(scaledFont(15, this.store.textSizeIndex))
          .fontWeight(this.isUnread() ? 600 : FontWeight.Normal)
          .fontColor(this.palette.ink)
          .maxLines(1)
          .textOverflow({ overflow: TextOverflow.Ellipsis })
          .flexShrink(1);

        if (effectiveSessionPinScope(this.node.pinnedAt, this.node.pinScope) === 'project') {
          KettuIcon({ icon: 'pin', iconSize: 11, tint: this.palette.faint })
            .flexShrink(0);
        }
      }
      .layoutWeight(1)
      .alignItems(VerticalAlign.Center);

      // 行尾紧凑状态：可选子会话胶囊（不做三层缩进）+ 运行中子智能体计数 + 优先级状态
      Row({ space: 6 }) {
        if (this.node.session !== undefined) {
          SubagentCountBadge({
            store: this.store,
            sessionId: this.node.session.id,
            palette: this.palette,
            strings: this.strings,
            compact: true,
          });
        }
        if (this.node.children.length > 0) {
          Row({ space: 2.5 }) {
            KettuIcon({ icon: 'subsession', iconSize: 11, tint: this.palette.faint });
            Text(String(this.node.children.length))
              .fontSize(scaledFont(11, this.store.textSizeIndex))
              .fontWeight(FontWeight.Medium)
              .fontColor(this.palette.ink3)
              .maxLines(1);
          }
          .height(18)
          .padding({ left: 5, right: 5 })
          .borderRadius(6)
          .backgroundColor(this.palette.subtle)
          .alignItems(VerticalAlign.Center);
        }

        if (this.node.needsYou) {
          Row({ space: 4 }) {
            Column()
              .width(7)
              .height(7)
              .borderRadius(3.5)
              .backgroundColor(this.palette.attDot);
            Text(this.strings.homeTreeWaiting)
              .fontSize(scaledFont(12.5, this.store.textSizeIndex))
              .fontWeight(FontWeight.Medium)
              .fontColor(this.palette.att)
              .maxLines(1);
          }
          .alignItems(VerticalAlign.Center);
        } else if (this.isRunning()) {
          if (this.hasPlanProgress()) {
            Row({ space: 3.5 }) {
              TreePlanMiniRing({
                done: this.planDone(),
                total: this.planTotal(),
                ringSize: 13,
                trackColor: this.palette.ringTrack,
                progressColor: this.palette.control,
              });
              Text(`${this.planDone()}/${this.planTotal()}`)
                .fontSize(scaledFont(12, this.store.textSizeIndex))
                .fontColor(this.palette.ink3)
                .maxLines(1);
            }
            .alignItems(VerticalAlign.Center);
          }
          TurnDots({
            phase: 'chase',
            color: this.hostOnline ? this.palette.fox : this.palette.faint,
            dotGridSize: 13,
            reduceMotion: !this.hostOnline || this.store.reduceMotion,
          });
        } else if (treeNodeStopKind(this.node) !== undefined) {
          Row({ space: 4 }) {
            KettuIcon({ icon: 'alert', iconSize: 12, tint: this.palette.dangerStrong });
            Text(treeNodeStopKind(this.node) === 'limit'
              ? this.strings.homeTreeLimit
              : this.strings.homeTreeFailed)
              .fontSize(scaledFont(12.5, this.store.textSizeIndex))
              .fontWeight(FontWeight.Medium)
              .fontColor(this.palette.dangerStrong)
              .maxLines(1);
          }
          .alignItems(VerticalAlign.Center);
        } else if (this.node.session?.phase === 'background') {
          BackgroundWait({
            palette: this.palette,
            language: this.lang(),
            textSize: scaledFont(12.5, this.store.textSizeIndex),
            brief: true,
          });
          if (this.isUnread()) {
            Column()
              .width(6.5)
              .height(6.5)
              .borderRadius(3.25)
              .backgroundColor(this.palette.control);
          }
        } else if (this.isUnread()) {
          Row({ space: 5 }) {
            Column()
              .width(6.5)
              .height(6.5)
              .borderRadius(3.25)
              .backgroundColor(this.palette.control);
            if (this.relativeTime().length > 0) {
              Text(this.relativeTime())
                .fontSize(scaledFont(12.5, this.store.textSizeIndex))
                .fontColor(this.palette.ink3)
                .maxLines(1);
            }
          }
          .alignItems(VerticalAlign.Center);
        } else if (this.relativeTime().length > 0) {
          Text(this.relativeTime())
            .fontSize(scaledFont(12.5, this.store.textSizeIndex))
            .fontColor(this.palette.faint)
            .maxLines(1);
        }
      }
      .alignItems(VerticalAlign.Center)
      .flexShrink(0);
    }
    .width('100%')
    .id(`home-tree-node-${this.node.id}`)
    .constraintSize({ minHeight: 40 })
    .padding({ left: 50, right: 20, top: 6, bottom: 6 })
    .alignItems(VerticalAlign.Center)
    .opacity(this.hostOnline ? 1 : 0.5)
    .backgroundColor(this.isSelectedSession() ? this.palette.selected : Color.Transparent)
    .stateStyles({
      pressed: {
        .backgroundColor(this.palette.hover)
      },
    })
      .onClick((): void => {
        const task = this.node.task;
        const session = this.node.session;
        if (this.node.kind === 'task' && task !== undefined) {
          this.onOpenTask(this.node.hostId, task.id);
        } else if (session !== undefined) {
          this.onOpenSession(session.id);
        }
      })
      .bindContextMenu(this.SessionContextMenu, ResponseType.LongPress);

      if (this.node.session !== undefined && this.swarmMembers().length > 0) {
        SwarmSidebarMemberRows({
          members: this.swarmMembers(),
          indentLeft: 76,
          palette: this.palette,
          textSizeIndex: this.store.textSizeIndex,
          isDark: this.isDark,
          reduceMotion: !this.hostOnline || this.store.reduceMotion,
          activeSessionId: this.store.activeSessionId ?? '',
          onTapMember: (member: SwarmSidebarMember): void => {
            if (member.sessionId !== null && member.sessionId.indexOf('/') > 0) {
              this.onOpenSession(member.sessionId);
            } else if (this.node.session !== undefined) {
              this.store.setSwarmFocus(this.node.session.id, member.name);
              this.onOpenSession(this.node.session.id);
            }
          },
        });
      }
    }
    .width('100%');
  }
}

/**
 * 方案 B2 展开区底部内联脚标行（非空项目展开后必显，height ~34vp）：
 * - 左侧从 50vp 起放 20vp 槽内 15vp `+` 图标 + 10vp 间距 + `New session`，与上方子会话图标及标题严格竖线对齐；
 * - 右侧在总根会话数 > 5 时显示 `All N ›`，<= 5 时显示 `Open project ›`，点击直达 ProjectPage。
 */
@Component
export struct HomeTreeProjectFooterRow {
  @Prop totalCount: number = 0;
  @Prop hostOnline: boolean = true;
  @Prop palette: ThemePalette;
  @Prop strings: KettuStrings;
  @Prop textSizeIndex: number = 2;
  onNewSession: () => void = () => {};
  onOpenProject: () => void = () => {};

  private trailingLabel(): string {
    if (this.totalCount > HOME_TREE_ROWS_SHOWN) {
      return this.strings.homeTreeAllCount.replace('{n}', String(this.totalCount));
    }
    return this.strings.homeTreeOpenProject;
  }

  build() {
    Row({ space: 10 }) {
      // 左侧：新建会话（严格对齐上方 50vp 图标中轴与 80vp 标题起线）
      Row({ space: 10 }) {
        Stack({ alignContent: Alignment.Center }) {
          KettuIcon({ icon: 'plus', iconSize: 15, tint: this.palette.faint });
        }
        .width(20)
        .height(20)
        .flexShrink(0);

        Text(projectStrings(this.strings.language).newSession)
          .fontSize(scaledFont(13.5, this.textSizeIndex))
          .fontColor(this.palette.ink3)
          .maxLines(1)
          .textOverflow({ overflow: TextOverflow.Ellipsis });
      }
      .height(34)
      .alignItems(VerticalAlign.Center)
      .opacity(this.hostOnline ? 1 : 0.45)
      .enabled(this.hostOnline)
      .padding({ right: 8 })
      .borderRadius(8)
      .stateStyles({
        pressed: {
          .backgroundColor(this.palette.hover)
        },
      })
      .onClick((): void => this.onNewSession());

      Blank().layoutWeight(1);

      // 右侧：All N › 或 Open project ›，点击进入 ProjectPage
      Row({ space: 3 }) {
        Text(this.trailingLabel())
          .fontSize(scaledFont(13, this.textSizeIndex))
          .fontWeight(FontWeight.Medium)
          .fontColor(this.palette.ink3)
          .maxLines(1);
        KettuIcon({ icon: 'chevron-right', iconSize: 13, tint: this.palette.faint });
      }
      .height(34)
      .alignItems(VerticalAlign.Center)
      .padding({ left: 8 })
      .borderRadius(8)
      .stateStyles({
        pressed: {
          .backgroundColor(this.palette.hover)
        },
      })
      .onClick((): void => this.onOpenProject());
    }
    .width('100%')
    .constraintSize({ minHeight: 34 })
    .padding({ left: 50, right: 20, top: 0, bottom: 4 })
    .alignItems(VerticalAlign.Center);
  }
}
