// Overview screen: one work list across every paired computer in three switchable presentations —
// Inbox (one row per waiting request with filter chips, in-place RequestSheet answering, and batch
// safe-permission approval; ready rows open their detail page; running/stopped folded away),
// Flow (status filter chips + report cards), and Timeline (last two hours on a shared clock).

import { ComponentContent } from '@kit.ArkUI';
import { BOTTOM_INSET_KEY } from '../entryability/EntryAbility';
import type { HdsNavigationMenuContentOptions } from '@kit.UIDesignKit';
import {
  buildHomeGroups,
  buildOverviewFacts,
  buildOverviewRows,
  canBatchSelectRequest,
  countInboxFilterCategories,
  formatWaitingDuration,
  inboxFilterMatches,
  inboxNeedCategoryOf,
  resolveBatchPermissionTarget,
  runBatchPermissionResponses,
  summarizeSessionReply,
  workflowLocaleName,
} from '@kettu/kit';
import type {
  BatchPermissionTarget,
  HomeNode,
  HostSummary,
  InboxFilterCounts,
  InboxNeedCategory,
  InboxNeedFilter,
  OverviewRowModel,
  OverviewStep,
  PlanStep,
  SessionSummary,
  ThreadEntry,
} from '@kettu/kit';
import {
  APPEARANCE_KEY_OVERVIEW_MODE,
  loadStoredStringPref,
  writeAppearancePref,
} from '../state/AppearancePrefs';
import type { AppStore } from '../state/AppStore';
import type { NeedItem } from '../state/RequestStore';
import type { ThemePalette } from '../theme/Palette';
import { projectStrings } from '../theme/ProjectStrings';
import { requestStrings } from '../theme/RequestStrings';
import type { KettuStrings } from '../theme/Strings';
import { MONO_FONT_FAMILY, scaledFont } from '../theme/Typography';
import { AgentBubble } from '../components/AgentMark';
import { HostIcon } from '../components/HostIcon';
import { KettuIcon } from '../components/KettuIcon';
import { PageTitleBar } from '../components/PageTitleBar';
import { ProjectIconMark } from '../components/ProjectIconMark';
import { NeedSourceMark } from '../components/RequestBar';
import { inboxRequestKindInfo, inboxRequestRowTitle } from '../components/RequestCopy';
import type { InboxRequestKindInfo, InboxRequestRowTitle } from '../components/RequestCopy';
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

function parseStoredMode(raw: string): OvMode {
  if (raw === 'flow' || raw === 'timeline' || raw === 'inbox') {
    return raw;
  }
  return 'inbox';
}

const TIMELINE_WINDOW_MS: number = 2 * 3600 * 1000;
const READY_WINDOW_MS: number = 24 * 3600 * 1000;
// Room the scrolling lists keep clear below their last row for the floating mode or batch bar.
const CAPSULE_SPACE: number = 96;

// Backdrop blur for floating chrome (rule: docs/architecture.md "Liquid glass material").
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
  @StorageProp(BOTTOM_INSET_KEY) bottomInset: number = 0;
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
  @State inboxFilter: InboxNeedFilter = 'all';
  @State selecting: boolean = false;
  @State selectedIds: string[] = [];
  @State batchBusy: boolean = false;
  @State batchFailures: Record<string, string> = {};
  @State runningExpanded: boolean = false;
  @State stoppedExpanded: boolean = false;

  aboutToAppear(): void {
    this.mode = parseStoredMode(loadStoredStringPref(APPEARANCE_KEY_OVERVIEW_MODE, ''));
    this.store.refreshPendingAsks();
    const scope = this.store.selectedHostId;
    const allSessions = this.store.sessions
      .concat(this.store.subSessions)
      .concat(this.store.taskSessions)
      .concat(this.store.botSessions);
    for (let i = 0; i < allSessions.length; i++) {
      const s = allSessions[i];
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

  private switchMode(tab: OvMode): void {
    this.mode = tab;
    writeAppearancePref(APPEARANCE_KEY_OVERVIEW_MODE, tab);
    if (tab !== 'inbox' && this.selecting) {
      this.exitSelection();
    }
  }

  private exitSelection(): void {
    this.selecting = false;
    this.selectedIds = [];
  }

  private collectInboxNeeds(): NeedItem[] {
    const scope = this.store.selectedHostId;
    return scope !== null
      ? this.store.globalNeedItems([scope])
      : this.store.globalNeedItems();
  }

  private inboxFilterCounts(allNeeds: NeedItem[]): InboxFilterCounts {
    const cats: InboxNeedCategory[] = [];
    for (let i = 0; i < allNeeds.length; i++) {
      const it = allNeeds[i];
      cats.push(inboxNeedCategoryOf(it.request, it.session?.needsYouReason));
    }
    return countInboxFilterCategories(cats);
  }

  private filterInboxNeeds(allNeeds: NeedItem[]): NeedItem[] {
    if (this.inboxFilter === 'all') return allNeeds;
    return allNeeds.filter((item: NeedItem): boolean =>
      inboxFilterMatches(inboxNeedCategoryOf(item.request, item.session?.needsYouReason), this.inboxFilter));
  }

  private safePermissionIds(list: NeedItem[]): string[] {
    const ids: string[] = [];
    for (let i = 0; i < list.length; i++) {
      const item = list[i];
      if (canBatchSelectRequest(item.request, item.hostOnline)) {
        ids.push(item.id);
      }
    }
    return ids;
  }

  private effectiveSelectedIds(visibleNeeds: NeedItem[]): string[] {
    if (this.selectedIds.length === 0) return [];
    const safeSet = new Set<string>(this.safePermissionIds(visibleNeeds));
    const out: string[] = [];
    for (let i = 0; i < this.selectedIds.length; i++) {
      const id = this.selectedIds[i];
      if (safeSet.has(id)) out.push(id);
    }
    return out;
  }

  private isRowSelected(id: string): boolean {
    return this.selectedIds.includes(id);
  }

  private toggleRowSelection(item: NeedItem): void {
    if (!canBatchSelectRequest(item.request, item.hostOnline)) return;
    if (this.isRowSelected(item.id)) {
      this.selectedIds = this.selectedIds.filter((x: string): boolean => x !== item.id);
    } else {
      this.selectedIds = this.selectedIds.concat([item.id]);
    }
  }

  private selectAllSafe(visibleNeeds: NeedItem[]): void {
    const safeIds = this.safePermissionIds(visibleNeeds);
    if (safeIds.length === 0) return;
    const currentEffective = this.effectiveSelectedIds(visibleNeeds);
    if (currentEffective.length === safeIds.length) {
      this.selectedIds = [];
    } else {
      this.selectedIds = safeIds;
    }
  }

  private async runBatchAction(mode: 'allow_once' | 'deny', visibleNeeds: NeedItem[]): Promise<void> {
    if (this.batchBusy) return;
    const picked = new Set<string>(this.effectiveSelectedIds(visibleNeeds));
    if (picked.size === 0) return;

    const targets: BatchPermissionTarget[] = [];
    const itemById = new Map<string, NeedItem>();
    for (let i = 0; i < visibleNeeds.length; i++) {
      const item = visibleNeeds[i];
      if (!picked.has(item.id)) continue;
      const target = resolveBatchPermissionTarget(item.id, item.sessionId, item.request, item.hostOnline, mode);
      if (target !== undefined) {
        targets.push(target);
        itemById.set(item.id, item);
      }
    }
    if (targets.length === 0) return;

    this.batchBusy = true;
    try {
      const outcome = await runBatchPermissionResponses(
        targets,
        mode,
        async (sessionId: string, requestId: string, optionId: string): Promise<string | undefined> =>
          this.store.resolvePermissionWithReason(sessionId, requestId, optionId),
      );
      if (!outcome.verified) return;

      const succeededSet = new Set<string>(outcome.succeededIds);
      const nextFailures: Record<string, string> = {};
      const prevKeys = Object.keys(this.batchFailures);
      for (let i = 0; i < prevKeys.length; i++) {
        const k = prevKeys[i];
        if (!succeededSet.has(k)) {
          nextFailures[k] = this.batchFailures[k];
        }
      }
      for (let i = 0; i < outcome.succeededIds.length; i++) {
        const id = outcome.succeededIds[i];
        const answered = itemById.get(id);
        if (answered !== undefined && answered.sessionId !== undefined) {
          this.store.markRequestAnsweredOptimistically(answered.sessionId, answered.request?.id);
        }
      }
      const failKeys = Object.keys(outcome.failures);
      for (let i = 0; i < failKeys.length; i++) {
        const id = failKeys[i];
        nextFailures[id] = outcome.failures[id];
      }
      this.batchFailures = nextFailures;
      this.exitSelection();
      this.store.refreshPendingAsks();
    } finally {
      this.batchBusy = false;
    }
  }

  private openInboxRequest(item: NeedItem): void {
    this.store.openRequestSheet(item.id, this.store.selectedHostId, this.inboxFilter);
  }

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
        this.exitSelection();
      },
    }];
    this.store.hosts.forEach((host: HostSummary) => {
      items.push({
        value: (this.store.selectedHostId === host.id ? '✓ ' : '') + host.name,
        action: () => {
          this.store.selectedHostId = host.id;
          this.exitSelection();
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

  private titleBarMenu(): HdsNavigationMenuContentOptions | undefined {
    if (this.selecting) return undefined;
    return {
      value: [{
        content: {
          icon: $r('sys.symbol.more'),
          label: this.strings.ovMore,
          componentId: 'ovHostScope',
          action: (): void => this.openHostMenu(),
        },
      }],
    };
  }

  private titleText(selectedCount: number): string {
    if (this.selecting && this.mode === 'inbox') {
      if (selectedCount > 0) {
        return projectStrings(this.strings.language).nSelected.replace('{n}', String(selectedCount));
      }
      return requestStrings(this.strings.language).inboxSelect;
    }
    return this.strings.navOverview;
  }

  build() {
    this.Body(this.collectItems(), this.collectInboxNeeds());
  }

  @Builder
  private Body(items: OvItem[], allNeeds: NeedItem[]) {
    Stack({ alignContent: Alignment.Bottom }) {
      Column() {
        Stack({ alignContent: Alignment.End }) {
          PageTitleBar({
            title: this.titleText(this.effectiveSelectedIds(this.filterInboxNeeds(allNeeds)).length),
            backLabel: this.selecting ? requestStrings(this.strings.language).cancel : this.strings.back,
            palette: this.palette,
            isDark: this.isDark,
            textStep: this.store.textSizeIndex,
            menu: this.titleBarMenu(),
            onBack: () => {
              if (this.selecting) {
                this.exitSelection();
              } else {
                this.onBack();
              }
            },
          });

          if (this.mode === 'inbox' && this.selecting) {
            Row() {
              Text(requestStrings(this.strings.language).cancel)
                .fontSize(scaledFont(13.5, this.textStep()))
                .fontWeight(FontWeight.Medium)
                .fontColor(this.palette.ink);
            }
            .height(32)
            .padding({ left: 12, right: 12 })
            .borderRadius(16)
            .clip(true)
            .backgroundBlurStyle(BlurStyle.COMPONENT_REGULAR, glassBlurOptions(this.isDark, this.palette.card))
            .border({ width: 0.5, color: this.palette.line })
            .margin({ right: 16 })
            .onClick((): void => this.exitSelection());
          } else if (this.mode === 'inbox' && allNeeds.length > 0) {
            Row() {
              Text(requestStrings(this.strings.language).inboxSelect)
                .fontSize(scaledFont(13.5, this.textStep()))
                .fontWeight(FontWeight.Medium)
                .fontColor(this.palette.ink);
            }
            .height(32)
            .padding({ left: 12, right: 12 })
            .borderRadius(16)
            .clip(true)
            .backgroundBlurStyle(BlurStyle.COMPONENT_REGULAR, glassBlurOptions(this.isDark, this.palette.card))
            .border({ width: 0.5, color: this.palette.line })
            .margin({ right: 64 })
            .onClick((): void => {
              this.selecting = true;
              this.selectedIds = [];
            });
          }
        }
        .width('100%');

        if (items.length === 0 && allNeeds.length === 0) {
          this.EmptyState();
        } else if (this.mode === 'inbox') {
          this.InboxContent(items, allNeeds);
        } else if (this.mode === 'flow') {
          this.FlowContent(items);
        } else {
          this.TimelineContent(items);
        }
      }
      .width('100%')
      .height('100%');

      if (this.mode === 'inbox' && this.selecting) {
        if (this.effectiveSelectedIds(this.filterInboxNeeds(allNeeds)).length > 0) {
          this.BatchActionBar(this.filterInboxNeeds(allNeeds));
        }
      } else {
        this.ModeCapsule(allNeeds.length);
      }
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
  private InboxNeedsHeader(filteredNeeds: NeedItem[]) {
    Row({ space: 6 }) {
      Column().width(7).height(7).borderRadius(7 / 2).backgroundColor(this.palette.attDot);
      Text(this.strings.ovNeedsYou)
        .fontSize(scaledFont(14, this.textStep()))
        .fontColor(this.palette.ink3);
      Text(`${filteredNeeds.length}`)
        .fontSize(scaledFont(14, this.textStep()))
        .fontColor(this.palette.faint);
      Blank();
      if (this.selecting && this.safePermissionIds(filteredNeeds).length > 0) {
        Text(requestStrings(this.strings.language).selectAllSafePermissions)
          .fontSize(scaledFont(13, this.textStep()))
          .fontWeight(FontWeight.Medium)
          .fontColor(this.palette.control)
          .maxLines(1)
          .onClick((): void => this.selectAllSafe(filteredNeeds));
      }
    }
    .width('100%')
    .alignItems(VerticalAlign.Center)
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
  // Inbox: per-waiting-request Needs you rows + scrollable filter chips,
  // ready rows open detail pages, running/stopped stay folded.
  // ---------------------------------------------------------------------------

  private rowTitleFor(item: NeedItem): InboxRequestRowTitle {
    const askState = item.sessionId !== undefined ? this.store.pendingAsksBySession[item.sessionId] : undefined;
    const taskView = item.task !== undefined ? this.store.taskViewFor(item.hostId, item.task.id) : undefined;
    return inboxRequestRowTitle(item, askState, taskView, this.strings.language);
  }

  private rowKindFor(item: NeedItem): InboxRequestKindInfo {
    return inboxRequestKindInfo(item, this.strings.language);
  }

  private showHostPillInInbox(): boolean {
    return this.store.selectedHostId === null && this.store.hosts.length > 1;
  }

  private failureFor(id: string): string {
    return this.batchFailures[id] ?? '';
  }

  @Builder
  private InboxFilterChips(counts: InboxFilterCounts) {
    // Horizontal List avoids Scroll's tap-swallowing issue while remaining horizontally scrollable.
    List({ space: 8 }) {
      ListItem() {
        this.InboxChip(requestStrings(this.strings.language).filterAll, counts.all, 'all');
      }
      ListItem() {
        this.InboxChip(requestStrings(this.strings.language).filterPermissions, counts.permissions, 'permissions');
      }
      ListItem() {
        this.InboxChip(requestStrings(this.strings.language).filterQuestions, counts.questions, 'questions');
      }
      ListItem() {
        this.InboxChip(requestStrings(this.strings.language).filterPlans, counts.plans, 'plans');
      }
    }
    .listDirection(Axis.Horizontal)
    .scrollBar(BarState.Off)
    .edgeEffect(EdgeEffect.Spring)
    .width('100%')
    .height(44)
    .padding({ left: 16, right: 16, top: 4, bottom: 4 });
  }

  @Builder
  private InboxChip(label: string, count: number, key: InboxNeedFilter) {
    Row({ space: 5 }) {
      Text(label)
        .fontSize(scaledFont(13.5, this.textStep()))
        .fontWeight(this.inboxFilter === key ? FontWeight.Medium : FontWeight.Normal)
        .fontColor(this.inboxFilter === key ? this.palette.onFill : this.palette.ink);
      Text(`${count}`)
        .fontSize(scaledFont(12.5, this.textStep()))
        .fontColor(this.inboxFilter === key ? this.palette.onFill : this.palette.ink3)
        .opacity(this.inboxFilter === key ? 0.78 : 1);
    }
    .padding({ left: 12, right: 12, top: 6, bottom: 6 })
    .borderRadius(999)
    .backgroundColor(this.inboxFilter === key ? this.palette.inkFill : this.palette.subtle)
    .onClick((): void => {
      this.inboxFilter = key;
    });
  }

  @Builder
  private InboxRequestRow(item: NeedItem, title: InboxRequestRowTitle, kindInfo: InboxRequestKindInfo, eligible: boolean) {
    Row({ space: 10 }) {
      if (this.selecting) {
        if (eligible && this.isRowSelected(item.id)) {
          Stack({ alignContent: Alignment.Center }) {
            KettuIcon({ icon: 'check', iconSize: 12, tint: '#FFFFFF' });
          }
          .width(22)
          .height(22)
          .borderRadius(11)
          .backgroundColor(this.palette.control)
          .margin({ top: 6 });
        } else if (eligible) {
          Column()
            .width(22)
            .height(22)
            .borderRadius(11)
            .border({ width: 1.5, color: this.palette.lineStrong })
            .margin({ top: 6 });
        } else {
          Column()
            .width(22)
            .height(22)
            .borderRadius(11)
            .border({ width: 1.5, color: this.palette.disabled })
            .backgroundColor(this.palette.subtle)
            .opacity(0.45)
            .margin({ top: 6 });
        }
      }

      NeedSourceMark({
        store: this.store,
        item,
        markSize: 34,
        palette: this.palette,
        isDark: this.isDark,
        showAskDot: !this.selecting,
        ringColor: this.palette.app,
      });

      Column({ space: 4 }) {
        Row({ space: 8 }) {
          if (title.mono) {
            Text(title.text)
              .fontSize(scaledFont(14.5, this.textStep()))
              .fontFamily(MONO_FONT_FAMILY)
              .fontWeight(FontWeight.Medium)
              .fontColor(this.palette.ink)
              .maxLines(1)
              .textOverflow({ overflow: TextOverflow.Ellipsis })
              .layoutWeight(1);
          } else {
            Text(title.text)
              .fontSize(scaledFont(15.5, this.textStep()))
              .fontWeight(FontWeight.Medium)
              .fontColor(this.palette.ink)
              .maxLines(1)
              .wordBreak(WordBreak.BREAK_ALL)
              .textOverflow({ overflow: TextOverflow.Ellipsis })
              .layoutWeight(1);
          }

          Text(formatWaitingDuration(item.askedAt, Date.now(), this.strings.language === 'zh-CN'))
            .fontSize(scaledFont(12.5, this.textStep()))
            .fontColor(this.palette.ink3)
            .maxLines(1);
        }
        .width('100%')
        .alignItems(VerticalAlign.Center);

        Row({ space: 6 }) {
          Row({ space: 0 }) {
            Text(kindInfo.label)
              .fontSize(scaledFont(13, this.textStep()))
              .fontWeight(kindInfo.destructive ? FontWeight.Medium : FontWeight.Normal)
              .fontColor(kindInfo.destructive ? this.palette.dangerStrong : this.palette.ink3)
              .maxLines(1)
              .flexShrink(0);

            if (item.title.length > 0) {
              Text(` · ${item.title}`)
                .fontSize(scaledFont(13, this.textStep()))
                .fontColor(this.palette.ink3)
                .maxLines(1)
                .textOverflow({ overflow: TextOverflow.Ellipsis })
                .layoutWeight(1);
            }
          }
          .alignItems(VerticalAlign.Center)
          .layoutWeight(1);

          if (this.showHostPillInInbox()) {
            Row({ space: 3.5 }) {
              HostIcon({
                platform: item.hostPlatform,
                iconSize: 11,
                tint: this.palette.faint,
              });
              Text(item.hostName)
                .fontSize(scaledFont(11.5, this.textStep()))
                .fontColor(this.palette.faint)
                .maxLines(1)
                .constraintSize({ maxWidth: 108 })
                .textOverflow({ overflow: TextOverflow.Ellipsis });
            }
            .alignItems(VerticalAlign.Center)
            .flexShrink(0);
          }
        }
        .width('100%')
        .alignItems(VerticalAlign.Center);

        if (this.failureFor(item.id).length > 0) {
          Text(this.failureFor(item.id))
            .fontSize(scaledFont(12, this.textStep()))
            .fontColor(this.palette.danger)
            .maxLines(2)
            .textOverflow({ overflow: TextOverflow.Ellipsis })
            .width('100%');
        }
      }
      .layoutWeight(1)
      .alignItems(HorizontalAlign.Start);
    }
    .width('100%')
    .alignItems(VerticalAlign.Top)
    .padding({ left: 20, right: 20, top: 11, bottom: 11 })
    .opacity(this.selecting && !eligible ? 0.65 : 1)
    .stateStyles({
      pressed: {
        .backgroundColor(this.selecting && !eligible ? Color.Transparent : this.palette.hover)
      },
    })
    .onClick((): void => {
      if (this.selecting) {
        this.toggleRowSelection(item);
      } else {
        this.openInboxRequest(item);
      }
    });
  }

  @Builder
  private InboxContent(items: OvItem[], allNeeds: NeedItem[]) {
    Column() {
      if (allNeeds.length > 0) {
        this.InboxFilterChips(this.inboxFilterCounts(allNeeds));
      }
      List() {
        this.InboxGroups(items, allNeeds, this.filterInboxNeeds(allNeeds));
      }
      .layoutWeight(1)
      .width('100%')
      .scrollBar(BarState.Off)
      .edgeEffect(EdgeEffect.Spring)
      .contentEndOffset(CAPSULE_SPACE + this.bottomInset);
    }
    .layoutWeight(1)
    .width('100%');
  }

  @Builder
  private InboxGroups(items: OvItem[], allNeeds: NeedItem[], filteredNeeds: NeedItem[]) {
    if (allNeeds.length === 0 && this.inBucket(items, 'ready').length === 0) {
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

    if (allNeeds.length > 0) {
      ListItemGroup({ header: this.InboxNeedsHeader(filteredNeeds) }) {
        if (filteredNeeds.length === 0) {
          ListItem() {
            Text(requestStrings(this.strings.language).noMatchingRequests)
              .fontSize(scaledFont(13.5, this.textStep()))
              .fontColor(this.palette.ink3)
              .padding({ left: 20, right: 20, top: 14, bottom: 14 })
              .width('100%');
          }
        } else {
          ForEach(filteredNeeds, (item: NeedItem) => {
            ListItem() {
              this.InboxRequestRow(
                item,
                this.rowTitleFor(item),
                this.rowKindFor(item),
                canBatchSelectRequest(item.request, item.hostOnline),
              );
            }
          }, (item: NeedItem): string => {
            const elig = canBatchSelectRequest(item.request, item.hostOnline) ? 1 : 0;
            const sel = this.isRowSelected(item.id) ? 1 : 0;
            const fail = this.batchFailures[item.id] ?? '';
            return `${item.id}:${item.askedAt}:${this.selecting ? 1 : 0}:${elig}:${sel}:${fail}`;
          });
        }
      }
    }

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

  @Builder
  private BatchActionBar(visibleNeeds: NeedItem[]) {
    Row() {
      Row({ space: 10 }) {
        Button(requestStrings(this.strings.language).denyAllCount
          .replace('{n}', String(this.effectiveSelectedIds(visibleNeeds).length)), { type: ButtonType.Normal })
          .layoutWeight(1)
          .height(42)
          .fontSize(scaledFont(13.5, this.textStep()))
          .fontWeight(FontWeight.Medium)
          .fontColor(this.palette.danger)
          .backgroundColor(this.palette.card)
          .border({ width: 0.5, color: this.palette.line })
          .stateStyles({
            normal: {
              .backgroundColor(this.palette.card)
            },
            pressed: {
              .backgroundColor(this.palette.dangerTint)
            },
          })
          .borderRadius(13)
          .enabled(!this.batchBusy)
          .opacity(this.batchBusy ? 0.5 : 1)
          .onClick((): void => { void this.runBatchAction('deny', visibleNeeds); });

        Button(requestStrings(this.strings.language).allowAllOnceCount
          .replace('{n}', String(this.effectiveSelectedIds(visibleNeeds).length)), { type: ButtonType.Normal })
          .layoutWeight(1)
          .height(42)
          .fontSize(scaledFont(13.5, this.textStep()))
          .fontWeight(FontWeight.Medium)
          .fontColor(this.palette.primaryInk)
          .backgroundColor(this.palette.primaryBg)
          .borderRadius(13)
          .enabled(!this.batchBusy)
          .opacity(this.batchBusy ? 0.5 : 1)
          .onClick((): void => { void this.runBatchAction('allow_once', visibleNeeds); });
      }
      .width('100%')
      .padding({ left: 12, right: 12, top: 10, bottom: 10 })
      .borderRadius(22)
      .clip(true)
      .backgroundBlurStyle(BlurStyle.COMPONENT_ULTRA_THICK, glassBlurOptions(this.isDark, this.palette.tray))
      .border({ width: 0.5, color: this.palette.line })
      .shadow({ radius: 14, color: this.isDark ? '#44000000' : '#1A000000', offsetY: 4 });
    }
    .width('100%')
    .padding({ left: 14, right: 14, bottom: 14 + this.bottomInset });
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
      .contentEndOffset(CAPSULE_SPACE + this.bottomInset);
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
      .contentEndOffset(CAPSULE_SPACE + this.bottomInset);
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
    .padding({ left: 32, right: 32, bottom: 84 + this.bottomInset });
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
    .margin({ bottom: 14 + this.bottomInset });
  }

  @Builder
  private ModeTab(tab: OvMode, label: string, needsCount: number) {
    Row({ space: 5 }) {
      Text(label)
        .fontSize(scaledFont(14.5, this.textStep()))
        .fontWeight(this.mode === tab ? FontWeight.Medium : FontWeight.Normal)
        .fontColor(this.mode === tab ? this.palette.ink : this.palette.ink3);
      if (tab === 'inbox' && needsCount > 0) {
        Text(needsCount > 99 ? '99+' : `${needsCount}`)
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
      this.switchMode(tab);
    });
  }
}
