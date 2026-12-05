// Native HarmonyOS Marketplace page — 1:1 ArkUI port of Kettu for iOS MarketplaceView.swift.
// Features host selector header, + Add Your Own menu, search field, horizontally scrollable category
// filter chips (All / Plugins / Skills / MCP servers / Workflows / Installed / Published), Featured
// horizontal carousel, grouped category cards with 4-row fold & expand, Community listings, MCP library,
// Workflows library, Installed manager, Published view, item detail pages, and interactive sheets.

import { ComponentContent } from '@kit.ArkUI';
import {
  agentOwnPluginName,
  buildMarketSections,
  communityListingOfId,
  formatCompactInstalls,
  formatMarketFoldText,
  makeKeptServerItem,
  makeKeptSkillItem,
  makeServerItem,
  MarketStore,
  marketTitle,
  mcpSpecCommandBase,
  mcpSpecHost,
  mcpSpecIsRemote,
  pluginItemCount,
  pluginTagsFromAdds,
  pluginTagsFromContents,
  shortHomePath,
  workflowEntryGroup,
  workflowEntryNeedsApproval,
} from '@kettu/kit';
import type {
  AgentOwnPlugin,
  AgentOwnSkill,
  BuiltInSkill,
  CommunityItem,
  CommunityPagesState,
  HostSummary,
  InstalledKettuPlugin,
  MarketItem,
  MarketSection,
  MarketServer,
  MarketSkill,
  MarketTab,
  MarketWorkflowEntry,
  McpDiscoveryRow,
  McpStatusServer,
  MineListing,
  PublishDraft,
} from '@kettu/kit';
import type { AppStore } from '../state/AppStore';
import type { LiveAgent } from '../state/LiveSessions';
import type { ThemePalette } from '../theme/Palette';
import type { KettuStrings } from '../theme/Strings';
import { mFmt, MarketCopy, marketStrings } from '../theme/MarketStrings';
import { MONO_FONT_FAMILY, scaledFont } from '../theme/Typography';
import { HostIcon } from '../components/HostIcon';
import { KettuIcon } from '../components/KettuIcon';
import {
  brandNameForServer,
  communityTileArt,
  MarketTile,
  MarketTileArtSpec,
  marketItemArt,
  pluginTileArt,
  workflowEntryArt,
} from '../components/MarketBrands';
import {
  MarketActionButton,
  MarketBannerCard,
  MarketDoneBadge,
  MarketFoldRow,
  MarketKindTag,
  MarketPluginTagsRow,
  MarketSectionHeader,
  MarketToastPill,
} from '../components/MarketParts';
import { MarketSheetModal, MarketSheetRequest } from '../components/MarketSheets';
import { MarketDetailTarget, MarketDetailView } from '../components/MarketDetailView';

interface MarketHostMenuOptions {
  items: MenuElement[];
}

@Builder
function MarketHostMenuBuilder(options: MarketHostMenuOptions) {
  Menu() {
    ForEach(options.items, (item: MenuElement) => {
      MenuItem({ content: item.value })
        .onClick((): void => item.action());
    });
  }
}

const SECTION_FOLD_LIMIT: number = 4;

@Component
export struct MarketplacePage {
  @ObjectLink store: AppStore;
  @Prop palette: ThemePalette;
  @Prop isDark: boolean = false;
  @Prop strings: KettuStrings;
  @Prop initialHostId: string = '';
  @Link subDepth: number;
  @Prop @Watch('onSystemBackSignal') backSignal: number = 0;
  onBack: () => void = () => {};

  @State private activeHostId: string = '';
  @State private revision: number = 0;
  @State private activeTab: MarketTab = 'all';
  @State private searchText: string = '';
  @State private tabList: MarketTab[] = ['all', 'plugins', 'skills', 'mcp', 'workflows', 'installed'];
  @State private toastVisible: boolean = false;
  @State private toastText: string = '';
  @State private toastOk: boolean = true;
  @State private refreshing: boolean = false;
  @State private expandedSections: string[] = [];
  @State private communityShown: number = 4;
  @State private addingMenuOpen: boolean = false;
  @State private activeSheet: MarketSheetRequest = { kind: 'none' };
  @State private sheetRevision: number = 0;
  @State private detailStack: MarketDetailTarget[] = [];

  private market: MarketStore | undefined = undefined;
  private eventUnsub: (() => void) | undefined = undefined;
  private toastTimerId: number = -1;

  aboutToAppear(): void {
    const startHost = this.resolveInitialHost();
    this.switchHost(startHost);
  }

  aboutToDisappear(): void {
    this.teardownMarket();
  }

  private isZh(): boolean {
    return this.strings.language === 'zh-CN';
  }

  private copy(): MarketCopy {
    return marketStrings(this.strings.language);
  }

  private resolveInitialHost(): string {
    if (this.initialHostId.length > 0 && this.store.hostById(this.initialHostId) !== undefined) {
      return this.initialHostId;
    }
    if (this.store.selectedHostId !== null && this.store.hostById(this.store.selectedHostId) !== undefined) {
      return this.store.selectedHostId;
    }
    const connected = this.store.hosts.find((h: HostSummary): boolean => this.store.isHostConnected(h.id));
    return connected?.id ?? this.store.hosts[0]?.id ?? '';
  }

  private currentHost(): HostSummary | undefined {
    return this.store.hostById(this.activeHostId);
  }

  private hostAgents(): LiveAgent[] {
    return this.store.hostAgentsByHost[this.activeHostId] ?? [];
  }

  private agentDisplayName(agentId: string): string {
    return this.hostAgents().find((a: LiveAgent): boolean => a.id === agentId)?.name ?? agentId;
  }

  private syncSubDepth(): void {
    this.subDepth =
      (this.activeSheet.kind !== 'none' ? 1 : 0) +
      (this.addingMenuOpen ? 1 : 0) +
      this.detailStack.length;
  }

  private onSystemBackSignal(): void {
    if (this.activeSheet.kind !== 'none') {
      this.closeSheet();
      return;
    }
    if (this.addingMenuOpen) {
      this.addingMenuOpen = false;
      this.syncSubDepth();
      return;
    }
    if (this.popDetail()) {
      return;
    }
    this.onBack();
  }

  private teardownMarket(): void {
    if (this.toastTimerId >= 0) {
      clearTimeout(this.toastTimerId);
      this.toastTimerId = -1;
    }
    if (this.eventUnsub !== undefined) {
      this.eventUnsub();
      this.eventUnsub = undefined;
    }
    this.market?.dispose();
    this.market = undefined;
  }

  private syncFromMarket(): void {
    const m = this.market;
    this.activeTab = m?.tab ?? 'all';
    this.searchText = m?.query ?? '';
    this.tabList = m?.availableTabs() ?? ['all', 'plugins', 'skills', 'mcp', 'workflows', 'installed'];
    if (m?.toast !== undefined) {
      this.toastVisible = true;
      this.toastText = m.toast.text;
      this.toastOk = m.toast.ok;
    } else {
      this.toastVisible = false;
      this.toastText = '';
    }
    this.revision++;
  }

  private switchHost(hostId: string): void {
    this.teardownMarket();
    this.activeHostId = hostId;
    this.expandedSections = [];
    this.communityShown = 4;
    this.detailStack = [];
    this.activeSheet = { kind: 'none' };
    this.addingMenuOpen = false;
    this.syncSubDepth();
    if (hostId.length === 0) {
      this.syncFromMarket();
      return;
    }
    const hostName = this.store.hostById(hostId)?.name ?? hostId;
    const controller = new MarketStore(
      hostId,
      (hid: string, method: string, params: Object | null): Promise<Object | null> =>
        this.store.requestHost(hid, method, params),
      {
        isZh: this.isZh(),
        locale: this.strings.language,
        hostName,
        agentName: (aid: string): string => this.agentDisplayName(aid),
      },
      (): void => {
        this.syncFromMarket();
        this.scheduleToastClear();
      },
    );
    this.market = controller;
    this.syncFromMarket();
    this.eventUnsub = this.store.subscribeHostEvent(hostId, (event: Record<string, Object>): void => {
      controller.handleEvent(event);
    });
    if (this.store.isHostConnected(hostId)) {
      void controller.open();
    }
    this.revision++;
  }

  private scheduleToastClear(): void {
    if (this.market?.toast === undefined) return;
    if (this.toastTimerId >= 0) clearTimeout(this.toastTimerId);
    const toastId = this.market.toast.id;
    this.toastTimerId = setTimeout((): void => {
      this.toastTimerId = -1;
      if (this.market?.toast?.id === toastId) {
        this.market.clearToast();
      }
    }, 4000);
  }

  private glassStyle(): BackgroundBlurStyleOptions {
    return {
      policy: BlurStyleActivePolicy.ALWAYS_ACTIVE,
      inactiveColor: this.palette.tray,
      colorMode: this.isDark ? ThemeColorMode.DARK : ThemeColorMode.LIGHT,
      adaptiveColor: AdaptiveColor.DEFAULT,
    };
  }

  private openHostPicker(): void {
    if (this.store.hosts.length === 0) return;
    const c = this.copy();
    const items: MenuElement[] = this.store.hosts.map((host: HostSummary): MenuElement => {
      const online = this.store.isHostConnected(host.id);
      const prefix = host.id === this.activeHostId ? '✓ ' : '';
      return {
        value: `${prefix}${host.name} (${online ? c.online : c.offline})`,
        action: (): void => {
          if (host.id !== this.activeHostId) {
            this.switchHost(host.id);
          }
        },
      };
    });
    const ctx = this.getUIContext();
    const menu = new ComponentContent(ctx, wrapBuilder(MarketHostMenuBuilder), { items } as MarketHostMenuOptions);
    ctx.getPromptAction().openMenu(menu, { id: 'marketHostPicker' }, {
      onDisappear: (): void => menu.dispose(),
    }).catch((): void => {
      menu.dispose();
    });
  }

  private openSheet(req: MarketSheetRequest): void {
    this.addingMenuOpen = false;
    this.activeSheet = req;
    this.sheetRevision++;
    this.syncSubDepth();
  }

  private closeSheet(): void {
    this.activeSheet = { kind: 'none' };
    this.sheetRevision++;
    this.syncSubDepth();
  }

  private pushDetail(target: MarketDetailTarget): void {
    this.detailStack = this.detailStack.concat([target]);
    this.syncSubDepth();
  }

  private popDetail(): boolean {
    if (this.detailStack.length === 0) return false;
    this.detailStack = this.detailStack.slice(0, this.detailStack.length - 1);
    this.syncSubDepth();
    return true;
  }

  private tabLabel(tab: MarketTab): string {
    const c = this.copy();
    if (tab === 'plugins') return c.tabPlugins;
    if (tab === 'skills') return c.tabSkills;
    if (tab === 'mcp') return c.tabMcp;
    if (tab === 'workflows') return c.tabWorkflows;
    if (tab === 'installed') return c.tabInstalled;
    if (tab === 'published') return c.tabPublished;
    return c.tabAll;
  }

  private sectionTitle(section: MarketSection): string {
    const c = this.copy();
    if (section.titleKey === 'featured') return c.featured;
    if (section.titleKey === 'fromAnthropic') return c.fromAnthropic;
    if (section.titleKey === 'development') return c.developerTools;
    if (section.titleKey === 'data') return c.data;
    if (section.titleKey === 'productivity') return c.productivity;
    if (section.titleKey === 'design') return c.design;
    if (section.titleKey === 'skills') return c.tabSkills;
    if (section.titleKey === 'mcpServers') return c.tabMcp;
    if (section.titleKey === 'fromPublisher' && section.customTitle !== undefined) {
      return `${c.fromPrefix}${section.customTitle}`;
    }
    return c.moreServers;
  }

  private searchPrompt(): string {
    const c = this.copy();
    const tab = this.market?.tab ?? 'all';
    if (tab === 'installed') return c.searchInstalledPlaceholder;
    if (tab === 'published') return c.searchPublishedPlaceholder;
    return c.searchPlaceholder;
  }

  private sectionItemsVisible(section: MarketSection): MarketItem[] {
    if (this.expandedSections.includes(section.id)) return section.items;
    return section.items.slice(0, SECTION_FOLD_LIMIT);
  }

  private expandSection(id: string): void {
    if (!this.expandedSections.includes(id)) {
      this.expandedSections = this.expandedSections.concat([id]);
    }
  }

  private isDirectoryLoading(): boolean {
    const m = this.market;
    if (m === undefined) return false;
    return (m.catalog === undefined && m.catalogError === undefined) ||
      (m.skills === undefined && m.skillsError === undefined) ||
      m.searching;
  }

  private currentCommunityPages(): CommunityPagesState | undefined {
    const m = this.market;
    if (m === undefined) return undefined;
    return m.communityPages[m.communityScopeKey(m.tab)];
  }

  private itemBusyKey(item: MarketItem): string {
    if (item.kind === 'server' && item.server !== undefined) return item.server.id;
    if (item.kind === 'kept' && item.kept !== undefined) return item.kept.id;
    if (item.kind === 'skill' && item.skill !== undefined) return `skill:${item.skill.id}`;
    if (item.kind === 'keptSkill' && item.keptSkill !== undefined) return `skill:${item.keptSkill.id}`;
    return item.key;
  }

  private itemActionLabel(item: MarketItem): string {
    const c = this.copy();
    const m = this.market;
    if (m === undefined) return '';
    if (item.kind === 'server' && item.server !== undefined) {
      const kept = m.keptServer(item.server.id);
      if (kept !== undefined) {
        if (kept.spec.oauthFlow !== undefined && m.connections[kept.id]?.state === 'needs-reconnect') {
          return c.reconnect;
        }
        return '__DONE__';
      }
      if (item.server.spec.oauthFlow !== undefined) return c.connect;
      if (item.server.spec.inputs.length > 0) return c.setUp;
      return c.install;
    }
    if (item.kind === 'kept' && item.kept !== undefined) {
      if (item.kept.spec.oauthFlow !== undefined && m.connections[item.kept.id]?.state === 'needs-reconnect') {
        return c.reconnect;
      }
      return '__DONE__';
    }
    if (item.kind === 'skill' && item.skill !== undefined) {
      return m.keptSkill(item.skill.id) !== undefined ? '__DONE__' : c.install;
    }
    return '__DONE__';
  }

  private triggerItemAction(item: MarketItem): void {
    const m = this.market;
    if (m === undefined) return;
    if (item.kind === 'server' && item.server !== undefined) {
      const kept = m.keptServer(item.server.id);
      if (kept !== undefined) {
        if (kept.spec.oauthFlow !== undefined && m.connections[kept.id]?.state === 'needs-reconnect') {
          this.openSheet({ kind: 'connect', keptServer: kept });
        }
        return;
      }
      if (item.server.spec.oauthFlow !== undefined) {
        if (item.server.spec.oauthFlow === 'device') {
          this.openSheet({ kind: 'connect', server: item.server });
        } else {
          void m.keepForComputer(item.server, 'all');
        }
      } else {
        this.openSheet({ kind: 'installServer', server: item.server });
      }
    } else if (item.kind === 'kept' && item.kept !== undefined) {
      if (item.kept.spec.oauthFlow !== undefined && m.connections[item.kept.id]?.state === 'needs-reconnect') {
        this.openSheet({ kind: 'connect', keptServer: item.kept });
      }
    } else if (item.kind === 'skill' && item.skill !== undefined) {
      this.openSheet({ kind: 'installSkill', skill: item.skill });
    }
  }

  private itemPublisher(item: MarketItem): string {
    if (item.kind === 'server' && item.server !== undefined) return item.server.publisher;
    if (item.kind === 'skill' && item.skill !== undefined) return item.skill.publisher;
    if (item.kind === 'kept' && item.kept !== undefined) return mcpSpecIsRemote(item.kept.spec) ? mcpSpecHost(item.kept.spec) : mcpSpecCommandBase(item.kept.spec);
    if (item.kind === 'keptSkill' && item.keptSkill !== undefined) return item.keptSkill.origin;
    return '';
  }

  private keptServerArt(server: MarketServer): MarketTileArtSpec {
    const catalogEntry = this.market?.catalogServerById(server.id);
    if (catalogEntry !== undefined) return marketItemArt(makeServerItem(catalogEntry));
    const b = brandNameForServer(undefined, server.name);
    if (b !== undefined) return { mode: 'brand', brand: b };
    return marketItemArt(makeKeptServerItem(server));
  }

  private serverStateText(server: MarketServer): string {
    const c = this.copy();
    const m = this.market;
    if (!server.on) return c.offWord;
    if (server.spec.oauthFlow !== undefined && m !== undefined) {
      const conn = m.connections[server.id];
      if (conn?.state === 'connected') return conn.account ? mFmt(c.connectedAs, conn.account) : c.connectedWord;
      if (conn?.state === 'needs-reconnect') return c.needsReconnecting;
      if (conn?.state === 'error' && conn.message) return conn.message;
      if (m.finishingOnComputer().includes(server.id)) return mFmt(c.finishSignInOn, this.currentHost()?.name ?? '');
      return c.notConnectedWord;
    }
    if (mcpSpecIsRemote(server.spec)) return mFmt(c.connectsTo, mcpSpecHost(server.spec));
    return mcpSpecCommandBase(server.spec);
  }

  private serverStateColor(server: MarketServer): string {
    if (!server.on) return this.palette.ink3;
    if (server.spec.oauthFlow !== undefined && this.market !== undefined) {
      const conn = this.market.connections[server.id];
      if (conn?.state === 'connected') return this.palette.success;
      if (conn?.state === 'error') return this.palette.danger;
      return this.palette.att;
    }
    return this.palette.ink3;
  }

  build() {
    Stack({ alignContent: Alignment.Bottom }) {
      if (this.detailStack.length > 0) {
        MarketDetailView({
          market: this.market,
          storeRevision: this.revision,
          target: this.detailStack[this.detailStack.length - 1],
          hostName: this.currentHost()?.name ?? '',
          agents: this.hostAgents(),
          palette: this.palette,
          isDark: this.isDark,
          copy: this.copy(),
          isZh: this.isZh(),
          textStep: this.store.textSizeIndex,
          backLabel: this.strings.back,
          onBack: (): void => {
            this.popDetail();
          },
          onOpenSheet: (req: MarketSheetRequest): void => this.openSheet(req),
          onOpenItem: (next: MarketDetailTarget): void => this.pushDetail(next),
        });
      } else {
        Column() {
          this.TopHeaderBar();

          Refresh({ refreshing: $$this.refreshing }) {
            Scroll() {
              Column({ space: 18 }) {
                this.SearchAndTabs();

                ForEach([this.revision], (_rev: number) => {
                  Column({ space: 18 }) {
                    // Finishing OAuth on computer banners
                    ForEach(this.market?.finishingOnComputer() ?? [], (id: string) => {
                      Column() {
                        MarketBannerCard({
                          tone: 'warn',
                          icon: 'alert',
                          message: mFmt(
                            this.copy().finishingBanner,
                            this.market?.keptServer(id)?.title ?? id,
                            this.currentHost()?.name ?? '',
                          ),
                          palette: this.palette,
                          textStep: this.store.textSizeIndex,
                        });
                      }
                      .width('100%')
                      .padding({ left: 16, right: 16 });
                    }, (id: string): string => `fin-${id}`);

                    if (this.activeHostId.length === 0 || !this.store.isHostConnected(this.activeHostId)) {
                      Text(mFmt(this.copy().offlineNote, this.currentHost()?.name ?? ''))
                        .fontSize(scaledFont(14, this.store.textSizeIndex))
                        .fontColor(this.palette.ink3)
                        .width('100%')
                        .padding({ left: 20, right: 20, top: 12 });
                    } else if (this.activeTab === 'installed') {
                      this.InstalledBody();
                    } else if (this.activeTab === 'published') {
                      this.PublishedBody();
                    } else if (this.activeTab === 'workflows') {
                      this.WorkflowsBody();
                    } else {
                      this.DirectoryBody();
                    }
                  }
                  .width('100%');
                }, (rev: number): string =>
                  `body-${rev}-${this.activeTab}-${this.expandedSections.join(',')}-${this.communityShown}-${this.activeHostId}`);
              }
              .width('100%')
              .padding({ top: 6, bottom: 36 });
            }
            .height('100%')
            .width('100%')
            .align(Alignment.Top)
            .scrollBar(BarState.Off)
            .edgeEffect(EdgeEffect.Spring);
          }
          .layoutWeight(1)
          .width('100%')
          .onRefreshing((): void => {
            if (this.market !== undefined && this.store.isHostConnected(this.activeHostId)) {
              void this.market.refresh().finally((): void => {
                this.refreshing = false;
              });
            } else {
              this.refreshing = false;
            }
          });
        }
        .width('100%')
        .height('100%')
        .backgroundColor(this.palette.desk);
      }

      // Floating + Add Your Own menu overlay
      if (this.addingMenuOpen) {
        this.AddMenuOverlay();
      }

      // Active sheet overlay
      if (this.activeSheet.kind !== 'none') {
        MarketSheetModal({
          appStore: this.store,
          market: this.market,
          sheetRevision: this.sheetRevision,
          storeRevision: this.revision,
          request: this.activeSheet,
          hostId: this.activeHostId,
          hostName: this.currentHost()?.name ?? '',
          agents: this.hostAgents(),
          palette: this.palette,
          isDark: this.isDark,
          copy: this.copy(),
          isZh: this.isZh(),
          textStep: this.store.textSizeIndex,
          onClose: (): void => this.closeSheet(),
          onFollow: (next: MarketSheetRequest): void => this.openSheet(next),
        });
      }

      // Bottom toast pill
      if (this.toastVisible && this.activeSheet.kind === 'none') {
        MarketToastPill({
          text: this.toastText,
          ok: this.toastOk,
          palette: this.palette,
          textStep: this.store.textSizeIndex,
          onDismiss: (): void => this.market?.clearToast(),
        })
          .margin({ bottom: this.detailStack.length > 0 ? 82 : 16 });
      }
    }
    .width('100%')
    .height('100%');
  }

  // ============================================================================
  // Top Header Bar (matching Image 3: < | 市场 + host selector v | +)
  // ============================================================================

  @Builder
  private TopHeaderBar() {
    Row() {
      Stack({ alignContent: Alignment.Center }) {
        Column()
          .width('100%')
          .height('100%')
          .borderRadius(20)
          .backgroundColor(this.isDark ? '#24FFFFFF' : '#CCFFFFFF')
          .backgroundBlurStyle(BlurStyle.COMPONENT_ULTRA_THICK, this.glassStyle());
        KettuIcon({ icon: 'back', iconSize: 20, tint: this.palette.ink });
      }
      .width(40)
      .height(40)
      .borderRadius(20)
      .clip(true)
      .border({ width: 0.5, color: this.isDark ? '#33FFFFFF' : '#1A000000' })
      .accessibilityText(this.strings.back)
      .onClick((): void => this.onBack());

      Column({ space: 1 }) {
        Text(this.copy().title)
          .fontSize(scaledFont(17, this.store.textSizeIndex))
          .fontWeight(FontWeight.Medium)
          .fontColor(this.palette.ink)
          .maxLines(1);
        if (this.currentHost() !== undefined) {
          Row({ space: 4 }) {
            HostIcon({
              platform: this.currentHost()!.platform ?? '',
              iconSize: 11,
              tint: this.palette.ink3,
            });
            Text(this.currentHost()!.name)
              .fontSize(scaledFont(12.5, this.store.textSizeIndex))
              .fontColor(this.palette.ink3)
              .maxLines(1)
              .textOverflow({ overflow: TextOverflow.Ellipsis })
              .constraintSize({ maxWidth: 160 });
            KettuIcon({ icon: 'chevron-down', iconSize: 11, tint: this.palette.ink3 });
          }
          .alignItems(VerticalAlign.Center);
        }
      }
      .id('marketHostPicker')
      .layoutWeight(1)
      .alignItems(HorizontalAlign.Center)
      .padding({ left: 8, right: 8 })
      .onClick((): void => this.openHostPicker());

      Stack({ alignContent: Alignment.Center }) {
        Column()
          .width('100%')
          .height('100%')
          .borderRadius(20)
          .backgroundColor(this.isDark ? '#24FFFFFF' : '#CCFFFFFF')
          .backgroundBlurStyle(BlurStyle.COMPONENT_ULTRA_THICK, this.glassStyle());
        KettuIcon({
          icon: 'plus',
          iconSize: 19,
          tint: this.store.isHostConnected(this.activeHostId) ? this.palette.ink : this.palette.disabled,
        });
      }
      .width(40)
      .height(40)
      .borderRadius(20)
      .clip(true)
      .border({ width: 0.5, color: this.isDark ? '#33FFFFFF' : '#1A000000' })
      .accessibilityText(this.copy().addYourOwn)
      .onClick((): void => {
        if (this.store.isHostConnected(this.activeHostId)) {
          this.addingMenuOpen = !this.addingMenuOpen;
          this.syncSubDepth();
        }
      });
    }
    .width('100%')
    .height(56)
    .padding({ left: 16, right: 16 })
    .backgroundColor(this.palette.desk);
  }

  // ============================================================================
  // Search Field & Horizontal Filter Chips (List with Axis.Horizontal for reliable taps!)
  // ============================================================================

  @Builder
  private SearchAndTabs() {
    Column({ space: 10 }) {
      // Search bar matching Image 3
      Column() {
        Row({ space: 8 }) {
          KettuIcon({ icon: 'search', iconSize: 17, tint: this.palette.ink3 });
          TextInput({ placeholder: this.searchPrompt(), text: this.searchText })
            .fontSize(scaledFont(15, this.store.textSizeIndex))
            .fontColor(this.palette.ink)
            .placeholderColor(this.palette.ink3)
            .backgroundColor(Color.Transparent)
            .padding(0)
            .layoutWeight(1)
            .onChange((val: string): void => {
              this.searchText = val;
              this.market?.setQuery(val);
              this.communityShown = 4;
            });
          if (this.searchText.length > 0) {
            KettuIcon({ icon: 'close', iconSize: 15, tint: this.palette.ink3 })
              .onClick((): void => {
                this.searchText = '';
                this.market?.setQuery('');
                this.communityShown = 4;
              });
          }
        }
        .width('100%')
        .height(40)
        .padding({ left: 13, right: 13 })
        .borderRadius(12)
        .backgroundColor(this.palette.card)
        .border({ width: 0.5, color: this.palette.lineSubtle });
      }
      .width('100%')
      .padding({ left: 16, right: 16 });

      // Category filter pills (using horizontal List so ArkUI never swallows taps!)
      List({ space: 8 }) {
        ForEach(this.tabList, (tab: MarketTab) => {
          ListItem() {
            Text(this.tabLabel(tab))
              .fontSize(scaledFont(14, this.store.textSizeIndex))
              .fontWeight(this.activeTab === tab ? FontWeight.Medium : FontWeight.Normal)
              .fontColor(this.activeTab === tab ? this.palette.onFill : this.palette.ink2)
              .padding({ left: 14, right: 14, top: 7, bottom: 7 })
              .borderRadius(18)
              .backgroundColor(this.activeTab === tab ? this.palette.inkFill : this.palette.card)
              .border({ width: 0.5, color: this.activeTab === tab ? Color.Transparent : this.palette.lineSubtle })
              .onClick((): void => {
                this.activeTab = tab;
                this.market?.setTab(tab);
                this.communityShown = 4;
              });
          }
        }, (tab: MarketTab): string => `${tab}:${this.activeTab === tab}`);
      }
      .listDirection(Axis.Horizontal)
      .scrollBar(BarState.Off)
      .width('100%')
      .height(36)
      .contentStartOffset(16)
      .contentEndOffset(16);
    }
    .width('100%');
  }

  // ============================================================================
  // Directory Body (All / Plugins / Skills / MCP servers)
  // ============================================================================

  @Builder
  private DirectoryBody() {
    if (this.market?.tab === 'plugins' && !this.market.pluginsSupported) {
      Text(this.copy().pluginsUnsupported)
        .fontSize(scaledFont(13.5, this.store.textSizeIndex))
        .fontColor(this.palette.ink3)
        .width('100%')
        .padding({ left: 20, right: 20 });
    } else {
      if (this.market?.tab === 'mcp' && (this.market.query.trim().length === 0)) {
        this.McpTabExtras();
      }

      if (this.isDirectoryLoading() &&
        buildMarketSections(this.market?.catalog, this.market?.skills, this.market?.search, this.market?.tab ?? 'all', this.market?.query ?? '').length === 0) {
        Row() {
          LoadingProgress().width(28).height(28).color(this.palette.control);
        }
        .width('100%')
        .justifyContent(FlexAlign.Center)
        .padding({ top: 36, bottom: 36 });
      } else {
        ForEach(
          buildMarketSections(this.market?.catalog, this.market?.skills, this.market?.search, this.market?.tab ?? 'all', this.market?.query ?? ''),
          (section: MarketSection) => {
            if (section.cards) {
              this.FeaturedSectionView(section);
            } else {
              this.GroupedSectionView(section);
            }
          },
          (section: MarketSection): string =>
            `${section.id}:${section.items.length}:${this.expandedSections.includes(section.id)}:${this.revision}`,
        );
      }

      this.CommunitySectionsView();

      if (!this.isDirectoryLoading() &&
        buildMarketSections(this.market?.catalog, this.market?.skills, this.market?.search, this.market?.tab ?? 'all', this.market?.query ?? '').length === 0 &&
        this.currentCommunityPages()?.read === true &&
        (this.currentCommunityPages()?.items.length ?? 0) === 0 &&
        (this.currentCommunityPages()?.yours.length ?? 0) === 0) {
        Column({ space: 8 }) {
          KettuIcon({ icon: 'search', iconSize: 28, tint: this.palette.faint });
          Text(this.copy().nothingFound)
            .fontSize(scaledFont(16, this.store.textSizeIndex))
            .fontWeight(FontWeight.Medium)
            .fontColor(this.palette.ink);
          Text((this.market?.query ?? '').trim().length > 0
            ? mFmt(this.copy().nothingMatches, (this.market?.query ?? '').trim())
            : this.market?.tab === 'plugins' ? this.copy().noPluginsYet : this.copy().nothingFound)
            .fontSize(scaledFont(13.5, this.store.textSizeIndex))
            .fontColor(this.palette.ink3)
            .textAlign(TextAlign.Center);
        }
        .width('100%')
        .padding({ left: 28, right: 28, top: 32, bottom: 24 });
      }
    }
  }

  @Builder
  private FeaturedSectionView(section: MarketSection) {
    Column({ space: 4 }) {
      Column() {
        MarketSectionHeader({
          title: this.sectionTitle(section),
          countText: mFmt(this.copy().itemsCount, `${section.items.length}`),
          palette: this.palette,
          textStep: this.store.textSizeIndex,
        });
      }
      .width('100%')
      .padding({ left: 16, right: 16 });

      List({ space: 10 }) {
        ForEach(section.items, (item: MarketItem) => {
          ListItem() {
            Column({ space: 0 }) {
              Row() {
                MarketTile({ art: marketItemArt(item), tileSize: 'list', palette: this.palette, isDark: this.isDark });
                Blank().layoutWeight(1);
                this.ItemTrailingAction(item);
              }
              .width('100%')
              .alignItems(VerticalAlign.Top);

              Row({ space: 6 }) {
                Text(item.title)
                  .fontSize(scaledFont(15.5, this.store.textSizeIndex))
                  .fontWeight(FontWeight.Medium)
                  .fontColor(this.palette.ink)
                  .maxLines(1)
                  .textOverflow({ overflow: TextOverflow.Ellipsis })
                  .constraintSize({ maxWidth: 136 });
                MarketKindTag({
                  label: (item.kind === 'skill' || item.kind === 'keptSkill') ? this.copy().kindSkill : this.copy().kindMcp,
                  icon: (item.kind === 'skill' || item.kind === 'keptSkill') ? 'sparkles' : 'mcp',
                  palette: this.palette,
                  textStep: this.store.textSizeIndex,
                });
              }
              .width('100%')
              .margin({ top: 11 });

              Text(item.line)
                .fontSize(scaledFont(13.5, this.store.textSizeIndex))
                .lineHeight(scaledFont(19, this.store.textSizeIndex))
                .fontColor(this.palette.ink2)
                .maxLines(3)
                .textOverflow({ overflow: TextOverflow.Ellipsis })
                .width('100%')
                .margin({ top: 5 });
            }
            .width(236)
            .height(166)
            .padding({ left: 14, right: 14, top: 14, bottom: 14 })
            .alignItems(HorizontalAlign.Start)
            .borderRadius(18)
            .backgroundColor(this.palette.card)
            .border({ width: 0.5, color: this.palette.line })
            .onClick((): void => this.pushDetail({ kind: 'item', item }));
          }
        }, (item: MarketItem): string => `${item.key}:${this.itemActionLabel(item)}:${this.market?.busy.has(this.itemBusyKey(item))}`);
      }
      .listDirection(Axis.Horizontal)
      .scrollBar(BarState.Off)
      .width('100%')
      .height(170)
      .contentStartOffset(16)
      .contentEndOffset(16);
    }
    .width('100%');
  }

  @Builder
  private GroupedSectionView(section: MarketSection) {
    Column() {
      MarketSectionHeader({
        title: this.sectionTitle(section),
        countText: mFmt(this.copy().itemsCount, `${section.items.length}`),
        palette: this.palette,
        textStep: this.store.textSizeIndex,
      });
      Column() {
        ForEach(this.sectionItemsVisible(section), (item: MarketItem, index: number) => {
          if (index > 0) Divider().color(this.palette.lineSubtle).strokeWidth(0.5).margin({ left: 66 });
          this.DirectoryItemRow(item);
        }, (item: MarketItem): string => `${item.key}:${this.itemActionLabel(item)}:${this.market?.busy.has(this.itemBusyKey(item))}`);

        if (!this.expandedSections.includes(section.id) && section.items.length > SECTION_FOLD_LIMIT) {
          Divider().color(this.palette.lineSubtle).strokeWidth(0.5).margin({ left: 66 });
          MarketFoldRow({
            tiles: section.items.slice(SECTION_FOLD_LIMIT, SECTION_FOLD_LIMIT + 3).map(marketItemArt),
            label: formatMarketFoldText(
              section.items.slice(SECTION_FOLD_LIMIT, SECTION_FOLD_LIMIT + 2).map((i: MarketItem): string => i.title),
              section.items.length - SECTION_FOLD_LIMIT,
              false,
              this.isZh(),
            ),
            palette: this.palette,
            isDark: this.isDark,
            textStep: this.store.textSizeIndex,
            onTap: (): void => this.expandSection(section.id),
          });
        }
      }
      .width('100%')
      .borderRadius(16)
      .backgroundColor(this.palette.card)
      .border({ width: 0.5, color: this.palette.line })
      .clip(true);
    }
    .width('100%')
    .padding({ left: 16, right: 16 });
  }

  @Builder
  private DirectoryItemRow(item: MarketItem) {
    Row({ space: 12 }) {
      MarketTile({ art: marketItemArt(item), tileSize: 'list', palette: this.palette, isDark: this.isDark });
      Column({ space: 3 }) {
        Text(item.title)
          .fontSize(scaledFont(15.5, this.store.textSizeIndex))
          .fontWeight(FontWeight.Medium)
          .fontColor(this.palette.ink)
          .maxLines(1)
          .textOverflow({ overflow: TextOverflow.Ellipsis });
        Row({ space: 5 }) {
          MarketKindTag({
            label: (item.kind === 'skill' || item.kind === 'keptSkill') ? this.copy().kindSkill : this.copy().kindMcp,
            icon: (item.kind === 'skill' || item.kind === 'keptSkill') ? 'sparkles' : 'mcp',
            palette: this.palette,
            textStep: this.store.textSizeIndex,
          });
          if (this.itemPublisher(item).length > 0) {
            Text(this.itemPublisher(item))
              .fontSize(scaledFont(12.5, this.store.textSizeIndex))
              .fontColor(this.palette.ink3)
              .maxLines(1)
              .textOverflow({ overflow: TextOverflow.Ellipsis })
              .layoutWeight(1);
          }
        }
        .width('100%');
        if (item.line.length > 0) {
          Text(item.line)
            .fontSize(scaledFont(13.5, this.store.textSizeIndex))
            .lineHeight(scaledFont(19, this.store.textSizeIndex))
            .fontColor(this.palette.ink2)
            .maxLines(2)
            .textOverflow({ overflow: TextOverflow.Ellipsis });
        }
      }
      .alignItems(HorizontalAlign.Start)
      .layoutWeight(1);

      this.ItemTrailingAction(item);
    }
    .width('100%')
    .alignItems(VerticalAlign.Top)
    .padding({ left: 14, right: 14, top: 11, bottom: 11 })
    .onClick((): void => this.pushDetail({ kind: 'item', item }));
  }

  @Builder
  private ItemTrailingAction(item: MarketItem) {
    if (this.itemActionLabel(item) === '__DONE__') {
      MarketDoneBadge({ palette: this.palette, label: this.copy().installed });
    } else {
      MarketActionButton({
        label: this.itemActionLabel(item),
        busy: this.market?.busy.has(this.itemBusyKey(item)) === true,
        palette: this.palette,
        isDark: this.isDark,
        textStep: this.store.textSizeIndex,
        onTap: (): void => this.triggerItemAction(item),
      });
    }
  }

  // ============================================================================
  // Community Sections (Yours + Community with pagination)
  // ============================================================================

  @Builder
  private CommunitySectionsView() {
    if (this.currentCommunityPages() !== undefined && !this.currentCommunityPages()!.signedIn) {
      Column() {
        MarketSectionHeader({ title: this.copy().community, palette: this.palette, textStep: this.store.textSizeIndex });
        Row({ space: 12 }) {
          MarketTile({ art: { mode: 'glyph', icon: 'user' }, tileSize: 'list', palette: this.palette, isDark: this.isDark });
          Column({ space: 2 }) {
            Text(mFmt(this.copy().notSignedInTitle, this.currentHost()?.name ?? ''))
              .fontSize(scaledFont(15, this.store.textSizeIndex))
              .fontWeight(FontWeight.Medium)
              .fontColor(this.palette.ink);
            Text(mFmt(this.copy().notSignedInBody, this.currentHost()?.name ?? ''))
              .fontSize(scaledFont(13, this.store.textSizeIndex))
              .fontColor(this.palette.ink2);
          }
          .alignItems(HorizontalAlign.Start)
          .layoutWeight(1);
        }
        .width('100%')
        .padding(14)
        .borderRadius(16)
        .backgroundColor(this.palette.card)
        .border({ width: 0.5, color: this.palette.line });
      }
      .width('100%')
      .padding({ left: 16, right: 16 });
    } else if (this.currentCommunityPages()?.read === true) {
      if (this.currentCommunityPages()!.yours.length > 0) {
        Column() {
          MarketSectionHeader({
            title: this.copy().yours,
            countText: mFmt(this.copy().itemsCount, `${this.currentCommunityPages()!.yours.length}`),
            palette: this.palette,
            textStep: this.store.textSizeIndex,
          });
          Column() {
            ForEach(this.currentCommunityPages()!.yours, (item: CommunityItem, index: number) => {
              if (index > 0) Divider().color(this.palette.lineSubtle).strokeWidth(0.5).margin({ left: 66 });
              this.CommunityRowView(item);
            }, (item: CommunityItem): string => `yours-${item.id}:${this.revision}`);
          }
          .width('100%')
          .borderRadius(16)
          .backgroundColor(this.palette.card)
          .border({ width: 0.5, color: this.palette.line })
          .clip(true);
        }
        .width('100%')
        .padding({ left: 16, right: 16 });
      }

      if (this.currentCommunityPages()!.items.length > 0 || this.currentCommunityPages()!.error !== undefined) {
        Column() {
          MarketSectionHeader({
            title: this.copy().community,
            countText: this.currentCommunityPages()!.next !== undefined
              ? `${this.currentCommunityPages()!.items.length}+`
              : mFmt(this.copy().itemsCount, `${this.currentCommunityPages()!.items.length}`),
            palette: this.palette,
            textStep: this.store.textSizeIndex,
          });
          Column() {
            ForEach(this.currentCommunityPages()!.items.slice(0, this.communityShown), (item: CommunityItem, index: number) => {
              if (index > 0) Divider().color(this.palette.lineSubtle).strokeWidth(0.5).margin({ left: 66 });
              this.CommunityRowView(item);
            }, (item: CommunityItem): string => `comm-${item.id}:${this.revision}`);

            if (this.currentCommunityPages()!.items.length > this.communityShown ||
              this.currentCommunityPages()!.next !== undefined) {
              Divider().color(this.palette.lineSubtle).strokeWidth(0.5).margin({ left: 66 });
              MarketFoldRow({
                tiles: this.currentCommunityPages()!.items
                  .slice(this.communityShown, this.communityShown + 3)
                  .map((i: CommunityItem): MarketTileArtSpec => communityTileArt(i.kind, i.slug)),
                label: formatMarketFoldText(
                  this.currentCommunityPages()!.items.slice(this.communityShown, this.communityShown + 2)
                    .map((i: CommunityItem): string => i.name),
                  Math.max(0, this.currentCommunityPages()!.items.length - this.communityShown),
                  this.currentCommunityPages()!.next !== undefined,
                  this.isZh(),
                ),
                busy: this.currentCommunityPages()!.loading,
                palette: this.palette,
                isDark: this.isDark,
                textStep: this.store.textSizeIndex,
                onTap: (): void => {
                  const rest = this.currentCommunityPages()!.items.length - this.communityShown;
                  this.communityShown += 20;
                  if (this.currentCommunityPages()?.next !== undefined && rest < 20 && this.market !== undefined) {
                    void this.market.loadMoreCommunity(this.market.tab);
                  }
                },
              });
            }
            if (this.currentCommunityPages()!.error !== undefined) {
              Text(this.currentCommunityPages()!.error!)
                .fontSize(scaledFont(13.5, this.store.textSizeIndex))
                .fontColor(this.palette.ink3)
                .padding(14);
            }
          }
          .width('100%')
          .borderRadius(16)
          .backgroundColor(this.palette.card)
          .border({ width: 0.5, color: this.palette.line })
          .clip(true);
        }
        .width('100%')
        .padding({ left: 16, right: 16 });
      }
    }
  }

  @Builder
  private CommunityRowView(item: CommunityItem) {
    Row({ space: 12 }) {
      MarketTile({ art: communityTileArt(item.kind, item.slug), tileSize: 'list', palette: this.palette, isDark: this.isDark });
      Column({ space: 3 }) {
        Text(item.name)
          .fontSize(scaledFont(15.5, this.store.textSizeIndex))
          .fontWeight(FontWeight.Medium)
          .fontColor(this.palette.ink)
          .maxLines(1)
          .textOverflow({ overflow: TextOverflow.Ellipsis });
        Row({ space: 5 }) {
          MarketKindTag({
            label: item.kind === 'skill' ? this.copy().kindSkill
              : item.kind === 'workflow' ? this.copy().kindWorkflow
                : item.kind === 'agent-plugin' ? this.copy().kindPlugin : this.copy().kindMcp,
            icon: item.kind === 'skill' ? 'sparkles'
              : item.kind === 'workflow' ? 'flowchart'
                : item.kind === 'agent-plugin' ? 'puzzle' : 'mcp',
            palette: this.palette,
            textStep: this.store.textSizeIndex,
          });
          Text(`@${item.handle}`)
            .fontSize(scaledFont(12.5, this.store.textSizeIndex))
            .fontColor(this.palette.ink3)
            .maxLines(1);
          if (item.installs !== undefined && item.installs > 0) {
            Text(`· ${formatCompactInstalls(item.installs, this.isZh())}`)
              .fontSize(scaledFont(12.5, this.store.textSizeIndex))
              .fontColor(this.palette.ink3)
              .maxLines(1);
          }
        }
        if (item.kind === 'workflow' && item.steps !== undefined && item.steps.length > 0) {
          Text(item.steps.join(' · '))
            .fontSize(scaledFont(13, this.store.textSizeIndex))
            .fontColor(this.palette.ink2)
            .maxLines(2)
            .textOverflow({ overflow: TextOverflow.Ellipsis });
        } else if (item.description.length > 0) {
          Text(item.description)
            .fontSize(scaledFont(13.5, this.store.textSizeIndex))
            .fontColor(this.palette.ink2)
            .maxLines(2)
            .textOverflow({ overflow: TextOverflow.Ellipsis });
        }
        if (item.kind === 'agent-plugin' && item.adds !== undefined && item.adds.length > 0) {
          MarketPluginTagsRow({
            tags: pluginTagsFromAdds(item.adds),
            isZh: this.isZh(),
            palette: this.palette,
            textStep: this.store.textSizeIndex,
          });
        }
      }
      .alignItems(HorizontalAlign.Start)
      .layoutWeight(1);

      if (this.market?.communityInstalledHere(item.id, item.kind)) {
        if (item.kind !== 'mcp-server' && this.market.communityUpdateVersion(item.id, item.kind) !== undefined) {
          MarketActionButton({
            label: this.copy().update,
            busy: this.market.busy.has(`community:${item.id}`),
            palette: this.palette,
            isDark: this.isDark,
            textStep: this.store.textSizeIndex,
            onTap: (): void => {
              if (item.kind === 'workflow') void this.market?.addCommunityWorkflow(item.id, item.name, true);
              else if (item.kind === 'agent-plugin') {
                const p = this.market?.pluginByListing(item.id);
                if (p !== undefined) void this.market?.checkPluginUpdate(p);
              }
            },
          });
        } else {
          MarketDoneBadge({ palette: this.palette, label: this.copy().installed });
        }
      } else if (item.kind !== 'plugin') {
        MarketActionButton({
          label: item.kind === 'workflow' ? this.copy().add : this.copy().install,
          busy: this.market?.busy.has(`community:${item.id}`) === true,
          palette: this.palette,
          isDark: this.isDark,
          textStep: this.store.textSizeIndex,
          onTap: (): void => {
            if (item.kind === 'skill') {
              this.openSheet({ kind: 'communitySkill', communityItem: item });
            } else if (item.kind === 'workflow') {
              void this.market?.addCommunityWorkflow(item.id, item.name);
            } else if (item.kind === 'agent-plugin') {
              this.openSheet({ kind: 'pluginInstall', pluginSource: { kind: 'kettu', id: item.id }, pluginTitle: item.name });
            } else {
              this.pushDetail({ kind: 'community', listingId: item.id, listingName: item.name, communityItem: item });
            }
          },
        });
      }
    }
    .width('100%')
    .alignItems(VerticalAlign.Top)
    .padding({ left: 14, right: 14, top: 11, bottom: 11 })
    .onClick((): void => {
      this.pushDetail({ kind: 'community', listingId: item.id, listingName: item.name, communityItem: item });
    });
  }

  // ============================================================================
  // MCP Tab Extras (Your servers + Found elsewhere)
  // ============================================================================

  @Builder
  private McpTabExtras() {
    Column({ space: 18 }) {
      // Your servers
      Column() {
        MarketSectionHeader({
          title: this.copy().yourServers,
          countText: `${this.market?.kept?.mcp.length ?? 0}`,
          palette: this.palette,
          textStep: this.store.textSizeIndex,
        });
        if ((this.market?.kept?.mcp.length ?? 0) === 0 && this.market?.kept !== undefined) {
          Text(this.copy().noMcpServersYet)
            .fontSize(scaledFont(13.5, this.store.textSizeIndex))
            .fontColor(this.palette.ink3)
            .padding({ left: 4, top: 2 });
        } else if ((this.market?.kept?.mcp.length ?? 0) > 0) {
          Column() {
            ForEach(this.market!.kept!.mcp, (server: MarketServer, index: number) => {
              if (index > 0) Divider().color(this.palette.lineSubtle).strokeWidth(0.5).margin({ left: 66 });
              this.InstalledServerRow(server);
            }, (server: MarketServer): string => `your-mcp-${server.id}:${server.on}:${this.revision}`);
          }
          .width('100%')
          .borderRadius(16)
          .backgroundColor(this.palette.card)
          .border({ width: 0.5, color: this.palette.line })
          .clip(true);
        }
      }
      .width('100%');

      // Found elsewhere
      if (this.market?.discovery !== undefined && this.market.discovery.servers.length > 0) {
        Column() {
          MarketSectionHeader({
            title: this.copy().foundElsewhere,
            countText: `${this.market.discovery.servers.length}`,
            palette: this.palette,
            textStep: this.store.textSizeIndex,
          });
          Column() {
            ForEach(this.market.discovery.servers.slice(0, 5), (row: McpDiscoveryRow, index: number) => {
              if (index > 0) Divider().color(this.palette.lineSubtle).strokeWidth(0.5).margin({ left: 66 });
              Row({ space: 12 }) {
                MarketTile({
                  art: { mode: 'glyph', icon: 'mcp' },
                  tileSize: 'list',
                  palette: this.palette,
                  isDark: this.isDark,
                });
                Column({ space: 2 }) {
                  Text(marketTitle(row.name))
                    .fontSize(scaledFont(15, this.store.textSizeIndex))
                    .fontWeight(FontWeight.Medium)
                    .fontColor(this.palette.ink);
                  Text(row.sources[0]?.path ? shortHomePath(row.sources[0].path) : '')
                    .fontSize(scaledFont(12, this.store.textSizeIndex))
                    .fontFamily(MONO_FONT_FAMILY)
                    .fontColor(this.palette.ink3)
                    .maxLines(1)
                    .textOverflow({ overflow: TextOverflow.Ellipsis });
                }
                .alignItems(HorizontalAlign.Start)
                .layoutWeight(1);
                MarketActionButton({
                  label: this.copy().importAction.replace('…', ''),
                  palette: this.palette,
                  isDark: this.isDark,
                  textStep: this.store.textSizeIndex,
                  onTap: (): void => {
                    void this.market?.addMcpFromPreview([row], 'all');
                  },
                });
              }
              .width('100%')
              .padding({ left: 14, right: 14, top: 11, bottom: 11 });
            }, (row: McpDiscoveryRow): string => `disc-${row.id}`);
          }
          .width('100%')
          .borderRadius(16)
          .backgroundColor(this.palette.card)
          .border({ width: 0.5, color: this.palette.line })
          .clip(true);
        }
        .width('100%');
      }
    }
    .width('100%')
    .padding({ left: 16, right: 16 });
  }

  // ============================================================================
  // Workflows Tab
  // ============================================================================

  @Builder
  private WorkflowsBody() {
    Column({ space: 18 }) {
      if ((this.market?.query ?? '').trim().length === 0) {
        Text(this.copy().workflowIntro)
          .fontSize(scaledFont(13.5, this.store.textSizeIndex))
          .lineHeight(scaledFont(19, this.store.textSizeIndex))
          .fontColor(this.palette.ink3)
          .width('100%')
          .padding({ left: 20, right: 20 });
      }

      if (this.filteredWorkflows('official').length > 0) {
        this.WorkflowGroupCard(this.copy().officialWorkflows, this.filteredWorkflows('official'));
      }

      this.CommunitySectionsView();

      if (this.filteredWorkflows('added').length > 0) {
        this.WorkflowGroupCard(this.copy().addedFromGithub, this.filteredWorkflows('added'));
      }
      if (this.filteredWorkflows('yours').length > 0) {
        this.WorkflowGroupCard(this.copy().yourWorkflows, this.filteredWorkflows('yours'));
      }

      if ((this.market?.query ?? '').trim().length === 0) {
        Column() {
          Row({ space: 12 }) {
            MarketTile({ art: { mode: 'glyph', icon: 'link' }, tileSize: 'list', palette: this.palette, isDark: this.isDark });
            Column({ space: 2 }) {
              Text(this.copy().addWorkflowTitle.replace('…', ''))
                .fontSize(scaledFont(15, this.store.textSizeIndex))
                .fontWeight(FontWeight.Medium)
                .fontColor(this.palette.ink);
              Text(this.copy().addWorkflowNote)
                .fontSize(scaledFont(12.5, this.store.textSizeIndex))
                .fontColor(this.palette.ink3);
            }
            .alignItems(HorizontalAlign.Start)
            .layoutWeight(1);
            KettuIcon({ icon: 'chevron-right', iconSize: 15, tint: this.palette.faint });
          }
          .width('100%')
          .padding(14)
          .borderRadius(16)
          .backgroundColor(this.palette.card)
          .border({ width: 0.5, color: this.palette.line })
          .onClick((): void => this.openSheet({ kind: 'addWorkflow' }));
        }
        .width('100%')
        .padding({ left: 16, right: 16 });
      }
    }
    .width('100%');
  }

  private filteredWorkflows(group: 'official' | 'added' | 'yours'): MarketWorkflowEntry[] {
    const needle = (this.market?.query ?? '').trim().toLowerCase();
    return (this.market?.workflows ?? []).filter((w: MarketWorkflowEntry): boolean => {
      if (workflowEntryGroup(w) !== group) return false;
      if (needle.length === 0) return true;
      return `${w.name} ${w.description ?? ''}`.toLowerCase().includes(needle);
    });
  }

  @Builder
  private WorkflowGroupCard(title: string, rows: MarketWorkflowEntry[]) {
    Column() {
      MarketSectionHeader({
        title,
        countText: mFmt(this.copy().itemsCount, `${rows.length}`),
        palette: this.palette,
        textStep: this.store.textSizeIndex,
      });
      Column() {
        ForEach(rows, (entry: MarketWorkflowEntry, index: number) => {
          if (index > 0) Divider().color(this.palette.lineSubtle).strokeWidth(0.5).margin({ left: 66 });
          Row({ space: 12 }) {
            MarketTile({ art: workflowEntryArt(entry), tileSize: 'list', palette: this.palette, isDark: this.isDark });
            Column({ space: 3 }) {
              Text(entry.name)
                .fontSize(scaledFont(15.5, this.store.textSizeIndex))
                .fontWeight(FontWeight.Medium)
                .fontColor(this.palette.ink)
                .maxLines(1);
              Row({ space: 5 }) {
                MarketKindTag({ label: this.copy().kindWorkflow, icon: 'flowchart', palette: this.palette, textStep: this.store.textSizeIndex });
                Text(mFmt(this.copy().stepsWord, `${entry.steps.length}`))
                  .fontSize(scaledFont(12.5, this.store.textSizeIndex))
                  .fontColor(this.palette.ink3);
              }
              if (workflowEntryNeedsApproval(entry)) {
                Text(entry.approval === 'changed' ? this.copy().changedNeedsApproval : this.copy().needsApproval)
                  .fontSize(scaledFont(13, this.store.textSizeIndex))
                  .fontWeight(FontWeight.Medium)
                  .fontColor(this.palette.warning);
              } else if (entry.steps.length > 0) {
                Text(entry.steps.map((s): string => s.name).join(' · '))
                  .fontSize(scaledFont(13, this.store.textSizeIndex))
                  .fontColor(this.palette.ink2)
                  .maxLines(2)
                  .textOverflow({ overflow: TextOverflow.Ellipsis });
              }
            }
            .alignItems(HorizontalAlign.Start)
            .layoutWeight(1);
            KettuIcon({ icon: 'chevron-right', iconSize: 15, tint: this.palette.faint });
          }
          .width('100%')
          .padding({ left: 14, right: 14, top: 13, bottom: 13 })
          .onClick((): void => this.pushDetail({ kind: 'workflow', workflowId: entry.id }));
        }, (entry: MarketWorkflowEntry): string => `wf-${entry.id}:${entry.approval}`);
      }
      .width('100%')
      .borderRadius(16)
      .backgroundColor(this.palette.card)
      .border({ width: 0.5, color: this.palette.line })
      .clip(true);
    }
    .width('100%')
    .padding({ left: 16, right: 16 });
  }

  // ============================================================================
  // Installed Tab
  // ============================================================================

  private builtInKettuServer(): McpStatusServer | undefined {
    return this.market?.status?.servers.find((s: McpStatusServer): boolean => s.builtIn);
  }

  private filteredInstalledServers(): MarketServer[] {
    const q = (this.market?.query ?? '').trim().toLowerCase();
    return (this.market?.kept?.mcp ?? []).filter((s: MarketServer): boolean =>
      q.length === 0 || `${s.title} ${s.name} ${s.id}`.toLowerCase().includes(q));
  }

  private filteredInstalledSkills(): MarketSkill[] {
    const q = (this.market?.query ?? '').trim().toLowerCase();
    return (this.market?.kept?.skills ?? []).filter((s: MarketSkill): boolean =>
      q.length === 0 || `${s.name} ${s.description}`.toLowerCase().includes(q));
  }

  private filteredInstalledPlugins(): InstalledKettuPlugin[] {
    const q = (this.market?.query ?? '').trim().toLowerCase();
    return (this.market?.installedPlugins ?? []).filter((p: InstalledKettuPlugin): boolean =>
      q.length === 0 || `${p.contents.title} ${p.contents.name} ${p.contents.description}`.toLowerCase().includes(q));
  }

  @Builder
  private InstalledBody() {
    Column({ space: 18 }) {
      // Built-in (Kettu MCP server & built-in skills)
      if (this.builtInKettuServer() !== undefined || (this.market?.skills?.builtIn?.length ?? 0) > 0) {
        Column() {
          MarketSectionHeader({
            title: this.copy().builtIn,
            countText: mFmt(
              this.copy().itemsCount,
              `${(this.builtInKettuServer() !== undefined ? 1 : 0) + ((this.market?.skills?.builtIn?.length ?? 0) > 0 ? 1 : 0)}`,
            ),
            palette: this.palette,
            textStep: this.store.textSizeIndex,
          });
          Column() {
            if (this.builtInKettuServer() !== undefined) {
              Row({ space: 12 }) {
                MarketTile({ art: { mode: 'kettu' }, tileSize: 'list', palette: this.palette, isDark: this.isDark });
                Column({ space: 3 }) {
                  Row({ space: 6 }) {
                    Text(this.builtInKettuServer()!.title)
                      .fontSize(scaledFont(15.5, this.store.textSizeIndex))
                      .fontWeight(FontWeight.Medium)
                      .fontColor(this.palette.ink);
                    MarketKindTag({ label: this.copy().kindMcp, icon: 'mcp', palette: this.palette, textStep: this.store.textSizeIndex });
                    MarketKindTag({ label: this.copy().kindBuiltIn, palette: this.palette, textStep: this.store.textSizeIndex });
                  }
                  Row({ space: 6 }) {
                    Column()
                      .width(7).height(7).borderRadius(3.5)
                      .backgroundColor(this.builtInKettuServer()!.running ? this.palette.success : this.palette.danger);
                    Text(this.builtInKettuServer()!.running
                      ? mFmt(this.copy().runningTools, `${this.builtInKettuServer()!.tools.length}`)
                      : (this.builtInKettuServer()!.error ?? this.copy().notRunning))
                      .fontSize(scaledFont(12.5, this.store.textSizeIndex))
                      .fontColor(this.builtInKettuServer()!.running ? this.palette.ink3 : this.palette.danger);
                  }
                }
                .alignItems(HorizontalAlign.Start)
                .layoutWeight(1);
              }
              .width('100%')
              .padding({ left: 14, right: 14, top: 12, bottom: 12 });
            }
            if ((this.market?.skills?.builtIn?.length ?? 0) > 0) {
              if (this.builtInKettuServer() !== undefined) {
                Divider().color(this.palette.lineSubtle).strokeWidth(0.5).margin({ left: 66 });
              }
              Row({ space: 12 }) {
                MarketTile({ art: { mode: 'kettu' }, tileSize: 'list', palette: this.palette, isDark: this.isDark });
                Column({ space: 3 }) {
                  Row({ space: 6 }) {
                    Text(this.copy().kettuSkillsTitle)
                      .fontSize(scaledFont(15.5, this.store.textSizeIndex))
                      .fontWeight(FontWeight.Medium)
                      .fontColor(this.palette.ink);
                    MarketKindTag({ label: this.copy().kindSkill, icon: 'sparkles', palette: this.palette, textStep: this.store.textSizeIndex });
                    MarketKindTag({ label: this.copy().kindBuiltIn, palette: this.palette, textStep: this.store.textSizeIndex });
                  }
                  Text(`kettu-* · ${this.market!.skills!.builtIn!.length}`)
                    .fontSize(scaledFont(12.5, this.store.textSizeIndex))
                    .fontColor(this.palette.ink3);
                }
                .alignItems(HorizontalAlign.Start)
                .layoutWeight(1);
              }
              .width('100%')
              .padding({ left: 14, right: 14, top: 12, bottom: 12 });
            }
          }
          .width('100%')
          .borderRadius(16)
          .backgroundColor(this.palette.card)
          .border({ width: 0.5, color: this.palette.line })
          .clip(true);
        }
        .width('100%');
      }

      // Installed Plugins
      if (this.filteredInstalledPlugins().length > 0) {
        Column() {
          MarketSectionHeader({
            title: this.copy().tabPlugins,
            countText: mFmt(this.copy().itemsCount, `${this.filteredInstalledPlugins().length}`),
            palette: this.palette,
            textStep: this.store.textSizeIndex,
          });
          Column() {
            ForEach(this.filteredInstalledPlugins(), (plugin: InstalledKettuPlugin, index: number) => {
              if (index > 0) Divider().color(this.palette.lineSubtle).strokeWidth(0.5).margin({ left: 66 });
              Row({ space: 12 }) {
                MarketTile({ art: pluginTileArt(plugin.contents.name), tileSize: 'list', palette: this.palette, isDark: this.isDark });
                Column({ space: 3 }) {
                  Row({ space: 6 }) {
                    Text(this.market?.pluginName(plugin) ?? plugin.contents.title)
                      .fontSize(scaledFont(15.5, this.store.textSizeIndex))
                      .fontWeight(FontWeight.Medium)
                      .fontColor(this.palette.ink)
                      .maxLines(1);
                    if (plugin.development) {
                      MarketKindTag({ label: this.copy().kindDev, palette: this.palette, textStep: this.store.textSizeIndex });
                    }
                  }
                  Text(`${pluginItemCount(plugin.contents)} · ${this.copy().everyAgent}`)
                    .fontSize(scaledFont(12.5, this.store.textSizeIndex))
                    .fontColor(this.palette.ink3);
                  MarketPluginTagsRow({
                    tags: pluginTagsFromContents(plugin.contents),
                    isZh: this.isZh(),
                    palette: this.palette,
                    textStep: this.store.textSizeIndex,
                  });
                }
                .alignItems(HorizontalAlign.Start)
                .layoutWeight(1)
                .opacity(plugin.enabled ? 1 : 0.6);

                Toggle({ type: ToggleType.Switch, isOn: plugin.enabled })
                  .selectedColor(this.palette.switchOn)
                  .onChange((on: boolean): void => {
                    void this.market?.setPluginEnabled(plugin, on);
                  });
              }
              .width('100%')
              .padding({ left: 14, right: 14, top: 11, bottom: 11 })
              .onClick((): void => this.pushDetail({ kind: 'plugin', pluginId: plugin.id }));
            }, (plugin: InstalledKettuPlugin): string => `plug-${plugin.id}:${plugin.enabled}:${this.revision}`);
          }
          .width('100%')
          .borderRadius(16)
          .backgroundColor(this.palette.card)
          .border({ width: 0.5, color: this.palette.line })
          .clip(true);
        }
        .width('100%');
      }

      // Installed MCP servers
      if (this.filteredInstalledServers().length > 0) {
        Column() {
          MarketSectionHeader({
            title: this.copy().tabMcp,
            countText: mFmt(this.copy().itemsCount, `${this.filteredInstalledServers().length}`),
            palette: this.palette,
            textStep: this.store.textSizeIndex,
          });
          Column() {
            ForEach(this.filteredInstalledServers(), (server: MarketServer, index: number) => {
              if (index > 0) Divider().color(this.palette.lineSubtle).strokeWidth(0.5).margin({ left: 66 });
              this.InstalledServerRow(server);
            }, (server: MarketServer): string => `inst-sv-${server.id}:${server.on}:${this.revision}`);
          }
          .width('100%')
          .borderRadius(16)
          .backgroundColor(this.palette.card)
          .border({ width: 0.5, color: this.palette.line })
          .clip(true);
        }
        .width('100%');
      }

      // Installed Skills
      if (this.filteredInstalledSkills().length > 0) {
        Column() {
          MarketSectionHeader({
            title: this.copy().tabSkills,
            countText: mFmt(this.copy().itemsCount, `${this.filteredInstalledSkills().length}`),
            palette: this.palette,
            textStep: this.store.textSizeIndex,
          });
          Column() {
            ForEach(this.filteredInstalledSkills(), (skill: MarketSkill, index: number) => {
              if (index > 0) Divider().color(this.palette.lineSubtle).strokeWidth(0.5).margin({ left: 66 });
              Row({ space: 12 }) {
                MarketTile({
                  art: marketItemArt(makeKeptSkillItem(skill)),
                  tileSize: 'list',
                  palette: this.palette,
                  isDark: this.isDark,
                });
                Column({ space: 2 }) {
                  Text(marketTitle(skill.name))
                    .fontSize(scaledFont(15.5, this.store.textSizeIndex))
                    .fontWeight(FontWeight.Medium)
                    .fontColor(this.palette.ink)
                    .maxLines(1);
                  Text(skill.origin)
                    .fontSize(scaledFont(12.5, this.store.textSizeIndex))
                    .fontColor(this.palette.ink3)
                    .maxLines(1)
                    .textOverflow({ overflow: TextOverflow.Ellipsis });
                }
                .alignItems(HorizontalAlign.Start)
                .layoutWeight(1)
                .opacity(skill.on ? 1 : 0.6);

                Toggle({ type: ToggleType.Switch, isOn: skill.on })
                  .selectedColor(this.palette.switchOn)
                  .onChange((on: boolean): void => {
                    void this.market?.toggleSkillOn(skill, on);
                  });
              }
              .width('100%')
              .padding({ left: 14, right: 14, top: 11, bottom: 11 })
              .onClick((): void => {
                const listing = communityListingOfId(skill.id);
                if (listing !== undefined) {
                  this.pushDetail({ kind: 'community', listingId: listing, listingName: marketTitle(skill.name) });
                } else {
                  this.pushDetail({ kind: 'item', item: makeKeptSkillItem(skill) });
                }
              });
            }, (skill: MarketSkill): string => `inst-sk-${skill.id}:${skill.on}:${this.revision}`);
          }
          .width('100%')
          .borderRadius(16)
          .backgroundColor(this.palette.card)
          .border({ width: 0.5, color: this.palette.line })
          .clip(true);
        }
        .width('100%');
      }

      // Agents' own (read-only)
      if (((this.market?.skills?.own ?? []).filter((s: AgentOwnSkill): boolean => s.plugin === undefined).length > 0) ||
        ((this.market?.ownPlugins?.plugins.length ?? 0) > 0)) {
        Column() {
          MarketSectionHeader({
            title: this.copy().agentsOwn,
            palette: this.palette,
            textStep: this.store.textSizeIndex,
          });
          Column() {
            ForEach(this.market?.ownPlugins?.plugins ?? [], (p: AgentOwnPlugin, index: number) => {
              if (index > 0) Divider().color(this.palette.lineSubtle).strokeWidth(0.5).margin({ left: 66 });
              Row({ space: 12 }) {
                MarketTile({ art: { mode: 'glyph', icon: 'puzzle' }, tileSize: 'list', palette: this.palette, isDark: this.isDark });
                Column({ space: 2 }) {
                  Text(marketTitle(agentOwnPluginName(p.id)))
                    .fontSize(scaledFont(15, this.store.textSizeIndex))
                    .fontColor(this.palette.ink);
                  Text(`${this.agentDisplayName(p.agentId)} · ${this.copy().managedByAgent}`)
                    .fontSize(scaledFont(12.5, this.store.textSizeIndex))
                    .fontColor(this.palette.ink3);
                }
                .alignItems(HorizontalAlign.Start)
                .layoutWeight(1);
              }
              .width('100%')
              .padding({ left: 14, right: 14, top: 11, bottom: 11 })
              .opacity(p.enabled ? 1 : 0.5);
            }, (p: AgentOwnPlugin): string => `own-p-${p.agentId}:${p.id}`);

            ForEach(
              (this.market?.skills?.own ?? []).filter((s: AgentOwnSkill): boolean => s.plugin === undefined),
              (sk: AgentOwnSkill, index: number) => {
                if (index > 0 || (this.market?.ownPlugins?.plugins.length ?? 0) > 0) {
                  Divider().color(this.palette.lineSubtle).strokeWidth(0.5).margin({ left: 66 });
                }
                Row({ space: 12 }) {
                  MarketTile({ art: { mode: 'glyph', icon: 'sparkles' }, tileSize: 'list', palette: this.palette, isDark: this.isDark });
                  Column({ space: 2 }) {
                    Text(sk.name)
                      .fontSize(scaledFont(15, this.store.textSizeIndex))
                      .fontColor(this.palette.ink);
                    Text(`${this.agentDisplayName(sk.agentId)} · ${shortHomePath(sk.path)}`)
                      .fontSize(scaledFont(12, this.store.textSizeIndex))
                      .fontColor(this.palette.ink3)
                      .maxLines(1)
                      .textOverflow({ overflow: TextOverflow.Ellipsis });
                  }
                  .alignItems(HorizontalAlign.Start)
                  .layoutWeight(1);
                }
                .width('100%')
                .padding({ left: 14, right: 14, top: 11, bottom: 11 })
                .opacity(sk.enabled ? 1 : 0.5);
              },
              (sk: AgentOwnSkill): string => `own-sk-${sk.agentId}:${sk.path}`,
            );
          }
          .width('100%')
          .borderRadius(16)
          .backgroundColor(this.palette.card)
          .border({ width: 0.5, color: this.palette.line })
          .clip(true);
          Text(this.copy().agentsOwnFooter)
            .fontSize(scaledFont(12, this.store.textSizeIndex))
            .fontColor(this.palette.ink3)
            .padding({ left: 8, right: 8, top: 7 });
        }
        .width('100%');
      }

      if (this.filteredInstalledServers().length === 0 &&
        this.filteredInstalledSkills().length === 0 &&
        this.filteredInstalledPlugins().length === 0 &&
        this.market?.kept !== undefined) {
        Text(this.copy().nothingInstalledYet)
          .fontSize(scaledFont(13.5, this.store.textSizeIndex))
          .fontColor(this.palette.ink3)
          .padding({ left: 4, right: 4 });
      }
    }
    .width('100%')
    .padding({ left: 16, right: 16 });
  }

  @Builder
  private InstalledServerRow(server: MarketServer) {
    Row({ space: 12 }) {
      MarketTile({ art: this.keptServerArt(server), tileSize: 'list', palette: this.palette, isDark: this.isDark });
      Column({ space: 2 }) {
        Text(server.title)
          .fontSize(scaledFont(15.5, this.store.textSizeIndex))
          .fontWeight(FontWeight.Medium)
          .fontColor(this.palette.ink)
          .maxLines(1);
        Text(this.serverStateText(server))
          .fontSize(scaledFont(12.5, this.store.textSizeIndex))
          .fontColor(this.serverStateColor(server))
          .maxLines(1)
          .textOverflow({ overflow: TextOverflow.Ellipsis });
      }
      .alignItems(HorizontalAlign.Start)
      .layoutWeight(1)
      .opacity(server.on ? 1 : 0.6);

      if (server.spec.oauthFlow !== undefined &&
        (this.market?.connections[server.id]?.state === 'needs-reconnect' ||
          this.market?.connections[server.id]?.state === 'error')) {
        MarketActionButton({
          label: this.copy().reconnect,
          palette: this.palette,
          isDark: this.isDark,
          textStep: this.store.textSizeIndex,
          onTap: (): void => this.openSheet({ kind: 'connect', keptServer: server }),
        });
      } else {
        Toggle({ type: ToggleType.Switch, isOn: server.on })
          .selectedColor(this.palette.switchOn)
          .onChange((on: boolean): void => {
            void this.market?.toggleServerOn(server, on);
          });
      }
    }
    .width('100%')
    .padding({ left: 14, right: 14, top: 11, bottom: 11 })
    .onClick((): void => {
      const listing = communityListingOfId(server.id);
      if (listing !== undefined) {
        this.pushDetail({ kind: 'community', listingId: listing, listingName: server.title });
      } else {
        this.pushDetail({ kind: 'item', item: makeKeptServerItem(server) });
      }
    });
  }

  // ============================================================================
  // Published Tab
  // ============================================================================

  @Builder
  private PublishedBody() {
    Column({ space: 18 }) {
      if (this.market?.published === undefined && this.market?.publishedError === undefined) {
        Row() {
          LoadingProgress().width(26).height(26).color(this.palette.control);
        }
        .width('100%')
        .justifyContent(FlexAlign.Center)
        .padding({ top: 32, bottom: 32 });
      } else if (this.market?.publishedError !== undefined) {
        MarketBannerCard({
          tone: 'warn',
          icon: 'alert',
          message: this.market.publishedError,
          actionLabel: this.copy().retry,
          palette: this.palette,
          textStep: this.store.textSizeIndex,
          onAction: (): void => {
            void this.market?.loadPublished();
          },
        });
      } else if (this.market?.published !== undefined) {
        if (this.market.published.drafts.length > 0) {
          Column() {
            MarketSectionHeader({
              title: this.strings.sectionNeedsYou,
              countText: `${this.market.published.drafts.length}`,
              palette: this.palette,
              textStep: this.store.textSizeIndex,
            });
            Column() {
              ForEach(this.market.published.drafts, (draft: PublishDraft, index: number) => {
                if (index > 0) Divider().color(this.palette.lineSubtle).strokeWidth(0.5).margin({ left: 66 });
                Row({ space: 12 }) {
                  MarketTile({ art: communityTileArt(draft.kind, draft.slug), tileSize: 'list', palette: this.palette, isDark: this.isDark });
                  Column({ space: 2 }) {
                    Text(draft.name).fontSize(scaledFont(15.5, this.store.textSizeIndex)).fontWeight(FontWeight.Medium).fontColor(this.palette.ink);
                    Text(draft.error ?? draft.description)
                      .fontSize(scaledFont(12.5, this.store.textSizeIndex))
                      .fontColor(draft.error !== undefined ? this.palette.dangerStrong : this.palette.ink3)
                      .maxLines(2);
                  }
                  .alignItems(HorizontalAlign.Start)
                  .layoutWeight(1);
                }
                .width('100%')
                .padding(14);
              }, (draft: PublishDraft): string => draft.id);
            }
            .width('100%')
            .borderRadius(16)
            .backgroundColor(this.palette.card)
            .border({ width: 0.5, color: this.palette.line })
            .clip(true);
          }
          .width('100%');
        }

        if (this.market.published.listings.length === 0) {
          Text(this.copy().noPublishedYet)
            .fontSize(scaledFont(14, this.store.textSizeIndex))
            .fontColor(this.palette.ink3);
        } else {
          Column() {
            MarketSectionHeader({
              title: this.market.published.handle ? `@${this.market.published.handle}` : this.copy().tabPublished,
              countText: mFmt(this.copy().itemsCount, `${this.market.published.listings.length}`),
              palette: this.palette,
              textStep: this.store.textSizeIndex,
            });
            Column() {
              ForEach(this.market.published.listings, (listing: MineListing, index: number) => {
                if (index > 0) Divider().color(this.palette.lineSubtle).strokeWidth(0.5).margin({ left: 66 });
                Row({ space: 12 }) {
                  MarketTile({ art: communityTileArt(listing.kind, listing.slug), tileSize: 'list', palette: this.palette, isDark: this.isDark });
                  Column({ space: 2 }) {
                    Text(listing.name).fontSize(scaledFont(15.5, this.store.textSizeIndex)).fontWeight(FontWeight.Medium).fontColor(this.palette.ink);
                    Text(`${listing.current ?? '—'} · ${formatCompactInstalls(listing.totalInstalls, this.isZh())}`)
                      .fontSize(scaledFont(12.5, this.store.textSizeIndex))
                      .fontColor(this.palette.ink3);
                  }
                  .alignItems(HorizontalAlign.Start)
                  .layoutWeight(1);
                  KettuIcon({ icon: 'chevron-right', iconSize: 15, tint: this.palette.faint });
                }
                .width('100%')
                .padding(14)
                .onClick((): void => this.pushDetail({ kind: 'community', listingId: listing.id, listingName: listing.name }));
              }, (listing: MineListing): string => listing.id);
            }
            .width('100%')
            .borderRadius(16)
            .backgroundColor(this.palette.card)
            .border({ width: 0.5, color: this.palette.line })
            .clip(true);
          }
          .width('100%');
        }
      }
    }
    .width('100%')
    .padding({ left: 16, right: 16 });
  }

  // ============================================================================
  // + Add Your Own Floating Menu Overlay
  // ============================================================================

  @Builder
  private AddMenuOverlay() {
    Stack({ alignContent: Alignment.TopEnd }) {
      Column()
        .width('100%')
        .height('100%')
        .backgroundColor(this.palette.scrim)
        .onClick((): void => {
          this.addingMenuOpen = false;
          this.syncSubDepth();
        });

      Column({ space: 0 }) {
        Text(this.copy().addYourOwn)
          .fontSize(scaledFont(12.5, this.store.textSizeIndex))
          .fontWeight(FontWeight.Medium)
          .fontColor(this.palette.ink3)
          .width('100%')
          .padding({ left: 14, right: 14, top: 12, bottom: 6 });

        this.AddMenuRow('mcp', this.copy().addServerTitle, mFmt(this.copy().addServerNote, this.currentHost()?.name ?? ''), (): void => {
          this.openSheet({ kind: 'addServer' });
        });
        this.AddMenuRow('folder', this.copy().addSkillFolderTitle, mFmt(this.copy().addSkillFolderNote, this.currentHost()?.name ?? ''), (): void => {
          this.openSheet({ kind: 'skillFolder' });
        });
        this.AddMenuRow('github', this.copy().addSkillGithubTitle, this.copy().addSkillGithubNote, (): void => {
          this.openSheet({ kind: 'addSkill' });
        });
        this.AddMenuRow('puzzle', this.copy().addPluginGithubTitle, this.copy().addPluginGithubNote, (): void => {
          this.openSheet({ kind: 'addPlugin' });
        });
        Divider().color(this.palette.line).strokeWidth(0.5).margin({ top: 4, bottom: 4 });
        this.AddMenuRow('flowchart', this.copy().addWorkflowTitle, this.copy().addWorkflowNote, (): void => {
          this.openSheet({ kind: 'addWorkflow' });
        });
      }
      .width(316)
      .padding({ bottom: 6 })
      .borderRadius(16)
      .backgroundColor(this.palette.card)
      .border({ width: 0.5, color: this.palette.line })
      .shadow({ radius: 22, color: '#38000000', offsetY: 8 })
      .margin({ top: 52, right: 16 })
      .onClick((): void => {
        // Keep taps inside card from dismissing
      });
    }
    .width('100%')
    .height('100%');
  }

  @Builder
  private AddMenuRow(icon: string, title: string, note: string, action: () => void) {
    Row({ space: 11 }) {
      KettuIcon({ icon, iconSize: 19, tint: this.palette.iconInk });
      Column({ space: 1 }) {
        Text(title)
          .fontSize(scaledFont(15, this.store.textSizeIndex))
          .fontColor(this.palette.ink)
          .maxLines(1);
        Text(note)
          .fontSize(scaledFont(12, this.store.textSizeIndex))
          .fontColor(this.palette.ink3)
          .maxLines(1)
          .textOverflow({ overflow: TextOverflow.Ellipsis });
      }
      .alignItems(HorizontalAlign.Start)
      .layoutWeight(1);
    }
    .width('100%')
    .padding({ left: 14, right: 14, top: 9, bottom: 9 })
    .onClick((): void => action());
  }
}
