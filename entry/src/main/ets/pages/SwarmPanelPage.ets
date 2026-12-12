// Full Swarm Panel Page (1:1 parity with iOS PR #222 `SwarmPanelView.swift`):
// - Header (LiveStatusPill / Done / Idle + active/standby count), Goal & progress bar + workstream pills.
// - `Board (N)` tab: search, Kettu-blue `Follow` switch, conditional channel pills, `New messages` divider,
//   tokenized post cards (`@member` filter chips, `#seq` jump highlight, inline code, `Brief`/`Done`/`Stall` badges).
// - `Members (N)` tab: search, grouped Coordinator / Working / Standby / collapsible Removed,
//   per-member actions (`Open session`, `Switch model…`, `Remove` -> prefills Coordinator draft), inline `SwarmMemberDMPage`.
// - `Graph` tab: playback bar (Play/Pause, Slider, `#step/total`, Live), interactive Canvas directed `@mention`
//   Bezier graph with weighted edge counts & node focus selection, plus active step post card.

import { LengthMetricsUnit } from '@kit.ArkUI';
import type { AppStore, HostEventUnsubscribe } from '../state/AppStore';
import type { HostWireEvent } from '../state/LiveSessions';
import {
  buildSessionsSnapshotParams,
  buildSwarmGraphEdges,
  extractSwarmFromHostEvent,
  parseSwarmFromSessionSnapshot,
  swarmActiveMembers,
  swarmLiveMembers,
  swarmProgress,
  swarmRemoveMemberPrompt,
  swarmRemovedMembers,
  swarmShowsChannels,
  swarmStandbyMembers,
  swarmSwitchModelPrompt,
  tokenizeSwarmPost,
} from '../state/SwarmProtocol';
import type {
  SwarmGraphEdge,
  SwarmMember,
  SwarmPost,
  SwarmPostToken,
  SwarmSnapshot,
  SwarmWorkstream,
} from '../state/SwarmProtocol';
import type { ThemePalette } from '../theme/Palette';
import type { AppLanguage } from '../theme/Strings';
import { MONO_FONT_FAMILY } from '../theme/Typography';
import { workbenchSwarmCopy } from '../theme/WorkbenchSwarmStrings';
import type { WorkbenchSwarmCopy } from '../theme/WorkbenchSwarmStrings';
import { KettuIcon } from '../components/KettuIcon';
import { LiveStatusPill } from '../components/LiveSurfaceParts';
import { TurnDots } from '../components/TurnDots';
import { SwarmMemberDMPage } from './SwarmMemberDMPage';

type SwarmTabKind = 'board' | 'members' | 'graph';

interface GraphNodePos {
  name: string;
  x: number;
  y: number;
  state: string;
  role: string;
}

function splitFullSession(fullId: string): [string, string] {
  const idx = fullId.indexOf('/');
  if (idx <= 0) return ['', fullId];
  return [fullId.slice(0, idx), fullId.slice(idx + 1)];
}

function fmtSwarmCopy(template: string, pairs: [string, string][]): string {
  let out = template;
  for (let i = 0; i < pairs.length; i++) {
    out = out.split(`{${pairs[i][0]}}`).join(pairs[i][1]);
  }
  return out;
}

@Component
export struct SwarmPanelPage {
  @ObjectLink store: AppStore;
  @Prop @Watch('onSessionChanged') sessionId: string = '';
  @Prop palette: ThemePalette;
  @Prop language: AppLanguage = 'en';
  @Prop isDark: boolean = false;
  @Prop embedded: boolean = false;
  onClose?: () => void;
  onOpenMemberSession?: (fullSessionId: string) => void;
  onPrefillCoordinator?: (prompt: string) => void;

  @State private loading: boolean = true;
  @State private snapshot: SwarmSnapshot | null = null;
  @State private coordinatorRawId: string = '';
  @State private activeTab: SwarmTabKind = 'board';
  @State private boardSearch: string = '';
  @State private selectedChannel: string = '';
  @State private followBoard: boolean = true;
  @State private initialSeenSeq: number = 0;
  @State private highlightedSeq: number = 0;
  @State private memberSearch: string = '';
  @State private removedExpanded: boolean = false;
  @State private dmMemberName: string = '';
  // Graph playback & focus state
  @State private graphLive: boolean = true;
  @State private graphStep: number = 0;
  @State private graphPlaying: boolean = false;
  @State private focusedNode: string = '';
  private graphSettings: RenderingContextSettings = new RenderingContextSettings(true);
  private graphCtx: CanvasRenderingContext2D = new CanvasRenderingContext2D(this.graphSettings, LengthMetricsUnit.PX);
  private graphCanvasReady: boolean = false;
  private graphWidthVp: number = 340;
  private graphHeightVp: number = 240;
  private graphNodes: GraphNodePos[] = [];
  private playTimer: number = -1;
  private boardScroller: Scroller = new Scroller();
  private unsub: HostEventUnsubscribe | null = null;

  aboutToAppear(): void {
    this.unsub = this.store.onHostEvent((hId: string, ev: HostWireEvent): void => {
      const parts = splitFullSession(this.sessionId);
      if (parts[0].length === 0 || hId !== parts[0]) return;
      const targetRaw = this.coordinatorRawId.length > 0 ? this.coordinatorRawId : parts[1];
      const extracted = extractSwarmFromHostEvent(ev.type, ev.raw, targetRaw);
      if (extracted !== null) {
        this.applySnapshot(extracted, false);
      }
    });
    void this.reloadSwarm();
  }

  aboutToDisappear(): void {
    clearInterval(this.playTimer);
    if (this.unsub !== null) {
      this.unsub();
      this.unsub = null;
    }
  }

  onSessionChanged(): void {
    this.snapshot = null;
    this.coordinatorRawId = '';
    this.dmMemberName = '';
    void this.reloadSwarm();
  }

  private copy(): WorkbenchSwarmCopy {
    return workbenchSwarmCopy(this.language);
  }

  private hostId(): string {
    return splitFullSession(this.sessionId)[0];
  }

  private coordinatorFullSessionId(): string {
    const hId = this.hostId();
    if (hId.length === 0) return this.sessionId;
    const raw = this.coordinatorRawId.length > 0 ? this.coordinatorRawId : splitFullSession(this.sessionId)[1];
    return `${hId}/${raw}`;
  }

  private applySnapshot(next: SwarmSnapshot | null, isInitial: boolean): void {
    this.snapshot = next;
    if (next !== null) {
      const maxSeq = next.posts.length > 0 ? next.posts[next.posts.length - 1].seq : 0;
      if (isInitial) {
        this.initialSeenSeq = maxSeq;
      }
      if (this.graphLive) {
        this.graphStep = maxSeq;
      }
      if (this.followBoard && this.activeTab === 'board') {
        setTimeout((): void => {
          this.boardScroller.scrollEdge(Edge.Bottom);
        }, 60);
      }
      if (this.activeTab === 'graph') {
        setTimeout((): void => this.drawGraph(), 20);
      }
    }
  }

  async reloadSwarm(): Promise<void> {
    const parts = splitFullSession(this.sessionId);
    const hId = parts[0];
    const rawId = parts[1];
    if (hId.length === 0 || rawId.length === 0) {
      this.loading = false;
      return;
    }
    this.loading = true;
    try {
      const raw = await this.store.requestHost(hId, 'sessions.snapshot', buildSessionsSnapshotParams(rawId));
      const state = parseSwarmFromSessionSnapshot(raw, rawId);
      if (state.snapshot !== null) {
        this.coordinatorRawId = rawId;
        this.applySnapshot(state.snapshot, true);
      } else if (state.coordinatorSessionId !== null && state.coordinatorSessionId !== rawId) {
        this.coordinatorRawId = state.coordinatorSessionId;
        const coordRaw = await this.store.requestHost(
          hId,
          'sessions.snapshot',
          buildSessionsSnapshotParams(state.coordinatorSessionId),
        );
        const coordState = parseSwarmFromSessionSnapshot(coordRaw, state.coordinatorSessionId);
        this.applySnapshot(coordState.snapshot, true);
      } else {
        this.applySnapshot(null, true);
      }
    } catch {
      this.applySnapshot(null, true);
    } finally {
      this.loading = false;
    }
  }

  private filteredPosts(): SwarmPost[] {
    if (this.snapshot === null) return [];
    const q = this.boardSearch.trim().toLowerCase();
    const ch = this.selectedChannel;
    return this.snapshot.posts.filter((p: SwarmPost): boolean => {
      if (ch.length > 0 && p.channel !== ch) return false;
      if (q.length === 0) return true;
      if (q.startsWith('#')) {
        return `#${p.seq}` === q || `${p.seq}` === q.slice(1);
      }
      if (q.startsWith('@')) {
        const needle = q.slice(1);
        return p.agent.toLowerCase().includes(needle)
          || p.mentions.some((m: string): boolean => m.toLowerCase().includes(needle));
      }
      return p.text.toLowerCase().includes(q)
        || p.agent.toLowerCase().includes(q)
        || `#${p.seq}`.includes(q);
    });
  }

  private latestPostSeq(): number {
    if (this.snapshot === null || this.snapshot.posts.length === 0) return 0;
    return this.snapshot.posts[this.snapshot.posts.length - 1].seq;
  }

  private dmMember(): SwarmMember | null {
    if (this.snapshot === null || this.dmMemberName.length === 0) return null;
    return this.snapshot.members.find((m: SwarmMember): boolean => m.name === this.dmMemberName) ?? null;
  }

  private filterMembers(list: SwarmMember[]): SwarmMember[] {
    const q = this.memberSearch.trim().toLowerCase();
    if (q.length === 0) return list;
    return list.filter((m: SwarmMember): boolean =>
      m.name.toLowerCase().includes(q)
      || (m.model ?? '').toLowerCase().includes(q)
      || m.role.toLowerCase().includes(q));
  }

  private coordinatorMembers(): SwarmMember[] {
    if (this.snapshot === null) return [];
    return this.filterMembers(this.snapshot.members.filter((m: SwarmMember): boolean => m.role === 'coordinator'));
  }

  private workingMembers(): SwarmMember[] {
    if (this.snapshot === null) return [];
    return this.filterMembers(this.snapshot.members.filter((m: SwarmMember): boolean =>
      m.role !== 'coordinator' && m.state === 'working'));
  }

  private standbyMembersList(): SwarmMember[] {
    if (this.snapshot === null) return [];
    return this.filterMembers(swarmStandbyMembers(this.snapshot));
  }

  private removedMembersList(): SwarmMember[] {
    if (this.snapshot === null) return [];
    return this.filterMembers(swarmRemovedMembers(this.snapshot));
  }

  private prefillCoordinator(prompt: string): void {
    if (this.onPrefillCoordinator !== undefined) {
      this.onPrefillCoordinator(prompt);
    } else if (this.coordinatorFullSessionId().length > 0) {
      this.store.setDraft(this.coordinatorFullSessionId(), prompt);
    }
    this.store.showToast(this.copy().swarmDraftedForCoordinator);
  }

  private memberMenu(m: SwarmMember): MenuElement[] {
    const items: MenuElement[] = [];
    if ((m.sessionId ?? '').length > 0 && this.onOpenMemberSession !== undefined) {
      items.push({
        value: this.copy().swarmActionOpenSession,
        action: (): void => {
          this.onOpenMemberSession?.(`${this.hostId()}/${m.sessionId!}`);
        },
      });
    }
    if (m.role !== 'coordinator' && m.state !== 'killed') {
      items.push({
        value: this.copy().swarmActionSwitchModel,
        action: (): void => this.prefillCoordinator(swarmSwitchModelPrompt(m.name)),
      });
      items.push({
        value: this.copy().swarmActionRemove,
        action: (): void => this.prefillCoordinator(swarmRemoveMemberPrompt(m.name)),
      });
    }
    return items;
  }

  private roleLabel(role: string): string {
    const c = this.copy();
    if (role === 'coordinator') return c.swarmRoleCoordinator;
    if (role === 'verifier') return c.swarmRoleVerifier;
    if (role === 'monitor') return c.swarmRoleMonitor;
    return c.swarmRoleWorker;
  }

  private workspaceShort(mode: string): string {
    const c = this.copy();
    if (mode === 'share') return c.swarmWorkspaceShortShare;
    if (mode === 'branch') return c.swarmWorkspaceShortBranch;
    return c.swarmWorkspaceShortInherit;
  }

  // MARK: - Interactive Directed @mention Graph (Canvas)

  private maxStepSeq(): number {
    return this.latestPostSeq();
  }

  private effectiveGraphSeq(): number {
    return this.graphLive ? this.maxStepSeq() : this.graphStep;
  }

  private activeGraphPost(): SwarmPost | null {
    if (this.snapshot === null || this.snapshot.posts.length === 0) return null;
    const seq = this.effectiveGraphSeq();
    let best: SwarmPost | null = null;
    for (let i = 0; i < this.snapshot.posts.length; i++) {
      const p = this.snapshot.posts[i];
      if (p.seq <= seq) best = p;
    }
    return best;
  }

  private togglePlayback(): void {
    if (this.graphPlaying) {
      clearInterval(this.playTimer);
      this.playTimer = -1;
      this.graphPlaying = false;
      return;
    }
    const maxSeq = this.maxStepSeq();
    if (maxSeq <= 0) return;
    this.graphLive = false;
    if (this.graphStep >= maxSeq || this.graphStep <= 0) {
      this.graphStep = 1;
    }
    this.graphPlaying = true;
    this.drawGraph();
    clearInterval(this.playTimer);
    this.playTimer = setInterval((): void => {
      if (this.graphStep >= this.maxStepSeq()) {
        clearInterval(this.playTimer);
        this.playTimer = -1;
        this.graphPlaying = false;
        this.graphLive = true;
      } else {
        this.graphStep += 1;
      }
      this.drawGraph();
    }, 900);
  }

  private handleGraphTap(xVp: number, yVp: number): void {
    let hit = '';
    for (let i = 0; i < this.graphNodes.length; i++) {
      const n = this.graphNodes[i];
      const dx = xVp - n.x;
      const dy = yVp - n.y;
      if (Math.hypot(dx, dy) <= 28) {
        hit = n.name;
        break;
      }
    }
    this.focusedNode = hit === this.focusedNode ? '' : hit;
    this.drawGraph();
  }

  private drawGraph(): void {
    if (!this.graphCanvasReady || this.snapshot === null) return;
    const ctx = this.graphCtx;
    const wVp = Math.max(200, this.graphWidthVp);
    const hVp = Math.max(180, this.graphHeightVp);
    const wPx = this.getUIContext().vp2px(wVp);
    const hPx = this.getUIContext().vp2px(hVp);
    const vp = (v: number): number => this.getUIContext().vp2px(v);

    ctx.resetTransform();
    ctx.fillStyle = this.palette.card;
    ctx.fillRect(0, 0, wPx, hPx);

    const members = this.snapshot.members;
    if (members.length === 0) return;

    // Position nodes: coordinator near top-center, others in radial ring
    const positions: GraphNodePos[] = [];
    const coord = members.find((m: SwarmMember): boolean => m.role === 'coordinator');
    const others = members.filter((m: SwarmMember): boolean => m.role !== 'coordinator');
    const cx = wVp / 2;
    const cy = hVp / 2;
    const rx = Math.max(60, wVp * 0.34);
    const ry = Math.max(50, hVp * 0.33);

    if (coord !== undefined) {
      positions.push({
        name: coord.name,
        x: cx,
        y: others.length > 0 ? Math.max(38, cy - ry * 0.72) : cy,
        state: coord.state,
        role: coord.role,
      });
    }
    for (let i = 0; i < others.length; i++) {
      const angle = (Math.PI * 0.15) + ((Math.PI * 0.70) * (others.length === 1 ? 0.5 : i / (others.length - 1)));
      const x = cx + Math.cos(Math.PI - angle) * rx;
      const y = cy + Math.sin(angle) * ry * 0.85 + 10;
      positions.push({
        name: others[i].name,
        x,
        y,
        state: others[i].state,
        role: others[i].role,
      });
    }
    this.graphNodes = positions;

    const nodeMap = new Map<string, GraphNodePos>();
    for (let i = 0; i < positions.length; i++) {
      nodeMap.set(positions[i].name, positions[i]);
    }

    const edges: SwarmGraphEdge[] = buildSwarmGraphEdges(this.snapshot.members, this.snapshot.posts, this.effectiveGraphSeq());
    const activePost = this.activeGraphPost();
    const focused = this.focusedNode;

    // Draw curved directed Bezier edges with arrowheads + weighted count badges
    for (let i = 0; i < edges.length; i++) {
      const e = edges[i];
      const a = nodeMap.get(e.from);
      const b = nodeMap.get(e.to);
      if (a === undefined || b === undefined) continue;
      const isFocusedEdge = focused.length === 0 || e.from === focused || e.to === focused;
      const isLatestEdge = activePost !== null && e.latestSeq === activePost.seq;

      const x1 = vp(a.x);
      const y1 = vp(a.y);
      const x2 = vp(b.x);
      const y2 = vp(b.y);
      const mx = (x1 + x2) / 2;
      const my = (y1 + y2) / 2;
      const dx = x2 - x1;
      const dy = y2 - y1;
      const len = Math.max(1, Math.hypot(dx, dy));
      const nx = -dy / len;
      const ny = dx / len;
      const curve = vp(18);
      const cpx = mx + nx * curve;
      const cpy = my + ny * curve;

      ctx.strokeStyle = isLatestEdge
        ? this.palette.fox
        : (isFocusedEdge ? this.palette.control : this.palette.line);
      ctx.lineWidth = vp(isLatestEdge ? 2.4 : (isFocusedEdge ? Math.min(3, 1.2 + e.count * 0.35) : 1));
      ctx.globalAlpha = isFocusedEdge ? 0.92 : 0.22;
      ctx.beginPath();
      ctx.moveTo(x1, y1);
      ctx.quadraticCurveTo(cpx, cpy, x2, y2);
      ctx.stroke();

      // Count pill at midpoint of curve
      if (e.count > 0 && isFocusedEdge) {
        const bx = 0.25 * x1 + 0.5 * cpx + 0.25 * x2;
        const by = 0.25 * y1 + 0.5 * cpy + 0.25 * y2;
        const r = vp(9);
        ctx.globalAlpha = 1;
        ctx.fillStyle = isLatestEdge ? this.palette.fox : this.palette.control;
        ctx.beginPath();
        ctx.arc(bx, by, r, 0, Math.PI * 2);
        ctx.fill();
        ctx.fillStyle = '#FFFFFF';
        ctx.font = `600 ${Math.round(vp(9.5))}px sans-serif`;
        ctx.textAlign = 'center';
        ctx.textBaseline = 'middle';
        ctx.fillText(`${e.count}`, bx, by);
      }
    }

    // Draw nodes
    ctx.globalAlpha = 1;
    for (let i = 0; i < positions.length; i++) {
      const n = positions[i];
      const connectedToFocus = focused.length === 0
        || n.name === focused
        || edges.some((e: SwarmGraphEdge): boolean =>
          (e.from === focused && e.to === n.name) || (e.to === focused && e.from === n.name));
      const px = vp(n.x);
      const py = vp(n.y);
      const r = vp(n.role === 'coordinator' ? 18 : 15);

      ctx.globalAlpha = connectedToFocus ? 1 : 0.28;
      ctx.fillStyle = n.state === 'working'
        ? this.palette.attTint
        : (n.state === 'killed' ? this.palette.subtle : this.palette.controlTint);
      ctx.strokeStyle = n.name === focused
        ? this.palette.control
        : (n.state === 'working' ? this.palette.fox : (n.role === 'coordinator' ? this.palette.control : this.palette.lineStrong));
      ctx.lineWidth = vp(n.name === focused || n.state === 'working' ? 2.2 : 1.2);
      ctx.beginPath();
      ctx.arc(px, py, r, 0, Math.PI * 2);
      ctx.fill();
      ctx.stroke();

      // Label
      ctx.fillStyle = this.palette.ink;
      ctx.font = `600 ${Math.round(vp(10.5))}px sans-serif`;
      ctx.textAlign = 'center';
      ctx.textBaseline = 'top';
      ctx.fillText(`@${n.name}`, px, py + r + vp(4));
    }
    ctx.globalAlpha = 1;
  }

  @Builder
  private SegmentedTabButton(tab: SwarmTabKind, label: string) {
    Text(label)
      .fontSize(12.5)
      .fontWeight(this.activeTab === tab ? 600 : FontWeight.Medium)
      .fontColor(this.activeTab === tab ? this.palette.ink : this.palette.ink3)
      .textAlign(TextAlign.Center)
      .layoutWeight(1)
      .height(32)
      .borderRadius(9)
      .backgroundColor(this.activeTab === tab ? this.palette.card : Color.Transparent)
      .onClick((): void => {
        this.activeTab = tab;
        if (tab === 'graph') {
          setTimeout((): void => this.drawGraph(), 30);
        }
      });
  }

  @Builder
  private PostCard(post: SwarmPost, isLatest: boolean) {
    Column({ space: 6 }) {
      Row({ space: 6 }) {
        Text(`#${post.seq}`)
          .fontSize(11.5).fontFamily(MONO_FONT_FAMILY).fontWeight(600)
          .fontColor(isLatest ? this.palette.control : this.palette.ink3);
        Text(`@${post.agent}`)
          .fontSize(12.5).fontFamily(MONO_FONT_FAMILY).fontWeight(600).fontColor(this.palette.ink)
          .onClick((): void => {
            this.boardSearch = `@${post.agent}`;
          });

        if (post.kind === 'brief') {
          Text(this.copy().swarmBrief)
            .fontSize(10.5).fontWeight(600).fontColor(this.palette.control)
            .padding({ left: 6, right: 6, top: 2, bottom: 2 })
            .borderRadius(999).backgroundColor(this.palette.controlTint);
        } else if (post.kind === 'done') {
          Text(this.copy().swarmDone)
            .fontSize(10.5).fontWeight(600).fontColor(this.palette.success)
            .padding({ left: 6, right: 6, top: 2, bottom: 2 })
            .borderRadius(999).backgroundColor(this.palette.successTint);
        } else if (post.kind === 'stall') {
          Text(this.copy().swarmStall)
            .fontSize(10.5).fontWeight(600).fontColor(this.palette.warning)
            .padding({ left: 6, right: 6, top: 2, bottom: 2 })
            .borderRadius(999).backgroundColor(this.palette.warningTint);
        }

        if (this.snapshot !== null && swarmShowsChannels(this.snapshot) && post.channel.length > 0) {
          Text(`#${post.channel}`)
            .fontSize(10.5).fontFamily(MONO_FONT_FAMILY).fontColor(this.palette.ink3);
        }

        Blank().layoutWeight(1);

        if (post.time.length > 0) {
          Text(post.time)
            .fontSize(11).fontFamily(MONO_FONT_FAMILY).fontColor(this.palette.faint);
        }
      }.width('100%').alignItems(VerticalAlign.Center);

      // Tokenized text with inline code, @mentions, and #seq refs
      Text() {
        ForEach(tokenizeSwarmPost(post.text), (tok: SwarmPostToken, idx: number) => {
          if (tok.kind === 'mention') {
            Span(`@${tok.text}`)
              .fontSize(13.5)
              .fontFamily(MONO_FONT_FAMILY)
              .fontWeight(600)
              .fontColor(this.palette.control)
              .onClick((): void => {
                this.boardSearch = `@${tok.text}`;
              });
          } else if (tok.kind === 'ref' && tok.refSeq !== undefined) {
            Span(tok.text)
              .fontSize(13.5)
              .fontFamily(MONO_FONT_FAMILY)
              .fontWeight(600)
              .fontColor(this.palette.violet)
              .onClick((): void => {
                this.highlightedSeq = tok.refSeq!;
                this.boardSearch = '';
              });
          } else if (tok.kind === 'code') {
            Span(tok.text)
              .fontSize(12.5)
              .fontFamily(MONO_FONT_FAMILY)
              .fontColor(this.palette.codeInline);
          } else {
            Span(tok.text)
              .fontSize(13.5)
              .fontColor(this.palette.ink);
          }
        }, (tok: SwarmPostToken, idx: number): string => `${post.seq}:${idx}:${tok.kind}`);
      }
      .lineHeight(20)
      .width('100%');
    }
    .width('100%')
    .padding(12)
    .borderRadius(13)
    .backgroundColor(this.highlightedSeq === post.seq ? this.palette.controlTint : this.palette.card)
    .border({
      width: isLatest || this.highlightedSeq === post.seq ? 1 : 0.5,
      color: isLatest || this.highlightedSeq === post.seq ? this.palette.control : this.palette.lineSubtle,
    })
    .alignItems(HorizontalAlign.Start);
  }

  @Builder
  private MemberRow(m: SwarmMember) {
    Row({ space: 10 }) {
      if (m.state === 'working') {
        TurnDots({ phase: 'chase', color: this.palette.fox, dotGridSize: 13 });
      } else {
        Column()
          .width(8).height(8).borderRadius(4)
          .backgroundColor(m.state === 'killed' ? this.palette.faint : (m.role === 'coordinator' ? this.palette.control : this.palette.ok));
      }

      Column({ space: 2 }) {
        Row({ space: 6 }) {
          Text(`@${m.name}`)
            .fontSize(14).fontFamily(MONO_FONT_FAMILY).fontWeight(600)
            .fontColor(m.state === 'killed' ? this.palette.ink3 : this.palette.ink);
          if (m.quotaPaused === true) {
            Text(this.copy().swarmQuotaPaused)
              .fontSize(10.5).fontWeight(600).fontColor(this.palette.warning)
              .padding({ left: 6, right: 6, top: 2, bottom: 2 })
              .borderRadius(999).backgroundColor(this.palette.warningTint);
          }
        }.alignItems(VerticalAlign.Center);

        Text(`${this.roleLabel(m.role)}${m.model ? ' · ' + m.model : ''} · ${this.workspaceShort(m.workspaceMode)}`)
          .fontSize(11.5).fontColor(this.palette.ink3)
          .maxLines(1).textOverflow({ overflow: TextOverflow.Ellipsis });
      }
      .alignItems(HorizontalAlign.Start)
      .layoutWeight(1)
      .onClick((): void => {
        if (m.role !== 'coordinator') {
          this.dmMemberName = m.name;
        }
      });

      if (m.lastPostSeq > 0) {
        Text(`#${m.lastPostSeq}`)
          .fontSize(11).fontFamily(MONO_FONT_FAMILY).fontColor(this.palette.faint);
      }

      if (this.memberMenu(m).length > 0) {
        Text('•••')
          .fontSize(13.5).fontColor(this.palette.ink3).padding(6)
          .bindMenu(this.memberMenu(m));
      }
    }
    .width('100%')
    .padding({ left: 12, right: 8, top: 10, bottom: 10 })
    .borderRadius(12)
    .backgroundColor(this.palette.card)
    .border({ width: 0.5, color: this.palette.lineSubtle })
    .alignItems(VerticalAlign.Center);
  }

  build() {
    if (this.dmMember() !== null && this.snapshot !== null) {
      SwarmMemberDMPage({
        store: this.store,
        hostId: this.hostId(),
        coordinatorFullSessionId: this.coordinatorFullSessionId(),
        member: this.dmMember()!,
        posts: this.snapshot.posts,
        palette: this.palette,
        language: this.language,
        isDark: this.isDark,
        onBack: (): void => { this.dmMemberName = ''; },
        onOpenMemberSession: this.onOpenMemberSession,
        onPrefillCoordinator: this.onPrefillCoordinator,
      });
    } else {
      Column({ space: 0 }) {
        // Header
        if (!this.embedded) {
          Row({ space: 10 }) {
            if (this.onClose !== undefined) {
              Row() { KettuIcon({ icon: 'back', iconSize: 17, tint: this.palette.ink }); }
                .width(34).height(34).borderRadius(17).backgroundColor(this.palette.subtle)
                .justifyContent(FlexAlign.Center)
                .onClick((): void => { this.onClose?.(); });
            }
            Column({ space: 1 }) {
              Text(this.snapshot !== null && this.snapshot.title.length > 0 ? this.snapshot.title : this.copy().swarmTitle)
                .fontSize(16).fontWeight(600).fontColor(this.palette.ink)
                .maxLines(1).textOverflow({ overflow: TextOverflow.Ellipsis });
              if (this.snapshot !== null) {
                Text(fmtSwarmCopy(this.copy().swarmActiveStandby, [
                  ['active', `${swarmActiveMembers(this.snapshot).length}`],
                  ['standby', `${swarmStandbyMembers(this.snapshot).length}`],
                ]))
                  .fontSize(11.5).fontColor(this.palette.ink3);
              }
            }.alignItems(HorizontalAlign.Start).layoutWeight(1);

            if (this.snapshot !== null) {
              if (this.snapshot.status === 'active' || swarmActiveMembers(this.snapshot).length > 0) {
                LiveStatusPill({ label: this.copy().swarmLive, agentActive: true, palette: this.palette });
              } else {
                Text(this.snapshot.status === 'done' ? this.copy().swarmDone : this.copy().swarmIdle)
                  .fontSize(11.5).fontWeight(600)
                  .fontColor(this.snapshot.status === 'done' ? this.palette.success : this.palette.ink3)
                  .padding({ left: 9, right: 9, top: 4, bottom: 4 })
                  .borderRadius(999)
                  .backgroundColor(this.snapshot.status === 'done' ? this.palette.successTint : this.palette.subtle);
              }
            }
          }
          .width('100%')
          .padding({ left: 14, right: 14, top: 10, bottom: 10 })
          .backgroundColor(this.palette.app)
          .alignItems(VerticalAlign.Center);

          Divider().color(this.palette.lineSubtle);
        }

        if (this.loading) {
          Column() { TurnDots({ phase: 'read', color: this.palette.ink3, dotGridSize: 22 }); }
            .layoutWeight(1).width('100%').justifyContent(FlexAlign.Center);
        } else if (this.snapshot === null) {
          Column({ space: 10 }) {
            KettuIcon({ icon: 'users', iconSize: 32, tint: this.palette.faint });
            Text(this.copy().swarmEmptyTitle)
              .fontSize(15.5).fontWeight(600).fontColor(this.palette.ink);
            Text(this.copy().swarmEmptyDetail)
              .fontSize(13).lineHeight(19).fontColor(this.palette.ink3).textAlign(TextAlign.Center);
          }
          .layoutWeight(1).width('100%').padding(28).justifyContent(FlexAlign.Center);
        } else {
          // Overview Goal + Progress + Workstream pills
          if ((this.snapshot.overview.goal ?? '').length > 0 || this.snapshot.overview.totalCount > 0) {
            Column({ space: 8 }) {
              if ((this.snapshot.overview.goal ?? '').length > 0) {
                Text(this.snapshot.overview.goal!)
                  .fontSize(13).lineHeight(19).fontColor(this.palette.ink2)
                  .maxLines(3).textOverflow({ overflow: TextOverflow.Ellipsis }).width('100%');
              }
              if (this.snapshot.overview.totalCount > 0) {
                Row({ space: 8 }) {
                  Stack({ alignContent: Alignment.Start }) {
                    Column().width('100%').height(5).borderRadius(2.5).backgroundColor(this.palette.track);
                    Column()
                      .width(`${Math.round(swarmProgress(this.snapshot.overview) * 100)}%`)
                      .height(5).borderRadius(2.5).backgroundColor(this.palette.control);
                  }.layoutWeight(1);

                  Text(fmtSwarmCopy(this.copy().swarmDoneRatio, [
                    ['done', `${this.snapshot.overview.doneCount}`],
                    ['total', `${this.snapshot.overview.totalCount}`],
                  ]))
                    .fontSize(11).fontFamily(MONO_FONT_FAMILY).fontColor(this.palette.ink3);
                }.width('100%').alignItems(VerticalAlign.Center);
              }
              if (this.snapshot.overview.streams.length > 0) {
                Scroll() {
                  Row({ space: 6 }) {
                    ForEach(this.snapshot.overview.streams, (ws: SwarmWorkstream) => {
                      Row({ space: 5 }) {
                        if (ws.status === 'active') {
                          TurnDots({ phase: 'chase', color: this.palette.fox, dotGridSize: 10 });
                        } else if (ws.status === 'done') {
                          KettuIcon({ icon: 'check', iconSize: 11, tint: this.palette.ok });
                        }
                        Text(ws.title)
                          .fontSize(11.5).fontWeight(FontWeight.Medium).fontColor(this.palette.ink);
                      }
                      .padding({ left: 8, right: 8, top: 4, bottom: 4 })
                      .borderRadius(999)
                      .backgroundColor(ws.status === 'active' ? this.palette.attTint : (ws.status === 'done' ? this.palette.successTint : this.palette.subtle))
                      .alignItems(VerticalAlign.Center);
                    }, (ws: SwarmWorkstream): string => `${ws.id}:${ws.status}`);
                  };
                }.scrollable(ScrollDirection.Horizontal).scrollBar(BarState.Off).width('100%');
              }
            }
            .width('100%')
            .padding({ left: 14, right: 14, top: 10, bottom: 10 })
            .backgroundColor(this.palette.app);
          }

          // Segmented tab bar: Board (N) / Members (N) / Graph
          Row({ space: 4 }) {
            this.SegmentedTabButton('board', `${this.copy().swarmTabBoard} (${this.snapshot.posts.length})`);
            this.SegmentedTabButton('members', `${this.copy().swarmTabMembers} (${swarmLiveMembers(this.snapshot).length})`);
            this.SegmentedTabButton('graph', this.copy().swarmTabGraph);
          }
          .width('100%')
          .padding(4)
          .margin({ left: 14, right: 14, top: 6, bottom: 8 })
          .borderRadius(12)
          .backgroundColor(this.palette.subtle);

          // Tab Body
          if (this.activeTab === 'board') {
            Column({ space: 0 }) {
              Row({ space: 8 }) {
                TextInput({ text: this.boardSearch, placeholder: this.copy().swarmSearchBoard })
                  .fontSize(13).fontColor(this.palette.ink).backgroundColor(this.palette.card)
                  .border({ width: 0.5, color: this.palette.lineSubtle })
                  .borderRadius(10).padding({ left: 10, right: 10, top: 7, bottom: 7 }).layoutWeight(1)
                  .onChange((v: string): void => { this.boardSearch = v; });

                Row({ space: 5 }) {
                  Text(this.copy().swarmFollow).fontSize(12).fontColor(this.palette.ink2);
                  Toggle({ type: ToggleType.Switch, isOn: this.followBoard })
                    .selectedColor(this.palette.switchOn)
                    .onChange((isOn: boolean): void => {
                      this.followBoard = isOn;
                      if (isOn) this.boardScroller.scrollEdge(Edge.Bottom);
                    });
                }.alignItems(VerticalAlign.Center);
              }
              .width('100%')
              .padding({ left: 14, right: 14, bottom: 8 })
              .alignItems(VerticalAlign.Center);

              // Conditional channel filter pills (only shown when >1 channel)
              if (swarmShowsChannels(this.snapshot)) {
                Scroll() {
                  Row({ space: 6 }) {
                    Text(this.copy().swarmAllChannels)
                      .fontSize(12).fontWeight(FontWeight.Medium)
                      .fontColor(this.selectedChannel.length === 0 ? this.palette.onFill : this.palette.ink2)
                      .padding({ left: 10, right: 10, top: 4, bottom: 4 }).borderRadius(999)
                      .backgroundColor(this.selectedChannel.length === 0 ? this.palette.inkFill : this.palette.card)
                      .onClick((): void => { this.selectedChannel = ''; });

                    ForEach(this.snapshot.channels, (ch: string) => {
                      Text(`#${ch}`)
                        .fontSize(12).fontFamily(MONO_FONT_FAMILY).fontWeight(FontWeight.Medium)
                        .fontColor(this.selectedChannel === ch ? this.palette.onFill : this.palette.ink2)
                        .padding({ left: 10, right: 10, top: 4, bottom: 4 }).borderRadius(999)
                        .backgroundColor(this.selectedChannel === ch ? this.palette.control : this.palette.card)
                        .onClick((): void => { this.selectedChannel = ch; });
                    }, (ch: string): string => ch);
                  }.padding({ left: 14, right: 14, bottom: 8 });
                }.scrollable(ScrollDirection.Horizontal).scrollBar(BarState.Off).width('100%');
              }

              if (this.filteredPosts().length === 0) {
                Column({ space: 6 }) {
                  Text(this.copy().swarmNoMatchingPosts).fontSize(14.5).fontWeight(600).fontColor(this.palette.ink);
                  Text(this.copy().swarmClearFilterHint).fontSize(12.5).fontColor(this.palette.ink3);
                }.layoutWeight(1).width('100%').justifyContent(FlexAlign.Center).padding(24);
              } else {
                Scroll(this.boardScroller) {
                  Column({ space: 8 }) {
                    ForEach(this.filteredPosts(), (post: SwarmPost) => {
                      Column({ space: 6 }) {
                        if (this.initialSeenSeq > 0 && post.seq === this.initialSeenSeq + 1) {
                          Row({ space: 8 }) {
                            Divider().color(this.palette.control).layoutWeight(1);
                            Text(this.copy().swarmNewMessages)
                              .fontSize(11).fontWeight(600).fontColor(this.palette.control);
                            Divider().color(this.palette.control).layoutWeight(1);
                          }.width('100%').padding({ top: 4, bottom: 4 });
                        }
                        this.PostCard(post, post.seq === this.latestPostSeq());
                      }.width('100%');
                    }, (p: SwarmPost): string => `bp:${p.seq}:${this.highlightedSeq === p.seq ? 'h' : ''}`);
                  }
                  .width('100%')
                  .padding({ left: 14, right: 14, top: 4, bottom: 20 });
                }.layoutWeight(1).width('100%');
              }
            }
            .layoutWeight(1)
            .width('100%');
          } else if (this.activeTab === 'members') {
            Column({ space: 0 }) {
              Row() {
                TextInput({ text: this.memberSearch, placeholder: this.copy().swarmSearchMembers })
                  .fontSize(13).fontColor(this.palette.ink).backgroundColor(this.palette.card)
                  .border({ width: 0.5, color: this.palette.lineSubtle })
                  .borderRadius(10).padding({ left: 10, right: 10, top: 7, bottom: 7 }).width('100%')
                  .onChange((v: string): void => { this.memberSearch = v; });
              }.width('100%').padding({ left: 14, right: 14, bottom: 8 });

              Scroll() {
                Column({ space: 12 }) {
                  if (this.coordinatorMembers().length > 0) {
                    Column({ space: 6 }) {
                      Text(this.copy().swarmSectionCoordinator)
                        .fontSize(12).fontWeight(600).fontColor(this.palette.ink3).width('100%');
                      ForEach(this.coordinatorMembers(), (m: SwarmMember) => {
                        this.MemberRow(m);
                      }, (m: SwarmMember): string => `mc:${m.name}:${m.state}`);
                    }.width('100%');
                  }

                  if (this.workingMembers().length > 0) {
                    Column({ space: 6 }) {
                      Text(`${this.copy().swarmSectionWorking} (${this.workingMembers().length})`)
                        .fontSize(12).fontWeight(600).fontColor(this.palette.att).width('100%');
                      ForEach(this.workingMembers(), (m: SwarmMember) => {
                        this.MemberRow(m);
                      }, (m: SwarmMember): string => `mw:${m.name}:${m.state}`);
                    }.width('100%');
                  }

                  if (this.standbyMembersList().length > 0) {
                    Column({ space: 6 }) {
                      Text(this.copy().swarmSectionStandby)
                        .fontSize(12).fontWeight(600).fontColor(this.palette.ink3).width('100%');
                      ForEach(this.standbyMembersList(), (m: SwarmMember) => {
                        this.MemberRow(m);
                      }, (m: SwarmMember): string => `ms:${m.name}:${m.state}`);
                    }.width('100%');
                  }

                  if (this.removedMembersList().length > 0) {
                    Column({ space: 6 }) {
                      Row({ space: 6 }) {
                        KettuIcon({ icon: this.removedExpanded ? 'chevron-down' : 'chevron-right', iconSize: 12, tint: this.palette.ink3 });
                        Text(`${this.copy().swarmSectionRemoved} (${this.removedMembersList().length})`)
                          .fontSize(12).fontWeight(600).fontColor(this.palette.ink3);
                      }
                      .width('100%')
                      .onClick((): void => { this.removedExpanded = !this.removedExpanded; });

                      if (this.removedExpanded) {
                        ForEach(this.removedMembersList(), (m: SwarmMember) => {
                          this.MemberRow(m);
                        }, (m: SwarmMember): string => `mr:${m.name}`);
                      }
                    }.width('100%');
                  }

                  Text(this.copy().swarmActionsFootnote)
                    .fontSize(11.5).lineHeight(17).fontColor(this.palette.ink3).width('100%').padding({ top: 4 });
                }
                .width('100%')
                .padding({ left: 14, right: 14, top: 4, bottom: 20 });
              }.layoutWeight(1).width('100%');
            }
            .layoutWeight(1)
            .width('100%');
          } else {
            // Graph tab: Playback controls + Interactive Canvas + Active Step Post Card
            Scroll() {
              Column({ space: 12 }) {
                Row({ space: 8 }) {
                  Row() {
                    KettuIcon({ icon: this.graphPlaying ? 'pause' : 'play', iconSize: 14, tint: this.palette.onFill });
                  }
                  .width(32).height(32).borderRadius(16).backgroundColor(this.palette.control)
                  .justifyContent(FlexAlign.Center)
                  .onClick((): void => this.togglePlayback());

                  Slider({
                    value: this.effectiveGraphSeq(),
                    min: 0,
                    max: Math.max(1, this.maxStepSeq()),
                    step: 1,
                  })
                    .selectedColor(this.palette.control)
                    .layoutWeight(1)
                    .onChange((val: number): void => {
                      const next = Math.round(val);
                      this.graphLive = next >= this.maxStepSeq();
                      this.graphStep = next;
                      this.drawGraph();
                    });

                  Text(`#${this.effectiveGraphSeq()}/${this.maxStepSeq()}`)
                    .fontSize(11.5).fontFamily(MONO_FONT_FAMILY).fontColor(this.palette.ink2);

                  Text(this.copy().swarmLive)
                    .fontSize(11.5).fontWeight(600)
                    .fontColor(this.graphLive ? this.palette.onFill : this.palette.control)
                    .padding({ left: 8, right: 8, top: 4, bottom: 4 })
                    .borderRadius(999)
                    .backgroundColor(this.graphLive ? this.palette.control : this.palette.controlTint)
                    .onClick((): void => {
                      clearInterval(this.playTimer);
                      this.graphPlaying = false;
                      this.graphLive = true;
                      this.graphStep = this.maxStepSeq();
                      this.drawGraph();
                    });
                }
                .width('100%')
                .padding(10)
                .borderRadius(12)
                .backgroundColor(this.palette.card)
                .border({ width: 0.5, color: this.palette.lineSubtle })
                .alignItems(VerticalAlign.Center);

                // Interactive Canvas directed graph
                Canvas(this.graphCtx)
                  .width('100%')
                  .height(250)
                  .borderRadius(14)
                  .clip(true)
                  .border({ width: 0.5, color: this.palette.lineSubtle })
                  .onReady((): void => {
                    this.graphCanvasReady = true;
                    this.drawGraph();
                  })
                  .onAreaChange((_old: Area, next: Area): void => {
                    const w = Number(next.width);
                    const h = Number(next.height);
                    if (w > 40 && h > 40) {
                      this.graphWidthVp = w;
                      this.graphHeightVp = h;
                      this.drawGraph();
                    }
                  })
                  .onClick((ev: ClickEvent): void => {
                    this.handleGraphTap(ev.x, ev.y);
                  });

                Text(this.copy().swarmTapNodeHint)
                  .fontSize(11.5).fontColor(this.palette.ink3).width('100%');

                if (this.activeGraphPost() !== null) {
                  this.PostCard(this.activeGraphPost()!, true);
                }
              }
              .width('100%')
              .padding({ left: 14, right: 14, top: 4, bottom: 24 });
            }
            .layoutWeight(1)
            .width('100%');
          }
        }
      }
      .width('100%')
      .height('100%')
      .backgroundColor(this.palette.desk);
    }
  }
}
