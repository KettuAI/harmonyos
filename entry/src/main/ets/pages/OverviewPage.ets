// Overview screen ported from Kettu for Android OverviewScreen / Kettu for iOS Overview:
// one work list across every paired computer in three switchable presentations —
// Inbox (ready first, running/stopped folded away), Flow (status filter chips + report cards)
// and Timeline (last two hours on a shared clock). Data the HarmonyOS model does not have
// yet (PRs, artifact counts, branch sub-sessions, workflow tasks) is simply not rendered.

import { ComponentContent } from '@kit.ArkUI';
import {
  buildHomeGroups,
  buildOverviewFacts,
  buildOverviewRows,
  summarizeSessionReply,
  workflowLocaleName,
} from '@kettu/kit';
import type {
  HomeNode,
  HostSummary,
  OverviewRowModel,
  OverviewStep,
  PlanStep,
  SessionSummary,
  ThreadEntry,
} from '@kettu/kit';
import type { AppStore } from '../state/AppStore';
import type { ThemePalette } from '../theme/Palette';
import { PageTitleBar } from '../components/PageTitleBar';
import type { KettuStrings } from '../theme/Strings';
import { scaledFont } from '../theme/Typography';
import { AgentBubble } from '../components/AgentMark';
import { KettuIcon } from '../components/KettuIcon';
import { ProjectIconMark } from '../components/ProjectIconMark';
import { formatRelativeClock } from './HomeSessionsTab';

type OvMode = 'inbox' | 'flow' | 'timeline';
type OvFilter = 'all' | 'needs' | 'ready' | 'running' | 'stopped';

interface OvItem {
  session: SessionSummary;
  rowId: string;
  isTask: boolean;
  taskId: string;
  bucket: OvFilter;
  plan: PlanStep[];
  planDone: number;
  chipSteps: PlanStep[];
  summary: string;
  prCount: number;
  artifactCount: number;
  subSessionCount: number;
}

interface HostMenuOptions {
  items: MenuElement[];
}

@Builder
function OvHostMenu(options: HostMenuOptions) {
  Menu() {
    ForEach(options.items, (item: MenuElement) => {
      MenuItem({ content: item.value })
        .onClick(() => item.action());
    });
  }
}

function fmt(template: string, n: number): string {
  return template.replace('%d', `${n}`);
}

function pad2(n: number): string {
  return n < 10 ? `0${n}` : `${n}`;
}

function clockOf(epochMs: number): string {
  const d = new Date(epochMs);
  return `${pad2(d.getHours())}:${pad2(d.getMinutes())}`;
}

const TIMELINE_WINDOW_MS: number = 2 * 3600 * 1000;
const READY_WINDOW_MS: number = 24 * 3600 * 1000;
// Room the scrolling lists keep clear below their last row for the floating mode capsule.
const CAPSULE_SPACE: number = 92;

// Backdrop blur for the floating mode capsule
// (rule: docs/architecture.md "Liquid glass material"). colorMode follows the in-app
// theme rather than the system theme; inactiveColor keeps control usable when the blur
// is deactivated (window unfocused or low-computing-power device).
function glassBlurOptions(dark: boolean, fallback: string): BackgroundBlurStyleOptions {
  return {
    policy: BlurStyleActivePolicy.ALWAYS_ACTIVE,
    inactiveColor: fallback,
    colorMode: dark ? ThemeColorMode.DARK : ThemeColorMode.LIGHT,
    adaptiveColor: AdaptiveColor.DEFAULT,
  };
}

@Component
export struct OverviewPage {
  @ObjectLink store: AppStore;
  @Prop palette: ThemePalette;
  @Prop strings: KettuStrings;
  @Prop isDark: boolean = false;
  onBack: () => void = () => {};
  onOpenSession: (sessionId: string) => void = () => {};
  onOpenTask?: (hostId: string, taskId: string) => void;
  onOpenDetail?: (rowId: string, hostId: string) => void;

  @State mode: OvMode = 'inbox';
  @State filter: OvFilter = 'all';
  @State runningExpanded: boolean = false;
  @State stoppedExpanded: boolean = false;

  aboutToAppear(): void {
    const scope = this.store.selectedHostId;
    for (let i = 0; i < this.store.sessions.length; i++) {
      const s = this.store.sessions[i];
      if (scope !== null && s.hostId !== scope) continue;
      void this.store.refreshSessionOutputs(s.hostId, s.id, s.updatedAt);
    }
    for (let i = 0; i < this.store.tasks.length; i++) {
      const t = this.store.tasks[i];
      if (scope !== null && t.hostId !== scope) continue;
      if (this.store.taskViewFor(t.hostId, t.id) === undefined) {
        void this.store.loadTaskView(t.hostId, t.id);
      }
    }
  }

  private openItem(item: OvItem): void {
    if (this.onOpenDetail !== undefined && item.rowId.length > 0) {
      this.onOpenDetail(item.rowId, item.session.hostId);
      return;
    }
    if (item.isTask && this.onOpenTask !== undefined) {
      this.onOpenTask(item.session.hostId, item.taskId);
      return;
    }
    this.onOpenSession(item.session.id);
  }

  private textStep(): number {
    return this.store.textSizeIndex;
  }

  // iOS OverviewModel bucket priority, adapted to the HarmonyOS session model:
  // stopped covers both failed sessions and idle work older than a day with no finished plan.
  private classify(session: SessionSummary, plan: PlanStep[], planDone: number): OvFilter {
    if (session.phase === 'needs_you' || session.pendingRequestCount > 0) {
      return 'needs';
    }
    if (session.phase === 'running') {
      return 'running';
    }
    if (session.phase === 'error') {
      return 'stopped';
    }
    if (plan.length > 0 && planDone >= plan.length) {
      return 'ready';
    }
    return Date.now() - session.updatedAt <= READY_WINDOW_MS ? 'ready' : 'stopped';
  }

  private collectItems(): OvItem[] {
    const hostId = this.store.selectedHostId;
    const combinedSessions = this.store.sessions.concat(this.store.subSessions);
    const groups = buildHomeGroups(combinedSessions, this.store.tasks, this.store.taskSessions, hostId);
    const allNodes: HomeNode[] = groups.needsYou.concat(groups.running).concat(groups.recent);
    const overviewRows = buildOverviewRows(allNodes);
    const items: OvItem[] = [];
    const zh = this.strings.language === 'zh-CN';

    for (let i = 0; i < overviewRows.length; i++) {
      const row: OverviewRowModel = overviewRows[i];
      const isTask = row.node.kind === 'task' && row.node.task !== undefined;
      const bucket: OvFilter = row.state === 'you' ? 'needs' : row.state;

      if (isTask && row.node.task !== undefined) {
        const t = row.node.task;
        const facts = buildOverviewFacts({
          row,
          hostCount: this.store.hosts.length,
          zh,
          taskView: this.store.taskViewFor(row.hostId, t.id),
        });
        const plan: PlanStep[] = (facts.steps ?? []).map((st: OverviewStep): PlanStep => ({
          title: st.name,
          status: st.look === 'done' ? 'done' : (st.look === 'running' || st.look === 'you' ? 'in_progress' : 'pending'),
        }));
        const planDone = plan.filter((p: PlanStep): boolean => p.status === 'done').length;
        const active = plan.filter((p: PlanStep): boolean => p.status !== 'done');
        const done = plan.filter((p: PlanStep): boolean => p.status === 'done');
        const syntheticSession: SessionSummary = {
          id: `task:${t.hostId}/${t.id}`,
          hostId: t.hostId,
          hostName: row.hostName,
          projectPath: t.projectPath,
          projectName: t.projectName,
          title: facts.title.length > 0 ? facts.title : workflowLocaleName(this.store.taskViewFor(row.hostId, t.id), t, this.strings.localeCode),
          agentId: 'workflow',
          agentName: workflowLocaleName(this.store.taskViewFor(row.hostId, t.id), t, this.strings.localeCode),
          model: '',
          effort: 'medium',
          permissionMode: 'default',
          phase: bucket === 'needs' ? 'needs_you' : (bucket === 'running' ? 'running' : (bucket === 'stopped' ? 'error' : 'idle')),
          status: bucket === 'needs'
            ? 'awaiting_permission'
            : (bucket === 'running' ? 'running' : (bucket === 'stopped' ? 'failed' : 'ready')),
          attention: bucket === 'needs' ? 'permission' : 'none',
          unread: t.unread,
          pendingRequestCount: bucket === 'needs' ? 1 : 0,
          contextPercent: 0,
          updatedAt: t.updatedAt,
          startedAt: t.createdAt,
          createdAt: t.createdAt,
          pinned: t.pinnedAt !== undefined,
        };
        items.push({
          session: syntheticSession,
          rowId: row.id,
          isTask: true,
          taskId: t.id,
          bucket,
          plan,
          planDone,
          chipSteps: active.concat(done).slice(0, 2),
          summary: facts.now,
          prCount: facts.prCount,
          artifactCount: facts.artifactCount,
          subSessionCount: facts.subSessions.length,
        });
      } else if (row.node.kind === 'session' && row.node.session !== undefined) {
        const session = row.node.session;
        const entries = this.store.getThread(session.id).entries;
        let fallbackPlan: PlanStep[] = [];
        let fallbackReply = session.needsYouReason ?? '';
        let foundPlan = false;
        let foundReply = fallbackReply.length > 0;
        for (let j = entries.length - 1; j >= 0 && (!foundPlan || !foundReply); j--) {
          const entry: ThreadEntry = entries[j];
          if (!foundPlan && entry.planSteps !== undefined && entry.planSteps.length > 0) {
            fallbackPlan = entry.planSteps;
            foundPlan = true;
          }
          if (!foundReply && entry.kind === 'assistant' && entry.text !== undefined && entry.text.trim().length > 0) {
            const line = summarizeSessionReply(entry.text);
            if (line.length > 0) {
              fallbackReply = line;
              foundReply = true;
            }
          }
        }
        const facts = buildOverviewFacts({
          row,
          hostCount: this.store.hosts.length,
          zh,
          sessionOutputs: this.store.sessionOutputsFor(session.hostId, session.id),
          fallbackReply,
          fallbackPlan,
        });
        const plan: PlanStep[] = facts.read?.plan ?? fallbackPlan;
        const planDone = plan.filter((p: PlanStep): boolean => p.status === 'done').length;
        const active = plan.filter((p: PlanStep): boolean => p.status !== 'done');
        const done = plan.filter((p: PlanStep): boolean => p.status === 'done');
        items.push({
          session,
          rowId: row.id,
          isTask: false,
          taskId: '',
          bucket: this.classify(session, plan, planDone),
          plan,
          planDone,
          chipSteps: active.concat(done).slice(0, 2),
          summary: facts.now.length > 0 ? facts.now : fallbackReply,
          prCount: facts.prCount,
          artifactCount: facts.artifactCount,
          subSessionCount: facts.subSessions.length,
        });
      }
    }
    items.sort((a: OvItem, b: OvItem) => b.session.updatedAt - a.session.updatedAt);
    return items;
  }

  private inBucket(items: OvItem[], bucket: OvFilter): OvItem[] {
    return items.filter((item: OvItem) => item.bucket === bucket);
  }

  private elapsedSince(epochMs: number): string {
    const diffSec = Math.max(0, Math.floor((Date.now() - epochMs) / 1000));
    const mins = Math.floor(diffSec / 60);
    const secs = diffSec % 60;
    if (mins >= 60) {
      return `${fmt(this.strings.ovHoursShort, Math.floor(mins / 60))} ${fmt(this.strings.ovMinutesShort, mins % 60)}`;
    }
    if (mins > 0) {
      return `${fmt(this.strings.ovMinutesShort, mins)} ${fmt(this.strings.ovSecondsShort, secs)}`;
    }
    return fmt(this.strings.ovSecondsShort, secs);
  }

  private openHostMenu(): void {
    const items: MenuElement[] = [{
      value: (this.store.selectedHostId === null ? '✓ ' : '') + this.strings.allComputers,
      action: () => {
        this.store.selectedHostId = null;
      },
    }];
    this.store.hosts.forEach((host: HostSummary) => {
      items.push({
        value: (this.store.selectedHostId === host.id ? '✓ ' : '') + host.name,
        action: () => {
          this.store.selectedHostId = host.id;
        },
      });
    });
    const context = this.getUIContext();
    const menu = new ComponentContent(context, wrapBuilder(OvHostMenu), { items } as HostMenuOptions);
    context.getPromptAction().openMenu(menu, { id: 'ovHostScope' }, {
      onDisappear: () => menu.dispose(),
    }).catch((error: Error) => {
      menu.dispose();
      console.error('Failed to open the overview computer menu', error.message);
    });
  }

  build() {
    this.Body(this.collectItems());
  }

  @Builder
  private Body(items: OvItem[]) {
    Stack({ alignContent: Alignment.Bottom }) {
      Column() {
        PageTitleBar({
          title: this.strings.navOverview, backLabel: this.strings.back,
          palette: this.palette, isDark: this.isDark, textStep: this.store.textSizeIndex,
          menu: { value: [{ content: {
            icon: $r('sys.symbol.more'), label: this.strings.ovMore,
            componentId: 'ovHostScope', action: () => this.openHostMenu(),
          } }] },
          onBack: () => this.onBack(),
        });
        if (items.length === 0) {
          this.EmptyState();
        } else if (this.mode === 'inbox') {
          this.InboxContent(items);
        } else if (this.mode === 'flow') {
          this.FlowContent(items);
        } else {
          this.TimelineContent(items);
        }
      }
      .width('100%')
      .height('100%');

      this.ModeCapsule(this.inBucket(items, 'needs').length);
    }
    .width('100%')
    .height('100%')
    .backgroundColor(this.palette.app);
  }

  // ---------------------------------------------------------------------------
  // Shared rows
  // ---------------------------------------------------------------------------

  @Builder
  private SectionLabel(text: string, count: number, dotColor: string) {
    Row({ space: 6 }) {
      Column().width(7).height(7).borderRadius(7 / 2).backgroundColor(dotColor);
      Text(text)
        .fontSize(scaledFont(14, this.textStep()))
        .fontColor(this.palette.ink3);
      Text(`${count}`)
        .fontSize(scaledFont(14, this.textStep()))
        .fontColor(this.palette.faint);
    }
    .width('100%')
    .padding({ left: 20, right: 20, top: 10, bottom: 2 });
  }

  @Builder
  private LeadingMark(session: SessionSummary, isTask: boolean = false) {
    Stack({ alignContent: Alignment.BottomEnd }) {
      if (isTask) {
        Stack() {
          KettuIcon({ icon: 'flowchart', iconSize: 16, tint: this.palette.fox });
        }
        .width(36)
        .height(36)
        .borderRadius(18)
        .backgroundColor(this.palette.attTint);
      } else if (session.phase === 'error') {
        Stack() {
          KettuIcon({ icon: 'alert', iconSize: 15, tint: this.palette.dangerStrong });
        }
        .width(36)
        .height(36)
        .borderRadius(18)
        .backgroundColor(this.palette.dangerTint);
      } else {
        AgentBubble({
          agentId: session.agentId,
          agentName: session.agentName,
          isDark: this.isDark,
          bubbleColor: this.palette.subtle,
          ink: this.palette.ink,
          bubbleSize: 36,
        });
      }
      if (session.phase === 'running') {
        Row({ space: 2 }) {
          Column().width(3).height(3).borderRadius(3 / 2).backgroundColor(this.palette.ink2);
          Column().width(3).height(3).borderRadius(3 / 2).backgroundColor(this.palette.ink2);
          Column().width(3).height(3).borderRadius(3 / 2).backgroundColor(this.palette.ink2);
        }
        .padding({ left: 4, right: 4, top: 3, bottom: 3 })
        .borderRadius(999)
        .backgroundColor(this.palette.card)
        .border({ width: 0.5, color: this.palette.line })
        .offset({ x: 5, y: 3 });
      } else if (session.phase === 'needs_you' || session.pendingRequestCount > 0) {
        Column()
          .width(10)
          .height(10)
          .borderRadius(10 / 2)
          .backgroundColor(this.palette.attDot)
          .border({ width: 2, color: this.palette.app })
          .offset({ x: 2, y: 2 });
      }
    }
  }

  // Flat work row shared by Inbox and Flow: agent bubble, title + project line, clock,
  // then plan progress with per-step marks (or live step chips while running) and the
  // agent's two-line report preview.
  @Builder
  private WorkRow(item: OvItem, chevron: boolean) {
    Row() {
      this.LeadingMark(item.session, item.isTask);
      Column({ space: 5 }) {
        Row({ space: 8 }) {
          Text(item.session.title)
            .fontSize(scaledFont(16.5, this.textStep()))
            .fontWeight(FontWeight.Medium)
            .fontColor(this.palette.ink)
            .maxLines(1)
            .wordBreak(WordBreak.BREAK_ALL)
            .textOverflow({ overflow: TextOverflow.Ellipsis })
            .layoutWeight(1);
          Text(item.bucket === 'running'
            ? this.elapsedSince(item.session.startedAt ?? item.session.updatedAt)
            : formatRelativeClock(item.session.updatedAt, this.strings))
            .fontSize(scaledFont(13.5, this.textStep()))
            .fontColor(this.palette.ink3)
            .maxLines(1);
          if (chevron) {
            KettuIcon({ icon: 'chevron-right', iconSize: 15, tint: this.palette.faint });
          }
        }
        .width('100%');

        Row({ space: 5 }) {
          ProjectIconMark({
            icon: item.session.scratch === true ? undefined : this.store.projectIconFor(item.session.hostId, item.session.projectPath),
            markSize: 12,
            fallbackKind: item.session.scratch === true || item.session.projectName.length === 0 ? 'dashed' : 'line',
            repo: this.store.projectIsRepo(item.session.hostId, item.session.projectPath),
            defaultIconTint: this.palette.ink3,
            palette: this.palette,
          });
          Text(`${item.session.scratch !== true && item.session.projectName.length > 0 ? item.session.projectName : this.strings.homeNoProject} · ${item.session.agentName}`)
            .fontSize(scaledFont(13.5, this.textStep()))
            .fontColor(this.palette.ink3)
            .maxLines(1)
            .textOverflow({ overflow: TextOverflow.Ellipsis })
            .layoutWeight(1);
        }
        .alignItems(VerticalAlign.Center)
        .width('100%');

        if (item.bucket === 'running') {
          this.StepChips(item);
        } else if (item.plan.length > 0) {
          this.PlanStepsRow(item);
        }

        if (item.prCount > 0 || item.artifactCount > 0 || item.subSessionCount > 0) {
          Row({ space: 6 }) {
            if (item.prCount > 0) {
              Row({ space: 4 }) {
                KettuIcon({ icon: 'pr', iconSize: 12, tint: this.palette.ok });
                Text(`${item.prCount}`)
                  .fontSize(scaledFont(11.5, this.textStep()))
                  .fontWeight(FontWeight.Medium)
                  .fontColor(this.palette.ok);
              }
              .padding({ left: 6, right: 6, top: 2, bottom: 2 })
              .borderRadius(7)
              .backgroundColor(this.palette.successTint);
            }
            if (item.artifactCount > 0) {
              Row({ space: 4 }) {
                KettuIcon({ icon: 'doc', iconSize: 12, tint: this.palette.control });
                Text(`${item.artifactCount}`)
                  .fontSize(scaledFont(11.5, this.textStep()))
                  .fontWeight(FontWeight.Medium)
                  .fontColor(this.palette.control);
              }
              .padding({ left: 6, right: 6, top: 2, bottom: 2 })
              .borderRadius(7)
              .backgroundColor(this.palette.controlTint);
            }
            if (item.subSessionCount > 0) {
              Row({ space: 4 }) {
                KettuIcon({ icon: 'subsession', iconSize: 12, tint: this.palette.ink2 });
                Text(`${item.subSessionCount}`)
                  .fontSize(scaledFont(11.5, this.textStep()))
                  .fontWeight(FontWeight.Medium)
                  .fontColor(this.palette.ink2);
              }
              .padding({ left: 6, right: 6, top: 2, bottom: 2 })
              .borderRadius(7)
              .backgroundColor(this.palette.subtle);
            }
          }
          .alignItems(VerticalAlign.Center);
        }

        if (item.summary.length > 0) {
          Text(item.summary)
            .fontSize(scaledFont(14.5, this.textStep()))
            .fontColor(item.bucket === 'needs' ? this.palette.att : this.palette.ink2)
            .maxLines(2)
            .textOverflow({ overflow: TextOverflow.Ellipsis });
        }
      }
      .layoutWeight(1)
      .alignItems(HorizontalAlign.Start)
      .margin({ left: 12 });
    }
    .width('100%')
    .alignItems(VerticalAlign.Top)
    .padding({ left: 20, right: 20, top: 12, bottom: 12 })
    .stateStyles({
      pressed: {
        .backgroundColor(this.palette.hover)
      },
    })
    .onClick(() => {
      this.openItem(item);
    });
  }

  // Green per-step check circles with the 全部完成 / n/m steps tally.
  @Builder
  private PlanStepsRow(item: OvItem) {
    Row({ space: 4 }) {
      ForEach(item.plan.slice(0, 5), (step: PlanStep) => {
        if (step.status === 'done') {
          KettuIcon({ icon: 'check-circle', iconSize: 16, tint: this.palette.ok });
        } else {
          Column()
            .width(16)
            .height(16)
            .borderRadius(8)
            .border({ width: 1.5, color: step.status === 'in_progress' ? this.palette.fox : this.palette.faint });
        }
      }, (step: PlanStep, idx: number) => `${idx}-${step.status}`);
      if (item.plan.length > 5) {
        Text(`+${item.plan.length - 5}`)
          .fontSize(scaledFont(12, this.textStep()))
          .fontColor(this.palette.ink3);
      }
      Text(item.planDone >= item.plan.length
        ? this.strings.ovAllDone
        : `${item.planDone}/${item.plan.length} ${this.strings.ovStepsSuffix}`)
        .fontSize(scaledFont(13, this.textStep()))
        .fontColor(item.planDone >= item.plan.length ? this.palette.ink3 : this.palette.ink2)
        .margin({ left: 4 });
    }
    .width('100%');
  }

  // Live step chips on running rows: the active step glows fox orange.
  @Builder
  private StepChips(item: OvItem) {
    Flex({ wrap: FlexWrap.Wrap }) {
      ForEach(item.chipSteps, (step: PlanStep) => {
        Text(step.title)
          .fontSize(scaledFont(12, this.textStep()))
          .fontColor(step.status === 'in_progress' ? this.palette.att : this.palette.ink3)
          .maxLines(1)
          .textOverflow({ overflow: TextOverflow.Ellipsis })
          .padding({ left: 8, right: 8, top: 3, bottom: 3 })
          .margin({ right: 6, bottom: 4 })
          .borderRadius(999)
          .backgroundColor(step.status === 'in_progress' ? this.palette.attTint : this.palette.subtle);
      }, (step: PlanStep, idx: number) => `${idx}-${step.status}-${step.title.length}`);
      if (item.plan.length > 2) {
        Text(`+${item.plan.length - 2}`)
          .fontSize(scaledFont(12, this.textStep()))
          .fontColor(this.palette.ink3)
          .padding({ left: 8, right: 8, top: 3, bottom: 3 })
          .margin({ bottom: 4 });
      }
    }
    .width('100%');
  }

  // Collapsed Inbox group row: 1 个运行中 + first title, expanding in place.
  @Builder
  private FoldRow(items: OvItem[], expanded: boolean, template: string, accent: string, onToggle: () => void) {
    Column() {
      Divider().color(this.palette.lineSubtle).strokeWidth(0.5).margin({ left: 20, right: 20 });
      Row({ space: 10 }) {
        Column().width(8).height(8).borderRadius(8 / 2).backgroundColor(accent);
        Text(fmt(template, items.length))
          .fontSize(scaledFont(16.5, this.textStep()))
          .fontWeight(FontWeight.Medium)
          .fontColor(this.palette.ink);
        Text(items[0].session.title)
          .fontSize(scaledFont(14.5, this.textStep()))
          .fontColor(this.palette.ink3)
          .maxLines(1)
          .textOverflow({ overflow: TextOverflow.Ellipsis })
          .layoutWeight(1);
        KettuIcon({ icon: expanded ? 'chevron-up' : 'chevron-down', iconSize: 15, tint: this.palette.faint });
      }
      .width('100%')
      .padding({ left: 20, right: 20, top: 13, bottom: 13 })
      .stateStyles({
        pressed: {
          .backgroundColor(this.palette.hover)
        },
      })
      .onClick(onToggle);
    }
    .width('100%');
  }

  // ---------------------------------------------------------------------------
  // Inbox: needs-you and ready rows open, running and stopped folded behind one row each.
  // ---------------------------------------------------------------------------

  @Builder
  private InboxContent(items: OvItem[]) {
    List() {
      this.InboxGroups(items);
    }
    .layoutWeight(1)
    .width('100%')
    .scrollBar(BarState.Off)
    .edgeEffect(EdgeEffect.Spring)
    .contentEndOffset(CAPSULE_SPACE);
  }

  @Builder
  private InboxGroups(items: OvItem[]) {
    if (this.inBucket(items, 'needs').length === 0 && this.inBucket(items, 'ready').length === 0) {
      ListItem() {
        Row({ space: 12 }) {
          Stack() {
            KettuIcon({ icon: 'check', iconSize: 17, tint: this.palette.success });
          }
          .width(36)
          .height(36)
          .borderRadius(18)
          .backgroundColor(this.palette.successTint);
          Column({ space: 2 }) {
            Text(this.strings.ovCaughtUpTitle)
              .fontSize(scaledFont(15.5, this.textStep()))
              .fontWeight(FontWeight.Medium)
              .fontColor(this.palette.ink);
            Text(this.strings.ovCaughtUpBody)
              .fontSize(scaledFont(13, this.textStep()))
              .fontColor(this.palette.ink3);
          }
          .layoutWeight(1)
          .alignItems(HorizontalAlign.Start);
        }
        .width('100%')
        .padding({ left: 20, right: 20, top: 14, bottom: 14 });
      }
    }

    this.InboxSection(this.inBucket(items, 'needs'), this.strings.ovNeedsYou, this.palette.limitWarn);
    this.InboxSection(this.inBucket(items, 'ready'), this.strings.ovReady, this.palette.ok);

    if (this.inBucket(items, 'running').length > 0) {
      ListItem() {
        this.FoldRow(this.inBucket(items, 'running'), this.runningExpanded, this.strings.ovCollapsedRunning, this.palette.fox, () => {
          this.runningExpanded = !this.runningExpanded;
        });
      }
      if (this.runningExpanded) {
        ForEach(this.inBucket(items, 'running'), (item: OvItem) => {
          ListItem() {
            this.WorkRow(item, true);
          }
        }, (item: OvItem) => `run-${item.session.id}`);
      }
    }

    if (this.inBucket(items, 'stopped').length > 0) {
      ListItem() {
        this.FoldRow(this.inBucket(items, 'stopped'), this.stoppedExpanded, this.strings.ovCollapsedStopped, this.palette.ink3, () => {
          this.stoppedExpanded = !this.stoppedExpanded;
        });
      }
      if (this.stoppedExpanded) {
        ForEach(this.inBucket(items, 'stopped'), (item: OvItem) => {
          ListItem() {
            this.WorkRow(item, true);
          }
        }, (item: OvItem) => `stop-${item.session.id}`);
      }
    }
  }

  @Builder
  private InboxSection(items: OvItem[], title: string, dotColor: string) {
    if (items.length > 0) {
      ListItemGroup({ header: this.SectionLabel(title, items.length, dotColor) }) {
        ForEach(items, (item: OvItem) => {
          ListItem() {
            this.WorkRow(item, true);
          }
        }, (item: OvItem) => item.session.id);
      }
    }
  }

  // ---------------------------------------------------------------------------
  // Flow: filter chips on top, every bucket expanded as report rows.
  // ---------------------------------------------------------------------------

  @Builder
  private FlowContent(items: OvItem[]) {
    Column() {
      this.FilterChips(items);
      List() {
        // Filter branches are structural ifs reading this.filter directly: argument-position
        // state reads do not register subscriptions in ArkUI state V1.
        if (this.filter === 'all' || this.filter === 'needs') {
          this.FlowSection(this.inBucket(items, 'needs'), this.strings.ovNeedsYou, this.palette.limitWarn);
        }
        if (this.filter === 'all' || this.filter === 'ready') {
          this.FlowSection(this.inBucket(items, 'ready'), this.strings.ovReady, this.palette.ok);
        }
        if (this.filter === 'all' || this.filter === 'running') {
          this.FlowSection(this.inBucket(items, 'running'), this.strings.ovRunning, this.palette.fox);
        }
        if (this.filter === 'all' || this.filter === 'stopped') {
          this.FlowSection(this.inBucket(items, 'stopped'), this.strings.ovStopped, this.palette.ink3);
        }
      }
      .layoutWeight(1)
      .width('100%')
      .scrollBar(BarState.Off)
      .edgeEffect(EdgeEffect.Spring)
      .contentEndOffset(CAPSULE_SPACE);
    }
    .layoutWeight(1)
    .width('100%');
  }

  @Builder
  private FlowSection(items: OvItem[], title: string, dotColor: string) {
    if (items.length > 0) {
      ListItemGroup({ header: this.SectionLabel(title, items.length, dotColor) }) {
        ForEach(items, (item: OvItem) => {
          ListItem() {
            this.WorkRow(item, false);
          }
        }, (item: OvItem) => item.session.id);
      }
    }
  }

  @Builder
  private FilterChips(items: OvItem[]) {
    // Chips wrap onto a second row when narrow instead of scrolling horizontally:
    // on this API level horizontal scroll containers swallow their children's clicks.
    Flex({ wrap: FlexWrap.Wrap }) {
      this.Chip(this.strings.ovChipAll, items.length, '', 'all');
      this.Chip(this.strings.ovReady, this.inBucket(items, 'ready').length, this.palette.ok, 'ready');
      this.Chip(this.strings.ovNeedsYou, this.inBucket(items, 'needs').length, this.palette.limitWarn, 'needs');
      this.Chip(this.strings.ovRunning, this.inBucket(items, 'running').length, this.palette.attDot, 'running');
      this.Chip(this.strings.ovStopped, this.inBucket(items, 'stopped').length, this.palette.ink3, 'stopped');
    }
    .width('100%')
    .padding({ left: 16, right: 16, top: 4, bottom: 8 });
  }

  // The selected look branches structurally on this.filter inside the chip itself:
  // ternaries in builder arguments freeze their value at first render in ArkUI state V1.
  @Builder
  private Chip(label: string, count: number, dotColor: string, key: OvFilter) {
    Row({ space: 5 }) {
      if (dotColor.length > 0) {
        Column().width(7).height(7).borderRadius(7 / 2).backgroundColor(dotColor);
      }
      Text(label)
        .fontSize(scaledFont(14, this.textStep()))
        .fontColor(this.filter === key ? this.palette.onFill : this.palette.ink);
      Text(`${count}`)
        .fontSize(scaledFont(13, this.textStep()))
        .fontColor(this.filter === key ? this.palette.onFill : this.palette.ink3)
        .opacity(this.filter === key ? 0.78 : 1);
    }
    .padding({ left: 12, right: 12, top: 7, bottom: 7 })
    .margin({ right: 8, bottom: 8 })
    .borderRadius(999)
    .backgroundColor(this.filter === key ? this.palette.inkFill : this.palette.subtle)
    .onClick(() => {
      this.filter = key;
    });
  }

  // ---------------------------------------------------------------------------
  // Timeline: the same buckets laid over a shared two-hour clock.
  // ---------------------------------------------------------------------------

  @Builder
  private TimelineContent(items: OvItem[]) {
    Column() {
      this.FilterChips(items);
      this.TimeRuler();
      List() {
        if (this.filter === 'all' || this.filter === 'needs') {
          this.TimelineSection(this.inBucket(items, 'needs'), this.strings.ovNeedsYou, this.palette.limitWarn);
        }
        if (this.filter === 'all' || this.filter === 'ready') {
          this.TimelineSection(this.inBucket(items, 'ready'), this.strings.ovReady, this.palette.ok);
        }
        if (this.filter === 'all' || this.filter === 'running') {
          this.TimelineSection(this.inBucket(items, 'running'), this.strings.ovRunning, this.palette.fox);
        }
        if (this.filter === 'all' || this.filter === 'stopped') {
          this.TimelineSection(this.inBucket(items, 'stopped'), this.strings.ovStopped, this.palette.ink3);
        }
      }
      .layoutWeight(1)
      .width('100%')
      .scrollBar(BarState.Off)
      .edgeEffect(EdgeEffect.Spring)
      .contentEndOffset(CAPSULE_SPACE);
    }
    .layoutWeight(1)
    .width('100%');
  }

  @Builder
  private TimeRuler() {
    Row() {
      Column().layoutWeight(1);
      Column() {
        Text(clockOf(Date.now() - 90 * 60 * 1000))
          .fontSize(scaledFont(12, this.textStep()))
          .fontColor(this.palette.ink3);
      }
      .layoutWeight(1)
      .alignItems(HorizontalAlign.End);
      Column() {
        Text(clockOf(Date.now() - 60 * 60 * 1000))
          .fontSize(scaledFont(12, this.textStep()))
          .fontColor(this.palette.ink3);
      }
      .layoutWeight(1)
      .alignItems(HorizontalAlign.End);
      Column() {
        Text(clockOf(Date.now() - 30 * 60 * 1000))
          .fontSize(scaledFont(12, this.textStep()))
          .fontColor(this.palette.ink3);
      }
      .layoutWeight(1)
      .alignItems(HorizontalAlign.End);
      Column() {
        Text(this.strings.ovNow)
          .fontSize(scaledFont(12, this.textStep()))
          .fontWeight(FontWeight.Medium)
          .fontColor(this.palette.fox);
      }
      .layoutWeight(1)
      .alignItems(HorizontalAlign.End);
    }
    .width('100%')
    .padding({ left: 20, right: 20, bottom: 6 });
  }

  @Builder
  private TimelineSection(items: OvItem[], title: string, dotColor: string) {
    if (items.length > 0) {
      ListItemGroup({ header: this.SectionLabel(title, items.length, dotColor) }) {
        ForEach(items, (item: OvItem) => {
          ListItem() {
            this.TimelineRow(item);
          }
        }, (item: OvItem) => item.session.id);
      }
    }
  }

  @Builder
  private TimelineRow(item: OvItem) {
    Column({ space: 7 }) {
      Row({ space: 10 }) {
        AgentBubble({
          agentId: item.session.agentId,
          agentName: item.session.agentName,
          isDark: this.isDark,
          bubbleColor: this.palette.subtle,
          ink: this.palette.ink,
          bubbleSize: 28,
        });
        Text(item.session.title)
          .fontSize(scaledFont(15.5, this.textStep()))
          .fontWeight(FontWeight.Medium)
          .fontColor(this.palette.ink)
          .maxLines(1)
          .wordBreak(WordBreak.BREAK_ALL)
          .textOverflow({ overflow: TextOverflow.Ellipsis })
          .layoutWeight(1);
        Text(formatRelativeClock(item.session.updatedAt, this.strings))
          .fontSize(scaledFont(13, this.textStep()))
          .fontColor(this.palette.ink3)
          .maxLines(1);
      }
      .width('100%');

      this.TimelineBar(item);
    }
    .width('100%')
    .alignItems(HorizontalAlign.Start)
    .padding({ left: 20, right: 20, top: 9, bottom: 9 })
    .stateStyles({
      pressed: {
        .backgroundColor(this.palette.hover)
      },
    })
    .onClick(() => {
      this.openItem(item);
    });
  }

  // shortcut: waiting bars are solid amber rather than the reference's hatched stripes;
  // revisit if the hatched look is ever missed.
  @Builder
  private TimelineBar(item: OvItem) {
    if (this.barOutsideWindow(item)) {
      Row() {
        Text(this.strings.ovEarlierWindow)
          .fontSize(scaledFont(11.5, this.textStep()))
          .fontColor(this.palette.faint)
          .maxLines(1);
      }
      .width('100%')
      .height(14)
      .borderRadius(7)
      .justifyContent(FlexAlign.Center)
      .backgroundColor(this.palette.subtle);
    } else {
      Stack() {
        Row()
          .width('100%')
          .height(18)
          .borderRadius(6)
          .backgroundColor(this.palette.subtle);
        Row() {
          if (this.barStartWeight(item) > 0.02) {
            Blank().layoutWeight(this.barStartWeight(item));
          }
          Column()
            .layoutWeight(this.barMiddleWeight(item))
            .height('100%')
            .borderRadius(5)
            .backgroundColor(this.barColor(item));
          if (this.barEndWeight(item) > 0.02) {
            Blank().layoutWeight(this.barEndWeight(item));
          }
        }
        .width('100%')
        .height(18)
        .padding({ top: 2, bottom: 2 });
        this.GridLines();
        Row() {
          Blank().layoutWeight(1);
          Column().width(2).height('100%').backgroundColor(this.palette.fox);
        }
        .width('100%')
        .height(18)
        .hitTestBehavior(HitTestMode.None);
      }
      .width('100%')
      .height(18)
      .clip(true)
      .borderRadius(6);
    }
  }

  @Builder
  private GridLines() {
    Row() {
      Blank().layoutWeight(1);
      Column().width(1).height('100%').backgroundColor(this.palette.lineSubtle);
      Blank().layoutWeight(1);
      Column().width(1).height('100%').backgroundColor(this.palette.lineSubtle);
      Blank().layoutWeight(1);
      Column().width(1).height('100%').backgroundColor(this.palette.lineSubtle);
      Blank().layoutWeight(1);
    }
    .width('100%')
    .height(18)
    .hitTestBehavior(HitTestMode.None);
  }

  private barColor(item: OvItem): string {
    if (item.bucket === 'running') {
      return this.palette.fox;
    }
    if (item.bucket === 'needs') {
      return this.palette.limitWarn;
    }
    if (item.bucket === 'ready') {
      return this.palette.ok;
    }
    return item.session.phase === 'error' ? this.palette.dangerStrong : this.palette.faint;
  }

  private barEndTs(item: OvItem): number {
    const startTs = item.session.startedAt ?? item.session.updatedAt;
    if (item.bucket === 'running' || item.bucket === 'needs') {
      return Date.now();
    }
    return Math.max(item.session.updatedAt, startTs + 120 * 1000);
  }

  private barOutsideWindow(item: OvItem): boolean {
    return this.barEndTs(item) <= Date.now() - TIMELINE_WINDOW_MS;
  }

  private barStartRatio(item: OvItem): number {
    const windowStart = Date.now() - TIMELINE_WINDOW_MS;
    const startTs = item.session.startedAt ?? item.session.updatedAt;
    return Math.max(0, Math.min(0.94, (startTs - windowStart) / TIMELINE_WINDOW_MS));
  }

  private barEndRatio(item: OvItem): number {
    const windowStart = Date.now() - TIMELINE_WINDOW_MS;
    return Math.max(this.barStartRatio(item) + 0.04, Math.min(1, (this.barEndTs(item) - windowStart) / TIMELINE_WINDOW_MS));
  }

  private barStartWeight(item: OvItem): number {
    return this.barStartRatio(item);
  }

  private barMiddleWeight(item: OvItem): number {
    return this.barEndRatio(item) - this.barStartRatio(item);
  }

  private barEndWeight(item: OvItem): number {
    return 1 - this.barEndRatio(item);
  }

  // ---------------------------------------------------------------------------
  // Empty state & floating mode capsule
  // ---------------------------------------------------------------------------

  @Builder
  private EmptyState() {
    Column({ space: 10 }) {
      KettuIcon({ icon: 'overview', iconSize: 34, tint: this.palette.faint });
      Text(this.strings.ovEmptyTitle)
        .fontSize(scaledFont(16, this.textStep()))
        .fontWeight(FontWeight.Medium)
        .fontColor(this.palette.ink2)
        .textAlign(TextAlign.Center);
      Text(this.strings.ovEmptyBody)
        .fontSize(scaledFont(13.5, this.textStep()))
        .fontColor(this.palette.ink3)
        .textAlign(TextAlign.Center);
    }
    .layoutWeight(1)
    .width('100%')
    .justifyContent(FlexAlign.Center)
    .padding({ left: 32, right: 32, bottom: 84 });
  }

  @Builder
  private ModeCapsule(needsCount: number) {
    Row({ space: 2 }) {
      this.ModeTab('inbox', this.strings.ovModeInbox, needsCount);
      this.ModeTab('flow', this.strings.ovModeFlow, needsCount);
      this.ModeTab('timeline', this.strings.ovModeTimeline, needsCount);
    }
    .padding(4)
    .borderRadius(999)
    .backgroundBlurStyle(BlurStyle.COMPONENT_ULTRA_THICK, glassBlurOptions(this.isDark, this.palette.tray))
    .border({ width: 0.5, color: this.palette.line })
    .shadow({ radius: 12, color: this.isDark ? '#44000000' : '#14000000', offsetY: 2 })
    .margin({ bottom: 14 });
  }

  @Builder
  private ModeTab(tab: OvMode, label: string, needsCount: number) {
    Row({ space: 5 }) {
      Text(label)
        .fontSize(scaledFont(14.5, this.textStep()))
        .fontWeight(this.mode === tab ? FontWeight.Medium : FontWeight.Normal)
        .fontColor(this.mode === tab ? this.palette.ink : this.palette.ink3);
      if (tab === 'inbox' && needsCount > 0) {
        Text(`${needsCount}`)
          .fontSize(scaledFont(11, this.textStep()))
          .fontColor(Color.White)
          .padding({ left: 5, right: 5, top: 1, bottom: 1 })
          .borderRadius(999)
          .backgroundColor(this.palette.attDot);
      }
    }
    .padding({ left: 18, right: 18, top: 9, bottom: 9 })
    .borderRadius(999)
    .backgroundColor(this.mode === tab ? this.palette.card : Color.Transparent)
    .shadow(this.mode === tab
      ? { radius: 6, color: this.isDark ? '#33000000' : '#0F000000', offsetY: 1 }
      : { radius: 0, color: Color.Transparent })
    .onClick(() => {
      this.mode = tab;
    });
  }
}
