// Detail pages pushed inside MarketplacePage:
// - MCP server & Skill detail (MarketItemPage.swift)
// - Kettu Community listing detail (CommunityItemPage in MarketCommunity.swift)
// - Installed Kettu Plugin detail (KettuPluginPage in PluginPage.swift)
// - Workflow detail (WorkflowPage.swift)

import { common } from '@kit.AbilityKit';
import {
  communityKeptId,
  formatCompactInstalls,
  formatMarketDay,
  listPluginPermissions,
  makeServerItem,
  makeSkillItem,
  marketAgentTakesSkills,
  marketAgentsIds,
  marketAgentsSetting,
  marketTitle,
  mcpSpecHost,
  mcpSpecIsRemote,
  mcpSpecRuns,
  pluginPickText,
  shortHomePath,
  shortUrlDisplay,
  workflowEntryNeedsApproval,
} from '@kettu/kit';
import type {
  BundleRef,
  CatalogServer,
  CatalogSkill,
  CommunityItem,
  InstalledKettuPlugin,
  MarketAgents,
  MarketItem,
  MarketListing,
  MarketServer,
  MarketSkill,
  MarketStore,
  MarketWorkflowEntry,
  MarketWorkflowStep,
  McpInput,
  McpSpec,
  PluginPermissionInfo,
} from '@kettu/kit';
import type { LiveAgent } from '../state/LiveSessions';
import type { ThemePalette } from '../theme/Palette';
import { mFmt, MarketCopy } from '../theme/MarketStrings';
import { MONO_FONT_FAMILY, scaledFont } from '../theme/Typography';
import { KettuIcon } from './KettuIcon';
import { PageTitleBar } from './PageTitleBar';
import {
  communityTileArt,
  MarketTile,
  MarketTileArtSpec,
  marketItemArt,
  pluginTileArt,
  workflowEntryArt,
} from './MarketBrands';
import {
  MarketAgentRow,
  MarketBannerCard,
  MarketKindTag,
} from './MarketParts';
import type { MarketSheetRequest } from './MarketSheets';

export interface MarketDetailTarget {
  kind: 'item' | 'community' | 'plugin' | 'workflow';
  item?: MarketItem;
  listingId?: string;
  listingName?: string;
  communityItem?: CommunityItem;
  pluginId?: string;
  workflowId?: string;
}

interface DetailFact {
  label: string;
  value: string;
}

@Component
export struct MarketDetailView {
  market: MarketStore | undefined = undefined;
  @Prop storeRevision: number = 0;
  @Prop target: MarketDetailTarget = { kind: 'item' };
  @Prop hostName: string = '';
  @Prop agents: LiveAgent[] = [];
  @Prop palette: ThemePalette;
  @Prop isDark: boolean = false;
  @Prop copy: MarketCopy;
  @Prop isZh: boolean = false;
  @Prop textStep: number = 2;
  @Prop backLabel: string = '';
  onBack: () => void = () => {};
  onOpenSheet: (req: MarketSheetRequest) => void = () => {};
  onOpenItem: (next: MarketDetailTarget) => void = () => {};

  @State private inlineInputs: Record<string, string> = {};
  @State private confirmingRemove: boolean = false;
  @State private moreMenuOpen: boolean = false;
  @State private busyAction: boolean = false;

  aboutToAppear(): void {
    if (this.target.kind === 'community' && this.target.listingId !== undefined) {
      void this.market?.loadListing(this.target.listingId);
    }
  }

  private setInlineInput(key: string, value: string): void {
    const next: Record<string, string> = {};
    for (const k of Object.keys(this.inlineInputs)) next[k] = this.inlineInputs[k];
    next[key] = value;
    this.inlineInputs = next;
  }

  private openExternal(url: string): void {
    try {
      const ctx = this.getUIContext().getHostContext() as common.UIAbilityContext;
      void ctx.openLink(url).catch((): void => {});
    } catch {
      // Ignore
    }
  }

  private glassStyle(): BackgroundBlurStyleOptions {
    return {
      policy: BlurStyleActivePolicy.ALWAYS_ACTIVE,
      inactiveColor: this.palette.tray,
      colorMode: this.isDark ? ThemeColorMode.DARK : ThemeColorMode.LIGHT,
      adaptiveColor: AdaptiveColor.DEFAULT,
    };
  }

  private agentName(id: string): string {
    return this.agents.find((a: LiveAgent): boolean => a.id === id)?.name ?? id;
  }

  private agentsSummary(agents: MarketAgents): string {
    if (agents === 'all') return this.copy.everyAgent;
    if (agents.length === 0) return this.copy.noAgent;
    return agents.map((id: string): string => this.agentName(id)).join(this.isZh ? '、' : ', ');
  }

  private resolveCatalogServer(): CatalogServer | undefined {
    const item = this.target.item;
    if (item === undefined) return undefined;
    if (item.kind === 'server') return item.server;
    if (item.kind === 'kept' && item.kept !== undefined) {
      return this.market?.catalogServerById(item.kept.id);
    }
    return undefined;
  }

  private resolveKeptServer(): MarketServer | undefined {
    const item = this.target.item;
    if (item === undefined) return undefined;
    if (item.kind === 'server' && item.server !== undefined) return this.market?.keptServer(item.server.id);
    if (item.kind === 'kept' && item.kept !== undefined) return this.market?.keptServer(item.kept.id) ?? item.kept;
    return undefined;
  }

  private resolveCatalogSkill(): CatalogSkill | undefined {
    const item = this.target.item;
    if (item === undefined) return undefined;
    if (item.kind === 'skill') return item.skill;
    if (item.kind === 'keptSkill' && item.keptSkill !== undefined) {
      return this.market?.catalogSkillById(item.keptSkill.id);
    }
    return undefined;
  }

  private resolveKeptSkill(): MarketSkill | undefined {
    const item = this.target.item;
    if (item === undefined) return undefined;
    if (item.kind === 'skill' && item.skill !== undefined) return this.market?.keptSkill(item.skill.id);
    if (item.kind === 'keptSkill' && item.keptSkill !== undefined) return this.market?.keptSkill(item.keptSkill.id) ?? item.keptSkill;
    return undefined;
  }

  private serverStatusLine(server: MarketServer): string {
    if (!server.on) return this.copy.offWord;
    if (server.spec.oauthFlow === undefined) return this.agentsSummary(server.agents);
    const conn = this.market?.connections[server.id];
    if (conn?.state === 'connected') {
      return conn.account !== undefined ? mFmt(this.copy.connectedAs, conn.account) : this.copy.connectedWord;
    }
    if (conn?.state === 'needs-reconnect') return this.copy.needsReconnecting;
    if (conn?.state === 'error' && conn.message !== undefined) return conn.message;
    return server.spec.oauthFlow === 'device'
      ? this.copy.notConnectedWord
      : mFmt(this.copy.finishSignInOn, this.hostName);
  }

  private missingInputs(server: CatalogServer): boolean {
    return server.spec.inputs.some((inp: McpInput): boolean =>
      inp.required && (this.inlineInputs[inp.name] ?? '').trim().length === 0);
  }

  private serverNeighbours(): MarketItem[] {
    const id = this.resolveCatalogServer()?.id ?? this.resolveKeptServer()?.id;
    if (id === undefined || this.market?.catalog === undefined) return [];
    const sections = this.market.catalog.sections;
    for (let i = 0; i < sections.length; i++) {
      if (sections[i].id === 'featured') continue;
      if (sections[i].items.some((s: CatalogServer): boolean => s.id === id)) {
        return sections[i].items.filter((s: CatalogServer): boolean => s.id !== id).slice(0, 3).map(makeServerItem);
      }
    }
    return [];
  }

  private skillNeighbours(): MarketItem[] {
    const skill = this.resolveCatalogSkill();
    if (skill === undefined || this.market?.skills === undefined) return [];
    return this.market.skills.catalog
      .filter((s: CatalogSkill): boolean => s.publisher === skill.publisher && s.id !== skill.id)
      .slice(0, 3)
      .map(makeSkillItem);
  }

  build() {
    Stack({ alignContent: Alignment.Bottom }) {
      Column() {
        PageTitleBar({
          title: '',
          backLabel: this.backLabel,
          palette: this.palette,
          isDark: this.isDark,
          textStep: this.textStep,
          onBack: (): void => this.onBack(),
        });

        Scroll() {
          Column({ space: 18 }) {
            ForEach([this.storeRevision], (_rev: number) => {
              Column({ space: 18 }) {
                if (this.target.kind === 'item' && this.target.item !== undefined) {
                  if (this.target.item.kind === 'server' || this.target.item.kind === 'kept') {
                    this.ServerDetailBody();
                  } else {
                    this.SkillDetailBody();
                  }
                } else if (this.target.kind === 'community' && this.target.listingId !== undefined) {
                  this.CommunityDetailBody(this.target.listingId);
                } else if (this.target.kind === 'plugin' && this.target.pluginId !== undefined) {
                  this.PluginDetailBody(this.target.pluginId);
                } else if (this.target.kind === 'workflow' && this.target.workflowId !== undefined) {
                  this.WorkflowDetailBody(this.target.workflowId);
                }
              }
              .width('100%');
            }, (rev: number): string => `det-${rev}-${this.target.kind}-${this.target.listingId ?? ''}`);
          }
          .width('100%')
          .padding({ left: 16, right: 16, top: 8, bottom: 124 });
        }
        .layoutWeight(1)
        .width('100%')
        .align(Alignment.Top)
        .scrollBar(BarState.Off)
        .edgeEffect(EdgeEffect.Spring);
      }
      .width('100%')
      .height('100%')
      .backgroundColor(this.palette.desk);

      // Soft bottom fade scrim so scrolled content never clashes behind the floating glass CTA
      Column()
        .width('100%')
        .height(104)
        .linearGradient({
          angle: 180,
          colors: [['#00' + this.palette.desk.substring(1), 0], [this.palette.desk, 0.72]],
        })
        .hitTestBehavior(HitTestMode.None);

      // Floating Liquid Glass bottom action bar
      ForEach([this.storeRevision], (_rev: number) => {
        this.BottomBar();
      }, (rev: number): string => `bar-${rev}-${this.busyAction}`);

      // More menu overlay
      if (this.moreMenuOpen) {
        this.MoreMenuOverlay();
      }

      // Uninstall confirmation overlay
      if (this.confirmingRemove) {
        this.ConfirmRemoveOverlay();
      }
    }
    .width('100%')
    .height('100%');
  }

  @Builder
  private HeadCard(
    art: MarketTileArtSpec,
    title: string,
    kindLabel: string,
    kindIcon: string,
    byline: string,
    official: boolean,
    description: string,
    facts: DetailFact[],
  ) {
    Column({ space: 0 }) {
      Row({ space: 14 }) {
        MarketTile({ art, tileSize: 'xlarge', palette: this.palette, isDark: this.isDark });
        Column({ space: 5 }) {
          Row({ space: 8 }) {
            Text(title)
              .fontSize(scaledFont(20, this.textStep))
              .fontWeight(FontWeight.Medium)
              .fontColor(this.palette.ink)
              .maxLines(2)
              .textOverflow({ overflow: TextOverflow.Ellipsis })
              .layoutWeight(1);
            if (kindLabel.length > 0) {
              MarketKindTag({ label: kindLabel, icon: kindIcon, palette: this.palette, textStep: this.textStep });
            }
          }
          .width('100%');

          Row({ space: 5 }) {
            Text(byline)
              .fontSize(scaledFont(13.5, this.textStep))
              .fontColor(this.palette.ink3)
              .maxLines(1)
              .textOverflow({ overflow: TextOverflow.Ellipsis });
            if (official) {
              Text('·').fontSize(scaledFont(13.5, this.textStep)).fontColor(this.palette.faint);
              KettuIcon({ icon: 'badge-check', iconSize: 14, tint: this.palette.control });
              Text(this.copy.official)
                .fontSize(scaledFont(13, this.textStep))
                .fontColor(this.palette.ink3);
            }
          }
        }
        .alignItems(HorizontalAlign.Start)
        .layoutWeight(1);
      }
      .width('100%');

      if (description.length > 0) {
        Text(description)
          .fontSize(scaledFont(15, this.textStep))
          .lineHeight(scaledFont(22, this.textStep))
          .fontColor(this.palette.ink2)
          .width('100%')
          .margin({ top: 13 });
      }

      if (facts.length > 0) {
        Divider().color(this.palette.line).strokeWidth(0.5).margin({ top: 15, bottom: 14 });
        Flex({ wrap: FlexWrap.Wrap }) {
          ForEach(facts, (f: DetailFact) => {
            Column({ space: 3 }) {
              Text(f.label)
                .fontSize(scaledFont(12.5, this.textStep))
                .fontColor(this.palette.ink3)
                .maxLines(1);
              Text(f.value)
                .fontSize(scaledFont(14.5, this.textStep))
                .fontColor(this.palette.ink)
                .maxLines(1)
                .textOverflow({ overflow: TextOverflow.Ellipsis });
            }
            .width('50%')
            .alignItems(HorizontalAlign.Start)
            .padding({ right: 10, bottom: 10 });
          }, (f: DetailFact): string => `${f.label}:${f.value}`);
        }
        .width('100%');
      }
    }
    .width('100%')
    .padding(16)
    .borderRadius(18)
    .backgroundColor(this.palette.card)
    .border({ width: 0.5, color: this.palette.line });
  }

  @Builder
  private GroupTitle(text: string, trailing: string = '') {
    Row() {
      Text(text)
        .fontSize(scaledFont(13.5, this.textStep))
        .fontWeight(FontWeight.Medium)
        .fontColor(this.palette.ink3);
      Blank().layoutWeight(1);
      if (trailing.length > 0) {
        Text(trailing)
          .fontSize(scaledFont(13, this.textStep))
          .fontColor(this.palette.ink3);
      }
    }
    .width('100%')
    .padding({ left: 6, right: 6, bottom: 7 });
  }

  @Builder
  private ChooseAgentsSection(current: MarketAgents, forSkills: boolean, onChange: (next: MarketAgents) => void) {
    if (this.agents.length > 0) {
      Column() {
        this.GroupTitle(
          this.copy.chooseAgents,
          `${marketAgentsIds(current, this.agents.map((a: LiveAgent): string => a.id), forSkills).length} / ${
            this.agents.filter((a: LiveAgent): boolean => !forSkills || marketAgentTakesSkills(a.id)).length
          }`,
        );
        Column() {
          ForEach(this.agents, (agent: LiveAgent, index: number) => {
            if (index > 0) Divider().color(this.palette.lineSubtle).strokeWidth(0.5).margin({ left: 58 });
            MarketAgentRow({
              agentId: agent.id,
              agentName: agent.name,
              note: (!forSkills || marketAgentTakesSkills(agent.id)) ? '' : this.copy.takesNoSkills,
              checked: marketAgentsIds(current, this.agents.map((a: LiveAgent): string => a.id), forSkills).includes(agent.id),
              enabledRow: !forSkills || marketAgentTakesSkills(agent.id),
              useSwitch: false,
              palette: this.palette,
              isDark: this.isDark,
              textStep: this.textStep,
              onToggle: (on: boolean): void => {
                const allIds = this.agents.map((a: LiveAgent): string => a.id);
                onChange(marketAgentsSetting(current, agent.id, on, allIds, forSkills));
              },
            });
          }, (agent: LiveAgent): string => `${agent.id}:${this.storeRevision}`);
        }
        .width('100%')
        .borderRadius(15)
        .backgroundColor(this.palette.card)
        .border({ width: 0.5, color: this.palette.line })
        .clip(true);
      }
      .width('100%');
    }
  }

  @Builder
  private RunsAndNeedsSection(title: string, spec: McpSpec) {
    Column() {
      this.GroupTitle(this.copy.runsAndNeeds);
      Column() {
        this.TwoLineInfoRow(
          mcpSpecIsRemote(spec) ? 'cloud' : 'terminal',
          mFmt(mcpSpecIsRemote(spec) ? this.copy.runsNothingOn : this.copy.runsOn, this.hostName),
          mcpSpecIsRemote(spec) ? mFmt(this.copy.connectsTo, mcpSpecHost(spec)) : mcpSpecRuns(spec),
          !mcpSpecIsRemote(spec),
        );
        if (spec.oauthFlow !== undefined) {
          Divider().color(this.palette.lineSubtle).strokeWidth(0.5).margin({ left: 48 });
          this.TwoLineInfoRow(
            'key',
            spec.oauthFlow === 'device'
              ? mFmt(this.copy.connectsWithCode, title)
              : mFmt(this.copy.signsInWithBrowser, this.hostName),
            this.copy.kettuKeepsSignIn,
            false,
          );
        }
        ForEach(spec.inputs, (inp: McpInput) => {
          Divider().color(this.palette.lineSubtle).strokeWidth(0.5).margin({ left: 48 });
          this.TwoLineInfoRow(
            'key',
            mFmt(this.copy.needsInput, inp.name),
            inp.description ?? (inp.secret ? mFmt(this.copy.keptInKeychain, this.hostName) : ''),
            false,
          );
        }, (inp: McpInput): string => inp.name);
      }
      .width('100%')
      .borderRadius(15)
      .backgroundColor(this.palette.card)
      .border({ width: 0.5, color: this.palette.line })
      .clip(true);
    }
    .width('100%');
  }

  @Builder
  private TwoLineInfoRow(icon: string, title: string, subtitle: string, monoSub: boolean) {
    Row({ space: 12 }) {
      KettuIcon({ icon, iconSize: 19, tint: this.palette.iconInk });
      Column({ space: 2 }) {
        Text(title)
          .fontSize(scaledFont(15, this.textStep))
          .fontColor(this.palette.ink);
        if (subtitle.length > 0) {
          Text(subtitle)
            .fontSize(scaledFont(12.5, this.textStep))
            .fontFamily(monoSub ? MONO_FONT_FAMILY : undefined)
            .fontColor(this.palette.ink3)
            .maxLines(2)
            .textOverflow({ overflow: TextOverflow.Ellipsis });
        }
      }
      .alignItems(HorizontalAlign.Start)
      .layoutWeight(1);
    }
    .width('100%')
    .padding({ left: 14, right: 14, top: 12, bottom: 12 });
  }

  @Builder
  private LinksSection(repository: string | undefined, website: string | undefined) {
    if ((repository !== undefined && repository.length > 0) || (website !== undefined && website.length > 0)) {
      Column() {
        Column() {
          if (repository !== undefined && repository.length > 0) {
            this.OutLinkRow('code', this.copy.sourceLabel, repository.split('/').pop() ?? repository, repository);
          }
          if (website !== undefined && website.length > 0) {
            if (repository !== undefined && repository.length > 0) {
              Divider().color(this.palette.lineSubtle).strokeWidth(0.5).margin({ left: 48 });
            }
            this.OutLinkRow('globe', this.copy.websiteLabel, shortUrlDisplay(website), website);
          }
          if (repository !== undefined && repository.includes('github.com')) {
            Divider().color(this.palette.lineSubtle).strokeWidth(0.5).margin({ left: 48 });
            this.OutLinkRow('flag', this.copy.reportProblem, '', `${repository.replace(/\/$/, '')}/issues`);
          }
        }
        .width('100%')
        .borderRadius(15)
        .backgroundColor(this.palette.card)
        .border({ width: 0.5, color: this.palette.line })
        .clip(true);
      }
      .width('100%');
    }
  }

  @Builder
  private OutLinkRow(icon: string, label: string, value: string, url: string) {
    Row({ space: 12 }) {
      KettuIcon({ icon, iconSize: 19, tint: this.palette.iconInk });
      Text(label)
        .fontSize(scaledFont(15.5, this.textStep))
        .fontColor(this.palette.ink)
        .layoutWeight(1);
      if (value.length > 0) {
        Text(value)
          .fontSize(scaledFont(13.5, this.textStep))
          .fontColor(this.palette.ink3)
          .maxLines(1)
          .textOverflow({ overflow: TextOverflow.Ellipsis })
          .constraintSize({ maxWidth: '45%' });
      }
      KettuIcon({ icon: 'external', iconSize: 14, tint: this.palette.faint });
    }
    .width('100%')
    .padding({ left: 14, right: 14, top: 13, bottom: 13 })
    .onClick((): void => this.openExternal(url));
  }

  @Builder
  private ServerDetailBody() {
    if (this.target.item !== undefined) {
      this.HeadCard(
        this.resolveCatalogServer() !== undefined
          ? marketItemArt(makeServerItem(this.resolveCatalogServer()!))
          : marketItemArt(this.target.item),
        this.target.item.title,
        this.copy.kindMcpServer,
        'mcp',
        this.resolveCatalogServer()?.publisher ?? (this.isZh ? '由你添加' : 'Added by you'),
        this.resolveCatalogServer()?.official === true,
        this.resolveCatalogServer()?.description ?? this.target.item.line,
        [
          { label: this.copy.worksWith, value: this.copy.everyAgent },
          {
            label: this.copy.fromLabel,
            value: (this.resolveCatalogServer() !== undefined || this.resolveKeptServer()?.source === 'registry')
              ? 'MCP Registry' : this.resolveKeptServer()?.source === 'kettu' ? 'Kettu Marketplace' : (this.isZh ? '自定义' : 'You'),
          },
          { label: this.copy.versionLabel, value: this.resolveCatalogServer()?.version ?? this.resolveKeptServer()?.version ?? '—' },
          { label: this.copy.updatedLabel, value: formatMarketDay(this.resolveCatalogServer()?.updated, this.isZh) },
        ],
      );

      if (this.resolveKeptServer() !== undefined) {
        this.ChooseAgentsSection(this.resolveKeptServer()!.agents, false, (next: MarketAgents): void => {
          const kept = this.resolveKeptServer();
          if (kept !== undefined) void this.market?.setServerAgents(kept, next);
        });
      }

      if ((this.resolveKeptServer()?.spec ?? this.resolveCatalogServer()?.spec) !== undefined) {
        this.RunsAndNeedsSection(this.target.item.title, (this.resolveKeptServer()?.spec ?? this.resolveCatalogServer()?.spec)!);
      }

      if (this.resolveKeptServer() === undefined && this.resolveCatalogServer() !== undefined &&
        this.resolveCatalogServer()!.spec.oauthFlow === undefined && this.resolveCatalogServer()!.spec.inputs.length > 0) {
        Column() {
          this.GroupTitle(this.copy.setUp);
          Column() {
            ForEach(this.resolveCatalogServer()!.spec.inputs, (inp: McpInput, index: number) => {
              if (index > 0) Divider().color(this.palette.lineSubtle).strokeWidth(0.5).margin({ left: 14 });
              Column({ space: 4 }) {
                Row({ space: 6 }) {
                  Text(inp.name).fontSize(scaledFont(12, this.textStep)).fontFamily(MONO_FONT_FAMILY).fontColor(this.palette.ink2);
                  if (inp.required) {
                    Text(this.copy.requiredWord).fontSize(scaledFont(11.5, this.textStep)).fontColor(this.palette.faint);
                  }
                }
                TextInput({ placeholder: inp.name, text: this.inlineInputs[inp.name] ?? '' })
                  .type(inp.secret ? InputType.Password : InputType.Normal)
                  .fontSize(scaledFont(14, this.textStep))
                  .fontFamily(MONO_FONT_FAMILY)
                  .fontColor(this.palette.ink)
                  .backgroundColor(this.palette.subtle)
                  .borderRadius(10)
                  .height(42)
                  .onChange((v: string): void => this.setInlineInput(inp.name, v));
              }
              .width('100%')
              .alignItems(HorizontalAlign.Start)
              .padding(14);
            }, (inp: McpInput): string => inp.name);
          }
          .width('100%')
          .borderRadius(15)
          .backgroundColor(this.palette.card)
          .border({ width: 0.5, color: this.palette.line });
          Text(mFmt(this.copy.keychainNote, this.hostName))
            .fontSize(scaledFont(12, this.textStep))
            .fontColor(this.palette.ink3)
            .padding({ left: 8, right: 8, top: 8 });
        }
        .width('100%');
      }

      this.LinksSection(this.resolveCatalogServer()?.repository, this.resolveCatalogServer()?.website);
      this.NeighboursSection(this.serverNeighbours());
    }
  }

  @Builder
  private SkillDetailBody() {
    if (this.target.item !== undefined) {
      this.HeadCard(
        marketItemArt(this.target.item),
        this.target.item.title,
        this.copy.kindSkill,
        'sparkles',
        this.resolveCatalogSkill()?.publisher ?? (this.isZh ? '自定义' : 'You'),
        this.resolveCatalogSkill()?.official === true,
        this.resolveCatalogSkill()?.description ?? this.resolveKeptSkill()?.description ?? '',
        [
          { label: this.copy.worksWith, value: this.copy.everyAgent },
          {
            label: this.copy.fromLabel,
            value: this.resolveKeptSkill()?.source === 'github' ? 'GitHub'
              : this.resolveKeptSkill()?.source === 'local' ? (this.isZh ? '本地文件夹' : 'A folder')
                : this.resolveKeptSkill()?.source === 'kettu' ? 'Kettu Marketplace' : 'Skills catalog',
          },
          {
            label: this.copy.versionLabel,
            value: (this.resolveCatalogSkill()?.version ?? this.resolveKeptSkill()?.version ?? '—').slice(0, 7),
          },
          { label: this.copy.publisherLabel, value: this.resolveCatalogSkill()?.publisher ?? (this.isZh ? '自定义' : 'You') },
        ],
      );

      if (this.resolveKeptSkill() !== undefined) {
        this.ChooseAgentsSection(this.resolveKeptSkill()!.agents, true, (next: MarketAgents): void => {
          const kept = this.resolveKeptSkill();
          if (kept !== undefined) void this.market?.setSkillAgents(kept, next);
        });
      }

      this.LinksSection(
        this.resolveCatalogSkill()?.repository ??
          (this.resolveKeptSkill()?.source === 'github' ? this.resolveKeptSkill()?.origin : undefined),
        undefined,
      );
      this.NeighboursSection(this.skillNeighbours());
    }
  }

  @Builder
  private NeighboursSection(items: MarketItem[]) {
    if (items.length > 0) {
      Column() {
        this.GroupTitle(this.copy.moreLikeThis);
        Column() {
          ForEach(items, (item: MarketItem, index: number) => {
            if (index > 0) Divider().color(this.palette.lineSubtle).strokeWidth(0.5).margin({ left: 66 });
            Row({ space: 12 }) {
              MarketTile({ art: marketItemArt(item), tileSize: 'list', palette: this.palette, isDark: this.isDark });
              Column({ space: 2 }) {
                Text(item.title)
                  .fontSize(scaledFont(15.5, this.textStep))
                  .fontWeight(FontWeight.Medium)
                  .fontColor(this.palette.ink)
                  .maxLines(1);
                Text(item.line)
                  .fontSize(scaledFont(13, this.textStep))
                  .fontColor(this.palette.ink2)
                  .maxLines(2)
                  .textOverflow({ overflow: TextOverflow.Ellipsis });
              }
              .alignItems(HorizontalAlign.Start)
              .layoutWeight(1);
              KettuIcon({ icon: 'chevron-right', iconSize: 15, tint: this.palette.faint });
            }
            .width('100%')
            .padding({ left: 14, right: 14, top: 12, bottom: 12 })
            .onClick((): void => this.onOpenItem({ kind: 'item', item }));
          }, (item: MarketItem): string => item.key);
        }
        .width('100%')
        .borderRadius(15)
        .backgroundColor(this.palette.card)
        .border({ width: 0.5, color: this.palette.line })
        .clip(true);
      }
      .width('100%');
    }
  }

  @Builder
  private CommunityDetailBody(listingId: string) {
    if (this.market?.listings[listingId] === undefined) {
      Row() {
        LoadingProgress().width(28).height(28).color(this.palette.control);
      }
      .width('100%')
      .justifyContent(FlexAlign.Center)
      .padding({ top: 48, bottom: 48 });
    } else if (this.market.listings[listingId].status === 'failed') {
      MarketBannerCard({
        tone: 'warn',
        icon: 'alert',
        message: this.market.listings[listingId].error ?? (this.isZh ? '无法读取此条目' : "Couldn't read this listing"),
        actionLabel: this.copy.retry,
        palette: this.palette,
        textStep: this.textStep,
        onAction: (): void => {
          void this.market?.loadListing(listingId, true);
        },
      });
    } else if (this.market.listings[listingId].listing?.state === 'listed' &&
      this.market.listings[listingId].listing?.listing !== undefined) {
      this.ListedCommunityContent(
        this.market.listings[listingId].listing!.listing!,
        this.market.listings[listingId].listing!.server,
        this.market.listings[listingId].listing!.bundle,
      );
    } else {
      MarketBannerCard({
        tone: 'neutral',
        icon: 'info',
        message: this.isZh ? '此条目已下架或不再列出。' : 'This listing is no longer available.',
        palette: this.palette,
        textStep: this.textStep,
      });
    }
  }

  @Builder
  private ListedCommunityContent(listing: MarketListing, server: CatalogServer | undefined, _bundle: BundleRef | undefined) {
    this.HeadCard(
      communityTileArt(listing.kind, listing.slug),
      listing.name,
      listing.kind === 'skill' ? this.copy.kindSkill
        : listing.kind === 'workflow' ? this.copy.kindWorkflow
          : listing.kind === 'agent-plugin' ? this.copy.kindPlugin : this.copy.kindMcpServer,
      listing.kind === 'skill' ? 'sparkles'
        : listing.kind === 'workflow' ? 'flowchart'
          : listing.kind === 'agent-plugin' ? 'puzzle' : 'mcp',
      `@${listing.handle}`,
      listing.official === true,
      listing.description,
      [
        { label: this.copy.versionLabel, value: listing.version },
        { label: this.copy.updatedLabel, value: formatMarketDay(listing.updatedAt, this.isZh) },
        { label: this.copy.publisherLabel, value: `@${listing.handle}` },
        { label: this.copy.fromLabel, value: formatCompactInstalls(listing.installs, this.isZh) },
      ],
    );

    if (listing.about !== undefined && listing.about.length > 0) {
      Column({ space: 6 }) {
        Text(listing.about)
          .fontSize(scaledFont(14.5, this.textStep))
          .lineHeight(scaledFont(21, this.textStep))
          .fontColor(this.palette.ink2)
          .width('100%');
      }
      .width('100%')
      .padding(16)
      .borderRadius(15)
      .backgroundColor(this.palette.card)
      .border({ width: 0.5, color: this.palette.line });
    }

    if (server !== undefined) {
      this.RunsAndNeedsSection(listing.name, server.spec);
    }

    // Report row
    Row({ space: 12 }) {
      KettuIcon({ icon: 'flag', iconSize: 18, tint: this.palette.iconInk });
      Text(this.copy.reportProblem)
        .fontSize(scaledFont(15.5, this.textStep))
        .fontColor(this.palette.ink)
        .layoutWeight(1);
      KettuIcon({ icon: 'chevron-right', iconSize: 15, tint: this.palette.faint });
    }
    .width('100%')
    .padding({ left: 14, right: 14, top: 13, bottom: 13 })
    .borderRadius(15)
    .backgroundColor(this.palette.card)
    .border({ width: 0.5, color: this.palette.line })
    .onClick((): void => {
      this.onOpenSheet({ kind: 'report', listingId: listing.id, listingName: listing.name });
    });
  }

  @Builder
  private PluginDetailBody(pluginId: string) {
    if (this.market?.pluginById(pluginId) !== undefined) {
      this.InstalledPluginContent(this.market.pluginById(pluginId)!);
    } else {
      MarketBannerCard({
        tone: 'neutral',
        icon: 'info',
        message: this.isZh ? '此插件未安装在此电脑上。' : `This plugin isn't installed on ${this.hostName}.`,
        palette: this.palette,
        textStep: this.textStep,
      });
    }
  }

  @Builder
  private InstalledPluginContent(plugin: InstalledKettuPlugin) {
    this.HeadCard(
      pluginTileArt(plugin.contents.name),
      this.market?.pluginName(plugin) ?? plugin.contents.title,
      this.copy.kindPlugin,
      'puzzle',
      plugin.origin ?? plugin.contents.author ?? (this.isZh ? '插件' : 'Plugin'),
      false,
      pluginPickText(plugin.contents.descriptions, plugin.contents.description, this.isZh ? 'zh-CN' : 'en'),
      [
        { label: this.copy.worksWith, value: this.copy.everyAgent },
        { label: this.copy.versionLabel, value: plugin.contents.version ?? '—' },
      ],
    );

    if (plugin.held !== undefined) {
      MarketBannerCard({
        tone: 'warn',
        icon: 'alert',
        message: this.isZh
          ? `版本 ${plugin.held.version ?? ''} 请求更多权限。批准前不会应用更新。`
          : `Update ${plugin.held.version ?? ''} asks for more permissions. Nothing changes until you apply it.`,
        actionLabel: this.copy.approve,
        palette: this.palette,
        textStep: this.textStep,
        onAction: (): void => {
          void this.market?.applyPluginUpdate(plugin.id);
        },
      });
    }

    Column() {
      this.GroupTitle(this.copy.runsAndNeeds);
      Column() {
        if (plugin.contents.script !== undefined) {
          this.TwoLineInfoRow('code', this.copy.pluginRunsScript, this.copy.pluginSandboxNote, false);
          ForEach(listPluginPermissions(plugin.contents.permissions), (perm: PluginPermissionInfo) => {
            Divider().color(this.palette.lineSubtle).strokeWidth(0.5).margin({ left: 48 });
            this.TwoLineInfoRow(
              perm.kind === 'network' ? 'globe' : perm.risk === 2 ? 'shield' : 'info',
              perm.raw,
              perm.risk === 2 ? this.copy.pluginHighRisk : '',
              false,
            );
          }, (perm: PluginPermissionInfo): string => perm.raw);
        } else {
          this.TwoLineInfoRow('info', this.copy.pluginRunsNoCode, '', false);
        }
      }
      .width('100%')
      .borderRadius(15)
      .backgroundColor(this.palette.card)
      .border({ width: 0.5, color: this.palette.line })
      .clip(true);
    }
    .width('100%');
  }

  @Builder
  private WorkflowDetailBody(workflowId: string) {
    if (this.market?.workflows.find((w: MarketWorkflowEntry): boolean => w.id === workflowId) !== undefined) {
      this.WorkflowEntryContent(this.market.workflows.find((w: MarketWorkflowEntry): boolean => w.id === workflowId)!);
    } else {
      MarketBannerCard({
        tone: 'neutral',
        icon: 'flowchart',
        message: this.isZh ? '未找到该工作流。' : "This workflow isn't here.",
        palette: this.palette,
        textStep: this.textStep,
      });
    }
  }

  @Builder
  private WorkflowEntryContent(entry: MarketWorkflowEntry) {
    this.HeadCard(
      workflowEntryArt(entry),
      entry.name,
      this.copy.kindWorkflow,
      'flowchart',
      entry.source === 'official' ? this.copy.kettuOfficial : (entry.originHandle ? `@${entry.originHandle}` : entry.source),
      entry.source === 'official',
      entry.description ?? '',
      [
        { label: this.isZh ? '步骤' : 'Steps', value: `${entry.steps.length}` },
        {
          label: this.isZh ? '状态' : 'Status',
          value: workflowEntryNeedsApproval(entry) ? this.copy.needsApproval : (this.isZh ? '已批准' : 'Approved'),
        },
      ],
    );

    if (workflowEntryNeedsApproval(entry)) {
      MarketBannerCard({
        tone: 'warn',
        icon: 'alert',
        message: entry.approval === 'changed'
          ? (this.isZh ? '工作流自上次批准后发生了更改，重新批准后才能启动新任务。' : "It changed since you approved it. New tasks can't use it until you approve this version.")
          : (this.isZh ? '请检查各步骤使用的工具与提示词，批准后即可用于启动任务。' : 'Look at what each step does and the tools it uses, then approve it to start tasks with it.'),
        palette: this.palette,
        textStep: this.textStep,
      });
    }

    if (entry.steps.length > 0) {
      Column() {
        this.GroupTitle(this.isZh ? '步骤' : 'Steps', `${entry.steps.length}`);
        Column() {
          ForEach(entry.steps, (step: MarketWorkflowStep, index: number) => {
            if (index > 0) Divider().color(this.palette.lineSubtle).strokeWidth(0.5).margin({ left: 48 });
            Row({ space: 12 }) {
              Text(`${index + 1}`)
                .fontSize(scaledFont(13, this.textStep))
                .fontWeight(FontWeight.Medium)
                .fontColor((step.by === 'you' || step.youReview) ? this.palette.warning : this.palette.ink3)
                .width(22)
                .textAlign(TextAlign.Center);
              Column({ space: 2 }) {
                Row({ space: 6 }) {
                  Text(step.name)
                    .fontSize(scaledFont(15, this.textStep))
                    .fontWeight(FontWeight.Medium)
                    .fontColor((step.by === 'you' || step.youReview) ? this.palette.warning : this.palette.ink);
                }
                if (step.prompt !== undefined && step.prompt.length > 0) {
                  Text(step.prompt)
                    .fontSize(scaledFont(12.5, this.textStep))
                    .fontColor(this.palette.ink3)
                    .maxLines(2)
                    .textOverflow({ overflow: TextOverflow.Ellipsis });
                }
              }
              .alignItems(HorizontalAlign.Start)
              .layoutWeight(1);
            }
            .width('100%')
            .padding({ left: 14, right: 14, top: 12, bottom: 12 });
          }, (step: MarketWorkflowStep): string => step.id);
        }
        .width('100%')
        .borderRadius(15)
        .backgroundColor(this.palette.card)
        .border({ width: 0.5, color: this.palette.line })
        .clip(true);
      }
      .width('100%');
    }

    if (entry.file !== undefined && entry.file.length > 0) {
      Row({ space: 10 }) {
        KettuIcon({ icon: 'doc', iconSize: 17, tint: this.palette.iconInk });
        Text(shortHomePath(entry.file))
          .fontSize(scaledFont(13, this.textStep))
          .fontFamily(MONO_FONT_FAMILY)
          .fontColor(this.palette.ink2)
          .maxLines(1)
          .textOverflow({ overflow: TextOverflow.Ellipsis })
          .layoutWeight(1);
      }
      .width('100%')
      .padding(14)
      .borderRadius(15)
      .backgroundColor(this.palette.card)
      .border({ width: 0.5, color: this.palette.line });
    }
  }

  // ============================================================================
  // Floating Liquid Glass bottom bar
  // ============================================================================

  @Builder
  private BottomBar() {
    if (this.target.kind === 'item' && this.target.item !== undefined) {
      if (this.target.item.kind === 'server' || this.target.item.kind === 'kept') {
        if (this.resolveKeptServer() !== undefined) {
          this.InstalledGlassBar(
            this.copy.installed,
            this.serverStatusLine(this.resolveKeptServer()!),
            this.resolveKeptServer()!.on,
            (on: boolean): void => {
              const s = this.resolveKeptServer();
              if (s !== undefined) void this.market?.toggleServerOn(s, on);
            },
          );
        } else if (this.resolveCatalogServer() !== undefined) {
          this.ActionGlassBar(
            this.resolveCatalogServer()!.spec.oauthFlow !== undefined ? this.copy.connect : this.copy.install,
            this.market?.busy.has(this.resolveCatalogServer()!.id) === true,
            this.resolveCatalogServer()!.spec.oauthFlow === undefined &&
              this.resolveCatalogServer()!.spec.inputs.length > 0 &&
              this.missingInputs(this.resolveCatalogServer()!),
            (): void => {
              const s = this.resolveCatalogServer();
              if (s === undefined || this.market === undefined) return;
              if (s.spec.oauthFlow !== undefined) {
                if (s.spec.oauthFlow === 'device') {
                  this.onOpenSheet({ kind: 'connect', server: s });
                } else {
                  void this.market.keepForComputer(s, 'all');
                }
              } else if (s.spec.inputs.length === 0) {
                this.onOpenSheet({ kind: 'installServer', server: s });
              } else {
                void this.market.installServer(s, 'all', this.inlineInputs);
              }
            },
          );
        }
      } else {
        if (this.resolveKeptSkill() !== undefined) {
          this.InstalledGlassBar(
            this.copy.installed,
            this.agentsSummary(this.resolveKeptSkill()!.agents),
            this.resolveKeptSkill()!.on,
            (on: boolean): void => {
              const sk = this.resolveKeptSkill();
              if (sk !== undefined) void this.market?.toggleSkillOn(sk, on);
            },
          );
        } else if (this.resolveCatalogSkill() !== undefined) {
          this.ActionGlassBar(
            this.copy.install,
            this.market?.busy.has(`skill:${this.resolveCatalogSkill()!.id}`) === true,
            false,
            (): void => {
              const sk = this.resolveCatalogSkill();
              if (sk !== undefined) this.onOpenSheet({ kind: 'installSkill', skill: sk });
            },
          );
        }
      }
    } else if (this.target.kind === 'plugin' && this.target.pluginId !== undefined &&
      this.market?.pluginById(this.target.pluginId) !== undefined) {
      this.InstalledGlassBar(
        this.copy.installed,
        this.market.pluginById(this.target.pluginId)!.enabled ? this.copy.everyAgent : this.copy.offWord,
        this.market.pluginById(this.target.pluginId)!.enabled,
        (on: boolean): void => {
          const p = this.market?.pluginById(this.target.pluginId!);
          if (p !== undefined) void this.market?.setPluginEnabled(p, on);
        },
      );
    } else if (this.target.kind === 'workflow' && this.target.workflowId !== undefined) {
      if (this.market?.workflows.find((w: MarketWorkflowEntry): boolean => w.id === this.target.workflowId) !== undefined &&
        workflowEntryNeedsApproval(this.market.workflows.find((w: MarketWorkflowEntry): boolean => w.id === this.target.workflowId)!)) {
        Row({ space: 10 }) {
          Button(this.copy.deleteWord)
            .fontSize(scaledFont(15.5, this.textStep))
            .fontColor(this.palette.dangerStrong)
            .backgroundColor(this.palette.dangerTint)
            .borderRadius(20)
            .height(44)
            .layoutWeight(1)
            .onClick((): void => {
              this.confirmingRemove = true;
            });
          Button(this.copy.approve)
            .fontSize(scaledFont(15.5, this.textStep))
            .fontColor('#FFFFFF')
            .backgroundColor(this.palette.control)
            .borderRadius(20)
            .height(44)
            .layoutWeight(1)
            .onClick((): void => {
              if (this.target.workflowId !== undefined) void this.market?.approveWorkflow(this.target.workflowId);
            });
        }
        .width('92%')
        .padding(8)
        .borderRadius(28)
        .backgroundBlurStyle(BlurStyle.COMPONENT_ULTRA_THICK, this.glassStyle())
        .border({ width: 0.5, color: this.palette.line })
        .margin({ bottom: 12 });
      }
    } else if (this.target.kind === 'community' && this.target.listingId !== undefined &&
      this.market?.listings[this.target.listingId]?.listing?.state === 'listed' &&
      this.market?.listings[this.target.listingId]?.listing?.listing !== undefined) {
      this.CommunityBottomBar(
        this.market.listings[this.target.listingId].listing!.listing!,
        this.market.listings[this.target.listingId].listing!.server,
        this.market.listings[this.target.listingId].listing!.bundle,
      );
    }
  }

  @Builder
  private CommunityBottomBar(listing: MarketListing, server: CatalogServer | undefined, bundle: BundleRef | undefined) {
    if (this.market?.communityInstalledHere(listing.id, listing.kind)) {
      this.InstalledGlassBar(
        this.copy.installed,
        listing.version,
        true,
        undefined,
      );
    } else {
      this.ActionGlassBar(
        listing.kind === 'workflow' ? this.copy.add
          : (server !== undefined && server.spec.oauthFlow !== undefined) ? this.copy.connect : this.copy.install,
        this.busyAction || this.market?.busy.has(`community:${listing.id}`) === true,
        false,
        (): void => {
          if (this.market === undefined) return;
          if (listing.kind === 'skill') {
            this.onOpenSheet({
              kind: 'communitySkill',
              communityItem: {
                id: listing.id, handle: listing.handle, slug: listing.slug, name: listing.name,
                kind: listing.kind, description: listing.description, visibility: listing.visibility,
                version: listing.version, updatedAt: listing.updatedAt,
              },
            });
          } else if (listing.kind === 'workflow') {
            void this.market.addCommunityWorkflow(listing.id, listing.name);
          } else if (listing.kind === 'agent-plugin') {
            this.onOpenSheet({ kind: 'pluginInstall', pluginSource: { kind: 'kettu', id: listing.id }, pluginTitle: listing.name });
          } else if (bundle !== undefined) {
            this.busyAction = true;
            void this.market.prepareBundle(listing.id, listing.name, undefined).then((step): void => {
              this.busyAction = false;
              if (step.action === 'ask' && step.plan !== undefined) {
                this.onOpenSheet({ kind: 'bundle', bundlePlan: step.plan });
              } else if (step.action === 'blocked' && step.plan !== undefined) {
                this.market?.showToast(step.plan.blocked ?? 'Blocked', false);
              }
            });
          } else if (server !== undefined) {
            if (server.spec.oauthFlow !== undefined) {
              if (server.spec.oauthFlow === 'device') this.onOpenSheet({ kind: 'connect', server });
              else void this.market.keepForComputer(server, 'all');
            } else {
              this.onOpenSheet({ kind: 'installServer', server });
            }
          }
        },
      );
    }
  }

  @Builder
  private ActionGlassBar(label: string, busy: boolean, disabled: boolean, action: () => void) {
    Row() {
      Button({ type: ButtonType.Normal }) {
        if (busy) {
          LoadingProgress().width(20).height(20).color('#FFFFFF');
        } else {
          Text(label)
            .fontSize(scaledFont(16, this.textStep))
            .fontWeight(FontWeight.Medium)
            .fontColor('#FFFFFF');
        }
      }
      .width('100%')
      .height(44)
      .borderRadius(20)
      .backgroundColor(disabled ? this.palette.disabled : this.palette.control)
      .enabled(!busy && !disabled)
      .onClick((): void => action());
    }
    .width('92%')
    .padding(8)
    .borderRadius(28)
    .backgroundBlurStyle(BlurStyle.COMPONENT_ULTRA_THICK, this.glassStyle())
    .border({ width: 0.5, color: this.palette.line })
    .margin({ bottom: 12 });
  }

  @Builder
  private InstalledGlassBar(title: string, note: string, isOn: boolean, onToggle: ((on: boolean) => void) | undefined) {
    Row({ space: 10 }) {
      Stack({ alignContent: Alignment.Center }) {
        KettuIcon({ icon: 'check', iconSize: 18, tint: this.palette.success });
      }
      .width(40)
      .height(40)
      .borderRadius(20)
      .backgroundColor(this.palette.successTint)
      .border({ width: 0.5, color: this.palette.successEdge });

      Column({ space: 1 }) {
        Text(title)
          .fontSize(scaledFont(15.5, this.textStep))
          .fontWeight(FontWeight.Medium)
          .fontColor(this.palette.ink);
        if (note.length > 0) {
          Text(note)
            .fontSize(scaledFont(12.5, this.textStep))
            .fontColor(this.palette.ink3)
            .maxLines(1)
            .textOverflow({ overflow: TextOverflow.Ellipsis });
        }
      }
      .alignItems(HorizontalAlign.Start)
      .layoutWeight(1);

      if (onToggle !== undefined) {
        Toggle({ type: ToggleType.Switch, isOn })
          .selectedColor(this.palette.switchOn)
          .onChange((v: boolean): void => onToggle(v));
      }

      Stack({ alignContent: Alignment.Center }) {
        KettuIcon({ icon: 'more', iconSize: 19, tint: this.palette.ink });
      }
      .width(40)
      .height(40)
      .borderRadius(20)
      .backgroundColor(this.palette.subtle)
      .border({ width: 0.5, color: this.palette.line })
      .onClick((): void => {
        this.moreMenuOpen = true;
      });
    }
    .width('92%')
    .padding(8)
    .borderRadius(28)
    .backgroundBlurStyle(BlurStyle.COMPONENT_ULTRA_THICK, this.glassStyle())
    .border({ width: 0.5, color: this.palette.line })
    .margin({ bottom: 12 });
  }

  @Builder
  private MoreMenuOverlay() {
    Stack({ alignContent: Alignment.BottomEnd }) {
      Column()
        .width('100%')
        .height('100%')
        .backgroundColor(this.palette.scrim)
        .onClick((): void => {
          this.moreMenuOpen = false;
        });

      Column() {
        if (this.resolveKeptServer() !== undefined) {
          if (this.resolveKeptServer()!.spec.inputs.length > 0) {
            this.MenuActionRow('key', this.copy.changeKeys, false, (): void => {
              this.moreMenuOpen = false;
              this.onOpenSheet({ kind: 'keys', keptServer: this.resolveKeptServer()! });
            });
            Divider().color(this.palette.lineSubtle).strokeWidth(0.5);
          }
          this.MenuActionRow('users', this.copy.chooseAgentsEllipsis, false, (): void => {
            this.moreMenuOpen = false;
            this.onOpenSheet({ kind: 'serverAgents', keptServer: this.resolveKeptServer()! });
          });
          if (this.resolveKeptServer()!.spec.oauthFlow !== undefined) {
            Divider().color(this.palette.lineSubtle).strokeWidth(0.5);
            this.MenuActionRow('refresh', this.copy.reconnectEllipsis, false, (): void => {
              this.moreMenuOpen = false;
              this.onOpenSheet({ kind: 'connect', keptServer: this.resolveKeptServer()! });
            });
            if (this.market?.connections[this.resolveKeptServer()!.id]?.state === 'connected') {
              Divider().color(this.palette.lineSubtle).strokeWidth(0.5);
              this.MenuActionRow('unlink', this.copy.disconnect, false, (): void => {
                this.moreMenuOpen = false;
                void this.market?.disconnectServer(this.resolveKeptServer()!);
              });
            }
          }
          Divider().color(this.palette.lineSubtle).strokeWidth(0.5);
          this.MenuActionRow('trash', this.copy.uninstallEllipsis, true, (): void => {
            this.moreMenuOpen = false;
            this.confirmingRemove = true;
          });
        } else if (this.resolveKeptSkill() !== undefined) {
          this.MenuActionRow('users', this.copy.chooseAgentsEllipsis, false, (): void => {
            this.moreMenuOpen = false;
            this.onOpenSheet({ kind: 'skillAgents', keptSkill: this.resolveKeptSkill()! });
          });
          Divider().color(this.palette.lineSubtle).strokeWidth(0.5);
          this.MenuActionRow('trash', this.copy.removeEllipsis, true, (): void => {
            this.moreMenuOpen = false;
            this.confirmingRemove = true;
          });
        } else if (this.target.kind === 'plugin' && this.target.pluginId !== undefined &&
          this.market?.pluginById(this.target.pluginId) !== undefined) {
          this.MenuActionRow('refresh', this.copy.checkUpdates, false, (): void => {
            this.moreMenuOpen = false;
            const p = this.market?.pluginById(this.target.pluginId!);
            if (p !== undefined) void this.market?.checkPluginUpdate(p);
          });
          if (this.market.pluginById(this.target.pluginId)!.previous !== undefined) {
            Divider().color(this.palette.lineSubtle).strokeWidth(0.5);
            this.MenuActionRow('undo', this.copy.rollBack, false, (): void => {
              this.moreMenuOpen = false;
              const p = this.market?.pluginById(this.target.pluginId!);
              if (p !== undefined) void this.market?.rollBackPlugin(p);
            });
          }
          Divider().color(this.palette.lineSubtle).strokeWidth(0.5);
          this.MenuActionRow('trash', this.copy.uninstallEllipsis, true, (): void => {
            this.moreMenuOpen = false;
            this.confirmingRemove = true;
          });
        } else if (this.target.kind === 'community' && this.target.listingId !== undefined) {
          this.MenuActionRow('trash', this.copy.uninstallEllipsis, true, (): void => {
            this.moreMenuOpen = false;
            this.confirmingRemove = true;
          });
        }
      }
      .width(230)
      .borderRadius(16)
      .backgroundColor(this.palette.card)
      .border({ width: 0.5, color: this.palette.line })
      .shadow({ radius: 20, color: '#38000000', offsetY: 6 })
      .margin({ right: 20, bottom: 76 })
      .clip(true);
    }
    .width('100%')
    .height('100%');
  }

  @Builder
  private MenuActionRow(icon: string, label: string, destructive: boolean, action: () => void) {
    Row({ space: 10 }) {
      KettuIcon({ icon, iconSize: 18, tint: destructive ? this.palette.dangerStrong : this.palette.iconInk });
      Text(label)
        .fontSize(scaledFont(15, this.textStep))
        .fontColor(destructive ? this.palette.dangerStrong : this.palette.ink)
        .layoutWeight(1);
    }
    .width('100%')
    .padding({ left: 14, right: 14, top: 12, bottom: 12 })
    .onClick((): void => action());
  }

  @Builder
  private ConfirmRemoveOverlay() {
    Stack({ alignContent: Alignment.Center }) {
      Column()
        .width('100%')
        .height('100%')
        .backgroundColor(this.palette.scrim)
        .onClick((): void => {
          this.confirmingRemove = false;
        });

      Column({ space: 14 }) {
        Text(this.target.kind === 'workflow' ? this.copy.deleteWord : this.copy.uninstall)
          .fontSize(scaledFont(17, this.textStep))
          .fontWeight(FontWeight.Medium)
          .fontColor(this.palette.ink);
        Text(this.target.kind === 'plugin'
          ? this.copy.pluginUninstallBody
          : this.resolveKeptSkill() !== undefined
            ? mFmt(this.copy.skillUninstallBody, this.hostName)
            : mFmt(this.copy.serverUninstallBody, this.hostName))
          .fontSize(scaledFont(14, this.textStep))
          .lineHeight(scaledFont(20, this.textStep))
          .fontColor(this.palette.ink2);
        Row({ space: 10 }) {
          Button(this.copy.cancel)
            .fontSize(scaledFont(15, this.textStep))
            .fontColor(this.palette.ink)
            .backgroundColor(this.palette.subtle)
            .borderRadius(12)
            .height(42)
            .layoutWeight(1)
            .onClick((): void => {
              this.confirmingRemove = false;
            });
          Button(this.target.kind === 'workflow' ? this.copy.deleteWord : this.copy.uninstall)
            .fontSize(scaledFont(15, this.textStep))
            .fontColor('#FFFFFF')
            .backgroundColor(this.palette.dangerStrong)
            .borderRadius(12)
            .height(42)
            .layoutWeight(1)
            .onClick((): void => {
              this.confirmingRemove = false;
              void this.performRemove();
            });
        }
        .width('100%');
      }
      .width('84%')
      .padding(20)
      .borderRadius(20)
      .backgroundColor(this.palette.card)
      .border({ width: 0.5, color: this.palette.line });
    }
    .width('100%')
    .height('100%');
  }

  private async performRemove(): Promise<void> {
    if (this.market === undefined) return;
    if (this.resolveKeptSkill() !== undefined) {
      await this.market.removeSkill(this.resolveKeptSkill()!);
    } else if (this.resolveKeptServer() !== undefined) {
      await this.market.uninstallServer(this.resolveKeptServer()!);
    } else if (this.target.kind === 'plugin' && this.target.pluginId !== undefined) {
      const p = this.market.pluginById(this.target.pluginId);
      if (p !== undefined) {
        await this.market.uninstallPlugin(p);
        this.onBack();
      }
    } else if (this.target.kind === 'workflow' && this.target.workflowId !== undefined) {
      await this.market.deleteWorkflow(this.target.workflowId);
      this.onBack();
    } else if (this.target.kind === 'community' && this.target.listingId !== undefined) {
      const lid = this.target.listingId;
      const keptSk = this.market.keptSkill(communityKeptId(lid));
      const keptSv = this.market.keptServer(communityKeptId(lid));
      const plugin = this.market.pluginByListing(lid);
      const wf = this.market.listingWorkflow(lid);
      if (keptSk !== undefined) await this.market.removeSkill(keptSk);
      else if (keptSv !== undefined) await this.market.uninstallServer(keptSv);
      else if (plugin !== undefined) await this.market.uninstallPlugin(plugin);
      else if (wf !== undefined) await this.market.deleteWorkflow(wf.id);
    }
  }
}
