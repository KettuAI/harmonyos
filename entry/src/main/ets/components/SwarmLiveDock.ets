// Floating Liquid Glass Swarm Live Dock (1:1 parity with iOS PR #222 `SwarmLiveDock.swift`):
// Ready for Integration to mount unconditionally in `SessionDetailPage` above the composer.
// Renders zero height when the session has no active Swarm; otherwise shows Swarm title,
// live active/total count with native 3x3 TurnDots, and latest `#seq @agent: preview` post.

import type { AppStore, HostEventUnsubscribe } from '../state/AppStore';
import type { HostWireEvent } from '../state/LiveSessions';
import {
  buildSessionsSnapshotParams,
  deriveSwarmBadgeSummary,
  extractSwarmFromHostEvent,
  parseSwarmFromSessionSnapshot,
} from '../state/SwarmProtocol';
import type { SwarmBadgeSummary, SwarmSnapshot } from '../state/SwarmProtocol';
import type { ThemePalette } from '../theme/Palette';
import type { AppLanguage } from '../theme/Strings';
import { MONO_FONT_FAMILY } from '../theme/Typography';
import { workbenchSwarmCopy } from '../theme/WorkbenchSwarmStrings';
import type { WorkbenchSwarmCopy } from '../theme/WorkbenchSwarmStrings';
import { KettuIcon } from './KettuIcon';
import { TurnDots } from './TurnDots';

function splitFullSession(fullId: string): [string, string] {
  const idx = fullId.indexOf('/');
  if (idx <= 0) return ['', fullId];
  return [fullId.slice(0, idx), fullId.slice(idx + 1)];
}

function fmtDockCopy(template: string, pairs: [string, string][]): string {
  let out = template;
  for (let i = 0; i < pairs.length; i++) {
    out = out.split(`{${pairs[i][0]}}`).join(pairs[i][1]);
  }
  return out;
}

@Component
export struct SwarmLiveDock {
  @ObjectLink store: AppStore;
  @Prop @Watch('onSessionChanged') sessionId: string = '';
  @Prop palette: ThemePalette;
  @Prop language: AppLanguage = 'en';
  @Prop isDark: boolean = false;
  onOpenSwarm: () => void = () => {};

  @State private snapshot: SwarmSnapshot | null = null;
  @State private coordinatorRawId: string = '';
  private unsub: HostEventUnsubscribe | null = null;

  aboutToAppear(): void {
    this.unsub = this.store.onHostEvent((hId: string, ev: HostWireEvent): void => {
      const parts = splitFullSession(this.sessionId);
      if (parts[0].length === 0 || hId !== parts[0]) return;
      const targetRawId = this.coordinatorRawId.length > 0 ? this.coordinatorRawId : parts[1];
      const extracted = extractSwarmFromHostEvent(ev.type, ev.raw, targetRawId);
      if (extracted !== null) {
        this.snapshot = extracted;
      }
    });
    void this.loadSwarm();
  }

  aboutToDisappear(): void {
    if (this.unsub !== null) {
      this.unsub();
      this.unsub = null;
    }
  }

  onSessionChanged(): void {
    this.snapshot = null;
    this.coordinatorRawId = '';
    void this.loadSwarm();
  }

  private copy(): WorkbenchSwarmCopy {
    return workbenchSwarmCopy(this.language);
  }

  private async loadSwarm(): Promise<void> {
    const parts = splitFullSession(this.sessionId);
    const hostId = parts[0];
    const rawId = parts[1];
    if (hostId.length === 0 || rawId.length === 0) return;
    try {
      const raw = await this.store.requestHost(hostId, 'sessions.snapshot', buildSessionsSnapshotParams(rawId));
      const state = parseSwarmFromSessionSnapshot(raw, rawId);
      if (state.snapshot !== null) {
        this.snapshot = state.snapshot;
        this.coordinatorRawId = rawId;
      } else if (state.coordinatorSessionId !== null && state.coordinatorSessionId !== rawId) {
        this.coordinatorRawId = state.coordinatorSessionId;
        const coordRaw = await this.store.requestHost(
          hostId,
          'sessions.snapshot',
          buildSessionsSnapshotParams(state.coordinatorSessionId),
        );
        const coordState = parseSwarmFromSessionSnapshot(coordRaw, state.coordinatorSessionId);
        this.snapshot = coordState.snapshot;
      }
    } catch {
      // Older hosts or offline sessions simply hide the dock.
    }
  }

  private badge(): SwarmBadgeSummary | null {
    if (this.snapshot === null) return null;
    return deriveSwarmBadgeSummary(this.snapshot);
  }

  private shouldShow(): boolean {
    if (this.snapshot === null) return false;
    const b = this.badge();
    if (b === null) return false;
    return this.snapshot.status !== 'done' || b.activeCount > 0;
  }

  build() {
    if (this.shouldShow() && this.badge() !== null) {
      Row({ space: 10 }) {
        if (this.badge()!.activeCount > 0) {
          TurnDots({ phase: 'chase', color: this.palette.fox, dotGridSize: 14 });
        } else {
          KettuIcon({ icon: 'users', iconSize: 15, tint: this.palette.control });
        }

        Column({ space: 2 }) {
          Row({ space: 6 }) {
            Text(this.copy().swarmDockPrefix.replace('{title}', this.badge()!.title || this.copy().swarmTitle))
              .fontSize(13)
              .fontWeight(600)
              .fontColor(this.palette.ink)
              .maxLines(1)
              .textOverflow({ overflow: TextOverflow.Ellipsis })
              .layoutWeight(1);

            Text(fmtDockCopy(this.copy().subActiveRatio, [
              ['active', `${this.badge()!.activeCount}`],
              ['total', `${this.badge()!.totalCount}`],
            ]))
              .fontSize(11)
              .fontFamily(MONO_FONT_FAMILY)
              .fontWeight(600)
              .fontColor(this.badge()!.activeCount > 0 ? this.palette.att : this.palette.control)
              .padding({ left: 7, right: 7, top: 2, bottom: 2 })
              .borderRadius(999)
              .backgroundColor(this.badge()!.activeCount > 0 ? this.palette.attTint : this.palette.controlTint);
          }
          .width('100%')
          .alignItems(VerticalAlign.Center);

          if (this.badge()!.latestPost !== undefined) {
            Text(`#${this.badge()!.latestPost!.seq} @${this.badge()!.latestPost!.agent}: ${this.badge()!.latestPost!.preview}`)
              .fontSize(11.5)
              .fontColor(this.palette.ink2)
              .maxLines(1)
              .textOverflow({ overflow: TextOverflow.Ellipsis })
              .width('100%');
          }
        }
        .alignItems(HorizontalAlign.Start)
        .layoutWeight(1);

        KettuIcon({ icon: 'chevron-right', iconSize: 14, tint: this.palette.faint });
      }
      .width('100%')
      .padding({ left: 13, right: 11, top: 9, bottom: 9 })
      .margin({ top: 4, bottom: 4 })
      .borderRadius(16)
      .alignItems(VerticalAlign.Center)
      .backgroundBlurStyle(BlurStyle.COMPONENT_ULTRA_THICK, {
        policy: BlurStyleActivePolicy.ALWAYS_ACTIVE,
        colorMode: this.isDark ? ThemeColorMode.DARK : ThemeColorMode.LIGHT,
        inactiveColor: this.palette.card,
      })
      .border({
        width: 0.75,
        color: this.badge()!.activeCount > 0 ? this.palette.attRing : this.palette.control,
      })
      .shadow({ radius: 12, color: '#1F000000', offsetY: 3 })
      .onClick((): void => this.onOpenSwarm());
    }
  }
}
