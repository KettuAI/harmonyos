// Individual Agent & Provider management page (1:1 port of AgentPage.swift & ProviderPages.swift):
// - Enable toggle, Display name, Badge color of an added agent, Program, Permission mode of new sessions
// - Account sign-out & refresh
// - API key status & AgentKeySheet
// - Providers list with API key / provider actions
// - When its harness compacts a conversation on its own, when it has such a setting
// - Install / Update / Reinstall / Uninstall / Task Log sheet / Remove custom agent

import { pasteboard } from '@kit.BasicServicesKit';
import { vibrator } from '@kit.SensorServiceKit';
import {
  AGENT_DOT_COLORS,
  AGY_AUTO_COMPACT_MAX_PERCENT,
  AGY_AUTO_COMPACT_MIN_PERCENT,
  AGY_AUTO_COMPACT_SINCE,
  antigravityAutoCompactThreshold,
  compactLabel,
  compactSteps,
  hostSupportsAgyAutoCompact,
  isAgentNameTooLong,
  normalizedAgentName,
  parseCompactInput,
} from '@kettu/kit';
import type {
  AgentDotColor,
  AgentProviderInfo,
  AutoCompactThresholdPatch,
  ConfigChoice,
  HostSettings,
  HostSettingsAgentPatch,
  RichAgentStatus,
  SessionConfig,
} from '@kettu/kit';
import type { AppStore } from '../state/AppStore';
import type { AgentStartOptions } from '../state/BotProtocol';
import { formatAutoCompactLine } from '../state/SessionInfoModel';
import type { AutoCompactRow, AutoCompactSettings } from '../state/SessionInfoModel';
import { takesStartMode } from '../state/HostAgentsProtocol';
import type { ThemePalette } from '../theme/Palette';
import { providersThemesStrings } from '../theme/ProvidersThemesStrings';
import type { KettuStrings } from '../theme/Strings';
import { agentUpdateLabel, hostAdminStrings } from '../theme/HostAdminStrings';
import { MONO_FONT_FAMILY, scaledFont } from '../theme/Typography';
import { AgentKeySheet, HarnessLogSheet } from '../components/AgentKeySheet';
import { KettuIcon } from '../components/KettuIcon';
import { PageTitleBar } from '../components/PageTitleBar';
import { SettingSwitch } from '../components/SettingSwitch';
import { showAppToast } from '../components/ToastOverlay';
import { TurnDots } from '../components/TurnDots';
import { BOTTOM_INSET_KEY } from '../entryability/EntryAbility';

/** One of a few values to pick from. */
@Component
struct AgentChoice {
  @Prop label: string = '';
  @Prop chosen: boolean = false;
  @Prop usable: boolean = true;
  @Prop palette: ThemePalette;
  @Prop textStep: number = 2;
  onChoose: () => void = () => {};

  build() {
    Button(this.label)
      .constraintSize({ minHeight: 30 }).padding({ left: 12, right: 12, top: 4, bottom: 4 }).borderRadius(15)
      .margin({ right: 6, bottom: 6 })
      .fontSize(scaledFont(12.5, this.textStep))
      .fontColor(this.chosen ? '#FFFFFF' : this.palette.ink2)
      .backgroundColor(this.chosen ? this.palette.control : this.palette.subtle)
      .enabled(this.usable)
      .onClick((): void => this.onChoose());
  }
}

@Component
struct AgentSaveButton {
  @Prop label: string = '';
  @Prop usable: boolean = false;
  @Prop palette: ThemePalette;
  @Prop textStep: number = 2;
  onSave: () => void = () => {};

  build() {
    Button(this.label)
      .height(40).padding({ left: 14, right: 14 }).borderRadius(10)
      .fontSize(scaledFont(13.5, this.textStep)).fontWeight(600)
      .fontColor(this.usable ? '#FFFFFF' : this.palette.ink3)
      .backgroundColor(this.usable ? this.palette.control : this.palette.subtle)
      .enabled(this.usable)
      .onClick((): void => this.onSave());
  }
}

@Component
export struct HostAgentDetailPage {
  @StorageProp(BOTTOM_INSET_KEY) bottomInset: number = 0;
  @ObjectLink store: AppStore;
  @Prop hostId: string = '';
  @Prop agentId: string = '';
  @Prop palette: ThemePalette;
  @Prop isDark: boolean = false;
  @Prop strings: KettuStrings;
  onBack: () => void = () => {};

  @State nameDraft: string = '';
  @State nameTouched: boolean = false;
  @State renameBusy: boolean = false;
  @State renameError: string = '';
  @State loadingAgent: boolean = false;
  @State binaryDraft: string = '';
  @State binaryTouched: boolean = false;
  @State showKeySheet: boolean = false;
  @State keyTargetProviderId: string = '';
  @State keyTargetTitle: string = '';
  @State keyTargetEnv: string = '';
  @State showLogSheet: boolean = false;
  @State confirmRemove: boolean = false;
  @State autoCompact: AutoCompactSettings | null = null;
  @State compactDraft: string = '';
  @State compactError: string = '';
  @State busy: boolean = false;
  // 邮箱复制完成态与状态重置定时器
  @State emailCopied: boolean = false;
  private emailCopyTimer: number = -1;
  private extrasLoaded: boolean = false;

  aboutToAppear(): void {
    this.syncFromAgent(true);
    if (this.online()) {
      if (this.agent() === undefined) {
        this.loadingAgent = true;
      }
      // 从用量限额页等入口直达时可能尚未拉取主机智能体详情缓存，主动补拉避免空白页。
      void this.store.refreshHostAgents(this.hostId).finally((): void => {
        this.loadingAgent = false;
        this.syncFromAgent(false);
      });
    }
  }

  private online(): boolean {
    const h = this.store.hostById(this.hostId);
    return h !== undefined && this.store.hostSignal(h) === 'connected';
  }

  private syncFromAgent(forceName: boolean): void {
    const a = this.agent();
    if (a === undefined) return;
    if (forceName || !this.nameTouched) {
      this.nameDraft = a.name;
    }
    if (!this.binaryTouched) this.binaryDraft = a.binary ?? '';
    if (!this.extrasLoaded && this.online()) {
      this.extrasLoaded = true;
      void this.store.refreshAgentOptions(this.hostId);
      void this.store.loadHostAdminCore(this.hostId).catch((): void => {});
      // Antigravity uses Kettu's own threshold setting in host settings rather than `agents.autoCompact`.
      if (!this.isAntigravityAgent()) {
        // Refused for an agent whose harness has no such setting, which then shows none.
        void this.store.fetchHostAutoCompact(this.hostId, this.agentId).then((settings?: AutoCompactSettings): void => {
          this.autoCompact = settings ?? null;
        }).catch((): void => {});
      }
    }
  }

  aboutToDisappear(): void {
    if (this.emailCopyTimer !== -1) {
      clearTimeout(this.emailCopyTimer);
      this.emailCopyTimer = -1;
    }
  }

  // 返回去除首尾空白后的账号邮箱，无值时返回空串
  private accountEmail(): string {
    return (this.agent()?.account?.email ?? '').trim();
  }

  // 复制账号邮箱到系统剪贴板，并触发图标切换、轻触震动与 Toast 反馈
  private copyAccountEmail(email: string): void {
    const trimmed = email.trim();
    if (trimmed.length === 0) return;
    try {
      const board = pasteboard.getSystemPasteboard();
      const data = pasteboard.createData(pasteboard.MIMETYPE_TEXT_PLAIN, trimmed);
      void board.setData(data).then((): void => {
        this.emailCopied = true;
        if (this.emailCopyTimer !== -1) {
          clearTimeout(this.emailCopyTimer);
        }
        this.emailCopyTimer = setTimeout((): void => {
          this.emailCopied = false;
          this.emailCopyTimer = -1;
        }, 1500);
        try {
          vibrator.startVibration(
            { type: 'preset', effectId: 'haptic.effect.soft', count: 1 },
            { id: 0, usage: 'touch' },
          ).catch((): void => {});
        } catch {
          // 模拟器或无线性马达设备跳过震动反馈
        }
        showAppToast(hostAdminStrings(this.strings.language).copied, '', undefined, 'copy');
      }).catch((): void => {});
    } catch {
      // 剪贴板不可用时静默忽略
    }
  }

  private agent(): RichAgentStatus | undefined {
    const _rev = this.store.hostAdminRevision;
    void _rev;
    const list = this.store.hostRichAgentsByHost[this.hostId] ?? [];
    for (let i = 0; i < list.length; i++) {
      if (list[i].id === this.agentId) return list[i];
    }
    return undefined;
  }

  private canSaveName(): boolean {
    const a = this.agent();
    if (a === undefined || !this.online() || this.renameBusy || this.busy) return false;
    const cleaned = normalizedAgentName(this.nameDraft);
    return cleaned !== null && cleaned !== a.name;
  }

  /** 独立提交智能体重命名（不与其它字段混批，失败时给出明确提示）。 */
  private async submitRename(): Promise<void> {
    const a = this.agent();
    const cleaned = normalizedAgentName(this.nameDraft);
    if (a === undefined || cleaned === null || cleaned === a.name || !this.online() || this.renameBusy) return;
    this.renameBusy = true;
    this.renameError = '';
    try {
      await this.store.renameHostAgent(this.hostId, this.agentId, cleaned);
      this.nameDraft = cleaned;
      this.nameTouched = false;
      showAppToast(hostAdminStrings(this.strings.language).agentRenamed, '', undefined, 'check-circle');
    } catch (err) {
      const detail = err instanceof Error && err.message.trim().length > 0
        ? err.message.trim()
        : hostAdminStrings(this.strings.language).agentRenameFailed;
      this.renameError = detail;
      showAppToast(detail);
    } finally {
      this.renameBusy = false;
    }
  }

  /** Saves a change, and says why when the computer refuses it. */
  private async change(work: () => Promise<void>): Promise<boolean> {
    if (this.busy || !this.online()) return false;
    this.busy = true;
    try {
      await work();
      return true;
    } catch (err) {
      const reason = err instanceof Error ? err.message.trim() : '';
      showAppToast(reason.length > 0 ? reason : hostAdminStrings(this.strings.language).changeFailed, '', undefined, 'alert');
      return false;
    } finally {
      this.busy = false;
    }
  }

  private async confirmUninstallHarness(): Promise<void> {
    const programErrors: string[] = [];
    const done = await this.change(async (): Promise<void> => {
      const err = await this.store.uninstallHostAgent(this.hostId, this.agentId);
      if (err !== undefined && err.length > 0) programErrors.push(err);
    });
    this.confirmRemove = false;
    if (!done) return;
    if (programErrors.length > 0) {
      showAppToast(programErrors[0], '', undefined, 'alert');
    }
    this.onBack();
  }

  private harnessName(): string {
    return this.agent()?.harnessName ?? this.agent()?.name ?? '';
  }

  private canSaveBinary(): boolean {
    const path = this.binaryDraft.trim();
    return path.length > 0 && path !== (this.agent()?.binary ?? '') && this.online() && !this.busy;
  }

  private async saveBinary(): Promise<void> {
    const a = this.agent();
    if (a === undefined || !this.canSaveBinary()) return;
    const saved = await this.change((): Promise<void> =>
      this.store.setHostAgentBinary(this.hostId, a.harnessId, this.binaryDraft.trim()));
    if (!saved) return;
    this.binaryTouched = false;
    this.syncFromAgent(false);
    showAppToast(hostAdminStrings(this.strings.language).save, '', undefined, 'check-circle');
  }

  /** The permission modes the agent itself lists; none until it has been started once, or when it takes no default. */
  private modes(): ConfigChoice[] {
    if (!takesStartMode(this.agent()?.harnessId ?? '')) return [];
    const options = (this.store.agentOptionsByHost[this.hostId] ?? [])
      .find((o: AgentStartOptions): boolean => o.agentId === this.agentId);
    return options?.config.find((c: SessionConfig): boolean => c.category === 'mode')?.choices ?? [];
  }

  /** Empty when new sessions start in the agent's own mode. */
  private startMode(): string {
    const _rev = this.store.hostAdminRevision;
    void _rev;
    return this.store.hostSettingsByHost[this.hostId]?.startModes[this.agentId] ?? '';
  }

  private setStartMode(mode: string): void {
    if (mode === this.startMode()) return;
    void this.change((): Promise<void> =>
      this.store.setHostAgentStartMode(this.hostId, this.agentId, mode.length > 0 ? mode : null));
  }

  private compactValues(): number[] {
    const settings = this.autoCompact;
    if (settings === null) return [];
    const steps = compactSteps(settings.unit, settings.min, settings.max);
    if (settings.all !== undefined && !steps.includes(settings.all)) steps.push(settings.all);
    return steps;
  }

  private compactOwnCount(): number {
    return (this.autoCompact?.models ?? [])
      .filter((row: AutoCompactRow): boolean => row.value !== undefined || row.other !== undefined).length;
  }

  private compactLine(): string {
    if (this.autoCompact?.allOther !== undefined) return this.autoCompact.allOther;
    return formatAutoCompactLine(this.autoCompact, undefined, this.strings.language)
      ?? hostAdminStrings(this.strings.language).agentCompactAutoLine.replace('{harness}', this.harnessName());
  }

  private async setCompact(value: number | null): Promise<void> {
    const saved = await this.change(async (): Promise<void> => {
      this.autoCompact = (await this.store.setHostAutoCompact(this.hostId, this.agentId, value)) ?? this.autoCompact;
    });
    if (saved) this.compactDraft = '';
  }

  private saveCompactDraft(): void {
    const settings = this.autoCompact;
    if (settings === null) return;
    const value = parseCompactInput(settings.unit, this.compactDraft);
    if (value === undefined || value < settings.min || value > settings.max) {
      this.compactError = hostAdminStrings(this.strings.language).agentCompactRange
        .replace('{min}', compactLabel(settings.unit, settings.min))
        .replace('{max}', compactLabel(settings.unit, settings.max));
      return;
    }
    void this.setCompact(value);
  }

  private isAntigravityAgent(): boolean {
    const harness = this.agent()?.harnessId;
    if (harness !== undefined && harness.length > 0) return harness === 'antigravity';
    return this.agentId === 'antigravity' || this.agentId.startsWith('antigravity~');
  }

  private hostSettings(): HostSettings | undefined {
    const _rev = this.store.hostAdminRevision;
    void _rev;
    return this.store.hostSettingsByHost[this.hostId];
  }

  private hostVersion(): string | undefined {
    const _rev = this.store.hostAdminRevision;
    void _rev;
    const detailsVersion = (this.store.hostDetailsByHost[this.hostId]?.version ?? '').trim();
    if (detailsVersion.length > 0) return detailsVersion;
    const summaryVersion = (this.store.hostById(this.hostId)?.version ?? '').trim();
    return summaryVersion.length > 0 ? summaryVersion : undefined;
  }

  private agyAutoCompactSupported(): boolean {
    return hostSupportsAgyAutoCompact(this.hostVersion(), this.hostSettings());
  }

  private agyAutoCompactThreshold(): number | null {
    return antigravityAutoCompactThreshold(this.hostSettings());
  }

  private agyAutoCompactValues(): number[] {
    const steps = compactSteps('percent', AGY_AUTO_COMPACT_MIN_PERCENT, AGY_AUTO_COMPACT_MAX_PERCENT);
    const current = this.agyAutoCompactThreshold();
    if (current !== null && !steps.includes(current)) steps.push(current);
    return steps;
  }

  private agyAutoCompactLine(): string {
    const current = this.agyAutoCompactThreshold();
    const copy = hostAdminStrings(this.strings.language);
    if (current === null) return copy.agentAgyCompactOffLine;
    return copy.agentAgyCompactAtLine.replace('{percent}', compactLabel('percent', current));
  }

  private agyAutoCompactUsable(): boolean {
    return this.online() && !this.busy && this.agyAutoCompactSupported();
  }

  private async setAgyAutoCompact(value: AutoCompactThresholdPatch): Promise<void> {
    if (!this.agyAutoCompactSupported()) return;
    const current = this.agyAutoCompactThreshold();
    if ((value === false && current === null) || (typeof value === 'number' && current === value)) {
      this.compactDraft = '';
      this.compactError = '';
      return;
    }
    const saved = await this.change(async (): Promise<void> => {
      const entry: HostSettingsAgentPatch = { autoCompactThreshold: value };
      const agents: Record<string, HostSettingsAgentPatch> = {};
      agents['antigravity'] = entry;
      await this.store.updateHostSettingsPatch(this.hostId, { agents });
    });
    if (saved) {
      this.compactDraft = '';
      this.compactError = '';
    }
  }

  private saveAgyCompactDraft(): void {
    if (!this.agyAutoCompactSupported()) return;
    const value = parseCompactInput('percent', this.compactDraft);
    if (value === undefined || !Number.isInteger(value) ||
      value < AGY_AUTO_COMPACT_MIN_PERCENT || value > AGY_AUTO_COMPACT_MAX_PERCENT) {
      this.compactError = hostAdminStrings(this.strings.language).agentCompactRange
        .replace('{min}', compactLabel('percent', AGY_AUTO_COMPACT_MIN_PERCENT))
        .replace('{max}', compactLabel('percent', AGY_AUTO_COMPACT_MAX_PERCENT));
      return;
    }
    void this.setAgyAutoCompact(value);
  }

  @Builder
  private AgyAutoCompactSection() {
    Column({ space: 8 }) {
      Text(hostAdminStrings(this.strings.language).agentAutoCompact)
        .fontSize(scaledFont(14.5, this.store.textSizeIndex)).fontColor(this.palette.ink);
      Text(this.agyAutoCompactLine())
        .fontSize(scaledFont(12.5, this.store.textSizeIndex)).fontColor(this.palette.ink2);
      Text(hostAdminStrings(this.strings.language).agentAgyCompactDesc)
        .fontSize(scaledFont(12, this.store.textSizeIndex)).fontColor(this.palette.ink3);
      Flex({ wrap: FlexWrap.Wrap }) {
        AgentChoice({
          label: hostAdminStrings(this.strings.language).agentCompactOff,
          chosen: this.agyAutoCompactThreshold() === null,
          usable: this.agyAutoCompactUsable(), palette: this.palette, textStep: this.store.textSizeIndex,
          onChoose: (): void => { void this.setAgyAutoCompact(false); },
        });
        ForEach(this.agyAutoCompactValues(), (value: number) => {
          AgentChoice({
            label: compactLabel('percent', value),
            chosen: this.agyAutoCompactThreshold() === value,
            usable: this.agyAutoCompactUsable(), palette: this.palette, textStep: this.store.textSizeIndex,
            onChoose: (): void => { void this.setAgyAutoCompact(value); },
          });
        }, (value: number): string => `${value}`);
      }.width('100%');
      Row({ space: 8 }) {
        TextInput({
          text: this.compactDraft,
          placeholder: hostAdminStrings(this.strings.language).agentCompactTypePercent,
        })
          .height(40).borderRadius(10).backgroundColor(this.palette.subtle).layoutWeight(1)
          .fontSize(scaledFont(13.5, this.store.textSizeIndex)).fontColor(this.palette.ink)
          .enabled(this.agyAutoCompactUsable())
          .onChange((v: string): void => { this.compactDraft = v; this.compactError = ''; });
        AgentSaveButton({
          label: hostAdminStrings(this.strings.language).save,
          usable: this.compactDraft.trim().length > 0 && this.agyAutoCompactUsable(),
          palette: this.palette, textStep: this.store.textSizeIndex,
          onSave: (): void => this.saveAgyCompactDraft(),
        });
      }.width('100%');
      if (this.compactError.length > 0) {
        Text(this.compactError)
          .fontSize(scaledFont(12, this.store.textSizeIndex)).fontColor(this.palette.dangerStrong);
      }
      if (!this.agyAutoCompactSupported()) {
        Text(hostAdminStrings(this.strings.language).agentCompactOlderHost.replace('{version}', AGY_AUTO_COMPACT_SINCE))
          .fontSize(scaledFont(12, this.store.textSizeIndex)).fontColor(this.palette.ink3);
      }
    }
    .alignItems(HorizontalAlign.Start)
    .padding(14).borderRadius(14).backgroundColor(this.palette.card)
    .border({ width: 0.5, color: this.palette.line }).width('100%');
  }

  @Builder
  private AutoCompactSection() {
    Column({ space: 8 }) {
      Text(hostAdminStrings(this.strings.language).agentAutoCompact)
        .fontSize(scaledFont(14.5, this.store.textSizeIndex)).fontColor(this.palette.ink);
      Text(this.compactLine())
        .fontSize(scaledFont(12, this.store.textSizeIndex)).fontColor(this.palette.ink3);
      Flex({ wrap: FlexWrap.Wrap }) {
        AgentChoice({
          label: hostAdminStrings(this.strings.language).agentCompactAuto,
          chosen: this.autoCompact?.all === undefined && this.autoCompact?.allOther === undefined,
          usable: this.online() && !this.busy, palette: this.palette, textStep: this.store.textSizeIndex,
          onChoose: (): void => { void this.setCompact(null); },
        });
        ForEach(this.compactValues(), (value: number) => {
          AgentChoice({
            label: compactLabel(this.autoCompact?.unit ?? '', value),
            chosen: this.autoCompact?.all === value,
            usable: this.online() && !this.busy, palette: this.palette, textStep: this.store.textSizeIndex,
            onChoose: (): void => { void this.setCompact(value); },
          });
        }, (value: number): string => `${value}`);
      }.width('100%');
      Row({ space: 8 }) {
        TextInput({
          text: this.compactDraft,
          placeholder: this.autoCompact?.unit === 'percent'
            ? hostAdminStrings(this.strings.language).agentCompactTypePercent
            : hostAdminStrings(this.strings.language).agentCompactTypeTokens,
        })
          .height(40).borderRadius(10).backgroundColor(this.palette.subtle).layoutWeight(1)
          .fontSize(scaledFont(13.5, this.store.textSizeIndex)).fontColor(this.palette.ink)
          .onChange((v: string): void => { this.compactDraft = v; this.compactError = ''; });
        AgentSaveButton({
          label: hostAdminStrings(this.strings.language).save, usable: this.compactDraft.trim().length > 0 && this.online() && !this.busy,
          palette: this.palette, textStep: this.store.textSizeIndex,
          onSave: (): void => this.saveCompactDraft(),
        });
      }.width('100%');
      if (this.compactError.length > 0) {
        Text(this.compactError)
          .fontSize(scaledFont(12, this.store.textSizeIndex)).fontColor(this.palette.dangerStrong);
      }
      if (this.compactOwnCount() > 0) {
        Text(hostAdminStrings(this.strings.language).agentCompactOwn.replace('{count}', `${this.compactOwnCount()}`))
          .fontSize(scaledFont(12, this.store.textSizeIndex)).fontColor(this.palette.ink3);
      }
    }
    .alignItems(HorizontalAlign.Start)
    .padding(14).borderRadius(14).backgroundColor(this.palette.card)
    .border({ width: 0.5, color: this.palette.line }).width('100%');
  }

  @Builder
  private KeySheetModal() {
    AgentKeySheet({
      title: this.keyTargetTitle,
      envName: this.keyTargetEnv,
      palette: this.palette,
      language: this.strings.language,
      textSizeIndex: this.store.textSizeIndex,
      onSave: async (key: string): Promise<void> => {
        await this.store.setHostAgentApiKey(
          this.hostId,
          this.agentId,
          key,
          this.keyTargetProviderId.length > 0 ? this.keyTargetProviderId : undefined,
        );
        showAppToast(hostAdminStrings(this.strings.language).save, '', undefined, 'check-circle');
      },
      onClose: (): void => { this.showKeySheet = false; },
    });
  }

  @Builder
  private LogSheetModal() {
    if (this.agent()?.task !== undefined) {
      HarnessLogSheet({
        agentName: this.agent()?.name ?? this.agentId,
        task: this.agent()!.task!,
        palette: this.palette,
        language: this.strings.language,
        textSizeIndex: this.store.textSizeIndex,
        onCancelTask: (): void => {
          void this.store.cancelHostAgentTask(this.hostId, this.agentId);
        },
        onRetry: (): void => {
          const ag = this.agent();
          if (ag !== undefined) {
            if (!ag.available) void this.store.installHostAgentMethod(this.hostId, ag.id);
            else void this.store.updateHostAgent(this.hostId, ag.id);
          }
        },
        onClose: (): void => { this.showLogSheet = false; },
      });
    }
  }

  build() {
    Column() {
      PageTitleBar({
        title: this.agent()?.name ?? hostAdminStrings(this.strings.language).agentDetailTitle,
        backLabel: hostAdminStrings(this.strings.language).back,
        palette: this.palette,
        isDark: this.isDark,
        textStep: this.store.textSizeIndex,
        onBack: (): void => this.onBack(),
      });

      Scroll() {
        Column({ space: 16 }) {
          if (this.agent() === undefined) {
            Column({ space: 8 }) {
              Text(this.loadingAgent
                ? hostAdminStrings(this.strings.language).loading
                : hostAdminStrings(this.strings.language).agentNotFound)
                .fontSize(scaledFont(14.5, this.store.textSizeIndex))
                .fontColor(this.palette.ink3);
            }
            .padding(16)
            .borderRadius(14)
            .backgroundColor(this.palette.card)
            .border({ width: 0.5, color: this.palette.line })
            .width('100%')
            .alignItems(HorizontalAlign.Start);
          } else {
            // Expired sign-in warning banner
            if (this.agent()!.account?.needsLogin === true) {
              Row({ space: 8 }) {
                KettuIcon({ icon: 'alert', iconSize: 16, tint: this.palette.warning });
                Text(providersThemesStrings(this.strings.language).agentExpiredBanner)
                  .fontSize(scaledFont(13, this.store.textSizeIndex))
                  .fontColor(this.palette.ink)
                  .layoutWeight(1);
              }
              .padding(12)
              .borderRadius(12)
              .backgroundColor(this.palette.warningTint)
              .width('100%');
            }

            // Enable + Color + Name + Binary + Defaults
            Column({ space: 12 }) {
              Row() {
                Text(hostAdminStrings(this.strings.language).agentEnabledLabel)
                  .fontSize(scaledFont(15, this.store.textSizeIndex)).fontColor(this.palette.ink).layoutWeight(1);
                SettingSwitch({
                  on: this.agent()!.enabled,
                  usable: this.online() && !this.busy,
                  onColor: this.palette.switchOn, track: this.palette.track,
                  onSet: (isOn: boolean) => this.store.setHostAgentEnabled(this.hostId, this.agentId, isOn),
                });
              }.width('100%');

              Divider().color(this.palette.lineSubtle);

              Column({ space: 6 }) {
                Row() {
                  Text(hostAdminStrings(this.strings.language).agentRenameAction)
                    .fontSize(scaledFont(12, this.store.textSizeIndex)).fontColor(this.palette.ink3).layoutWeight(1);
                  if (this.agent()!.harnessName !== undefined && this.agent()!.harnessName !== this.agent()!.name) {
                    Text(this.agent()!.harnessName!)
                      .fontSize(scaledFont(12, this.store.textSizeIndex)).fontColor(this.palette.ink3);
                  }
                }.width('100%');
                Row({ space: 8 }) {
                  TextInput({ text: this.nameDraft })
                    .height(40).borderRadius(10).backgroundColor(this.palette.subtle)
                    .fontSize(scaledFont(14.5, this.store.textSizeIndex)).fontColor(this.palette.ink)
                    .enabled(this.online() && !this.renameBusy)
                    .layoutWeight(1)
                    .onChange((v: string): void => {
                      this.nameDraft = v;
                      this.nameTouched = true;
                      this.renameError = '';
                    });
                  Button(this.renameBusy
                    ? hostAdminStrings(this.strings.language).loading
                    : hostAdminStrings(this.strings.language).save)
                    .height(40).padding({ left: 14, right: 14 }).borderRadius(10)
                    .fontSize(scaledFont(13.5, this.store.textSizeIndex)).fontWeight(600)
                    .fontColor(this.canSaveName() ? '#FFFFFF' : this.palette.ink3)
                    .backgroundColor(this.canSaveName() ? this.palette.control : this.palette.subtle)
                    .enabled(this.canSaveName())
                    .onClick((): void => { void this.submitRename(); });
                }.width('100%');
                if (isAgentNameTooLong(this.nameDraft)) {
                  Text(hostAdminStrings(this.strings.language).agentNameTooLong)
                    .fontSize(scaledFont(12, this.store.textSizeIndex)).fontColor(this.palette.dangerStrong);
                } else if (this.renameError.length > 0) {
                  Text(this.renameError)
                    .fontSize(scaledFont(12, this.store.textSizeIndex)).fontColor(this.palette.dangerStrong);
                }
              }.alignItems(HorizontalAlign.Start).width('100%');

              if (this.agent()!.added) {
                Column({ space: 6 }) {
                  Text(hostAdminStrings(this.strings.language).agentColorLabel)
                    .fontSize(scaledFont(12, this.store.textSizeIndex)).fontColor(this.palette.ink3);
                  Row({ space: 8 }) {
                    ForEach(AGENT_DOT_COLORS, (c: AgentDotColor) => {
                      Stack() {
                        Column().width(22).height(22).borderRadius(11).backgroundColor(c.hex);
                        if (this.agent()?.color === c.hex) {
                          KettuIcon({ icon: 'check', iconSize: 12, tint: '#FFFFFF' });
                        }
                      }
                      .width(26).height(26).borderRadius(13)
                      .onClick((): void => {
                        void this.change((): Promise<void> => this.store.setHostAgentColor(this.hostId, this.agentId, c.id));
                      });
                    }, (c: AgentDotColor): string => c.id);
                  }
                }.alignItems(HorizontalAlign.Start).width('100%');
              }

              if (this.agent()!.takesProgram) {
                Column({ space: 6 }) {
                  Text(hostAdminStrings(this.strings.language).agentBinaryPath)
                    .fontSize(scaledFont(12, this.store.textSizeIndex)).fontColor(this.palette.ink3);
                  Row({ space: 8 }) {
                    TextInput({ text: this.binaryDraft, placeholder: this.agent()!.program ?? '/usr/local/bin/...' })
                      .height(40).borderRadius(10).backgroundColor(this.palette.subtle).layoutWeight(1)
                      .fontFamily(MONO_FONT_FAMILY).fontSize(scaledFont(13, this.store.textSizeIndex)).fontColor(this.palette.ink)
                      .onChange((v: string): void => {
                        this.binaryDraft = v;
                        this.binaryTouched = v.trim() !== (this.agent()?.binary ?? '');
                      });
                    AgentSaveButton({
                      label: hostAdminStrings(this.strings.language).save, usable: this.canSaveBinary(),
                      palette: this.palette, textStep: this.store.textSizeIndex,
                      onSave: (): void => { void this.saveBinary(); },
                    });
                  }.width('100%');
                  Text(hostAdminStrings(this.strings.language).agentBinaryNote.replace('{harness}', this.harnessName()))
                    .fontSize(scaledFont(12, this.store.textSizeIndex)).fontColor(this.palette.ink3);
                }.alignItems(HorizontalAlign.Start).width('100%');
              }

              if (this.modes().length > 0) {
                Column({ space: 6 }) {
                  Text(providersThemesStrings(this.strings.language).agentModePickerLabel)
                    .fontSize(scaledFont(12, this.store.textSizeIndex)).fontColor(this.palette.ink3);
                  Flex({ wrap: FlexWrap.Wrap }) {
                    AgentChoice({
                      label: this.strings.language === 'zh-CN' ? '默认' : 'Default',
                      chosen: this.startMode().length === 0,
                      usable: this.online() && !this.busy, palette: this.palette, textStep: this.store.textSizeIndex,
                      onChoose: (): void => this.setStartMode(''),
                    });
                    ForEach(this.modes(), (mode: ConfigChoice) => {
                      AgentChoice({
                        label: mode.name,
                        chosen: this.startMode() === mode.value,
                        usable: this.online() && !this.busy, palette: this.palette, textStep: this.store.textSizeIndex,
                        onChoose: (): void => this.setStartMode(mode.value),
                      });
                    }, (mode: ConfigChoice): string => mode.value);
                  }.width('100%');
                }.alignItems(HorizontalAlign.Start).width('100%');
              }
            }
            .padding(14).borderRadius(14).backgroundColor(this.palette.card)
            .border({ width: 0.5, color: this.palette.line }).width('100%');

            // Account section
            if (this.agent()!.account !== undefined || this.agent()!.supportsLogout) {
              Column({ space: 10 }) {
                Text(hostAdminStrings(this.strings.language).agentAccountSection)
                  .fontSize(scaledFont(12.5, this.store.textSizeIndex)).fontWeight(600)
                  .fontColor(this.palette.ink3).padding({ left: 4 });
                Column({ space: 10 }) {
                  Row() {
                    Column({ space: 2 }) {
                      Text(this.agent()!.account?.signedIn
                        ? (this.agent()!.account?.label ?? hostAdminStrings(this.strings.language).agentSignedIn)
                        : hostAdminStrings(this.strings.language).agentNotSignedIn)
                        .fontSize(scaledFont(14.5, this.store.textSizeIndex)).fontColor(this.palette.ink);
                      if (this.agent()!.account?.plan !== undefined) {
                        Text(this.agent()!.account!.plan!).fontSize(scaledFont(12, this.store.textSizeIndex)).fontColor(this.palette.ink3);
                      }
                    }.alignItems(HorizontalAlign.Start).layoutWeight(1);

                    Button(hostAdminStrings(this.strings.language).refresh)
                      .height(30).padding({ left: 10, right: 10 }).borderRadius(15)
                      .fontSize(scaledFont(12, this.store.textSizeIndex))
                      .fontColor(this.palette.control).backgroundColor(this.palette.controlTint)
                      .onClick((): void => { void this.change((): Promise<void> => this.store.refreshHostAgentAccount(this.hostId, this.agentId)); });
                  }.width('100%');

                  // 账号邮箱行：点击整行复制到剪贴板并切换完成态图标
                  if (this.accountEmail().length > 0) {
                    Divider().color(this.palette.lineSubtle);
                    Row({ space: 10 }) {
                      Text(hostAdminStrings(this.strings.language).agentEmail)
                        .fontSize(scaledFont(14.5, this.store.textSizeIndex))
                        .fontColor(this.palette.ink);
                      Row({ space: 6 }) {
                        Text(this.accountEmail())
                          .fontSize(scaledFont(14, this.store.textSizeIndex))
                          .fontColor(this.palette.ink2)
                          .maxLines(1)
                          .textOverflow({ overflow: TextOverflow.Ellipsis })
                          .textAlign(TextAlign.End)
                          .layoutWeight(1);
                        KettuIcon({
                          icon: this.emailCopied ? 'check' : 'copy',
                          iconSize: 14,
                          tint: this.emailCopied ? this.palette.success : this.palette.ink3,
                        });
                      }
                      .alignItems(VerticalAlign.Center)
                      .layoutWeight(1);
                    }
                    .width('100%')
                    .padding({ top: 6, bottom: 6, left: 4, right: 4 })
                    .borderRadius(8)
                    .stateStyles({
                      pressed: { .backgroundColor(this.palette.hover) },
                      normal: { .backgroundColor(Color.Transparent) },
                    })
                    .onClick((): void => {
                      this.copyAccountEmail(this.accountEmail());
                    });
                  }

                  if (this.agent()!.account?.signedIn && this.agent()!.supportsLogout) {
                    Button(hostAdminStrings(this.strings.language).agentSignOut)
                      .width('100%').height(38).borderRadius(10)
                      .fontSize(scaledFont(13.5, this.store.textSizeIndex))
                      .fontColor(this.palette.dangerStrong).backgroundColor(this.palette.dangerTint)
                      .onClick((): void => { void this.change((): Promise<void> => this.store.logoutHostAgent(this.hostId, this.agentId)); });
                  }
                }
                .padding(14).borderRadius(14).backgroundColor(this.palette.card)
                .border({ width: 0.5, color: this.palette.line }).width('100%');
              }
              .alignItems(HorizontalAlign.Start).width('100%');
            }

            // API key section
            if (this.agent()!.supportsApiKey) {
              Column({ space: 8 }) {
                Text(hostAdminStrings(this.strings.language).agentApiKeySection)
                  .fontSize(scaledFont(12.5, this.store.textSizeIndex)).fontWeight(600)
                  .fontColor(this.palette.ink3).padding({ left: 4 });
                Row({ space: 8 }) {
                  Column({ space: 2 }) {
                    Text(this.agent()!.apiKey?.set
                      ? (this.agent()!.apiKey?.hint ?? hostAdminStrings(this.strings.language).agentApiKeySet)
                      : hostAdminStrings(this.strings.language).agentApiKeyUnset)
                      .fontSize(scaledFont(14, this.store.textSizeIndex)).fontColor(this.palette.ink);
                    if (this.agent()!.apiKey?.env !== undefined) {
                      Text(this.agent()!.apiKey!.env!).fontSize(scaledFont(11.5, this.store.textSizeIndex))
                        .fontFamily(MONO_FONT_FAMILY).fontColor(this.palette.ink3);
                    }
                  }.alignItems(HorizontalAlign.Start).layoutWeight(1);

                  Button(hostAdminStrings(this.strings.language).agentSetApiKey)
                    .height(32).padding({ left: 10, right: 10 }).borderRadius(12)
                    .fontSize(scaledFont(12.5, this.store.textSizeIndex)).fontWeight(FontWeight.Medium)
                    .fontColor('#FFFFFF').backgroundColor(this.palette.control)
                    .onClick((): void => {
                      this.keyTargetProviderId = '';
                      this.keyTargetTitle = `${this.agent()!.name} · ${hostAdminStrings(this.strings.language).agentApiKeySection}`;
                      this.keyTargetEnv = this.agent()!.apiKey?.env ?? '';
                      this.showKeySheet = true;
                    });

                  if (this.agent()!.apiKey?.set) {
                    Button(hostAdminStrings(this.strings.language).agentClearApiKey)
                      .height(32).padding({ left: 10, right: 10 }).borderRadius(12)
                      .fontSize(scaledFont(12.5, this.store.textSizeIndex))
                      .fontColor(this.palette.dangerStrong).backgroundColor(this.palette.dangerTint)
                      .onClick((): void => { void this.change((): Promise<void> => this.store.clearHostAgentApiKey(this.hostId, this.agentId)); });
                  }
                }
                .padding(14).borderRadius(14).backgroundColor(this.palette.card)
                .border({ width: 0.5, color: this.palette.line }).width('100%');
              }
              .alignItems(HorizontalAlign.Start).width('100%');
            }

            // Providers section
            if (this.agent()!.providers.length > 0) {
              Column({ space: 8 }) {
                Text(hostAdminStrings(this.strings.language).agentProvidersSection)
                  .fontSize(scaledFont(12.5, this.store.textSizeIndex)).fontWeight(600)
                  .fontColor(this.palette.ink3).padding({ left: 4 });
                Column() {
                  ForEach(this.agent()!.providers, (prov: AgentProviderInfo, idx: number) => {
                    Column() {
                      if (idx > 0) Divider().color(this.palette.lineSubtle).margin({ left: 14 });
                      Row({ space: 8 }) {
                        Column({ space: 2 }) {
                          Text(prov.name).fontSize(scaledFont(14.5, this.store.textSizeIndex)).fontWeight(FontWeight.Medium).fontColor(this.palette.ink);
                          Text(prov.connected ? hostAdminStrings(this.strings.language).connected : hostAdminStrings(this.strings.language).agentApiKeyUnset)
                            .fontSize(scaledFont(12, this.store.textSizeIndex))
                            .fontColor(prov.connected ? this.palette.success : this.palette.ink3);
                        }.alignItems(HorizontalAlign.Start).layoutWeight(1);

                        if (prov.takesKey) {
                          Button(hostAdminStrings(this.strings.language).agentSetApiKey)
                            .height(30).padding({ left: 10, right: 10 }).borderRadius(12)
                            .fontSize(scaledFont(12, this.store.textSizeIndex))
                            .fontColor(this.palette.control).backgroundColor(this.palette.controlTint)
                            .onClick((): void => {
                              this.keyTargetProviderId = prov.id;
                              this.keyTargetTitle = prov.name;
                              this.keyTargetEnv = prov.apiKey?.env ?? '';
                              this.showKeySheet = true;
                            });
                        }
                      }
                      .padding({ left: 14, right: 14, top: 11, bottom: 11 }).width('100%');
                    }
                  }, (prov: AgentProviderInfo): string => `${prov.id}:${prov.connected}`);
                }
                .borderRadius(14).backgroundColor(this.palette.card)
                .border({ width: 0.5, color: this.palette.line }).width('100%');
              }
              .alignItems(HorizontalAlign.Start).width('100%');
            }

            if (this.autoCompact !== null) {
              this.AutoCompactSection();
            } else if (this.isAntigravityAgent()) {
              this.AgyAutoCompactSection();
            }

            // Harness Install / Update / Task Log / Uninstall
            Column({ space: 8 }) {
              if (this.agent()!.task !== undefined) {
                Row({ space: 8 }) {
                  if (this.agent()!.task!.status === 'running') {
                    TurnDots({ phase: 'chase', color: this.palette.control, dotGridSize: 16 });
                  }
                  Text(hostAdminStrings(this.strings.language).agentViewTaskLog)
                    .fontSize(scaledFont(14, this.store.textSizeIndex)).fontColor(this.palette.control).layoutWeight(1);
                  KettuIcon({ icon: 'chevron-right', iconSize: 14, tint: this.palette.control });
                }
                .padding(12).borderRadius(12).backgroundColor(this.palette.controlTint).width('100%')
                .onClick((): void => { this.showLogSheet = true; });
              }

              if (!this.agent()!.available && !this.agent()!.custom) {
                Button(hostAdminStrings(this.strings.language).agentInstallAction)
                  .width('100%').height(42).borderRadius(12)
                  .fontSize(scaledFont(14.5, this.store.textSizeIndex)).fontWeight(600)
                  .fontColor('#FFFFFF').backgroundColor(this.palette.control)
                  .onClick((): void => { void this.store.installHostAgentMethod(this.hostId, this.agentId); });
              } else if (this.agent()!.updateOnOwnPage) {
                Row({ space: 8 }) {
                  Button(`${agentUpdateLabel(this.agent()!, this.strings.language)} ${this.agent()!.latestVersion ?? ''}`)
                    .height(40).borderRadius(12).layoutWeight(1)
                    .fontSize(scaledFont(14, this.store.textSizeIndex)).fontWeight(600)
                    .fontColor('#FFFFFF').backgroundColor(this.palette.control)
                    .onClick((): void => { void this.store.updateHostAgent(this.hostId, this.agentId); });
                  if (this.agent()!.updateAvailable) {
                    Button(hostAdminStrings(this.strings.language).agentSkipUpdate)
                      .height(40).padding({ left: 12, right: 12 }).borderRadius(12)
                      .fontSize(scaledFont(13, this.store.textSizeIndex))
                      .fontColor(this.palette.ink2).backgroundColor(this.palette.subtle)
                      .onClick((): void => { void this.change((): Promise<void> => this.store.skipHostAgentUpdate(this.hostId, this.agentId)); });
                  }
                }.width('100%');
              }

              if (this.agent()!.added || this.agent()!.supportsUninstall) {
                if (this.confirmRemove) {
                  Row({ space: 10 }) {
                    Button(hostAdminStrings(this.strings.language).cancel)
                      .height(38).borderRadius(10).layoutWeight(1)
                      .fontColor(this.palette.ink).backgroundColor(this.palette.subtle)
                      .onClick((): void => { this.confirmRemove = false; });
                    Button(this.agent()!.added ? hostAdminStrings(this.strings.language).remove : hostAdminStrings(this.strings.language).agentUninstallAction)
                      .height(38).borderRadius(10).layoutWeight(1)
                      .fontColor('#FFFFFF').backgroundColor(this.palette.dangerStrong)
                      .onClick((): void => {
                        if (this.agent()!.added) {
                          void this.change((): Promise<void> => this.store.removeHostCustomAgent(this.hostId, this.agentId))
                            .then((removed: boolean): void => { if (removed) this.onBack(); });
                        } else {
                          void this.confirmUninstallHarness();
                        }
                      });
                  }.width('100%');
                } else {
                  Button(this.agent()!.added
                    ? hostAdminStrings(this.strings.language).agentRemoveCustom
                    : hostAdminStrings(this.strings.language).agentUninstallAction)
                    .width('100%').height(40).borderRadius(12)
                    .fontSize(scaledFont(14, this.store.textSizeIndex))
                    .fontColor(this.palette.dangerStrong).backgroundColor(this.palette.dangerTint)
                    .onClick((): void => { this.confirmRemove = true; });
                }
              }
            }
            .width('100%');
          }
        }
        .padding({ left: 16, right: 16, top: 12, bottom: 32 + this.bottomInset })
        .width('100%');
      }
      .align(Alignment.Top)
      .layoutWeight(1)
      .scrollBar(BarState.Off);

      Column().width(0).height(0).bindSheet($$this.showKeySheet, this.KeySheetModal, {
        height: SheetSize.FIT_CONTENT,
        dragBar: true,
        showClose: false,
        backgroundColor: this.palette.desk,
      });
      Column().width(0).height(0).bindSheet(this.showLogSheet && this.agent()?.task !== undefined, this.LogSheetModal, {
        height: SheetSize.LARGE,
        dragBar: true,
        showClose: false,
        backgroundColor: this.palette.desk,
        onDisappear: (): void => { this.showLogSheet = false; },
      });
    }
    .width('100%')
    .height('100%')
    .backgroundColor(this.palette.desk);
  }
}
