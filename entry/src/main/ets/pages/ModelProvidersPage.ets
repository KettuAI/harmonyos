// Model Providers management page (`g11-computers`): each provider with its key, addresses, balance and
// models, and the agents it is on for.

import type {
  AgentProviderBindingConfig,
  AgentProvidersConfig,
  DiscoveredConfigProvider,
  HostModelProvider,
  HostSummary,
  ProviderCategory,
  ProviderEndpoints,
  ProviderModel,
  ProviderPreset,
  ProviderSyncModelsResult,
  ProviderTestResult,
  RichAgentStatus,
} from '@kettu/kit';
import {
  formatProviderBalance,
  formatProviderCompactPrice,
  formatProviderContextTokens,
  PROVIDER_CONTEXT_PRESETS,
  providerEnabledModelCount,
} from '@kettu/kit';
import type { AppStore } from '../state/AppStore';
import {
  applyModelProviderSync,
  changedProviderModels,
  clearModelProviderKey,
  createModelProvider,
  discoverConfigProviders,
  importDiscoveredProvider,
  listAllAgentProviders,
  listModelProviders,
  listProviderPresets,
  ProvidersRpcCaller,
  refreshModelProviderBalance,
  removeModelProvider,
  setModelProviderKey,
  syncModelProviderModels,
  testModelProvider,
  updateModelProvider,
} from '../state/ProvidersProtocol';
import type { ThemePalette } from '../theme/Palette';
import { providersThemesStrings } from '../theme/ProvidersThemesStrings';
import type { AppLanguage } from '../theme/Strings';
import { MONO_FONT_FAMILY, scaledFont } from '../theme/Typography';
import { HostIcon } from '../components/HostIcon';
import { KettuIcon } from '../components/KettuIcon';
import {
  agentsTakingProviders,
  ProviderAgentPicks,
  ProviderAgentsSection,
  reachesProvider,
  switchProviderForAgents,
} from '../components/ProviderAgents';
import { TurnDots } from '../components/TurnDots';
import { BOTTOM_INSET_KEY, TOP_INSET_KEY } from '../entryability/EntryAbility';
import { SettingSwitch } from '../components/SettingSwitch';
import { DrawerSize } from '../theme/Metrics';
import { Scrim } from '../components/Scrim';
import { BackArrow } from '../components/BackStep';

const WIZARD_CATEGORIES: ProviderCategory[] = ['builtin', 'aggregator', 'local'];

@Component
export struct ModelProvidersPage {
  @StorageProp(TOP_INSET_KEY) topInset: number = 0;
  @StorageProp(BOTTOM_INSET_KEY) bottomInset: number = 0;

  @ObjectLink store: AppStore;
  @Prop hostId: string;
  @Prop palette: ThemePalette;
  @Prop lang: AppLanguage = 'en';
  @Prop isDark: boolean = false;
  @Prop textScaleIndex: number = 2;
  onBack: () => void = () => {};
  onOpenAgent?: (agentId: string) => void;

  @State viewMode: 'list' | 'detail' | 'wizard' = 'list';
  @State loading: boolean = false;
  @State loadError: string = '';
  @State providers: HostModelProvider[] = [];
  @State presets: ProviderPreset[] = [];
  @State discovered: DiscoveredConfigProvider[] = [];
  /** What each agent uses; `agentConfigsRead` is false until it is known. */
  @State agentConfigs: Record<string, AgentProvidersConfig> = {};
  @State agentConfigsRead: boolean = false;
  @State changingAgents: string[] = [];
  @State importingId: string = '';

  // Detail state
  @State selectedId: string = '';
  @State apiKeyDraft: string = '';
  @State endpointAnthropic: string = '';
  @State endpointChat: string = '';
  @State endpointResponses: string = '';
  @State savingDetail: boolean = false;
  @State testingConnection: boolean = false;
  @State testResult: ProviderTestResult | null = null;
  @State refreshingBalance: boolean = false;
  @State syncingModels: boolean = false;
  @State syncDiff: ProviderSyncModelsResult | null = null;
  @State syncSheetOpen: boolean = false;
  @State addModelSheetOpen: boolean = false;
  @State newModelId: string = '';
  @State newModelName: string = '';
  @State newModelContext: number = 200000;
  @State contextPickerModelId: string = '';
  @State contextSheetOpen: boolean = false;
  @State removeConfirmOpen: boolean = false;

  // 3-step Wizard state
  @State wizardStep: number = 1;
  @State wizardPreset: ProviderPreset | null = null;
  @State wizardName: string = '';
  @State wizardApiKey: string = '';
  @State wizardAnthropic: string = '';
  @State wizardChat: string = '';
  @State wizardResponses: string = '';
  @State wizardModels: ProviderModel[] = [];
  @State wizardCustomModelId: string = '';
  @State wizardSubmitting: boolean = false;
  /** The agents to turn the new provider on for; none until the user picks them. */
  @State wizardAgents: string[] = [];

  aboutToAppear(): void {
    void this.reloadAll();
    void this.store.refreshHostAgents(this.hostId);
  }

  private agents(): RichAgentStatus[] {
    const _rev = this.store.hostAdminRevision;
    void _rev;
    return agentsTakingProviders(this.store.hostRichAgentsByHost[this.hostId] ?? []);
  }

  private host(): HostSummary | undefined {
    for (let i = 0; i < this.store.hosts.length; i++) {
      if (this.store.hosts[i].id === this.hostId) return this.store.hosts[i];
    }
    return undefined;
  }

  private isOnline(): boolean {
    return this.store.isHostConnected(this.hostId);
  }

  private rpc(): ProvidersRpcCaller {
    return (method: string, params: Object | null): Promise<Object | null> =>
      this.store.requestHost(this.hostId, method, params);
  }

  /** The page of a provider gets it once, so what can change is read from the provider as it is. */
  private nowOf(p: HostModelProvider): HostModelProvider {
    return this.providers.find((one: HostModelProvider): boolean => one.id === p.id) ?? p;
  }

  private selectedProvider(): HostModelProvider | undefined {
    for (let i = 0; i < this.providers.length; i++) {
      if (this.providers[i].id === this.selectedId) return this.providers[i];
    }
    return undefined;
  }

  private async reloadAll(): Promise<void> {
    if (!this.isOnline()) return;
    this.loading = true;
    this.loadError = '';
    try {
      const r = this.rpc();
      const list = await listModelProviders(r);
      const pres = await listProviderPresets(r).catch((): ProviderPreset[] => []);
      const disc = await discoverConfigProviders(r).catch((): DiscoveredConfigProvider[] => []);
      await this.readAgentConfigs().catch((): void => {});
      this.providers = list;
      this.presets = pres;
      this.discovered = disc.filter((d: DiscoveredConfigProvider): boolean => d.alreadyImported !== true);
      const cur = this.selectedProvider();
      if (cur !== undefined) {
        this.hydrateDetailDrafts(cur);
      }
    } catch (err) {
      this.loadError = (err as Error).message;
    } finally {
      this.loading = false;
    }
  }

  private async readAgentConfigs(): Promise<void> {
    this.agentConfigs = await listAllAgentProviders(this.rpc());
    this.agentConfigsRead = true;
  }

  private async readAgentConfigsAgain(): Promise<void> {
    try {
      await this.readAgentConfigs();
    } catch (err) {
      this.store.showToast((err as Error).message, '', undefined, 'alert');
    }
  }

  /** The configurations with some agents' replaced. */
  private mergedConfigs(changed: Record<string, AgentProvidersConfig>): Record<string, AgentProvidersConfig> {
    const next: Record<string, AgentProvidersConfig> = {};
    const kept = Object.keys(this.agentConfigs);
    for (let i = 0; i < kept.length; i++) next[kept[i]] = this.agentConfigs[kept[i]];
    const ids = Object.keys(changed);
    for (let i = 0; i < ids.length; i++) next[ids[i]] = changed[ids[i]];
    return next;
  }

  private async useProvider(p: HostModelProvider, agents: RichAgentStatus[], on: boolean): Promise<void> {
    const ids = agents.map((a: RichAgentStatus): string => a.id);
    const before: Record<string, AgentProvidersConfig> = {};
    const shown: Record<string, AgentProvidersConfig> = {};
    for (let i = 0; i < ids.length; i++) {
      const config: AgentProvidersConfig = this.agentConfigs[ids[i]] ?? { bindings: [] };
      before[ids[i]] = config;
      const bindings = config.bindings.filter((b: AgentProviderBindingConfig): boolean => b.providerId !== p.id);
      if (on) bindings.push({ providerId: p.id });
      shown[ids[i]] = {
        bindings,
        defaultSelection: config.defaultSelection,
        officialDisabled: config.officialDisabled,
      };
    }
    this.agentConfigs = this.mergedConfigs(shown);
    this.changingAgents = this.changingAgents.concat(ids);
    let changed: Record<string, AgentProvidersConfig> = {};
    let failure = '';
    try {
      const result = await switchProviderForAgents(this.rpc(), p, on, agents, this.lang);
      changed = result.configs;
      failure = result.failure;
    } catch (err) {
      failure = (err as Error).message;
    }
    this.agentConfigs = this.mergedConfigs(before);
    this.agentConfigs = this.mergedConfigs(changed);
    this.changingAgents = this.changingAgents.filter((id: string): boolean => !ids.includes(id));
    if (failure.length > 0) this.store.showToast(failure, '', undefined, 'alert');
    void this.store.refreshAgentProviders(this.hostId);
  }

  private hydrateDetailDrafts(p: HostModelProvider): void {
    this.apiKeyDraft = '';
    this.endpointAnthropic = p.endpoints.anthropic ?? '';
    this.endpointChat = p.endpoints.openaiChat ?? '';
    this.endpointResponses = p.endpoints.openaiResponses ?? '';
  }

  private openDetail(p: HostModelProvider): void {
    this.selectedId = p.id;
    this.testResult = null;
    this.syncDiff = null;
    this.hydrateDetailDrafts(p);
    this.viewMode = 'detail';
  }

  private startWizard(): void {
    this.wizardStep = 1;
    this.wizardPreset = null;
    this.wizardAgents = [];
    this.wizardName = '';
    this.wizardApiKey = '';
    this.wizardAnthropic = '';
    this.wizardChat = '';
    this.wizardResponses = '';
    this.wizardModels = [];
    this.wizardCustomModelId = '';
    this.viewMode = 'wizard';
  }

  private chooseWizardPreset(preset: ProviderPreset | null): void {
    this.wizardPreset = preset;
    this.wizardName = preset?.name ?? '';
    this.wizardAnthropic = preset?.endpoints.anthropic ?? '';
    this.wizardChat = preset?.endpoints.openaiChat ?? '';
    this.wizardResponses = preset?.endpoints.openaiResponses ?? '';
    this.wizardModels = preset?.defaultModels.slice() ?? [];
    this.wizardStep = 2;
  }

  private wizardEndpoints(): ProviderEndpoints {
    const out: ProviderEndpoints = {};
    if (this.wizardAnthropic.trim().length > 0) out.anthropic = this.wizardAnthropic.trim();
    if (this.wizardChat.trim().length > 0) out.openaiChat = this.wizardChat.trim();
    if (this.wizardResponses.trim().length > 0) out.openaiResponses = this.wizardResponses.trim();
    if (this.wizardPreset?.endpoints.gemini !== undefined) out.gemini = this.wizardPreset.endpoints.gemini;
    return out;
  }

  /** The agents that can reach a provider at the addresses typed so far. */
  private wizardAgentChoices(): RichAgentStatus[] {
    const draft: HostModelProvider = {
      id: '', name: '', category: 'custom', enabled: true, hasKey: false, endpoints: this.wizardEndpoints(), models: [],
    };
    return this.agents().filter((a: RichAgentStatus): boolean => reachesProvider(draft, a));
  }

  private async importDiscovered(item: DiscoveredConfigProvider): Promise<void> {
    if (this.importingId.length > 0) return;
    this.importingId = item.id;
    try {
      await importDiscoveredProvider(this.rpc(), item);
      this.store.showToast(providersThemesStrings(this.lang).providersImported, '', undefined, 'check');
      await this.reloadAll();
    } catch (err) {
      this.store.showToast((err as Error).message, '', undefined, 'alert');
    } finally {
      this.importingId = '';
    }
  }

  private async runConnectionTest(p: HostModelProvider): Promise<void> {
    if (this.testingConnection) return;
    this.testingConnection = true;
    this.testResult = null;
    try {
      this.testResult = await testModelProvider(this.rpc(), p.id);
    } catch (err) {
      this.testResult = { ok: false, error: (err as Error).message };
    } finally {
      this.testingConnection = false;
    }
  }

  private async toggleProviderEnabled(p: HostModelProvider, enabled: boolean): Promise<void> {
    try {
      await updateModelProvider(this.rpc(), p.id, { enabled });
      await this.reloadAll();
    } catch (err) {
      this.store.showToast((err as Error).message, '', undefined, 'alert');
    }
  }

  private async toggleFollowPreset(p: HostModelProvider, follow: boolean): Promise<void> {
    try {
      await updateModelProvider(this.rpc(), p.id, { followPresetUpdates: follow });
      await this.reloadAll();
    } catch (err) {
      this.store.showToast((err as Error).message, '', undefined, 'alert');
    }
  }

  private async saveApiKey(p: HostModelProvider): Promise<void> {
    const key = this.apiKeyDraft.trim();
    if (key.length === 0 || this.savingDetail) return;
    this.savingDetail = true;
    try {
      await setModelProviderKey(this.rpc(), p.id, key);
      this.apiKeyDraft = '';
      this.store.showToast(providersThemesStrings(this.lang).providersKeySet, '', undefined, 'check');
      await this.reloadAll();
    } catch (err) {
      this.store.showToast((err as Error).message, '', undefined, 'alert');
    } finally {
      this.savingDetail = false;
    }
  }

  private async clearKey(p: HostModelProvider): Promise<void> {
    if (this.savingDetail) return;
    this.savingDetail = true;
    try {
      await clearModelProviderKey(this.rpc(), p.id);
      await this.reloadAll();
    } catch (err) {
      this.store.showToast((err as Error).message, '', undefined, 'alert');
    } finally {
      this.savingDetail = false;
    }
  }

  private async saveEndpoints(p: HostModelProvider): Promise<void> {
    if (this.savingDetail) return;
    this.savingDetail = true;
    try {
      await updateModelProvider(this.rpc(), p.id, {
        endpoints: {
          anthropic: this.endpointAnthropic.trim().length > 0 ? this.endpointAnthropic.trim() : undefined,
          openaiChat: this.endpointChat.trim().length > 0 ? this.endpointChat.trim() : undefined,
          openaiResponses: this.endpointResponses.trim().length > 0 ? this.endpointResponses.trim() : undefined,
          // The page has no field for it, and what is left out is removed.
          gemini: p.endpoints.gemini,
        },
      });
      this.store.showToast(providersThemesStrings(this.lang).save, '', undefined, 'check');
      await this.reloadAll();
    } catch (err) {
      this.store.showToast((err as Error).message, '', undefined, 'alert');
    } finally {
      this.savingDetail = false;
    }
  }

  private async refreshBalance(p: HostModelProvider): Promise<void> {
    if (this.refreshingBalance) return;
    this.refreshingBalance = true;
    try {
      await refreshModelProviderBalance(this.rpc(), p.id);
      await this.reloadAll();
    } catch (err) {
      this.store.showToast((err as Error).message, '', undefined, 'alert');
    } finally {
      this.refreshingBalance = false;
    }
  }

  private async toggleModel(p: HostModelProvider, modelId: string, enabled: boolean): Promise<void> {
    const nextModels = changedProviderModels(this.nowOf(p).models, modelId, { enabled });
    try {
      await updateModelProvider(this.rpc(), p.id, { models: nextModels });
      await this.reloadAll();
    } catch (err) {
      this.store.showToast((err as Error).message, '', undefined, 'alert');
    }
  }

  private async updateModelContext(p: HostModelProvider, modelId: string, contextWindow: number): Promise<void> {
    const nextModels = changedProviderModels(this.nowOf(p).models, modelId, { contextWindow });
    try {
      await updateModelProvider(this.rpc(), p.id, { models: nextModels });
      this.contextSheetOpen = false;
      await this.reloadAll();
    } catch (err) {
      this.store.showToast((err as Error).message, '', undefined, 'alert');
    }
  }

  private async addCustomModel(p: HostModelProvider): Promise<void> {
    const id = this.newModelId.trim();
    if (id.length === 0) return;
    const nextModels = this.nowOf(p).models.slice();
    nextModels.push({
      id,
      name: this.newModelName.trim().length > 0 ? this.newModelName.trim() : undefined,
      enabled: true,
      contextWindow: this.newModelContext,
      custom: true,
    });
    try {
      await updateModelProvider(this.rpc(), p.id, { models: nextModels });
      this.newModelId = '';
      this.newModelName = '';
      this.addModelSheetOpen = false;
      await this.reloadAll();
    } catch (err) {
      this.store.showToast((err as Error).message, '', undefined, 'alert');
    }
  }

  private async runSyncModels(p: HostModelProvider): Promise<void> {
    if (this.syncingModels) return;
    this.syncingModels = true;
    try {
      this.syncDiff = await syncModelProviderModels(this.rpc(), p.id);
      if (this.syncDiff.added.length === 0 && this.syncDiff.removed.length === 0 && this.syncDiff.updated.length === 0) {
        this.store.showToast(providersThemesStrings(this.lang).providersSyncNone, '', undefined, 'check');
      } else {
        this.syncSheetOpen = true;
      }
    } catch (err) {
      this.store.showToast((err as Error).message, '', undefined, 'alert');
    } finally {
      this.syncingModels = false;
    }
  }

  private async applySyncDiff(p: HostModelProvider): Promise<void> {
    if (this.syncDiff === null) return;
    try {
      await applyModelProviderSync(this.rpc(), p.id, this.syncDiff.added, this.syncDiff.removed);
      this.syncSheetOpen = false;
      this.syncDiff = null;
      await this.reloadAll();
    } catch (err) {
      this.store.showToast((err as Error).message, '', undefined, 'alert');
    }
  }

  private async confirmRemoveProvider(p: HostModelProvider): Promise<void> {
    this.removeConfirmOpen = false;
    try {
      await removeModelProvider(this.rpc(), p.id);
      this.selectedId = '';
      this.viewMode = 'list';
      await this.reloadAll();
    } catch (err) {
      this.store.showToast((err as Error).message, '', undefined, 'alert');
    }
  }

  private async finishWizard(): Promise<void> {
    if (this.wizardSubmitting || this.wizardName.trim().length === 0) return;
    this.wizardSubmitting = true;
    try {
      const agents = this.wizardAgentChoices()
        .filter((a: RichAgentStatus): boolean => this.wizardAgents.includes(a.id));
      const created = await createModelProvider(this.rpc(), {
        name: this.wizardName.trim(),
        preset: this.wizardPreset ?? undefined,
        apiKey: this.wizardApiKey.trim().length > 0 ? this.wizardApiKey.trim() : undefined,
        endpoints: this.wizardEndpoints(),
        models: this.wizardModels,
        followPresetUpdates: this.wizardPreset !== null,
      });
      if (created !== undefined && agents.length > 0) await this.useProvider(created, agents, true);
      await this.reloadAll();
      if (created !== undefined) {
        this.openDetail(created);
      } else {
        this.viewMode = 'list';
      }
    } catch (err) {
      this.store.showToast((err as Error).message, '', undefined, 'alert');
    } finally {
      this.wizardSubmitting = false;
    }
  }

  private presetsInCategory(cat: ProviderCategory): ProviderPreset[] {
    const out: ProviderPreset[] = [];
    for (let i = 0; i < this.presets.length; i++) {
      if (this.presets[i].category === cat) out.push(this.presets[i]);
    }
    return out;
  }

  @Builder
  private SyncDiffSheet() {
    Column({ space: 14 }) {
      Text(providersThemesStrings(this.lang).providersSyncDiffTitle)
        .fontSize(scaledFont(17, this.textScaleIndex))
        .fontWeight(600)
        .fontColor(this.palette.ink)
        .width('100%')

      if (this.syncDiff !== null) {
        Scroll() {
          Column({ space: 10 }) {
            ForEach(this.syncDiff.added, (m: ProviderModel) => {
              Row({ space: 8 }) {
                Text('+')
                  .fontSize(scaledFont(13, this.textScaleIndex))
                  .fontWeight(FontWeight.Bold)
                  .fontColor(this.palette.added)
                Text(m.name ?? m.id)
                  .fontSize(scaledFont(14, this.textScaleIndex))
                  .fontColor(this.palette.ink)
                  .layoutWeight(1)
              }
              .width('100%')
              .padding({ left: 10, right: 10, top: 8, bottom: 8 })
              .borderRadius(8)
              .backgroundColor(this.palette.diffAdd)
            }, (m: ProviderModel) => `add-${m.id}`)

            ForEach(this.syncDiff.removed, (id: string) => {
              Row({ space: 8 }) {
                Text('−')
                  .fontSize(scaledFont(13, this.textScaleIndex))
                  .fontWeight(FontWeight.Bold)
                  .fontColor(this.palette.removed)
                Text(id)
                  .fontSize(scaledFont(14, this.textScaleIndex))
                  .fontColor(this.palette.ink)
                  .layoutWeight(1)
              }
              .width('100%')
              .padding({ left: 10, right: 10, top: 8, bottom: 8 })
              .borderRadius(8)
              .backgroundColor(this.palette.diffDel)
            }, (id: string) => `rem-${id}`)
          }
          .width('100%')
        }
        .constraintSize({ maxHeight: 240 })

        Row({ space: 10 }) {
          Button(providersThemesStrings(this.lang).cancel)
            .layoutWeight(1)
            .height(42)
            .borderRadius(12)
            .fontColor(this.palette.ink)
            .backgroundColor(this.palette.subtle)
            .onClick(() => { this.syncSheetOpen = false; })
          Button(providersThemesStrings(this.lang).providersSyncApply)
            .layoutWeight(1)
            .height(42)
            .borderRadius(12)
            .fontColor('#FFFFFF')
            .backgroundColor(this.palette.control)
            .onClick(() => {
              const p = this.selectedProvider();
              if (p !== undefined) void this.applySyncDiff(p);
            })
        }
        .width('100%')
      }
    }
    .width('100%')
    .padding({ left: 20, right: 20, top: 20, bottom: Math.max(24, this.bottomInset + 16) })
    .backgroundColor(this.palette.card)
  }

  @Builder
  private AddModelSheet() {
    Column({ space: 14 }) {
      Text(providersThemesStrings(this.lang).providersAddModel)
        .fontSize(scaledFont(17, this.textScaleIndex))
        .fontWeight(600)
        .fontColor(this.palette.ink)
        .width('100%')

      TextInput({
        text: this.newModelId,
        placeholder: providersThemesStrings(this.lang).providersModelIdPlaceholder,
      })
        .height(42)
        .fontSize(scaledFont(14, this.textScaleIndex))
        .fontFamily(MONO_FONT_FAMILY)
        .fontColor(this.palette.ink)
        .placeholderColor(this.palette.faint)
        .backgroundColor(this.palette.subtle)
        .borderRadius(10)
        .onChange((v: string) => { this.newModelId = v; })

      TextInput({
        text: this.newModelName,
        placeholder: providersThemesStrings(this.lang).providersModelNamePlaceholder,
      })
        .height(42)
        .fontSize(scaledFont(14, this.textScaleIndex))
        .fontColor(this.palette.ink)
        .placeholderColor(this.palette.faint)
        .backgroundColor(this.palette.subtle)
        .borderRadius(10)
        .onChange((v: string) => { this.newModelName = v; })

      Text(providersThemesStrings(this.lang).providersContextTitle)
        .fontSize(scaledFont(13, this.textScaleIndex))
        .fontColor(this.palette.ink2)
        .width('100%')

      Flex({ wrap: FlexWrap.Wrap }) {
        ForEach(PROVIDER_CONTEXT_PRESETS, (ctxVal: number) => {
          Button(formatProviderContextTokens(ctxVal))
            .fontSize(scaledFont(13, this.textScaleIndex))
            .fontColor(this.newModelContext === ctxVal ? '#FFFFFF' : this.palette.ink)
            .backgroundColor(this.newModelContext === ctxVal ? this.palette.control : this.palette.subtle)
            .borderRadius(999)
            .height(32)
            .padding({ left: 12, right: 12 })
            .margin({ right: 8, bottom: 8 })
            .onClick(() => { this.newModelContext = ctxVal; })
        }, (ctxVal: number) => `${ctxVal}`)
      }
      .width('100%')

      Button(providersThemesStrings(this.lang).add)
        .width('100%')
        .height(44)
        .borderRadius(12)
        .fontColor('#FFFFFF')
        .backgroundColor(this.palette.control)
        .enabled(this.newModelId.trim().length > 0)
        .onClick(() => {
          const p = this.selectedProvider();
          if (p !== undefined) void this.addCustomModel(p);
        })
    }
    .width('100%')
    .padding({ left: 20, right: 20, top: 20, bottom: Math.max(24, this.bottomInset + 16) })
    .backgroundColor(this.palette.card)
  }

  @Builder
  private ContextPickerSheet() {
    Column({ space: 14 }) {
      Text(providersThemesStrings(this.lang).providersContextTitle)
        .fontSize(scaledFont(17, this.textScaleIndex))
        .fontWeight(600)
        .fontColor(this.palette.ink)
        .width('100%')

      Flex({ wrap: FlexWrap.Wrap }) {
        ForEach(PROVIDER_CONTEXT_PRESETS, (ctxVal: number) => {
          Button(formatProviderContextTokens(ctxVal))
            .fontSize(scaledFont(14, this.textScaleIndex))
            .fontColor(this.palette.control)
            .backgroundColor(this.palette.primaryBg)
            .borderRadius(999)
            .height(36)
            .padding({ left: 14, right: 14 })
            .margin({ right: 8, bottom: 8 })
            .onClick(() => {
              const p = this.selectedProvider();
              if (p !== undefined && this.contextPickerModelId.length > 0) {
                void this.updateModelContext(p, this.contextPickerModelId, ctxVal);
              }
            })
        }, (ctxVal: number) => `pick-${ctxVal}`)
      }
      .width('100%')
    }
    .width('100%')
    .padding({ left: 20, right: 20, top: 20, bottom: Math.max(24, this.bottomInset + 16) })
    .backgroundColor(this.palette.card)
  }

  @Builder
  private ListBody() {
    Scroll() {
      Column({ space: 14 }) {
        if (!this.isOnline()) {
          Text(providersThemesStrings(this.lang).offlineHint)
            .fontSize(scaledFont(14, this.textScaleIndex))
            .fontColor(this.palette.ink2)
            .width('100%')
            .padding(16)
            .borderRadius(14)
            .backgroundColor(this.palette.card)
        } else {
          if (this.loadError.length > 0) {
            Row({ space: 8 }) {
              KettuIcon({ icon: 'alert', iconSize: 16, tint: this.palette.danger })
              Text(this.loadError)
                .fontSize(scaledFont(13, this.textScaleIndex))
                .fontColor(this.palette.danger)
                .layoutWeight(1)
            }
            .width('100%')
            .padding(12)
            .borderRadius(12)
            .backgroundColor(this.palette.dangerTint)
          }

          if (this.discovered.length > 0) {
            Column({ space: 8 }) {
              Text(providersThemesStrings(this.lang).providersDiscoveredTitle)
                .fontSize(scaledFont(12.5, this.textScaleIndex))
                .fontWeight(FontWeight.Medium)
                .fontColor(this.palette.ink3)
                .padding({ left: 4 })

              Column() {
                ForEach(this.discovered, (d: DiscoveredConfigProvider, idx: number) => {
                  if (idx > 0) {
                    Divider().color(this.palette.lineSubtle).margin({ left: 16 })
                  }
                  Row({ space: 10 }) {
                    Column({ space: 2 }) {
                      Text(d.name)
                        .fontSize(scaledFont(15, this.textScaleIndex))
                        .fontWeight(FontWeight.Medium)
                        .fontColor(this.palette.ink)
                      Text(d.source)
                        .fontSize(scaledFont(12, this.textScaleIndex))
                        .fontFamily(MONO_FONT_FAMILY)
                        .fontColor(this.palette.ink3)
                        .maxLines(1)
                        .textOverflow({ overflow: TextOverflow.Ellipsis })
                    }
                    .alignItems(HorizontalAlign.Start)
                    .layoutWeight(1)

                    Button() {
                      if (this.importingId === d.id) {
                        TurnDots({ phase: 'fetch', color: '#FFFFFF', dotGridSize: 13 })
                      } else {
                        Text(providersThemesStrings(this.lang).providersImport)
                          .fontSize(scaledFont(13, this.textScaleIndex))
                          .fontWeight(FontWeight.Medium)
                          .fontColor('#FFFFFF')
                      }
                    }
                    .height(32)
                    .padding({ left: 14, right: 14 })
                    .borderRadius(999)
                    .backgroundColor(this.palette.control)
                    .onClick(() => { void this.importDiscovered(d); })
                  }
                  .width('100%')
                  .padding({ left: 14, right: 14, top: 12, bottom: 12 })
                }, (d: DiscoveredConfigProvider) => d.id)
              }
              .width('100%')
              .borderRadius(16)
              .backgroundColor(this.palette.card)
              .border({ width: 0.5, color: this.palette.line })

              Text(providersThemesStrings(this.lang).providersDiscoveredFooter)
                .fontSize(scaledFont(12, this.textScaleIndex))
                .fontColor(this.palette.ink3)
                .padding({ left: 4 })
            }
            .width('100%')
            .alignItems(HorizontalAlign.Start)
          }

          if (this.loading && this.providers.length === 0) {
            Row({ space: 10 }) {
              TurnDots({ phase: 'fetch', color: this.palette.fox, dotGridSize: 14 })
              Text(providersThemesStrings(this.lang).loading)
                .fontSize(scaledFont(14, this.textScaleIndex))
                .fontColor(this.palette.ink2)
            }
            .width('100%')
            .justifyContent(FlexAlign.Center)
            .padding(28)
          } else if (this.providers.length === 0) {
            Column({ space: 10 }) {
              KettuIcon({ icon: 'plug', iconSize: 28, tint: this.palette.ink3 })
              Text(providersThemesStrings(this.lang).providersEmptyTitle)
                .fontSize(scaledFont(15.5, this.textScaleIndex))
                .fontWeight(600)
                .fontColor(this.palette.ink)
              Text(providersThemesStrings(this.lang).providersEmptyBody)
                .fontSize(scaledFont(13.5, this.textScaleIndex))
                .fontColor(this.palette.ink2)
                .textAlign(TextAlign.Center)
              Button(providersThemesStrings(this.lang).providersAdd)
                .fontSize(scaledFont(14, this.textScaleIndex))
                .fontColor('#FFFFFF')
                .backgroundColor(this.palette.control)
                .borderRadius(10)
                .height(40)
                .padding({ left: 18, right: 18 })
                .onClick(() => this.startWizard())
            }
            .width('100%')
            .padding(24)
            .borderRadius(16)
            .backgroundColor(this.palette.card)
            .border({ width: 0.5, color: this.palette.line })
          } else {
            Column() {
              ForEach(this.providers, (p: HostModelProvider, idx: number) => {
                if (idx > 0) {
                  Divider().color(this.palette.lineSubtle).margin({ left: 16 })
                }
                Row({ space: 12 }) {
                  Column({ space: 4 }) {
                    Row({ space: 6 }) {
                      Text(p.name)
                        .fontSize(scaledFont(15.5, this.textScaleIndex))
                        .fontWeight(FontWeight.Medium)
                        .fontColor(this.palette.ink)
                      if (!p.enabled) {
                        Text(providersThemesStrings(this.lang).disabled)
                          .fontSize(scaledFont(11, this.textScaleIndex))
                          .fontColor(this.palette.ink3)
                          .padding({ left: 7, right: 7, top: 2, bottom: 2 })
                          .borderRadius(999)
                          .backgroundColor(this.palette.subtle)
                      }
                    }

                    Column({ space: 2 }) {
                      Text(p.hasKey
                        ? (p.keyHint !== undefined ? `${providersThemesStrings(this.lang).providersKeySet} (${p.keyHint})` : providersThemesStrings(this.lang).providersKeySet)
                        : providersThemesStrings(this.lang).providersKeyMissing)
                        .fontSize(scaledFont(12, this.textScaleIndex))
                        .fontColor(p.hasKey ? this.palette.success : this.palette.warning)
                        .maxLines(1)
                        .textOverflow({ overflow: TextOverflow.Ellipsis })
                        .width('100%')
                      Text(providersThemesStrings(this.lang).providersEnabledModels
                        .replace('{n}', `${providerEnabledModelCount(p)}`))
                        .fontSize(scaledFont(12, this.textScaleIndex))
                        .fontColor(this.palette.ink3)
                        .maxLines(1)
                        .textOverflow({ overflow: TextOverflow.Ellipsis })
                        .width('100%')
                    }
                    .width('100%')
                    .alignItems(HorizontalAlign.Start)
                  }
                  .alignItems(HorizontalAlign.Start)
                  .layoutWeight(1)

                  if (formatProviderBalance(p.balance).length > 0) {
                    Text(formatProviderBalance(p.balance))
                      .fontSize(scaledFont(12.5, this.textScaleIndex))
                      .fontWeight(FontWeight.Medium)
                      .fontColor(this.palette.ink2)
                      .padding({ left: 8, right: 8, top: 4, bottom: 4 })
                      .borderRadius(8)
                      .backgroundColor(this.palette.subtle)
                  }

                  KettuIcon({ icon: 'chevron-right', iconSize: 15, tint: this.palette.ink3 })
                }
                .width('100%')
                .padding({ left: 16, right: 14, top: 14, bottom: 14 })
                .onClick(() => this.openDetail(p))
              }, (p: HostModelProvider) => p.id)
            }
            .width('100%')
            .borderRadius(16)
            .backgroundColor(this.palette.card)
            .border({ width: 0.5, color: this.palette.line })
          }
        }
      }
      .padding({ left: 16, right: 16, top: 6, bottom: Math.max(28, this.bottomInset + 20) })
    }
    .layoutWeight(1)
    .align(Alignment.TopStart)
    .scrollBar(BarState.Off)
  }

  @Builder
  private DetailBody(p: HostModelProvider) {
    Scroll() {
      Column({ space: 14 }) {
        // Test connection banner if run
        if (this.testResult !== null) {
          Row({ space: 8 }) {
            KettuIcon({
              icon: this.testResult.ok ? 'check-circle' : 'alert',
              iconSize: 16,
              tint: this.testResult.ok ? this.palette.success : this.palette.danger,
            })
            Text(this.testResult.ok
              ? providersThemesStrings(this.lang).providersTestOk.replace('{ms}', `${this.testResult.latencyMs ?? 0}`)
              : (this.testResult.error ?? providersThemesStrings(this.lang).providersTestFailed))
              .fontSize(scaledFont(13.5, this.textScaleIndex))
              .fontColor(this.testResult.ok ? this.palette.success : this.palette.danger)
              .layoutWeight(1)
          }
          .width('100%')
          .padding(12)
          .borderRadius(12)
          .backgroundColor(this.testResult.ok ? this.palette.successTint : this.palette.dangerTint)
        }

        // Enable + Follow preset updates
        Column() {
          Row() {
            Text(providersThemesStrings(this.lang).enabled)
              .fontSize(scaledFont(15, this.textScaleIndex))
              .fontColor(this.palette.ink)
              .layoutWeight(1)
            SettingSwitch({
              on: this.nowOf(p).enabled,
              onColor: this.palette.switchOn, track: this.palette.track,
              onSet: (isOn: boolean) => this.toggleProviderEnabled(p, isOn),
            })
          }
          .width('100%')
          .padding({ left: 16, right: 16, top: 12, bottom: 12 })

          if (p.presetId !== undefined) {
            Divider().color(this.palette.lineSubtle).margin({ left: 16 })
            Row({ space: 12 }) {
              Column({ space: 2 }) {
                Text(providersThemesStrings(this.lang).providersFollowPreset)
                  .fontSize(scaledFont(15, this.textScaleIndex))
                  .fontColor(this.palette.ink)
                Text(providersThemesStrings(this.lang).providersFollowPresetSub)
                  .fontSize(scaledFont(12, this.textScaleIndex))
                  .fontColor(this.palette.ink3)
              }
              .alignItems(HorizontalAlign.Start)
              .layoutWeight(1)
              SettingSwitch({
                on: this.nowOf(p).followPresetUpdates === true,
                onColor: this.palette.switchOn, track: this.palette.track,
                onSet: (isOn: boolean) => this.toggleFollowPreset(p, isOn),
              })
            }
            .width('100%')
            .padding({ left: 16, right: 16, top: 12, bottom: 12 })
          }
        }
        .width('100%')
        .borderRadius(16)
        .backgroundColor(this.palette.card)
        .border({ width: 0.5, color: this.palette.line })

        // API Key section
        Column({ space: 10 }) {
          Row() {
            Text(providersThemesStrings(this.lang).providersApiKeySection)
              .fontSize(scaledFont(13.5, this.textScaleIndex))
              .fontWeight(600)
              .fontColor(this.palette.ink)
              .layoutWeight(1)
            Text(p.hasKey ? (p.keyHint ?? providersThemesStrings(this.lang).providersKeySet) : providersThemesStrings(this.lang).providersKeyMissing)
              .fontSize(scaledFont(12.5, this.textScaleIndex))
              .fontFamily(p.keyHint !== undefined ? MONO_FONT_FAMILY : '')
              .fontColor(p.hasKey ? this.palette.success : this.palette.warning)
          }
          .width('100%')

          TextInput({
            text: this.apiKeyDraft,
            placeholder: providersThemesStrings(this.lang).providersApiKeyPlaceholder,
          })
            .type(InputType.Password)
            .height(42)
            .fontSize(scaledFont(14, this.textScaleIndex))
            .fontColor(this.palette.ink)
            .placeholderColor(this.palette.faint)
            .backgroundColor(this.palette.subtle)
            .borderRadius(10)
            .onChange((v: string) => { this.apiKeyDraft = v; })

          Row({ space: 10 }) {
            Button(p.hasKey
              ? providersThemesStrings(this.lang).providersReplaceKey
              : providersThemesStrings(this.lang).providersSetKey)
              .layoutWeight(1)
              .height(38)
              .borderRadius(10)
              .fontSize(scaledFont(14, this.textScaleIndex))
              .fontColor('#FFFFFF')
              .backgroundColor(this.palette.control)
              .enabled(this.apiKeyDraft.trim().length > 0 && !this.savingDetail)
              .onClick(() => { void this.saveApiKey(p); })

            if (p.hasKey) {
              Button(providersThemesStrings(this.lang).providersClearKey)
                .height(38)
                .padding({ left: 14, right: 14 })
                .borderRadius(10)
                .fontSize(scaledFont(13.5, this.textScaleIndex))
                .fontColor(this.palette.danger)
                .backgroundColor(this.palette.dangerTint)
                .onClick(() => { void this.clearKey(p); })
            }
          }
          .width('100%')
        }
        .width('100%')
        .padding(16)
        .borderRadius(16)
        .backgroundColor(this.palette.card)
        .border({ width: 0.5, color: this.palette.line })

        // Endpoints section
        Column({ space: 10 }) {
          Text(providersThemesStrings(this.lang).providersEndpointsSection)
            .fontSize(scaledFont(13.5, this.textScaleIndex))
            .fontWeight(600)
            .fontColor(this.palette.ink)
            .width('100%')

          Text(providersThemesStrings(this.lang).providersAnthropicEndpoint)
            .fontSize(scaledFont(12, this.textScaleIndex))
            .fontColor(this.palette.ink3)
            .width('100%')
          TextInput({ text: this.endpointAnthropic, placeholder: 'https://api.anthropic.com' })
            .height(40)
            .fontSize(scaledFont(13, this.textScaleIndex))
            .fontFamily(MONO_FONT_FAMILY)
            .fontColor(this.palette.ink)
            .placeholderColor(this.palette.faint)
            .backgroundColor(this.palette.subtle)
            .borderRadius(10)
            .onChange((v: string) => { this.endpointAnthropic = v; })

          Text(providersThemesStrings(this.lang).providersChatEndpoint)
            .fontSize(scaledFont(12, this.textScaleIndex))
            .fontColor(this.palette.ink3)
            .width('100%')
          TextInput({ text: this.endpointChat, placeholder: 'https://api.openai.com/v1/chat/completions' })
            .height(40)
            .fontSize(scaledFont(13, this.textScaleIndex))
            .fontFamily(MONO_FONT_FAMILY)
            .fontColor(this.palette.ink)
            .placeholderColor(this.palette.faint)
            .backgroundColor(this.palette.subtle)
            .borderRadius(10)
            .onChange((v: string) => { this.endpointChat = v; })

          Text(providersThemesStrings(this.lang).providersResponsesEndpoint)
            .fontSize(scaledFont(12, this.textScaleIndex))
            .fontColor(this.palette.ink3)
            .width('100%')
          TextInput({ text: this.endpointResponses, placeholder: 'https://api.openai.com/v1/responses' })
            .height(40)
            .fontSize(scaledFont(13, this.textScaleIndex))
            .fontFamily(MONO_FONT_FAMILY)
            .fontColor(this.palette.ink)
            .placeholderColor(this.palette.faint)
            .backgroundColor(this.palette.subtle)
            .borderRadius(10)
            .onChange((v: string) => { this.endpointResponses = v; })

          Button(providersThemesStrings(this.lang).save)
            .width('100%')
            .height(38)
            .borderRadius(10)
            .fontSize(scaledFont(14, this.textScaleIndex))
            .fontColor('#FFFFFF')
            .backgroundColor(this.palette.control)
            .enabled(!this.savingDetail)
            .onClick(() => { void this.saveEndpoints(p); })
        }
        .width('100%')
        .padding(16)
        .borderRadius(16)
        .backgroundColor(this.palette.card)
        .border({ width: 0.5, color: this.palette.line })

        // Balance card
        if (p.balance !== undefined) {
          Row({ space: 10 }) {
            Column({ space: 2 }) {
              Text(providersThemesStrings(this.lang).providersBalanceSection)
                .fontSize(scaledFont(13, this.textScaleIndex))
                .fontColor(this.palette.ink3)
              Text(formatProviderBalance(p.balance) || p.balance.error || '–')
                .fontSize(scaledFont(17, this.textScaleIndex))
                .fontWeight(600)
                .fontColor(this.palette.ink)
            }
            .alignItems(HorizontalAlign.Start)
            .layoutWeight(1)

            Button() {
              if (this.refreshingBalance) {
                TurnDots({ phase: 'fetch', color: this.palette.control, dotGridSize: 13 })
              } else {
                Text(providersThemesStrings(this.lang).providersBalanceRefresh)
                  .fontSize(scaledFont(13, this.textScaleIndex))
                  .fontColor(this.palette.control)
              }
            }
            .height(34)
            .padding({ left: 12, right: 12 })
            .borderRadius(999)
            .backgroundColor(this.palette.primaryBg)
            .onClick(() => { void this.refreshBalance(p); })
          }
          .width('100%')
          .padding(16)
          .borderRadius(16)
          .backgroundColor(this.palette.card)
          .border({ width: 0.5, color: this.palette.line })
        }

        if (this.agents().length > 0) {
          ProviderAgentsSection({
            provider: p,
            agents: this.agents(),
            configs: this.agentConfigs,
            configsRead: this.agentConfigsRead,
            changing: this.changingAgents,
            palette: this.palette,
            lang: this.lang,
            isDark: this.isDark,
            textScaleIndex: this.textScaleIndex,
            onUse: (agents: RichAgentStatus[], on: boolean) => this.useProvider(p, agents, on),
            onRead: (): void => { void this.readAgentConfigsAgain(); },
          })
        }

        // Models section
        Column({ space: 8 }) {
          Row({ space: 8 }) {
            Text(providersThemesStrings(this.lang).providersModelsSection)
              .fontSize(scaledFont(13.5, this.textScaleIndex))
              .fontWeight(600)
              .fontColor(this.palette.ink)
              .layoutWeight(1)

            Button() {
              if (this.syncingModels) {
                TurnDots({ phase: 'fetch', color: this.palette.control, dotGridSize: 13 })
              } else {
                Text(providersThemesStrings(this.lang).providersSyncModels)
                  .fontSize(scaledFont(12.5, this.textScaleIndex))
                  .fontColor(this.palette.control)
              }
            }
            .height(30)
            .padding({ left: 10, right: 10 })
            .borderRadius(999)
            .backgroundColor(this.palette.primaryBg)
            .onClick(() => { void this.runSyncModels(p); })

            Button(providersThemesStrings(this.lang).providersAddModel)
              .fontSize(scaledFont(12.5, this.textScaleIndex))
              .fontColor(this.palette.control)
              .backgroundColor(this.palette.primaryBg)
              .borderRadius(999)
              .height(30)
              .padding({ left: 10, right: 10 })
              .onClick(() => { this.addModelSheetOpen = true; })
          }
          .width('100%')
          .padding({ left: 16, right: 16, top: 14, bottom: 4 })

          ForEach(this.nowOf(p).models, (m: ProviderModel, idx: number) => {
            if (idx > 0) {
              Divider().color(this.palette.lineSubtle).margin({ left: 16 })
            }
            Row({ space: 10 }) {
              Column({ space: 3 }) {
                Text(m.name ?? m.id)
                  .fontSize(scaledFont(14.5, this.textScaleIndex))
                  .fontWeight(FontWeight.Medium)
                  .fontColor(this.palette.ink)
                  .maxLines(1)
                  .textOverflow({ overflow: TextOverflow.Ellipsis })
                Row({ space: 6 }) {
                  Text(m.id)
                    .fontSize(scaledFont(11.5, this.textScaleIndex))
                    .fontFamily(MONO_FONT_FAMILY)
                    .fontColor(this.palette.ink3)
                    .maxLines(1)
                    .textOverflow({ overflow: TextOverflow.Ellipsis })
                    .flexShrink(1)
                  if (formatProviderCompactPrice(m.pricing).length > 0) {
                    Text(formatProviderCompactPrice(m.pricing))
                      .fontSize(scaledFont(11.5, this.textScaleIndex))
                      .fontColor(this.palette.ink3)
                  }
                }
                .width('100%')
              }
              .alignItems(HorizontalAlign.Start)
              .layoutWeight(1)

              Button(formatProviderContextTokens(m.contextWindow) || 'Ctx')
                .fontSize(scaledFont(11.5, this.textScaleIndex))
                .fontColor(this.palette.ink2)
                .backgroundColor(this.palette.subtle)
                .borderRadius(8)
                .height(26)
                .padding({ left: 8, right: 8 })
                .onClick(() => {
                  this.contextPickerModelId = m.id;
                  this.contextSheetOpen = true;
                })

              SettingSwitch({
                on: m.enabled,
                onColor: this.palette.switchOn, track: this.palette.track,
                onSet: (isOn: boolean) => this.toggleModel(p, m.id, isOn),
              })
            }
            .width('100%')
            .padding({ left: 16, right: 14, top: 10, bottom: 10 })
          }, (m: ProviderModel) => `${m.id}:${m.enabled}:${m.contextWindow ?? ''}`)
        }
        .width('100%')
        .padding({ bottom: 6 })
        .borderRadius(16)
        .backgroundColor(this.palette.card)
        .border({ width: 0.5, color: this.palette.line })

        // Remove provider button
        Button(providersThemesStrings(this.lang).remove)
          .width('100%')
          .height(44)
          .borderRadius(14)
          .fontSize(scaledFont(15, this.textScaleIndex))
          .fontColor(this.palette.danger)
          .backgroundColor(this.palette.dangerTint)
          .onClick(() => { this.removeConfirmOpen = true; })
      }
      .padding({ left: 16, right: 16, top: 6, bottom: Math.max(28, this.bottomInset + 20) })
    }
    .layoutWeight(1)
    .align(Alignment.TopStart)
    .scrollBar(BarState.Off)
  }

  @Builder
  private WizardBody() {
    Scroll() {
      Column({ space: 14 }) {
        // Step indicator
        Row({ space: 6 }) {
          Text(`1 · ${providersThemesStrings(this.lang).providersWizardStep1}`)
            .fontSize(scaledFont(12, this.textScaleIndex))
            .fontWeight(this.wizardStep === 1 ? 600 : FontWeight.Normal)
            .fontColor(this.wizardStep === 1 ? this.palette.control : this.palette.ink3)
          Text('›').fontColor(this.palette.ink3)
          Text(`2 · ${providersThemesStrings(this.lang).providersWizardStep2}`)
            .fontSize(scaledFont(12, this.textScaleIndex))
            .fontWeight(this.wizardStep === 2 ? 600 : FontWeight.Normal)
            .fontColor(this.wizardStep === 2 ? this.palette.control : this.palette.ink3)
          Text('›').fontColor(this.palette.ink3)
          Text(`3 · ${providersThemesStrings(this.lang).providersWizardStep3}`)
            .fontSize(scaledFont(12, this.textScaleIndex))
            .fontWeight(this.wizardStep === 3 ? 600 : FontWeight.Normal)
            .fontColor(this.wizardStep === 3 ? this.palette.control : this.palette.ink3)
        }
        .width('100%')

        if (this.wizardStep === 1) {
          ForEach(WIZARD_CATEGORIES, (cat: ProviderCategory) => {
            if (this.presetsInCategory(cat).length > 0) {
              Column({ space: 6 }) {
                Text(cat === 'builtin'
                  ? providersThemesStrings(this.lang).providersCategoryBuiltin
                  : cat === 'aggregator'
                    ? providersThemesStrings(this.lang).providersCategoryAggregator
                    : providersThemesStrings(this.lang).providersCategoryLocal)
                  .fontSize(scaledFont(12.5, this.textScaleIndex))
                  .fontWeight(FontWeight.Medium)
                  .fontColor(this.palette.ink3)
                  .padding({ left: 4 })

                Column() {
                  ForEach(this.presetsInCategory(cat), (pr: ProviderPreset, idx: number) => {
                    if (idx > 0) {
                      Divider().color(this.palette.lineSubtle).margin({ left: 16 })
                    }
                    Row() {
                      Column({ space: 2 }) {
                        Text(pr.name)
                          .fontSize(scaledFont(15, this.textScaleIndex))
                          .fontWeight(FontWeight.Medium)
                          .fontColor(this.palette.ink)
                        if (pr.description !== undefined) {
                          Text(pr.description)
                            .fontSize(scaledFont(12.5, this.textScaleIndex))
                            .fontColor(this.palette.ink3)
                            .maxLines(1)
                            .textOverflow({ overflow: TextOverflow.Ellipsis })
                        }
                      }
                      .alignItems(HorizontalAlign.Start)
                      .layoutWeight(1)
                      KettuIcon({ icon: 'chevron-right', iconSize: 15, tint: this.palette.ink3 })
                    }
                    .width('100%')
                    .padding({ left: 16, right: 14, top: 13, bottom: 13 })
                    .onClick(() => this.chooseWizardPreset(pr))
                  }, (pr: ProviderPreset) => pr.id)
                }
                .width('100%')
                .borderRadius(16)
                .backgroundColor(this.palette.card)
                .border({ width: 0.5, color: this.palette.line })
              }
              .width('100%')
              .alignItems(HorizontalAlign.Start)
            }
          }, (cat: ProviderCategory) => cat)

          // Custom provider entry
          Row() {
            Text(providersThemesStrings(this.lang).providersCategoryCustom)
              .fontSize(scaledFont(15, this.textScaleIndex))
              .fontWeight(FontWeight.Medium)
              .fontColor(this.palette.control)
              .layoutWeight(1)
            KettuIcon({ icon: 'chevron-right', iconSize: 15, tint: this.palette.control })
          }
          .width('100%')
          .padding({ left: 16, right: 14, top: 14, bottom: 14 })
          .borderRadius(16)
          .backgroundColor(this.palette.card)
          .border({ width: 0.5, color: this.palette.line })
          .onClick(() => this.chooseWizardPreset(null))
        } else if (this.wizardStep === 2) {
          Column({ space: 10 }) {
            TextInput({
              text: this.wizardName,
              placeholder: providersThemesStrings(this.lang).providersNamePlaceholder,
            })
              .height(42)
              .fontSize(scaledFont(14.5, this.textScaleIndex))
              .fontColor(this.palette.ink)
              .placeholderColor(this.palette.faint)
              .backgroundColor(this.palette.subtle)
              .borderRadius(10)
              .onChange((v: string) => { this.wizardName = v; })

            TextInput({
              text: this.wizardApiKey,
              placeholder: providersThemesStrings(this.lang).providersApiKeyPlaceholder,
            })
              .type(InputType.Password)
              .height(42)
              .fontSize(scaledFont(14, this.textScaleIndex))
              .fontColor(this.palette.ink)
              .placeholderColor(this.palette.faint)
              .backgroundColor(this.palette.subtle)
              .borderRadius(10)
              .onChange((v: string) => { this.wizardApiKey = v; })

            TextInput({
              text: this.wizardAnthropic,
              placeholder: providersThemesStrings(this.lang).providersAnthropicEndpoint,
            })
              .height(40)
              .fontSize(scaledFont(13, this.textScaleIndex))
              .fontFamily(MONO_FONT_FAMILY)
              .fontColor(this.palette.ink)
              .placeholderColor(this.palette.faint)
              .backgroundColor(this.palette.subtle)
              .borderRadius(10)
              .onChange((v: string) => { this.wizardAnthropic = v; })

            TextInput({
              text: this.wizardChat,
              placeholder: providersThemesStrings(this.lang).providersChatEndpoint,
            })
              .height(40)
              .fontSize(scaledFont(13, this.textScaleIndex))
              .fontFamily(MONO_FONT_FAMILY)
              .fontColor(this.palette.ink)
              .placeholderColor(this.palette.faint)
              .backgroundColor(this.palette.subtle)
              .borderRadius(10)
              .onChange((v: string) => { this.wizardChat = v; })

            TextInput({
              text: this.wizardResponses,
              placeholder: providersThemesStrings(this.lang).providersResponsesEndpoint,
            })
              .height(40)
              .fontSize(scaledFont(13, this.textScaleIndex))
              .fontFamily(MONO_FONT_FAMILY)
              .fontColor(this.palette.ink)
              .placeholderColor(this.palette.faint)
              .backgroundColor(this.palette.subtle)
              .borderRadius(10)
              .onChange((v: string) => { this.wizardResponses = v; })

            Row({ space: 10 }) {
              Button(providersThemesStrings(this.lang).providersBack)
                .layoutWeight(1)
                .height(42)
                .borderRadius(12)
                .fontColor(this.palette.ink)
                .backgroundColor(this.palette.subtle)
                .onClick(() => { this.wizardStep = 1; })
              Button(providersThemesStrings(this.lang).providersNext)
                .layoutWeight(1)
                .height(42)
                .borderRadius(12)
                .fontColor('#FFFFFF')
                .backgroundColor(this.palette.control)
                .enabled(this.wizardName.trim().length > 0 && Object.keys(this.wizardEndpoints()).length > 0)
                .onClick(() => { this.wizardStep = 3; })
            }
            .width('100%')
          }
          .width('100%')
          .padding(16)
          .borderRadius(16)
          .backgroundColor(this.palette.card)
          .border({ width: 0.5, color: this.palette.line })
        } else {
          if (this.wizardAgentChoices().length > 0) {
            ProviderAgentPicks({
              agents: this.wizardAgentChoices(),
              picked: this.wizardAgents,
              palette: this.palette,
              lang: this.lang,
              isDark: this.isDark,
              textScaleIndex: this.textScaleIndex,
              onPicked: (ids: string[]): void => { this.wizardAgents = ids; },
            })
          }
          Column({ space: 10 }) {
            Row({ space: 8 }) {
              TextInput({
                text: this.wizardCustomModelId,
                placeholder: providersThemesStrings(this.lang).providersModelIdPlaceholder,
              })
                .layoutWeight(1)
                .height(40)
                .fontSize(scaledFont(13.5, this.textScaleIndex))
                .fontFamily(MONO_FONT_FAMILY)
                .fontColor(this.palette.ink)
                .placeholderColor(this.palette.faint)
                .backgroundColor(this.palette.subtle)
                .borderRadius(10)
                .onChange((v: string) => { this.wizardCustomModelId = v; })
              Button(providersThemesStrings(this.lang).add)
                .height(40)
                .padding({ left: 14, right: 14 })
                .borderRadius(10)
                .fontColor('#FFFFFF')
                .backgroundColor(this.palette.control)
                .enabled(this.wizardCustomModelId.trim().length > 0)
                .onClick(() => {
                  const id = this.wizardCustomModelId.trim();
                  if (id.length === 0) return;
                  const next = this.wizardModels.slice();
                  next.push({ id, enabled: true, custom: true });
                  this.wizardModels = next;
                  this.wizardCustomModelId = '';
                })
            }
            .width('100%')

            ForEach(this.wizardModels, (m: ProviderModel) => {
              Row() {
                Text(m.name ?? m.id)
                  .fontSize(scaledFont(14.5, this.textScaleIndex))
                  .fontColor(this.palette.ink)
                  .layoutWeight(1)
                SettingSwitch({
                  on: m.enabled,
                  onColor: this.palette.switchOn, track: this.palette.track,
                  onSet: (isOn: boolean): void => {
                    this.wizardModels = changedProviderModels(this.wizardModels, m.id, { enabled: isOn });
                  },
                })
              }
              .width('100%')
              .padding({ top: 6, bottom: 6 })
            }, (m: ProviderModel) => `wiz-${m.id}:${m.enabled}`)

            Row({ space: 10 }) {
              Button(providersThemesStrings(this.lang).providersBack)
                .layoutWeight(1)
                .height(42)
                .borderRadius(12)
                .fontColor(this.palette.ink)
                .backgroundColor(this.palette.subtle)
                .onClick(() => { this.wizardStep = 2; })
              Button() {
                if (this.wizardSubmitting) {
                  TurnDots({ phase: 'fetch', color: '#FFFFFF', dotGridSize: 14 })
                } else {
                  Text(providersThemesStrings(this.lang).providersFinish)
                    .fontSize(scaledFont(15, this.textScaleIndex))
                    .fontWeight(FontWeight.Medium)
                    .fontColor('#FFFFFF')
                }
              }
              .layoutWeight(1)
              .height(42)
              .borderRadius(12)
              .backgroundColor(this.palette.control)
              .enabled(!this.wizardSubmitting)
              .onClick(() => { void this.finishWizard(); })
            }
            .width('100%')
          }
          .width('100%')
          .padding(16)
          .borderRadius(16)
          .backgroundColor(this.palette.card)
          .border({ width: 0.5, color: this.palette.line })
        }
      }
      .padding({ left: 16, right: 16, top: 6, bottom: Math.max(28, this.bottomInset + 20) })
    }
    .layoutWeight(1)
    .align(Alignment.TopStart)
    .scrollBar(BarState.Off)
  }

  private goBack(): void {
    if (this.viewMode === 'list') this.onBack();
    else this.viewMode = 'list';
  }

  build() {
    Stack({ alignContent: Alignment.Center }) {
      Column() {
        // Top Bar
        Row({ space: 10 }) {
          Button({ type: ButtonType.Circle }) {
            BackArrow({ icon: 'chevron-left', iconSize: 18, tint: this.palette.ink, onBack: (): void => this.goBack() })
          }
          .width(36)
          .height(36)
          .backgroundColor(this.palette.card)
          .border({ width: 0.5, color: this.palette.line })
          .onClick((): void => this.goBack())

          Column({ space: 2 }) {
            Text(this.viewMode === 'wizard'
              ? providersThemesStrings(this.lang).providersWizardTitle
              : this.viewMode === 'detail' && this.selectedProvider() !== undefined
                ? (this.selectedProvider() as HostModelProvider).name
                : providersThemesStrings(this.lang).providersTitle)
              .fontSize(scaledFont(17, this.textScaleIndex))
              .fontWeight(600)
              .fontColor(this.palette.ink)
              .maxLines(1)
              .textOverflow({ overflow: TextOverflow.Ellipsis })
            if (this.host() !== undefined) {
              Row({ space: 5 }) {
                HostIcon({ platform: (this.host() as HostSummary).platform, iconSize: 12, tint: this.palette.ink3 })
                Text((this.host() as HostSummary).name)
                  .fontSize(scaledFont(12, this.textScaleIndex))
                  .fontColor(this.palette.ink3)
              }
            }
          }
          .alignItems(HorizontalAlign.Start)
          .layoutWeight(1)

          if (this.viewMode === 'list' && this.isOnline()) {
            Button({ type: ButtonType.Circle }) {
              if (this.loading) {
                TurnDots({ phase: 'fetch', color: this.palette.control, dotGridSize: 13 })
              } else {
                KettuIcon({ icon: 'refresh', iconSize: 16, tint: this.palette.ink2 })
              }
            }
            .width(34)
            .height(34)
            .backgroundColor(this.palette.card)
            .border({ width: 0.5, color: this.palette.line })
            .onClick(() => { void this.reloadAll(); })

            Button() {
              Row({ space: 4 }) {
                KettuIcon({ icon: 'plus', iconSize: 14, tint: '#FFFFFF' })
                Text(providersThemesStrings(this.lang).add)
                  .fontSize(scaledFont(13, this.textScaleIndex))
                  .fontWeight(FontWeight.Medium)
                  .fontColor('#FFFFFF')
              }
            }
            .height(34)
            .padding({ left: 12, right: 12 })
            .borderRadius(17)
            .backgroundColor(this.palette.control)
            .onClick(() => this.startWizard())
          } else if (this.viewMode === 'detail' && this.selectedProvider() !== undefined) {
            Button() {
              if (this.testingConnection) {
                TurnDots({ phase: 'fetch', color: this.palette.control, dotGridSize: 13 })
              } else {
                Text(providersThemesStrings(this.lang).providersTestConnection)
                  .fontSize(scaledFont(13, this.textScaleIndex))
                  .fontWeight(FontWeight.Medium)
                  .fontColor(this.palette.control)
              }
            }
            .height(34)
            .padding({ left: 12, right: 12 })
            .borderRadius(17)
            .backgroundColor(this.palette.primaryBg)
            .onClick(() => {
              const p = this.selectedProvider();
              if (p !== undefined) void this.runConnectionTest(p);
            })
          }
        }
        .width('100%')
        .padding({ left: 16, right: 16, top: 8, bottom: 10 })

        if (this.viewMode === 'list') {
          this.ListBody()
        } else if (this.viewMode === 'wizard') {
          this.WizardBody()
        } else if (this.selectedProvider() !== undefined) {
          this.DetailBody(this.selectedProvider() as HostModelProvider)
        }
      }
      .width('100%')
      .height('100%')
      .backgroundColor(this.palette.desk)

      Column().width(0).height(0).bindSheet($$this.syncSheetOpen, this.SyncDiffSheet, {
        radius: DrawerSize.corners,
        height: SheetSize.MEDIUM,
        dragBar: true,
        backgroundColor: this.palette.card,
        showClose: false,
      })
      Column().width(0).height(0).bindSheet($$this.addModelSheetOpen, this.AddModelSheet, {
        radius: DrawerSize.corners,
        height: SheetSize.MEDIUM,
        dragBar: true,
        backgroundColor: this.palette.card,
        showClose: false,
      })
      Column().width(0).height(0).bindSheet($$this.contextSheetOpen, this.ContextPickerSheet, {
        radius: DrawerSize.corners,
        height: SheetSize.FIT_CONTENT,
        dragBar: true,
        backgroundColor: this.palette.card,
        showClose: false,
      })

      if (this.removeConfirmOpen && this.selectedProvider() !== undefined) {
        Scrim({ shade: this.palette.scrim, onTap: (): void => { this.removeConfirmOpen = false; } });

        Column({ space: 14 }) {
          Text(providersThemesStrings(this.lang).providersRemoveConfirmTitle)
            .fontSize(scaledFont(16.5, this.textScaleIndex))
            .fontWeight(600)
            .fontColor(this.palette.ink)
          Text(providersThemesStrings(this.lang).providersRemoveConfirmBody
            .replace('{name}', (this.selectedProvider() as HostModelProvider).name))
            .fontSize(scaledFont(14, this.textScaleIndex))
            .fontColor(this.palette.ink2)
          Row({ space: 10 }) {
            Button(providersThemesStrings(this.lang).cancel)
              .layoutWeight(1)
              .height(40)
              .borderRadius(10)
              .fontColor(this.palette.ink)
              .backgroundColor(this.palette.subtle)
              .onClick(() => { this.removeConfirmOpen = false; })
            Button(providersThemesStrings(this.lang).remove)
              .layoutWeight(1)
              .height(40)
              .borderRadius(10)
              .fontColor('#FFFFFF')
              .backgroundColor(this.palette.danger)
              .onClick(() => {
                const p = this.selectedProvider();
                if (p !== undefined) void this.confirmRemoveProvider(p);
              })
          }
          .width('100%')
        }
        .width('86%')
        .padding(20)
        .borderRadius(18)
        .backgroundColor(this.palette.card)
        .border({ width: 0.5, color: this.palette.line })
      }
    }
    .width('100%')
    .height('100%')
  }
}
