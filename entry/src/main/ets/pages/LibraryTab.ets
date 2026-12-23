// The Library tab: what the agents made, the workflow tasks under way, and the ways to the
// workflows and the Marketplace.

import { buildHomeGroups, homeNodeEnd, homeNodeTitle } from '@kettu/kit';
import type { ArtifactSummary, HomeNode, HostSummary } from '@kettu/kit';
import { endKey, endText, hostIsAway, HomeLook } from '../components/home/HomeLook';
import { HomeNodeLabel, HomeRowGround } from '../components/home/HomeRows';
import { KettuIcon } from '../components/KettuIcon';
import { TabTitle } from '../components/TabTopBar';
import type { AppStore } from '../state/AppStore';
import { BarSize, DrawerSize, HomeSize, TypeSize } from '../theme/Metrics';
import type { ThemePalette } from '../theme/Palette';
import type { KettuStrings } from '../theme/Strings';
import { ArtifactsTabView } from './ArtifactsTabView';

const FEW: number = 3;

@Component
export struct LibraryTab {
  @ObjectLink store: AppStore;
  @Prop palette: ThemePalette;
  @Prop strings: KettuStrings;
  @Prop isDark: boolean = false;
  @Prop bottomSpace: number = 96;
  @Prop topTick: number = 0;
  onOpenArtifact: (artifact: ArtifactSummary, sheet?: string) => void = () => {};
  onOpenSession: (sessionId: string) => void = () => {};
  onOpenTask: (hostId: string, taskId: string) => void = () => {};
  onOpenWorkflows: () => void = () => {};
  onOpenMarketplace: () => void = () => {};
  onDockScroll: (delta: number, atTop: boolean) => void = () => {};

  private look(): HomeLook {
    return new HomeLook(this.palette, this.isDark, this.strings.language, this.store.textSizeIndex,
      this.store.reduceMotion);
  }

  /** What waits for the user first, then what runs. */
  private tasks(): HomeNode[] {
    const groups = buildHomeGroups([], this.store.tasks, this.store.taskSessions, null);
    const shown = new Set<string>(this.store.hosts.filter((h: HostSummary): boolean =>
      this.store.selectedHostId === null || h.id === this.store.selectedHostId).map((h: HostSummary): string => h.id));
    return groups.needsYou.concat(groups.running)
      .filter((n: HomeNode): boolean => n.task !== undefined && shown.has(n.hostId)).slice(0, FEW);
  }

  private taskKey(node: HomeNode): string {
    const look = this.look();
    return [node.id, look.id, homeNodeTitle(node), node.task?.status ?? '', endKey(homeNodeEnd(node), Date.now(), look),
      hostIsAway(this.store, this.store.hostById(node.hostId)) ? 'away' : ''].join('\u0001');
  }

  @Builder
  private Way(icon: string, title: string, act: () => void) {
    Row({ space: 10 }) {
      Row() {
        KettuIcon({ icon, iconSize: 18, tint: this.palette.ink });
      }
      .width(HomeSize.mark)
      .justifyContent(FlexAlign.Center);
      Text(title)
        .fontSize(this.look().font(TypeSize.row))
        .fontColor(this.palette.ink)
        .maxLines(1)
        .layoutWeight(1);
      KettuIcon({ icon: 'chevron-right', iconSize: 12, tint: this.palette.faint });
    }
    .width('100%')
    .constraintSize({ minHeight: HomeSize.row })
    .padding({ left: HomeSize.edge, right: HomeSize.edge })
    .accessibilityRole(AccessibilityRoleType.BUTTON)
    .onClick(act);
  }

  @Builder
  private TaskLabel(node: HomeNode) {
    HomeNodeLabel({
      node, top: true, end: homeNodeEnd(node), endText: endText(homeNodeEnd(node), Date.now(), this.look()),
      live: this.store.isHostConnected(node.hostId), look: this.look(),
      computer: this.store.hosts.length > 1 ? this.store.hostById(node.hostId)?.name ?? '' : '',
    });
  }

  build() {
    Column() {
      TabTitle({
        title: this.look().words.library, palette: this.palette, textSizeIndex: this.store.textSizeIndex,
      });
      Column() {
        ForEach(this.tasks(), (node: HomeNode) => {
          HomeRowGround({
            look: this.look(), dim: hostIsAway(this.store, this.store.hostById(node.hostId)),
            onTap: (): void => this.onOpenTask(node.hostId, node.task!.id),
            content: (): void => {
              this.TaskLabel(node);
            },
          });
          Divider().strokeWidth(0.5).color(this.palette.line).margin({ left: HomeSize.session });
        }, (node: HomeNode): string => this.taskKey(node));
        this.Way('workflow', this.look().words.workflows, (): void => this.onOpenWorkflows());
        Divider().strokeWidth(0.5).color(this.palette.line).margin({ left: HomeSize.session });
        this.Way('marketplace', this.look().words.marketplace, (): void => this.onOpenMarketplace());
      }
      .borderRadius(DrawerSize.groupRadius)
      .clip(true)
      .backgroundColor(this.palette.card)
      .margin({ left: 16, right: 16, top: 8 });
      ArtifactsTabView({
        dark: this.isDark,
        store: this.store,
        palette: this.palette,
        strings: this.strings,
        bottomSpace: this.bottomSpace,
        topTick: this.topTick,
        onDockScroll: (delta: number, atTop: boolean): void => this.onDockScroll(delta, atTop),
        onOpenArtifact: (artifact: ArtifactSummary, sheet?: string): void => this.onOpenArtifact(artifact, sheet),
        onOpenSession: (sessionId: string): void => this.onOpenSession(sessionId),
      })
        .layoutWeight(1);
    }
    .width('100%')
    .height('100%')
    .padding({ top: BarSize.top })
    .backgroundColor(this.palette.app);
  }
}
