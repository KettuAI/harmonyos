// Modal sheets for Marketplace flows: install server/skill, OAuth device code Connect,
// keys editor, per-agent chooser, plugin inspection consent, bundle config, report, and Add Your Own.
// 1:1 port of Kettu for iOS Marketplace/MarketSheets.swift, MarketAdd.swift, and PluginInstall.swift.

import { common } from '@kit.AbilityKit';
import { pasteboard } from '@kit.BasicServicesKit';
import {
  isGitHubRepoUrl,
  isWorkflowFileUrl,
  listPluginPermissions,
  marketAgentTakesSkills,
  marketAgentsFromChosen,
  marketAgentsIncludes,
  marketTitle,
  mcpSpecRuns,
  pluginPickText,
  shortHomePath,
  shortUrlDisplay,
} from '@kettu/kit';
import type {
  BundleInput,
  BundlePlan,
  CatalogServer,
  CatalogSkill,
  CommunityItem,
  MarketAgents,
  MarketServer,
  MarketSkill,
  MarketStore,
  McpDiscoveryRow,
  McpInput,
  PluginPermissionInfo,
  PluginPlan,
  PluginSource,
} from '@kettu/kit';
import type { AppStore } from '../state/AppStore';
import type { LiveAgent } from '../state/LiveSessions';
import type { ThemePalette } from '../theme/Palette';
import { mFmt, MarketCopy } from '../theme/MarketStrings';
import { MONO_FONT_FAMILY, scaledFont } from '../theme/Typography';
import { KettuIcon } from './KettuIcon';
import { MarketAgentRow, MarketBannerCard, MarketKindTag } from './MarketParts';
import { MarketTile, pluginTileArt } from './MarketBrands';

export type MarketSheetKind =
  | 'none'
  | 'installServer'
  | 'installSkill'
  | 'communitySkill'
  | 'connect'
  | 'keys'
  | 'serverAgents'
  | 'skillAgents'
  | 'addSkill'
  | 'addPlugin'
  | 'pluginInstall'
  | 'addWorkflow'
  | 'addServer'
  | 'skillFolder'
  | 'bundle'
  | 'report';

export interface MarketSheetRequest {
  kind: MarketSheetKind;
  server?: CatalogServer;
  keptServer?: MarketServer;
  skill?: CatalogSkill;
  keptSkill?: MarketSkill;
  communityItem?: CommunityItem;
  pluginSource?: PluginSource;
  pluginTitle?: string;
  bundlePlan?: BundlePlan;
  listingId?: string;
  listingName?: string;
}

@Component
export struct MarketSheetModal {
  @ObjectLink appStore: AppStore;
  market: MarketStore | undefined = undefined;
  @Prop @Watch('onSheetChange') sheetRevision: number = 0;
  @Prop @Watch('onStoreChange') storeRevision: number = 0;
  @Prop request: MarketSheetRequest = { kind: 'none' };
  @Prop hostId: string = '';
  @Prop hostName: string = '';
  @Prop agents: LiveAgent[] = [];
  @Prop palette: ThemePalette;
  @Prop isDark: boolean = false;
  @Prop copy: MarketCopy;
  @Prop isZh: boolean = false;
  @Prop textStep: number = 2;
  onClose: () => void = () => {};
  onFollow: (next: MarketSheetRequest) => void = () => {};

  @State private chosenAgents: string[] = [];
  @State private inputValues: Record<string, string> = {};
  @State private textDraft: string = '';
  @State private folderPath: string = '~';
  @State private folderChildren: string[] = [];
  @State private folderHasSkillMd: boolean = false;
  @State private folderLoading: boolean = false;
  @State private folderError: string = '';
  @State private previewRows: McpDiscoveryRow[] = [];
  @State private pluginPlan: PluginPlan | undefined = undefined;
  @State private pluginLoading: boolean = false;
  @State private busy: boolean = false;
  @State private errorText: string = '';
  @State private copied: boolean = false;
  private pluginInstalledOk: boolean = false;

  aboutToAppear(): void {
    this.initForRequest();
  }

  onSheetChange(): void {
    this.initForRequest();
  }

  onStoreChange(): void {
    // Auto-close Connect sheet once connection succeeds.
    if (this.request.kind === 'connect' && this.market !== undefined &&
      this.market.connecting === undefined && this.market.toast !== undefined && this.market.toast.ok) {
      this.onClose();
    }
  }

  private initForRequest(): void {
    this.errorText = '';
    this.busy = false;
    this.copied = false;
    this.textDraft = '';
    this.previewRows = [];
    this.pluginPlan = undefined;
    this.pluginLoading = false;
    this.pluginInstalledOk = false;
    this.inputValues = {};

    const kind = this.request.kind;
    if (kind === 'installServer') {
      this.chosenAgents = this.agents.map((a: LiveAgent): string => a.id);
    } else if (kind === 'installSkill' || kind === 'communitySkill' || kind === 'skillFolder') {
      this.chosenAgents = this.agents
        .filter((a: LiveAgent): boolean => marketAgentTakesSkills(a.id))
        .map((a: LiveAgent): string => a.id);
      if (kind === 'skillFolder') {
        void this.loadFolder('~');
      }
    } else if (kind === 'connect') {
      const flow = (this.request.server?.spec ?? this.request.keptServer?.spec)?.oauthFlow;
      const targetId = this.request.server?.id ?? this.request.keptServer?.id ?? '';
      if (flow === 'device' && this.market !== undefined && this.market.connecting?.serverId !== targetId) {
        void this.market.connectServer(this.request.server, this.request.keptServer, this.request.keptServer?.agents ?? 'all');
      }
    } else if (kind === 'pluginInstall' && this.request.pluginSource !== undefined) {
      void this.inspectPlugin(this.request.pluginSource);
    } else if (kind === 'bundle' && this.request.bundlePlan !== undefined) {
      const init: Record<string, string> = {};
      const prev = this.request.bundlePlan.previous ?? {};
      for (let i = 0; i < this.request.bundlePlan.inputs.length; i++) {
        const inp = this.request.bundlePlan.inputs[i];
        init[inp.key] = prev[inp.key] ?? inp.defaultValue ?? '';
      }
      this.inputValues = init;
    } else if (kind === 'addServer') {
      this.chosenAgents = this.agents.map((a: LiveAgent): string => a.id);
    }
  }

  private setInput(key: string, value: string): void {
    const next: Record<string, string> = {};
    for (const k of Object.keys(this.inputValues)) next[k] = this.inputValues[k];
    next[key] = value;
    this.inputValues = next;
  }

  private toggleAgent(id: string): void {
    if (this.chosenAgents.includes(id)) {
      this.chosenAgents = this.chosenAgents.filter((x: string): boolean => x !== id);
    } else {
      this.chosenAgents = this.chosenAgents.concat([id]);
    }
  }

  private closeSheet(): void {
    if (this.request.kind === 'pluginInstall' && !this.pluginInstalledOk && this.pluginPlan !== undefined) {
      this.market?.discardPluginPlan(this.pluginPlan.token);
    } else if (this.request.kind === 'bundle' && this.request.bundlePlan !== undefined) {
      this.market?.cancelBundle(this.request.bundlePlan);
    }
    this.onClose();
  }

  private openExternal(url: string): void {
    try {
      const ctx = this.getUIContext().getHostContext() as common.UIAbilityContext;
      void ctx.openLink(url).catch((): void => {});
    } catch {
      // Ignore link launch failure
    }
  }

  private copyText(text: string): void {
    try {
      const board = pasteboard.getSystemPasteboard();
      const data = pasteboard.createData(pasteboard.MIMETYPE_TEXT_PLAIN, text);
      void board.setData(data).then((): void => {
        this.copied = true;
      }).catch((): void => {});
    } catch {
      // Ignore clipboard failure
    }
  }

  private async inspectPlugin(source: PluginSource): Promise<void> {
    if (this.market === undefined) return;
    this.pluginLoading = true;
    this.errorText = '';
    try {
      this.pluginPlan = await this.market.inspectPlugin(source);
    } catch (error) {
      this.errorText = (error as Error).message;
    } finally {
      this.pluginLoading = false;
    }
  }

  private async loadFolder(path: string): Promise<void> {
    this.folderLoading = true;
    this.folderError = '';
    this.folderHasSkillMd = false;
    try {
      const reqParams: Record<string, string> = { 'path': path };
      const raw = await this.appStore.requestHost(this.hostId, 'paths.complete', reqParams) as Record<string, Object> | null;
      if (raw === null) throw new Error('Empty folder response');
      const folder = typeof raw.folder === 'string' ? raw.folder : path;
      const entries = Array.isArray(raw.entries) ? raw.entries as Record<string, Object>[] : [];
      const dirs: string[] = [];
      let hasSkill = false;
      for (let i = 0; i < entries.length; i++) {
        const e = entries[i];
        const name = typeof e.name === 'string' ? e.name : '';
        const kind = typeof e.kind === 'string' ? e.kind : '';
        if (kind === 'folder' && name.length > 0 && !name.startsWith('.')) dirs.push(name);
        if (kind === 'file' && name === 'SKILL.md') hasSkill = true;
      }
      this.folderPath = folder;
      this.folderChildren = dirs;
      this.folderHasSkillMd = hasSkill;
    } catch (error) {
      this.folderError = (error as Error).message;
    } finally {
      this.folderLoading = false;
    }
  }

  private parentFolderPath(): string {
    const p = this.folderPath.replace(/[\\/]+$/, '');
    const sep = p.includes('\\') ? '\\' : '/';
    const idx = p.lastIndexOf(sep);
    if (idx <= 0) return sep === '/' ? '/' : p;
    return p.slice(0, idx);
  }

  private childFolderPath(name: string): string {
    const sep = this.folderPath.includes('\\') ? '\\' : '/';
    return this.folderPath.endsWith(sep) ? `${this.folderPath}${name}` : `${this.folderPath}${sep}${name}`;
  }

  private agentNote(agent: LiveAgent, forSkills: boolean): string {
    const harness = agent.id.split('~')[0].toLowerCase();
    if (forSkills && !marketAgentTakesSkills(agent.id)) return this.copy.takesNoSkills;
    if (harness === 'opencode') return this.copy.takesNextStart;
    return '';
  }

  private sheetTitle(): string {
    const k = this.request.kind;
    if (k === 'installServer') return `${this.copy.install} ${this.request.server?.title ?? ''}`;
    if (k === 'installSkill') return `${this.copy.install} ${marketTitle(this.request.skill?.name ?? '')}`;
    if (k === 'communitySkill') return `${this.copy.install} ${this.request.communityItem?.name ?? ''}`;
    if (k === 'connect') return `${this.copy.connect} ${this.request.server?.title ?? this.request.keptServer?.title ?? ''}`;
    if (k === 'keys') return this.copy.changeKeys.replace('…', '');
    if (k === 'serverAgents') return `${this.request.keptServer?.title ?? ''} · ${this.copy.chooseAgents}`;
    if (k === 'skillAgents') return `${marketTitle(this.request.keptSkill?.name ?? '')} · ${this.copy.chooseAgents}`;
    if (k === 'addSkill') return this.copy.addSkillGithubTitle.replace('…', '');
    if (k === 'addPlugin') return this.copy.addPluginGithubTitle.replace('…', '');
    if (k === 'pluginInstall') return `${this.copy.install} ${this.request.pluginTitle ?? ''}`;
    if (k === 'addWorkflow') return this.copy.addWorkflowTitle.replace('…', '');
    if (k === 'addServer') return this.copy.addServerTitle.replace('…', '');
    if (k === 'skillFolder') return this.copy.addSkillFolderTitle.replace('…', '');
    if (k === 'bundle') return `${this.copy.install} ${this.request.bundlePlan?.name ?? ''}`;
    if (k === 'report') return this.copy.reportTitle;
    return '';
  }

  build() {
    Stack({ alignContent: Alignment.Bottom }) {
      Column()
        .width('100%')
        .height('100%')
        .backgroundColor(this.palette.scrim)
        .onClick((): void => {
          if (!this.busy) this.closeSheet();
        });

      Column({ space: 0 }) {
        // Drag handle + header
        Column()
          .width(36)
          .height(4)
          .borderRadius(2)
          .backgroundColor(this.palette.lineStrong)
          .margin({ top: 10, bottom: 8 });

        Row({ space: 10 }) {
          Text(this.sheetTitle())
            .fontSize(scaledFont(17, this.textStep))
            .fontWeight(FontWeight.Medium)
            .fontColor(this.palette.ink)
            .maxLines(1)
            .textOverflow({ overflow: TextOverflow.Ellipsis })
            .layoutWeight(1);
          Stack({ alignContent: Alignment.Center }) {
            KettuIcon({ icon: 'close', iconSize: 16, tint: this.palette.ink2 });
          }
          .width(30)
          .height(30)
          .borderRadius(15)
          .backgroundColor(this.palette.subtle)
          .onClick((): void => {
            if (!this.busy) this.closeSheet();
          });
        }
        .width('100%')
        .padding({ left: 20, right: 16, bottom: 12 });

        Scroll() {
          Column({ space: 12 }) {
            if (this.request.kind === 'installServer' && this.request.server !== undefined) {
              this.InstallServerBody(this.request.server);
            } else if (this.request.kind === 'installSkill' && this.request.skill !== undefined) {
              this.InstallSkillBody(this.request.skill);
            } else if (this.request.kind === 'communitySkill' && this.request.communityItem !== undefined) {
              this.CommunitySkillBody(this.request.communityItem);
            } else if (this.request.kind === 'connect') {
              this.ConnectBody();
            } else if (this.request.kind === 'keys' && this.request.keptServer !== undefined) {
              this.KeysBody(this.request.keptServer);
            } else if (this.request.kind === 'serverAgents' && this.request.keptServer !== undefined) {
              this.AgentsSwitchBody(false, this.request.keptServer.id, this.request.keptServer.agents);
            } else if (this.request.kind === 'skillAgents' && this.request.keptSkill !== undefined) {
              this.AgentsSwitchBody(true, this.request.keptSkill.id, this.request.keptSkill.agents);
            } else if (this.request.kind === 'addSkill') {
              this.AddGithubBody('skill');
            } else if (this.request.kind === 'addPlugin') {
              this.AddGithubBody('plugin');
            } else if (this.request.kind === 'addWorkflow') {
              this.AddGithubBody('workflow');
            } else if (this.request.kind === 'pluginInstall') {
              this.PluginConsentBody();
            } else if (this.request.kind === 'addServer') {
              this.AddServerBody();
            } else if (this.request.kind === 'skillFolder') {
              this.SkillFolderBody();
            } else if (this.request.kind === 'bundle' && this.request.bundlePlan !== undefined) {
              this.BundleBody(this.request.bundlePlan);
            } else if (this.request.kind === 'report') {
              this.ReportBody();
            }
          }
          .width('100%')
          .padding({ left: 20, right: 20, bottom: 24 });
        }
        .constraintSize({ maxHeight: '78%' })
        .scrollBar(BarState.Off)
        .edgeEffect(EdgeEffect.Spring);
      }
      .width('100%')
      .borderRadius({ topLeft: 24, topRight: 24 })
      .backgroundColor(this.palette.desk)
      .border({ width: { top: 0.5 }, color: this.palette.line })
      .onClick((): void => {
        // Absorb taps inside sheet
      });
    }
    .width('100%')
    .height('100%');
  }

  @Builder
  private AgentChecksCard(forSkills: boolean) {
    Column() {
      ForEach(this.agents, (agent: LiveAgent, index: number) => {
        if (index > 0) {
          Divider().color(this.palette.lineSubtle).strokeWidth(0.5).margin({ left: 58 });
        }
        MarketAgentRow({
          agentId: agent.id,
          agentName: agent.name,
          note: this.agentNote(agent, forSkills),
          checked: this.chosenAgents.includes(agent.id),
          enabledRow: !forSkills || marketAgentTakesSkills(agent.id),
          useSwitch: false,
          palette: this.palette,
          isDark: this.isDark,
          textStep: this.textStep,
          onToggle: (): void => this.toggleAgent(agent.id),
        });
      }, (agent: LiveAgent): string => `${agent.id}:${this.chosenAgents.includes(agent.id)}`);
    }
    .width('100%')
    .borderRadius(15)
    .backgroundColor(this.palette.card)
    .border({ width: 0.5, color: this.palette.line })
    .clip(true);
  }

  @Builder
  private PrimaryButton(label: string, enabled: boolean, onClick: () => void) {
    Button({ type: ButtonType.Normal }) {
      if (this.busy) {
        LoadingProgress().width(20).height(20).color('#FFFFFF');
      } else {
        Text(label)
          .fontSize(scaledFont(16, this.textStep))
          .fontWeight(FontWeight.Medium)
          .fontColor('#FFFFFF');
      }
    }
    .width('100%')
    .height(48)
    .borderRadius(14)
    .backgroundColor(enabled ? this.palette.control : this.palette.disabled)
    .enabled(enabled && !this.busy)
    .onClick((): void => onClick());
  }

  @Builder
  private InstallServerBody(server: CatalogServer) {
    Text(mFmt(this.isZh
      ? 'Kettu 会将其保存在 %s 上，并在会话开始时交给所选智能体。'
      : 'Kettu keeps it on %s and hands it to these agents when a session starts.', this.hostName))
      .fontSize(scaledFont(13.5, this.textStep))
      .fontColor(this.palette.ink3)
      .width('100%');

    if (this.agents.length > 0) {
      this.AgentChecksCard(false);
    }

    if (server.spec.inputs.length > 0) {
      Column() {
        ForEach(server.spec.inputs, (inp: McpInput, index: number) => {
          if (index > 0) Divider().color(this.palette.lineSubtle).strokeWidth(0.5).margin({ left: 14 });
          this.McpInputField(inp, false);
        }, (inp: McpInput): string => inp.name);
      }
      .width('100%')
      .borderRadius(15)
      .backgroundColor(this.palette.card)
      .border({ width: 0.5, color: this.palette.line });
    }

    this.PrimaryButton(
      this.copy.install,
      (this.agents.length === 0 || this.chosenAgents.length > 0) &&
        !server.spec.inputs.some((i: McpInput): boolean => i.required && (this.inputValues[i.name] ?? '').trim().length === 0),
      (): void => {
        if (this.market === undefined) return;
        const agentsChoice = this.agents.length === 0
          ? 'all'
          : marketAgentsFromChosen(this.chosenAgents, this.agents.map((a: LiveAgent): string => a.id), false);
        this.busy = true;
        void this.market.installServer(server, agentsChoice, this.inputValues).then((ok: boolean): void => {
          this.busy = false;
          if (ok) this.onClose();
        });
      },
    );
  }

  @Builder
  private McpInputField(inp: McpInput, kept: boolean) {
    Column({ space: 4 }) {
      Row({ space: 6 }) {
        Text(inp.name)
          .fontSize(scaledFont(12, this.textStep))
          .fontFamily(MONO_FONT_FAMILY)
          .fontColor(this.palette.ink2);
        if (kept) {
          Text(this.copy.keptOnComputer).fontSize(scaledFont(11.5, this.textStep)).fontColor(this.palette.faint);
        } else if (inp.required) {
          Text(this.copy.requiredWord).fontSize(scaledFont(11.5, this.textStep)).fontColor(this.palette.faint);
        }
      }
      TextInput({ placeholder: inp.name, text: this.inputValues[inp.name] ?? '' })
        .type(inp.secret ? InputType.Password : InputType.Normal)
        .fontSize(scaledFont(14, this.textStep))
        .fontFamily(MONO_FONT_FAMILY)
        .fontColor(this.palette.ink)
        .placeholderColor(this.palette.faint)
        .backgroundColor(this.palette.subtle)
        .borderRadius(10)
        .height(42)
        .onChange((v: string): void => this.setInput(inp.name, v));
      if (inp.description !== undefined && inp.description.length > 0) {
        Text(inp.description)
          .fontSize(scaledFont(12, this.textStep))
          .fontColor(this.palette.ink3)
          .maxLines(2);
      }
    }
    .width('100%')
    .alignItems(HorizontalAlign.Start)
    .padding(14);
  }

  @Builder
  private InstallSkillBody(skill: CatalogSkill) {
    Text(mFmt(this.isZh
      ? 'Kettu 会将其保存在 %s 上，并在会话开始时交给所选智能体。'
      : 'Kettu keeps it on %s and hands it to these agents when a session starts.', this.hostName))
      .fontSize(scaledFont(13.5, this.textStep))
      .fontColor(this.palette.ink3)
      .width('100%');

    if (this.agents.length > 0) {
      this.AgentChecksCard(true);
    }

    this.PrimaryButton(
      this.copy.install,
      this.agents.length === 0 || this.chosenAgents.length > 0,
      (): void => {
        if (this.market === undefined) return;
        const agentsChoice = this.agents.length === 0
          ? 'all'
          : marketAgentsFromChosen(this.chosenAgents, this.agents.map((a: LiveAgent): string => a.id), true);
        this.busy = true;
        void this.market.installSkill({ kind: 'catalog', id: skill.id }, agentsChoice, `skill:${skill.id}`).then((ok: boolean): void => {
          this.busy = false;
          if (ok) this.onClose();
        });
      },
    );
  }

  @Builder
  private CommunitySkillBody(item: CommunityItem) {
    Text(mFmt(this.isZh
      ? 'Kettu 会将其保存在 %s 上，并在会话开始时交给所选智能体。'
      : 'Kettu keeps it on %s and hands it to these agents when a session starts.', this.hostName))
      .fontSize(scaledFont(13.5, this.textStep))
      .fontColor(this.palette.ink3)
      .width('100%');

    if (this.agents.length > 0) {
      this.AgentChecksCard(true);
    }

    this.PrimaryButton(
      this.copy.install,
      this.agents.length === 0 || this.chosenAgents.length > 0,
      (): void => {
        if (this.market === undefined) return;
        const agentsChoice = this.agents.length === 0
          ? 'all'
          : marketAgentsFromChosen(this.chosenAgents, this.agents.map((a: LiveAgent): string => a.id), true);
        this.busy = true;
        void this.market.installCommunitySkill(item.id, agentsChoice).then((ok: boolean): void => {
          this.busy = false;
          if (ok) this.onClose();
        });
      },
    );
  }

  @Builder
  private ConnectBody() {
    ForEach([this.storeRevision], (_rev: number) => {
      Column({ space: 14 }) {
        if (this.market?.connecting !== undefined &&
        this.market.connecting.serverId === (this.request.server?.id ?? this.request.keptServer?.id ?? '')) {
        if (this.market.connecting.phase === 'waiting' && this.market.connecting.start?.kind === 'device') {
          Column({ space: 14 }) {
            Text(this.market.connecting.start.userCode ?? '')
              .fontSize(scaledFont(32, this.textStep))
              .fontFamily(MONO_FONT_FAMILY)
              .fontWeight(FontWeight.Medium)
              .fontColor(this.palette.ink)
              .letterSpacing(2)
              .textAlign(TextAlign.Center)
              .width('100%')
              .padding({ top: 20, bottom: 20 })
              .borderRadius(16)
              .backgroundColor(this.palette.card)
              .border({ width: 0.5, color: this.palette.line });

            Text(mFmt(this.copy.enterCodeAt, shortUrlDisplay(this.market.connecting.start.verificationUri ?? '')))
              .fontSize(scaledFont(14.5, this.textStep))
              .fontColor(this.palette.ink2)
              .textAlign(TextAlign.Center)
              .width('100%');

            Row({ space: 8 }) {
              LoadingProgress().width(16).height(16).color(this.palette.ink3);
              Text(mFmt(this.copy.waitingFor, this.market.connecting.title))
                .fontSize(scaledFont(14, this.textStep))
                .fontColor(this.palette.ink3);
            }
            .width('100%')
            .justifyContent(FlexAlign.Center);

            Text(mFmt(this.copy.connectCodeNote, this.hostName, this.market.connecting.title))
              .fontSize(scaledFont(12.5, this.textStep))
              .fontColor(this.palette.ink3)
              .textAlign(TextAlign.Center)
              .width('100%');

            Row({ space: 10 }) {
              Button(this.copied ? this.copy.copied : this.copy.copyCode)
                .fontSize(scaledFont(15, this.textStep))
                .fontColor(this.palette.ink)
                .backgroundColor(this.palette.card)
                .border({ width: 0.5, color: this.palette.lineStrong })
                .borderRadius(14)
                .height(46)
                .layoutWeight(1)
                .onClick((): void => {
                  const code = this.market?.connecting?.start?.userCode ?? '';
                  if (code.length > 0) this.copyText(code);
                });
              Button(`${this.copy.openPrefix}${this.market.connecting.title}`)
                .fontSize(scaledFont(15, this.textStep))
                .fontColor('#FFFFFF')
                .backgroundColor(this.palette.control)
                .borderRadius(14)
                .height(46)
                .layoutWeight(1)
                .onClick((): void => {
                  const uri = this.market?.connecting?.start?.verificationUri ?? '';
                  if (uri.length > 0) this.openExternal(uri);
                });
            }
            .width('100%');
          }
          .width('100%');
        } else if (this.market.connecting.phase === 'failed') {
          MarketBannerCard({
            tone: 'bad',
            icon: 'alert-circle',
            message: `${this.copy.didNotConnect}: ${this.market.connecting.error ?? ''}`,
            palette: this.palette,
            textStep: this.textStep,
          });
          this.PrimaryButton(
            (this.request.server?.spec ?? this.request.keptServer?.spec)?.oauthFlow === 'device'
              ? this.copy.getNewCode : this.copy.retry,
            true,
            (): void => {
              void this.market?.connectServer(this.request.server, this.request.keptServer, this.request.keptServer?.agents ?? 'all');
            },
          );
        } else {
          Column({ space: 12 }) {
            LoadingProgress().width(32).height(32).color(this.palette.control);
            Text(mFmt(this.market.connecting.phase === 'starting' ? this.copy.startingSignInOn : this.copy.finishSignInOn, this.hostName))
              .fontSize(scaledFont(14.5, this.textStep))
              .fontColor(this.palette.ink2);
          }
          .width('100%')
          .padding({ top: 20, bottom: 16 });
        }

        Button(this.copy.cancel)
          .fontSize(scaledFont(15, this.textStep))
          .fontColor(this.palette.ink)
          .backgroundColor(this.palette.card)
          .border({ width: 0.5, color: this.palette.line })
          .borderRadius(14)
          .width('100%')
          .height(44)
          .onClick((): void => {
            void this.market?.cancelConnect();
            this.onClose();
          });
      } else {
        Text(mFmt(this.copy.browserSignInNote, this.request.server?.title ?? this.request.keptServer?.title ?? '', this.hostName))
          .fontSize(scaledFont(14.5, this.textStep))
          .lineHeight(scaledFont(21, this.textStep))
          .fontColor(this.palette.ink2)
          .width('100%');
        this.PrimaryButton(this.copy.done, true, (): void => this.onClose());
      }
      }
      .width('100%');
    }, (rev: number): string => `conn-${rev}-${this.copied}`);
  }

  @Builder
  private KeysBody(server: MarketServer) {
    Text(mFmt(this.copy.keychainNote, this.hostName))
      .fontSize(scaledFont(13.5, this.textStep))
      .fontColor(this.palette.ink3)
      .width('100%');
    Column() {
      ForEach(server.spec.inputs, (inp: McpInput, index: number) => {
        if (index > 0) Divider().color(this.palette.lineSubtle).strokeWidth(0.5).margin({ left: 14 });
        this.McpInputField(inp, (this.market?.keys[server.id] ?? []).includes(inp.name));
      }, (inp: McpInput): string => inp.name);
    }
    .width('100%')
    .borderRadius(15)
    .backgroundColor(this.palette.card)
    .border({ width: 0.5, color: this.palette.line });

    this.PrimaryButton(
      this.copy.save,
      Object.keys(this.inputValues).some((k: string): boolean => this.inputValues[k].trim().length > 0),
      (): void => {
        if (this.market === undefined) return;
        this.busy = true;
        void this.market.changeKeys(server, this.inputValues).then((ok: boolean): void => {
          this.busy = false;
          if (ok) this.onClose();
        });
      },
    );
  }

  @Builder
  private AgentsSwitchBody(forSkills: boolean, itemId: string, initialAgents: MarketAgents) {
    ForEach([this.storeRevision], (_rev: number) => {
      Column() {
        ForEach(this.agents, (agent: LiveAgent, index: number) => {
          if (index > 0) Divider().color(this.palette.lineSubtle).strokeWidth(0.5).margin({ left: 58 });
          MarketAgentRow({
            agentId: agent.id,
            agentName: agent.name,
            note: this.agentNote(agent, forSkills),
            checked: marketAgentsIncludes(
              forSkills
                ? (this.market?.keptSkill(itemId)?.agents ?? initialAgents)
                : (this.market?.keptServer(itemId)?.agents ?? initialAgents),
              agent.id,
            ),
            enabledRow: !forSkills || marketAgentTakesSkills(agent.id),
            useSwitch: true,
            palette: this.palette,
            isDark: this.isDark,
            textStep: this.textStep,
            onToggle: (on: boolean): void => {
              if (this.market === undefined) return;
              const allIds = this.agents.map((a: LiveAgent): string => a.id);
              const curr = forSkills
                ? (this.market.keptSkill(itemId)?.agents ?? initialAgents)
                : (this.market.keptServer(itemId)?.agents ?? initialAgents);
              const currentIds = curr === 'all'
                ? allIds.filter((x: string): boolean => !forSkills || marketAgentTakesSkills(x))
                : curr.slice();
              const nextIds = on
                ? (currentIds.includes(agent.id) ? currentIds : currentIds.concat([agent.id]))
                : currentIds.filter((x: string): boolean => x !== agent.id);
              const nextAgents = marketAgentsFromChosen(nextIds, allIds, forSkills);
              if (forSkills && this.request.keptSkill !== undefined) {
                void this.market.setSkillAgents(this.request.keptSkill, nextAgents);
              } else if (!forSkills && this.request.keptServer !== undefined) {
                void this.market.setServerAgents(this.request.keptServer, nextAgents);
              }
            },
          });
        }, (agent: LiveAgent): string => `${agent.id}:${this.storeRevision}`);
      }
      .width('100%')
      .borderRadius(15)
      .backgroundColor(this.palette.card)
      .border({ width: 0.5, color: this.palette.line })
      .clip(true);
    }, (rev: number): string => `agents-${rev}-${itemId}`);
  }

  @Builder
  private AddGithubBody(mode: 'skill' | 'plugin' | 'workflow') {
    Text(mode === 'workflow'
      ? (this.isZh ? '粘贴 GitHub 上工作流文件的地址，批准后即可用于启动任务。' : 'Paste the address of a workflow file on GitHub. It can start tasks once you approve it.')
      : mode === 'plugin'
        ? (this.isZh ? '输入 GitHub 仓库或文件夹地址，安装前会先读取并展示所需权限。' : 'Enter a GitHub repository or folder URL. Kettu reads and checks it before installing.')
        : mFmt(this.isZh ? 'Kettu 会将此 Skill 复制到 %s 并提供给支持 Skills 的智能体。' : 'Kettu copies the skill to %s and hands it to every agent that takes Skills.', this.hostName))
      .fontSize(scaledFont(13.5, this.textStep))
      .fontColor(this.palette.ink3)
      .width('100%');

    TextInput({
      placeholder: mode === 'workflow'
        ? 'https://github.com/owner/repo/blob/main/workflow.yaml'
        : 'https://github.com/owner/repo',
      text: this.textDraft,
    })
      .fontSize(scaledFont(14, this.textStep))
      .fontFamily(MONO_FONT_FAMILY)
      .fontColor(this.palette.ink)
      .placeholderColor(this.palette.faint)
      .backgroundColor(this.palette.card)
      .border({ width: 0.5, color: this.palette.line })
      .borderRadius(14)
      .height(46)
      .onChange((v: string): void => {
        this.textDraft = v;
        this.errorText = '';
      });

    if (this.errorText.length > 0) {
      Text(this.errorText)
        .fontSize(scaledFont(13, this.textStep))
        .fontColor(this.palette.dangerStrong)
        .width('100%');
    }

    this.PrimaryButton(
      mode === 'plugin' ? this.copy.review : this.copy.add,
      mode === 'workflow' ? isWorkflowFileUrl(this.textDraft) : isGitHubRepoUrl(this.textDraft),
      (): void => {
        const link = this.textDraft.trim();
        if (mode === 'plugin') {
          const slug = link.split('/').pop() ?? 'Plugin';
          this.onFollow({ kind: 'pluginInstall', pluginSource: { kind: 'github', url: link }, pluginTitle: slug });
          return;
        }
        if (this.market === undefined) return;
        this.busy = true;
        this.errorText = '';
        if (mode === 'skill') {
          void this.market.installSkill({ kind: 'github', url: link }, 'all', `github:${link}`).then((ok: boolean): void => {
            this.busy = false;
            if (ok) this.onClose();
          });
        } else {
          void this.market.addWorkflowUrl(link).then((): void => {
            this.busy = false;
            this.onClose();
          }).catch((err: Error): void => {
            this.busy = false;
            this.errorText = err.message;
          });
        }
      },
    );
  }

  @Builder
  private PluginConsentBody() {
    if (this.pluginLoading) {
      Row() {
        LoadingProgress().width(28).height(28).color(this.palette.control);
      }
      .width('100%')
      .justifyContent(FlexAlign.Center)
      .padding({ top: 32, bottom: 32 });
    } else if (this.errorText.length > 0 && this.pluginPlan === undefined) {
      MarketBannerCard({
        tone: 'bad',
        icon: 'alert',
        message: this.errorText,
        actionLabel: this.copy.retry,
        palette: this.palette,
        textStep: this.textStep,
        onAction: (): void => {
          if (this.request.pluginSource !== undefined) void this.inspectPlugin(this.request.pluginSource);
        },
      });
    } else if (this.pluginPlan !== undefined) {
      Column({ space: 12 }) {
        // Header card
        Row({ space: 12 }) {
          MarketTile({
            art: pluginTileArt(this.pluginPlan.contents.name),
            tileSize: 'list',
            palette: this.palette,
            isDark: this.isDark,
          });
          Column({ space: 3 }) {
            Text(pluginPickText(this.pluginPlan.contents.titles, this.pluginPlan.contents.title, this.isZh ? 'zh-CN' : 'en'))
              .fontSize(scaledFont(16, this.textStep))
              .fontWeight(FontWeight.Medium)
              .fontColor(this.palette.ink);
            Row({ space: 6 }) {
              MarketKindTag({ label: this.copy.kindPlugin, icon: 'puzzle', palette: this.palette, textStep: this.textStep });
              if (this.pluginPlan.contents.version !== undefined) {
                Text(this.pluginPlan.contents.version)
                  .fontSize(scaledFont(12.5, this.textStep))
                  .fontColor(this.palette.ink3);
              }
            }
          }
          .alignItems(HorizontalAlign.Start)
          .layoutWeight(1);
        }
        .width('100%')
        .padding(14)
        .borderRadius(15)
        .backgroundColor(this.palette.card)
        .border({ width: 0.5, color: this.palette.line });

        Row({ space: 8 }) {
          KettuIcon({ icon: 'shield-check', iconSize: 16, tint: this.palette.success });
          Text(this.copy.pluginCheckedNote)
            .fontSize(scaledFont(13, this.textStep))
            .fontColor(this.palette.ink2)
            .layoutWeight(1);
        }
        .width('100%')
        .padding({ left: 4, right: 4 });

        if (this.pluginPlan.blocked !== undefined) {
          MarketBannerCard({
            tone: 'bad',
            icon: 'alert',
            message: this.pluginPlan.blocked,
            palette: this.palette,
            textStep: this.textStep,
          });
        }

        // Script permissions
        if (this.pluginPlan.contents.script !== undefined) {
          Text(this.copy.pluginScriptPermissions)
            .fontSize(scaledFont(13, this.textStep))
            .fontWeight(FontWeight.Medium)
            .fontColor(this.palette.ink3)
            .width('100%');
          Column({ space: 8 }) {
            if (this.pluginPlan.contents.permissions.length === 0) {
              Text(this.copy.pluginNoExtraPerms)
                .fontSize(scaledFont(13.5, this.textStep))
                .fontColor(this.palette.ink2);
            } else {
              ForEach(listPluginPermissions(this.pluginPlan.contents.permissions), (perm: PluginPermissionInfo) => {
                Row({ space: 8 }) {
                  KettuIcon({
                    icon: perm.kind === 'network' ? 'globe' : perm.risk === 2 ? 'shield' : 'info',
                    iconSize: 16,
                    tint: perm.risk === 2 ? this.palette.danger : this.palette.ink2,
                  });
                  Text(perm.raw)
                    .fontSize(scaledFont(13.5, this.textStep))
                    .fontColor(perm.risk === 2 ? this.palette.danger : this.palette.ink)
                    .layoutWeight(1);
                  if (perm.risk === 2) {
                    Text(this.copy.pluginHighRisk)
                      .fontSize(scaledFont(11, this.textStep))
                      .fontColor(this.palette.dangerStrong)
                      .padding({ left: 6, right: 6, top: 2, bottom: 2 })
                      .borderRadius(6)
                      .backgroundColor(this.palette.dangerTint);
                  }
                }
                .width('100%');
              }, (perm: PluginPermissionInfo): string => perm.raw);
            }
          }
          .width('100%')
          .padding(14)
          .borderRadius(15)
          .backgroundColor(this.palette.card)
          .border({ width: 0.5, color: this.palette.line });
          Text(this.copy.pluginSandboxNote)
            .fontSize(scaledFont(12, this.textStep))
            .fontColor(this.palette.ink3)
            .width('100%');
        }

        if (this.errorText.length > 0) {
          Text(this.errorText).fontSize(scaledFont(13, this.textStep)).fontColor(this.palette.dangerStrong).width('100%');
        }

        this.PrimaryButton(
          this.copy.install,
          this.pluginPlan.blocked === undefined,
          (): void => {
            if (this.market === undefined || this.pluginPlan === undefined) return;
            this.busy = true;
            this.errorText = '';
            void this.market.installPluginPlan(this.pluginPlan).then((): void => {
              this.busy = false;
              this.pluginInstalledOk = true;
              this.onClose();
            }).catch((err: Error): void => {
              this.busy = false;
              this.errorText = err.message;
            });
          },
        );
      }
      .width('100%');
    }
  }

  @Builder
  private AddServerBody() {
    Text(this.copy.mcpAddHint)
      .fontSize(scaledFont(13.5, this.textStep))
      .fontColor(this.palette.ink3)
      .width('100%');

    TextArea({ placeholder: 'https://mcp.example.com/mcp', text: this.textDraft })
      .fontSize(scaledFont(13.5, this.textStep))
      .fontFamily(MONO_FONT_FAMILY)
      .fontColor(this.palette.ink)
      .placeholderColor(this.palette.faint)
      .backgroundColor(this.palette.card)
      .border({ width: 0.5, color: this.palette.line })
      .borderRadius(14)
      .height(100)
      .onChange((v: string): void => {
        this.textDraft = v;
        this.previewRows = [];
        this.errorText = '';
      });

    if (this.errorText.length > 0) {
      Text(this.errorText).fontSize(scaledFont(13, this.textStep)).fontColor(this.palette.dangerStrong).width('100%');
    }

    if (this.previewRows.length > 0) {
      Column({ space: 8 }) {
        ForEach(this.previewRows, (row: McpDiscoveryRow) => {
          Row({ space: 10 }) {
            KettuIcon({ icon: 'mcp', iconSize: 18, tint: this.palette.ink2 });
            Column({ space: 2 }) {
              Text(marketTitle(row.name))
                .fontSize(scaledFont(15, this.textStep))
                .fontWeight(FontWeight.Medium)
                .fontColor(this.palette.ink);
              Text(mcpSpecRuns(row.spec))
                .fontSize(scaledFont(12, this.textStep))
                .fontFamily(MONO_FONT_FAMILY)
                .fontColor(this.palette.ink3)
                .maxLines(1)
                .textOverflow({ overflow: TextOverflow.Ellipsis });
            }
            .alignItems(HorizontalAlign.Start)
            .layoutWeight(1);
          }
          .width('100%')
          .padding(12)
          .borderRadius(12)
          .backgroundColor(this.palette.card)
          .border({ width: 0.5, color: this.palette.line });
        }, (row: McpDiscoveryRow): string => row.id);
      }
      .width('100%');

      this.PrimaryButton(this.copy.add, true, (): void => {
        if (this.market === undefined) return;
        this.busy = true;
        this.errorText = '';
        void this.market.addMcpFromPreview(this.previewRows, 'all').then((): void => {
          this.busy = false;
          this.onClose();
        }).catch((err: Error): void => {
          this.busy = false;
          this.errorText = err.message;
        });
      });
    } else {
      this.PrimaryButton(this.copy.mcpPreview, this.textDraft.trim().length > 0, (): void => {
        if (this.market === undefined) return;
        this.busy = true;
        this.errorText = '';
        void this.market.previewMcpText(this.textDraft.trim()).then((rows: McpDiscoveryRow[]): void => {
          this.busy = false;
          if (rows.length === 0) {
            this.errorText = this.isZh ? '未识别到有效的 MCP 服务器配置。' : 'No valid MCP server found in the text.';
          } else {
            this.previewRows = rows;
          }
        }).catch((err: Error): void => {
          this.busy = false;
          this.errorText = err.message;
        });
      });
    }
  }

  @Builder
  private SkillFolderBody() {
    Row({ space: 8 }) {
      KettuIcon({ icon: 'folder', iconSize: 16, tint: this.palette.folder });
      Text(shortHomePath(this.folderPath))
        .fontSize(scaledFont(13, this.textStep))
        .fontFamily(MONO_FONT_FAMILY)
        .fontColor(this.palette.ink)
        .maxLines(1)
        .textOverflow({ overflow: TextOverflow.Ellipsis })
        .layoutWeight(1);
      if (this.folderHasSkillMd) {
        MarketKindTag({ label: 'SKILL.md', icon: 'sparkles', palette: this.palette, textStep: this.textStep });
      }
      Text(this.isZh ? '上一级' : 'Up')
        .fontSize(scaledFont(13, this.textStep))
        .fontColor(this.palette.primaryInk)
        .padding({ left: 8, right: 8, top: 4, bottom: 4 })
        .onClick((): void => {
          void this.loadFolder(this.parentFolderPath());
        });
    }
    .width('100%')
    .padding(12)
    .borderRadius(12)
    .backgroundColor(this.palette.card)
    .border({ width: 0.5, color: this.palette.line });

    if (this.folderLoading) {
      Row() {
        LoadingProgress().width(24).height(24).color(this.palette.control);
      }
      .width('100%')
      .justifyContent(FlexAlign.Center)
      .padding(16);
    } else if (this.folderError.length > 0) {
      Text(this.folderError).fontSize(scaledFont(13, this.textStep)).fontColor(this.palette.dangerStrong).width('100%');
    } else if (this.folderChildren.length > 0) {
      Column() {
        ForEach(this.folderChildren.slice(0, 30), (dir: string, index: number) => {
          if (index > 0) Divider().color(this.palette.lineSubtle).strokeWidth(0.5).margin({ left: 42 });
          Row({ space: 10 }) {
            KettuIcon({ icon: 'folder', iconSize: 18, tint: this.palette.folder });
            Text(dir)
              .fontSize(scaledFont(14.5, this.textStep))
              .fontColor(this.palette.ink)
              .maxLines(1)
              .textOverflow({ overflow: TextOverflow.Ellipsis })
              .layoutWeight(1);
            KettuIcon({ icon: 'chevron-right', iconSize: 15, tint: this.palette.faint });
          }
          .width('100%')
          .padding({ left: 14, right: 14, top: 11, bottom: 11 })
          .onClick((): void => {
            void this.loadFolder(this.childFolderPath(dir));
          });
        }, (dir: string): string => `${this.folderPath}/${dir}`);
      }
      .width('100%')
      .borderRadius(15)
      .backgroundColor(this.palette.card)
      .border({ width: 0.5, color: this.palette.line })
      .clip(true);
    }

    this.PrimaryButton(
      this.copy.add,
      this.folderPath.length > 0 && !this.folderLoading,
      (): void => {
        if (this.market === undefined) return;
        this.busy = true;
        const agentsChoice = this.agents.length === 0
          ? 'all'
          : marketAgentsFromChosen(this.chosenAgents, this.agents.map((a: LiveAgent): string => a.id), true);
        void this.market.installSkill({ kind: 'local', path: this.folderPath }, agentsChoice, `local:${this.folderPath}`)
          .then((ok: boolean): void => {
            this.busy = false;
            if (ok) this.onClose();
          });
      },
    );
  }

  @Builder
  private BundleBody(plan: BundlePlan) {
    Text(`${plan.type} · ${plan.runs}`)
      .fontSize(scaledFont(12.5, this.textStep))
      .fontFamily(MONO_FONT_FAMILY)
      .fontColor(this.palette.ink3)
      .width('100%');

    if (plan.inputs.length > 0) {
      Column() {
        ForEach(plan.inputs, (inp: BundleInput, index: number) => {
          if (index > 0) Divider().color(this.palette.lineSubtle).strokeWidth(0.5).margin({ left: 14 });
          Column({ space: 4 }) {
            Row({ space: 6 }) {
              Text(inp.title).fontSize(scaledFont(13.5, this.textStep)).fontColor(this.palette.ink);
              if (inp.required) {
                Text(this.copy.requiredWord).fontSize(scaledFont(11.5, this.textStep)).fontColor(this.palette.faint);
              }
            }
            TextInput({ placeholder: inp.defaultValue ?? inp.key, text: this.inputValues[inp.key] ?? '' })
              .type(inp.secret ? InputType.Password : InputType.Normal)
              .fontSize(scaledFont(14, this.textStep))
              .fontFamily(MONO_FONT_FAMILY)
              .fontColor(this.palette.ink)
              .backgroundColor(this.palette.subtle)
              .borderRadius(10)
              .height(42)
              .onChange((v: string): void => this.setInput(inp.key, v));
            if (inp.description !== undefined && inp.description.length > 0) {
              Text(inp.description).fontSize(scaledFont(12, this.textStep)).fontColor(this.palette.ink3);
            }
          }
          .width('100%')
          .alignItems(HorizontalAlign.Start)
          .padding(14);
        }, (inp: BundleInput): string => inp.key);
      }
      .width('100%')
      .borderRadius(15)
      .backgroundColor(this.palette.card)
      .border({ width: 0.5, color: this.palette.line });
    }

    this.PrimaryButton(
      this.copy.install,
      !plan.inputs.some((i: BundleInput): boolean => i.required && (this.inputValues[i.key] ?? '').trim().length === 0),
      (): void => {
        if (this.market === undefined) return;
        this.busy = true;
        void this.market.commitBundle(plan, this.inputValues, this.request.keptServer).then((ok: boolean): void => {
          this.busy = false;
          if (ok) this.onClose();
        });
      },
    );
  }

  @Builder
  private ReportBody() {
    Text(this.copy.reportHint)
      .fontSize(scaledFont(13.5, this.textStep))
      .fontColor(this.palette.ink3)
      .width('100%');
    TextArea({ placeholder: this.copy.reportHint, text: this.textDraft })
      .fontSize(scaledFont(14.5, this.textStep))
      .fontColor(this.palette.ink)
      .placeholderColor(this.palette.faint)
      .backgroundColor(this.palette.card)
      .border({ width: 0.5, color: this.palette.line })
      .borderRadius(14)
      .height(110)
      .onChange((v: string): void => {
        this.textDraft = v;
        this.errorText = '';
      });
    if (this.errorText.length > 0) {
      Text(this.errorText).fontSize(scaledFont(13, this.textStep)).fontColor(this.palette.dangerStrong).width('100%');
    }
    this.PrimaryButton(this.copy.reportSend, this.textDraft.trim().length > 0, (): void => {
      if (this.market === undefined || this.request.listingId === undefined) return;
      this.busy = true;
      void this.market.reportCommunity(this.request.listingId, this.textDraft.trim()).then((): void => {
        this.busy = false;
        this.onClose();
      }).catch((err: Error): void => {
        this.busy = false;
        this.errorText = err.message;
      });
    });
  }
}
