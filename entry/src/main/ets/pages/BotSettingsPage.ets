// 5-Tab Instant-Save Bot Settings Page — 1:1 port of Kettu for iOS BotSettingsView.swift (PRs #130, #134, #142):
// Horizontal capsule tab bar: Role | Resources | Collab | Entries | Advanced
// - Role: Avatar picker, Name/Handle/Description, ROLE.md, Agent / Model / Effort (respecting noLevels),
//   Default chat level (BotGrantLevel).
// - Resources: Unified BotGrant list (project / folder / computer / ssh) with inline level switcher
//   (Full-access confirmation), swipe Remove, + Add resource (BotAddResourceSheet).
// - Collab: BotCollab (acceptHandoffs, isPrivate, per-Bot exceptions), BotNotify (waiting / done / failed),
//   Delivery defaults note, Recent handoffs list.
// - Entries: Installed channels (1:1 & shared -> BotChannelEntryPage), Webhooks (+ New -> BotNewWebhookSheet /
//   BotWebhookSecretSheet, tap -> BotWebhookDetailPage).
// - Advanced: Limits (maxConcurrent, maxDaily, timeLimitMinutes, maxUnattendedRounds), Move home computer,
//   Pause / Resume, Export .zip, Reset default chat, Delete Bot (BotDeleteSheet).

import { common } from '@kit.AbilityKit';
import {
  BOT_DEFAULT_CHAT_LEVEL,
  BOT_GRANT_LEVELS,
  BOT_SSH_GRANT_LEVELS,
  botChannelConnectionFor,
  botChannelEffectiveMode,
  botChannelTitle,
  botGrantDisplayName,
  botGrantId,
  botGrantWithLevel,
  botGrantWithSshLevel,
  effectiveBotGrants,
  mergeBotGrants,
  sanitizeBotHandleInput,
  standardBotCollab,
  standardBotNotify,
} from '@kettu/kit';
import type {
  BotAvatar,
  BotChanges,
  BotChannelView,
  BotCollab,
  BotGrant,
  BotGrantLevel,
  BotHandoffView,
  BotLimits,
  BotNotify,
  BotSshGrantLevel,
  BotView,
  BotWebhook,
  BotWebhookSecretResult,
  ConfigChoice,
  HostSummary,
} from '@kettu/kit';
import type { AppStore } from '../state/AppStore';
import type { AgentStartOptions, LiveAgent } from '../state/LiveSessions';
import type { ThemePalette } from '../theme/Palette';
import type { AppLanguage, KettuStrings } from '../theme/Strings';
import { botStrings } from '../theme/BotStrings';
import {
  botV2Strings,
  grantLevelShort,
  grantLevelTitle,
  relativeTimeText,
  sshLevelTitle,
} from '../theme/BotV2Strings';
import type { BotSettingsTab } from '../theme/BotV2Strings';
import { MONO_FONT_FAMILY, scaledFont } from '../theme/Typography';
import { BotAddResourceSheet } from '../components/BotAddResourceSheet';
import { BotAvatarPickerSheet } from '../components/BotAvatarPickerSheet';
import { BotAvatarView } from '../components/BotAvatarView';
import { BotPluginIconTile } from '../components/BotBadges';
import { BotDeleteSheet } from '../components/BotDeleteSheet';
import {
  BotGrantLevelPill,
  BotSshLevelPill,
  saveBotExportZip,
} from '../components/BotV2Parts';
import { KettuIcon } from '../components/KettuIcon';
import { BotNewWebhookSheet, BotWebhookSecretSheet } from './BotWebhookDetailPage';

const SETTINGS_TABS: BotSettingsTab[] = ['role', 'resources', 'collab', 'entries', 'advanced'];
/** 可选防跑飞限额字段枚举，与桌面端 Bot 设置项对齐。 */
type BotLimitField = 'concurrent' | 'daily' | 'time' | 'rounds';
const CONCURRENT_LIMIT_CHOICES: number[] = [1, 2, 3, 4, 5, 6, 8, 10];
const DAILY_LIMIT_CHOICES: number[] = [10, 20, 50, 100, 200, 500];
const TIME_LIMIT_CHOICES: number[] = [15, 30, 60, 120, 240];
const UNATTENDED_ROUND_CHOICES: number[] = [5, 10, 20, 50];

@Component
export struct BotSettingsPage {
  @ObjectLink store: AppStore;
  @Prop hostId: string;
  @Prop botId: string;
  @Prop initialTab: BotSettingsTab = 'role';
  @Prop palette: ThemePalette;
  @Prop strings: KettuStrings;
  @Prop isDark: boolean = false;
  @Prop topInset: number = 0;

  onBack: () => void = () => {};
  onDeleted: () => void = () => {};
  onOpenChannel: (hostId: string, botId: string, channelKey: string) => void = () => {};
  onOpenWebhook: (hostId: string, botId: string, webhookId: string) => void = () => {};

  @State activeTab: BotSettingsTab = 'role';
  // Text drafts saved cleanly on Save button / blur
  @State nameDraft: string = '';
  @State handleDraft: string = '';
  @State descDraft: string = '';
  @State roleDraft: string = '';
  @State roleDirty: boolean = false;
  @State savingRole: boolean = false;
  @State exporting: boolean = false;
  @State movingHome: boolean = false;

  // Modals / Sheets
  @State avatarPickerOpen: boolean = false;
  @State addResourceOpen: boolean = false;
  @State deleteSheetOpen: boolean = false;
  @State newWebhookOpen: boolean = false;
  @State createdWebhookSecret: BotWebhookSecretResult | null = null;

  aboutToAppear(): void {
    this.activeTab = this.initialTab;
    this.syncDraftsFromBot();
    void this.store.refreshAgentOptions(this.hostId);
    void this.store.refreshBotTargets(this.hostId);
  }

  private lang(): AppLanguage {
    return this.strings.language;
  }

  private online(): boolean {
    return this.store.isHostConnected(this.hostId);
  }

  private bot(): BotView | undefined {
    return this.store.botById(this.hostId, this.botId);
  }

  private syncDraftsFromBot(): void {
    const b = this.bot();
    if (b === undefined) return;
    this.nameDraft = b.name;
    this.handleDraft = b.handle;
    this.descDraft = b.description;
    this.roleDraft = b.roleMarkdown;
    this.roleDirty = false;
  }

  private async patchBot(changes: BotChanges): Promise<void> {
    if (!this.online()) return;
    try {
      await this.store.updateBot(this.hostId, this.botId, changes);
    } catch (error) {
      this.store.showToast((error as Error).message, '', undefined, 'alert');
    }
  }

  private async saveRoleIdentity(): Promise<void> {
    const b = this.bot();
    if (b === undefined || !this.online() || this.savingRole) return;
    const trimmedName = this.nameDraft.trim();
    if (trimmedName.length === 0) return;
    this.savingRole = true;
    try {
      await this.store.updateBot(this.hostId, this.botId, {
        name: trimmedName,
        handle: sanitizeBotHandleInput(this.handleDraft),
        description: this.descDraft.trim(),
        roleMarkdown: this.roleDraft,
      });
      this.roleDirty = false;
      this.store.showToast(botV2Strings(this.lang()).savedToast, '', undefined, 'check-circle');
    } catch (error) {
      this.store.showToast((error as Error).message, '', undefined, 'alert');
    } finally {
      this.savingRole = false;
    }
  }

  private tabLabel(t: BotSettingsTab): string {
    const s = botV2Strings(this.lang());
    switch (t) {
      case 'role': return s.role;
      case 'resources': return s.resources;
      case 'collab': return s.collab;
      case 'entries': return s.entries;
      default: return s.advanced;
    }
  }

  private agentOptionsFor(agentId: string): AgentStartOptions | undefined {
    return (this.store.agentOptionsByHost[this.hostId] ?? [])
      .find((o: AgentStartOptions): boolean => o.agentId === agentId);
  }

  private modelChoices(bot: BotView): ConfigChoice[] {
    return this.agentOptionsFor(bot.agentId)?.config.find((c): boolean => c.category === 'model')?.choices ?? [];
  }

  private effortChoices(bot: BotView): ConfigChoice[] {
    const opt = this.agentOptionsFor(bot.agentId);
    if (opt === undefined) return [];
    const activeModel = bot.model ?? '';
    if (activeModel.length > 0 && opt.noLevels !== undefined && opt.noLevels.includes(activeModel)) {
      return [];
    }
    return opt.config.find((c): boolean => c.category === 'thought_level')?.choices ?? [];
  }

  private currentModelLabel(bot: BotView): string {
    if (bot.model === undefined || bot.model.length === 0) return botV2Strings(this.lang()).agentDefault;
    const hit = this.modelChoices(bot).find((c: ConfigChoice): boolean => c.value === bot.model);
    return hit !== undefined ? hit.name : bot.model;
  }

  private currentEffortLabel(bot: BotView): string {
    if (bot.effort === undefined || bot.effort.length === 0) return botV2Strings(this.lang()).agentDefault;
    const hit = this.effortChoices(bot).find((c: ConfigChoice): boolean => c.value === bot.effort);
    return hit !== undefined ? hit.name : bot.effort;
  }

  private grants(bot: BotView): BotGrant[] {
    return effectiveBotGrants(bot);
  }

  private updateGrantLevel(bot: BotView, grant: BotGrant, nextLevel: BotGrantLevel): void {
    const apply = (): void => {
      const targetId = botGrantId(grant);
      const next = this.grants(bot).map((g: BotGrant): BotGrant =>
        botGrantId(g) === targetId ? botGrantWithLevel(g, nextLevel) : g);
      void this.patchBot({ grants: next });
    };
    if (nextLevel === 'full') {
      const s = botV2Strings(this.lang());
      this.getUIContext().showAlertDialog({
        title: s.fullAccessConfirmTitle,
        message: s.fullAccessConfirmBody,
        primaryButton: { value: s.cancel, action: (): void => {} },
        secondaryButton: {
          value: s.grantFullAccessAction,
          fontColor: this.palette.dangerStrong,
          action: (): void => apply(),
        },
      });
      return;
    }
    apply();
  }

  private updateGrantSshLevel(bot: BotView, grant: BotGrant, nextLevel: BotSshGrantLevel): void {
    const targetId = botGrantId(grant);
    const next = this.grants(bot).map((g: BotGrant): BotGrant =>
      botGrantId(g) === targetId ? botGrantWithSshLevel(g, nextLevel) : g);
    void this.patchBot({ grants: next });
  }

  private removeGrant(bot: BotView, grant: BotGrant): void {
    const targetId = botGrantId(grant);
    const next = this.grants(bot).filter((g: BotGrant): boolean => botGrantId(g) !== targetId);
    void this.patchBot({ grants: next });
  }

  private addGrants(bot: BotView, added: BotGrant[]): void {
    const merged = mergeBotGrants(this.grants(bot), added);
    void this.patchBot({ grants: merged });
  }

  private collab(bot: BotView): BotCollab {
    return bot.collab ?? standardBotCollab();
  }

  private notify(bot: BotView): BotNotify {
    return bot.notify ?? standardBotNotify();
  }

  private updateCollab(bot: BotView, patchAccept?: boolean, patchPrivate?: boolean, patchExceptions?: string[]): void {
    const cur = this.collab(bot);
    const next: BotCollab = {
      acceptHandoffs: patchAccept !== undefined ? patchAccept : cur.acceptHandoffs,
      isPrivate: patchPrivate !== undefined ? patchPrivate : cur.isPrivate,
      exceptions: patchExceptions !== undefined ? patchExceptions : cur.exceptions.slice(),
    };
    void this.patchBot({ collab: next });
  }

  private toggleCollabException(bot: BotView, otherBotId: string): void {
    const cur = this.collab(bot).exceptions;
    const next = cur.includes(otherBotId)
      ? cur.filter((id: string): boolean => id !== otherBotId)
      : cur.concat([otherBotId]);
    this.updateCollab(bot, undefined, undefined, next);
  }

  private updateNotify(bot: BotView, waiting?: boolean, done?: boolean, failed?: boolean): void {
    const cur = this.notify(bot);
    const next: BotNotify = {
      waiting: waiting !== undefined ? waiting : cur.waiting,
      done: done !== undefined ? done : cur.done,
      failed: failed !== undefined ? failed : cur.failed,
    };
    void this.patchBot({ notify: next });
  }

  /** 读取某项可选防跑飞限额的当前值；null 表示无限制。 */
  private limitValueOf(bot: BotView, field: BotLimitField): number | null {
    switch (field) {
      case 'concurrent': return bot.limits.maxConcurrent;
      case 'daily': return bot.limits.maxDaily;
      case 'time': return bot.limits.timeLimitMinutes;
      default: return bot.limits.maxUnattendedRounds;
    }
  }

  /** 返回某项可选限额的预设档位；若当前值不在预设列表中则合并升序展示。 */
  private limitChoices(field: BotLimitField, current: number | null): number[] {
    let base: number[];
    switch (field) {
      case 'concurrent':
        base = CONCURRENT_LIMIT_CHOICES;
        break;
      case 'daily':
        base = DAILY_LIMIT_CHOICES;
        break;
      case 'time':
        base = TIME_LIMIT_CHOICES;
        break;
      default:
        base = UNATTENDED_ROUND_CHOICES;
        break;
    }
    if (current === null || base.includes(current)) {
      return base;
    }
    const merged: number[] = base.slice();
    merged.push(current);
    merged.sort((a: number, b: number): number => a - b);
    return merged;
  }

  /** 格式化可选限额值文案；null 显示「无限制 / Unlimited」。 */
  private formatLimitChoice(field: BotLimitField, value: number | null): string {
    if (value === null) {
      return botV2Strings(this.lang()).unlimitedLabel;
    }
    const zh = this.lang() === 'zh-CN';
    switch (field) {
      case 'concurrent':
        return zh ? `${value} 段` : `${value} ${value === 1 ? 'session' : 'sessions'}`;
      case 'daily':
        return zh ? `${value} 段会话` : `${value} ${value === 1 ? 'session' : 'sessions'}`;
      case 'time':
        if (value >= 60 && value % 60 === 0) {
          const hrs = value / 60;
          return zh ? `${hrs} 小时` : `${hrs} hr`;
        }
        return zh ? `${value} 分钟` : `${value} min`;
      default:
        return zh ? `${value} 轮` : `${value} ${value === 1 ? 'round' : 'rounds'}`;
    }
  }

  /** 更新单条可选限额并即时提交给宿主机；传 null 显式清空回无限制。 */
  private setLimit(bot: BotView, field: BotLimitField, value: number | null): void {
    const cur = bot.limits;
    const next: BotLimits = {
      maxConcurrent: field === 'concurrent' ? value : cur.maxConcurrent,
      maxDaily: field === 'daily' ? value : cur.maxDaily,
      timeLimitMinutes: field === 'time' ? value : cur.timeLimitMinutes,
      maxUnattendedRounds: field === 'rounds' ? value : cur.maxUnattendedRounds,
    };
    void this.patchBot({ limits: next });
  }

  private otherOnlineHosts(): HostSummary[] {
    return this.store.hosts.filter((h: HostSummary): boolean => h.id !== this.hostId && this.store.isHostConnected(h.id));
  }

  private peerBots(): BotView[] {
    return this.store.bots.filter((b: BotView): boolean => b.hostId === this.hostId && b.id !== this.botId);
  }

  private hostChannels(): BotChannelView[] {
    return this.store.botChannels.filter((c: BotChannelView): boolean => c.hostId === this.hostId);
  }

  private async exportZip(): Promise<void> {
    if (!this.online() || this.exporting) return;
    this.exporting = true;
    try {
      const res = await this.store.exportBot(this.hostId, this.botId);
      const ctx = this.getUIContext().getHostContext() as common.UIAbilityContext;
      const saved = await saveBotExportZip(ctx, res);
      if (saved.length > 0) {
        this.store.showToast(botV2Strings(this.lang()).exportedZipToast.replace('{file}', res.fileName), '', undefined, 'download');
      }
    } catch (error) {
      this.store.showToast((error as Error).message, '', undefined, 'alert');
    } finally {
      this.exporting = false;
    }
  }

  private confirmMoveHome(targetHost: HostSummary): void {
    const b = this.bot();
    if (b === undefined) return;
    const s = botV2Strings(this.lang());
    this.getUIContext().showAlertDialog({
      title: s.moveHomeConfirmTitle.replace('{name}', b.name).replace('{host}', targetHost.name),
      message: s.moveHomeConfirmBody,
      primaryButton: { value: s.cancel, action: (): void => {} },
      secondaryButton: {
        value: s.moveAction,
        fontColor: this.palette.control,
        action: (): void => { void this.performMoveHome(targetHost.id); },
      },
    });
  }

  private async performMoveHome(targetHostId: string): Promise<void> {
    if (this.movingHome) return;
    this.movingHome = true;
    try {
      await this.store.moveBotHome(this.hostId, this.botId, targetHostId);
      this.store.showToast(botV2Strings(this.lang()).movedHomeToast, '', undefined, 'check-circle');
      this.onDeleted();
    } catch (error) {
      this.store.showToast((error as Error).message, '', undefined, 'alert');
    } finally {
      this.movingHome = false;
    }
  }

  private confirmResetDefaultChat(): void {
    const b = this.bot();
    if (b === undefined) return;
    const s = botV2Strings(this.lang());
    this.getUIContext().showAlertDialog({
      title: s.resetDefaultChatTitle,
      message: s.resetDefaultChatBody.replace('{name}', b.name),
      primaryButton: { value: s.cancel, action: (): void => {} },
      secondaryButton: {
        value: s.resetAction,
        fontColor: this.palette.dangerStrong,
        action: (): void => {
          void this.store.resetBotMain(this.hostId, this.botId).then((): void => {
            this.store.showToast(s.resetDefaultChatToast, '', undefined, 'refresh');
          }).catch(() => {});
        },
      },
    });
  }

  // MARK: Menus

  @Builder
  private AgentMenu(bot: BotView) {
    Menu() {
      ForEach(this.store.hostAgentsByHost[this.hostId] ?? [], (agent: LiveAgent) => {
        MenuItem({ content: (bot.agentId === agent.id ? '✓ ' : '') + agent.name })
          .onClick((): void => {
            void this.patchBot({ agentId: agent.id, clearModel: true, clearEffort: true });
          });
      }, (a: LiveAgent): string => a.id);
    }
  }

  @Builder
  private ModelMenu(bot: BotView) {
    Menu() {
      MenuItem({ content: ((bot.model?.length ?? 0) === 0 ? '✓ ' : '') + botV2Strings(this.lang()).agentDefault })
        .onClick((): void => { void this.patchBot({ clearModel: true, clearEffort: true }); });
      ForEach(this.modelChoices(bot), (choice: ConfigChoice) => {
        MenuItem({ content: (bot.model === choice.value ? '✓ ' : '') + choice.name })
          .onClick((): void => {
            const hidesEffort = this.agentOptionsFor(bot.agentId)?.noLevels?.includes(choice.value) === true;
            void this.patchBot({
              model: choice.value,
              clearEffort: hidesEffort ? true : undefined,
            });
          });
      }, (c: ConfigChoice): string => `sm-${c.value}`);
    }
  }

  @Builder
  private EffortMenu(bot: BotView) {
    Menu() {
      MenuItem({ content: ((bot.effort?.length ?? 0) === 0 ? '✓ ' : '') + botV2Strings(this.lang()).agentDefault })
        .onClick((): void => { void this.patchBot({ clearEffort: true }); });
      ForEach(this.effortChoices(bot), (choice: ConfigChoice) => {
        MenuItem({ content: (bot.effort === choice.value ? '✓ ' : '') + choice.name })
          .onClick((): void => { void this.patchBot({ effort: choice.value }); });
      }, (c: ConfigChoice): string => `se-${c.value}`);
    }
  }

  @Builder
  private GrantLevelMenu(bot: BotView, grant: BotGrant) {
    Menu() {
      if (grant.kind === 'ssh') {
        ForEach(BOT_SSH_GRANT_LEVELS, (lvl: BotSshGrantLevel) => {
          MenuItem({ content: (grant.level === lvl ? '✓ ' : '') + sshLevelTitle(lvl, this.lang()) })
            .onClick((): void => this.updateGrantSshLevel(bot, grant, lvl));
        }, (lvl: BotSshGrantLevel): string => `gl-s-${lvl}`);
      } else {
        ForEach(BOT_GRANT_LEVELS, (lvl: BotGrantLevel) => {
          MenuItem({ content: (grant.level === lvl ? '✓ ' : '') + grantLevelTitle(lvl, this.lang()) })
            .onClick((): void => this.updateGrantLevel(bot, grant, lvl));
        }, (lvl: BotGrantLevel): string => `gl-l-${lvl}`);
      }
      MenuItemGroup() {
        MenuItem({ content: botV2Strings(this.lang()).removeAction })
          .onClick((): void => this.removeGrant(bot, grant));
      }
    }
  }

  @Builder
  private GrantSwipeRemove(bot: BotView, grant: BotGrant) {
    Row() {
      Button(botV2Strings(this.lang()).removeAction, { type: ButtonType.Normal })
        .fontSize(scaledFont(13, this.store.textSizeIndex))
        .fontWeight(FontWeight.Medium)
        .fontColor('#FFFFFF')
        .backgroundColor(this.palette.dangerStrong)
        .borderRadius(12)
        .height('100%')
        .padding({ left: 12, right: 12 })
        .onClick((): void => this.removeGrant(bot, grant));
    }
    .padding({ left: 8 })
    .height('100%');
  }

  @Builder
  private MoveHomeMenu() {
    Menu() {
      ForEach(this.otherOnlineHosts(), (h: HostSummary) => {
        MenuItem({ content: h.name })
          .onClick((): void => this.confirmMoveHome(h));
      }, (h: HostSummary): string => `mh-${h.id}`);
    }
  }

  /** 可选防跑飞限额下拉菜单：首项固定为「无限制 / Unlimited」，其后为具体档位。 */
  @Builder
  private LimitMenu(bot: BotView, field: BotLimitField) {
    Menu() {
      MenuItem({
        content: (this.limitValueOf(bot, field) === null ? '✓ ' : '') + botV2Strings(this.lang()).unlimitedLabel,
      })
        .onClick((): void => {
          if (this.online()) this.setLimit(bot, field, null);
        });
      ForEach(this.limitChoices(field, this.limitValueOf(bot, field)), (n: number) => {
        MenuItem({
          content: (this.limitValueOf(bot, field) === n ? '✓ ' : '') + this.formatLimitChoice(field, n),
        })
          .onClick((): void => {
            if (this.online()) this.setLimit(bot, field, n);
          });
      }, (n: number): string => `lim-${field}-${n}`);
    }
  }

  /** 单条可选防跑飞限额配置行：展示标题、说明与当前档位，点击展开菜单切换无限制或具体上限。 */
  @Builder
  private LimitOptionRow(bot: BotView, field: BotLimitField, label: string, hint: string) {
    Row({ space: 10 }) {
      Column({ space: 2 }) {
        Text(label)
          .fontSize(scaledFont(14, this.store.textSizeIndex))
          .fontColor(this.palette.ink);
        Text(hint)
          .fontSize(scaledFont(12, this.store.textSizeIndex))
          .fontColor(this.palette.ink3);
      }
      .layoutWeight(1)
      .alignItems(HorizontalAlign.Start);

      Row({ space: 4 }) {
        Text(this.formatLimitChoice(field, this.limitValueOf(bot, field)))
          .fontSize(scaledFont(13.5, this.store.textSizeIndex))
          .fontWeight(this.limitValueOf(bot, field) !== null ? FontWeight.Medium : FontWeight.Normal)
          .fontColor(this.limitValueOf(bot, field) !== null ? this.palette.ink : this.palette.ink3);
        KettuIcon({ icon: 'chevron-down', iconSize: 12, tint: this.palette.faint });
      }
    }
    .width('100%')
    .padding({ left: 14, right: 14, top: 12, bottom: 12 })
    .alignItems(VerticalAlign.Center)
    .enabled(this.online())
    .bindMenu((): void => { this.LimitMenu(bot, field); });
  }

  // MARK: Tab Bodies

  @Builder
  private RoleTab(bot: BotView) {
    List({ space: 10 }) {
      // Avatar + Identity
      ListItem() {
        Column({ space: 12 }) {
          Row({ space: 14 }) {
            Stack({ alignContent: Alignment.BottomEnd }) {
              BotAvatarView({
                avatar: bot.avatar,
                avatarSize: 58,
                fallbackName: bot.name,
                customImageUrl: this.store.botAvatars[`${this.hostId}/${bot.id}`] ?? '',
                palette: this.palette,
                isDark: this.isDark,
                quiet: true,
                reduceMotion: this.store.reduceMotion,
              });
              Stack({ alignContent: Alignment.Center }) {
                KettuIcon({ icon: 'edit', iconSize: 11, tint: '#FFFFFF' });
              }
              .width(22)
              .height(22)
              .borderRadius(11)
              .backgroundColor(this.palette.control);
            }
            .onClick((): void => { if (this.online()) this.avatarPickerOpen = true; });

            Column({ space: 6 }) {
              TextInput({ text: this.nameDraft, placeholder: botStrings(this.lang()).namePlaceholder })
                .fontSize(scaledFont(15, this.store.textSizeIndex))
                .fontWeight(FontWeight.Medium)
                .fontColor(this.palette.ink)
                .backgroundColor(this.palette.subtle)
                .borderRadius(10)
                .height(38)
                .onChange((v: string): void => {
                  this.nameDraft = v;
                  this.roleDirty = true;
                });

              Row({ space: 4 }) {
                Text('@')
                  .fontSize(scaledFont(13.5, this.store.textSizeIndex))
                  .fontColor(this.palette.ink3);
                TextInput({ text: this.handleDraft, placeholder: 'handle' })
                  .fontSize(scaledFont(13.5, this.store.textSizeIndex))
                  .fontFamily(MONO_FONT_FAMILY)
                  .fontColor(this.palette.ink)
                  .backgroundColor(Color.Transparent)
                  .layoutWeight(1)
                  .height(34)
                  .padding(0)
                  .onChange((v: string): void => {
                    this.handleDraft = sanitizeBotHandleInput(v);
                    this.roleDirty = true;
                  });
              }
              .width('100%')
              .padding({ left: 10, right: 10 })
              .backgroundColor(this.palette.subtle)
              .borderRadius(10);
            }
            .layoutWeight(1);
          }
          .width('100%')
          .alignItems(VerticalAlign.Center);

          TextInput({ text: this.descDraft, placeholder: botStrings(this.lang()).oneLineRolePlaceholder })
            .fontSize(scaledFont(14, this.store.textSizeIndex))
            .fontColor(this.palette.ink)
            .backgroundColor(this.palette.subtle)
            .borderRadius(10)
            .height(40)
            .onChange((v: string): void => {
              this.descDraft = v;
              this.roleDirty = true;
            });

          Column({ space: 4 }) {
            Text('ROLE.md')
              .fontSize(scaledFont(12, this.store.textSizeIndex))
              .fontFamily(MONO_FONT_FAMILY)
              .fontWeight(FontWeight.Medium)
              .fontColor(this.palette.ink3);
            TextArea({ text: this.roleDraft, placeholder: botV2Strings(this.lang()).roleMarkdownPlaceholder })
              .fontSize(scaledFont(13.5, this.store.textSizeIndex))
              .fontColor(this.palette.ink)
              .backgroundColor(this.palette.subtle)
              .borderRadius(11)
              .constraintSize({ minHeight: 110, maxHeight: 220 })
              .onChange((v: string): void => {
                this.roleDraft = v;
                this.roleDirty = true;
              });
          }
          .width('100%')
          .alignItems(HorizontalAlign.Start);

          if (this.roleDirty) {
            Button(this.savingRole ? '...' : botV2Strings(this.lang()).save, { type: ButtonType.Normal })
              .width('100%')
              .height(40)
              .fontSize(scaledFont(14, this.store.textSizeIndex))
              .fontWeight(FontWeight.Medium)
              .fontColor(this.palette.primaryInk)
              .backgroundColor(this.palette.primaryBg)
              .borderRadius(11)
              .enabled(this.online() && !this.savingRole && this.nameDraft.trim().length > 0)
              .onClick((): void => { void this.saveRoleIdentity(); });
          }
        }
        .width('100%')
        .padding(14)
        .backgroundColor(this.palette.card)
        .borderRadius(15)
        .border({ width: 0.5, color: this.palette.line });
      }

      // Agent / Model / Effort (instant-save)
      ListItem() {
        Column({ space: 0 }) {
          Row({ space: 8 }) {
            Text(botV2Strings(this.lang()).agentLabel)
              .fontSize(scaledFont(14, this.store.textSizeIndex))
              .fontColor(this.palette.ink)
              .layoutWeight(1);
            Text(this.store.agentNameForHost(this.hostId, bot.agentId))
              .fontSize(scaledFont(13.5, this.store.textSizeIndex))
              .fontColor(this.palette.ink3);
            KettuIcon({ icon: 'chevron-down', iconSize: 12, tint: this.palette.faint });
          }
          .width('100%')
          .padding({ left: 14, right: 14, top: 13, bottom: 13 })
          .bindMenu((): void => { this.AgentMenu(bot); });

          if (this.modelChoices(bot).length > 0) {
            Divider().color(this.palette.lineSubtle).strokeWidth(0.5).margin({ left: 14 });
            Row({ space: 8 }) {
              Text(botV2Strings(this.lang()).modelLabel)
                .fontSize(scaledFont(14, this.store.textSizeIndex))
                .fontColor(this.palette.ink)
                .layoutWeight(1);
              Text(this.currentModelLabel(bot))
                .fontSize(scaledFont(13.5, this.store.textSizeIndex))
                .fontColor(this.palette.ink3);
              KettuIcon({ icon: 'chevron-down', iconSize: 12, tint: this.palette.faint });
            }
            .width('100%')
            .padding({ left: 14, right: 14, top: 13, bottom: 13 })
            .bindMenu((): void => { this.ModelMenu(bot); });
          }

          if (this.effortChoices(bot).length > 0) {
            Divider().color(this.palette.lineSubtle).strokeWidth(0.5).margin({ left: 14 });
            Row({ space: 8 }) {
              Text(botV2Strings(this.lang()).effortLabel)
                .fontSize(scaledFont(14, this.store.textSizeIndex))
                .fontColor(this.palette.ink)
                .layoutWeight(1);
              Text(this.currentEffortLabel(bot))
                .fontSize(scaledFont(13.5, this.store.textSizeIndex))
                .fontColor(this.palette.ink3);
              KettuIcon({ icon: 'chevron-down', iconSize: 12, tint: this.palette.faint });
            }
            .width('100%')
            .padding({ left: 14, right: 14, top: 13, bottom: 13 })
            .bindMenu((): void => { this.EffortMenu(bot); });
          }
        }
        .width('100%')
        .backgroundColor(this.palette.card)
        .borderRadius(15)
        .border({ width: 0.5, color: this.palette.line });
      }

      // Default chat level
      ListItem() {
        Column({ space: 8 }) {
          Text(botV2Strings(this.lang()).defaultChatLevel)
            .fontSize(scaledFont(14, this.store.textSizeIndex))
            .fontWeight(FontWeight.Medium)
            .fontColor(this.palette.ink)
            .width('100%');
          Row({ space: 6 }) {
            ForEach(BOT_GRANT_LEVELS, (lvl: BotGrantLevel) => {
              Text(grantLevelShort(lvl, this.lang()))
                .layoutWeight(1)
                .textAlign(TextAlign.Center)
                .fontSize(scaledFont(12, this.store.textSizeIndex))
                .fontWeight((bot.chatLevel ?? BOT_DEFAULT_CHAT_LEVEL) === lvl ? FontWeight.Medium : FontWeight.Normal)
                .fontColor((bot.chatLevel ?? BOT_DEFAULT_CHAT_LEVEL) === lvl
                  ? (lvl === 'full' ? this.palette.dangerStrong : this.palette.primaryInk)
                  : this.palette.ink2)
                .padding({ top: 7, bottom: 7 })
                .backgroundColor((bot.chatLevel ?? BOT_DEFAULT_CHAT_LEVEL) === lvl
                  ? (lvl === 'full' ? this.palette.dangerTint : this.palette.primaryBg)
                  : this.palette.subtle)
                .borderRadius(9)
                .onClick((): void => {
                  if (lvl === 'full') {
                    const s = botV2Strings(this.lang());
                    this.getUIContext().showAlertDialog({
                      title: s.fullAccessConfirmTitle,
                      message: s.fullAccessConfirmBody,
                      primaryButton: { value: s.cancel, action: (): void => {} },
                      secondaryButton: {
                        value: s.grantFullAccessAction,
                        fontColor: this.palette.dangerStrong,
                        action: (): void => { void this.patchBot({ chatLevel: lvl }); },
                      },
                    });
                  } else {
                    void this.patchBot({ chatLevel: lvl });
                  }
                });
            }, (lvl: BotGrantLevel): string => `dcl-${lvl}`);
          }
          .width('100%');
        }
        .width('100%')
        .padding(14)
        .backgroundColor(this.palette.card)
        .borderRadius(15)
        .border({ width: 0.5, color: this.palette.line });
      }

      ListItem() { Column().height(28); }
    }
    .layoutWeight(1)
    .width('100%')
    .padding({ left: 14, right: 14, top: 8 })
    .scrollBar(BarState.Off)
    .edgeEffect(EdgeEffect.Spring);
  }

  @Builder
  private ResourcesTab(bot: BotView) {
    List({ space: 8 }) {
      ListItem() {
        Row() {
          Text(botV2Strings(this.lang()).grantedResourcesHeader)
            .fontSize(scaledFont(12, this.store.textSizeIndex))
            .fontWeight(FontWeight.Medium)
            .fontColor(this.palette.ink3)
            .layoutWeight(1);
          if (this.online()) {
            Row({ space: 4 }) {
              KettuIcon({ icon: 'plus', iconSize: 13, tint: this.palette.control });
              Text(botV2Strings(this.lang()).addResourceTitle)
                .fontSize(scaledFont(12.5, this.store.textSizeIndex))
                .fontWeight(FontWeight.Medium)
                .fontColor(this.palette.control);
            }
            .onClick((): void => { this.addResourceOpen = true; });
          }
        }
        .width('100%')
        .padding({ left: 4, right: 4, top: 4, bottom: 2 });
      }

      if (this.grants(bot).length === 0) {
        ListItem() {
          Column({ space: 10 }) {
            Text(botV2Strings(this.lang()).noResourcesGranted)
              .fontSize(scaledFont(14, this.store.textSizeIndex))
              .fontWeight(FontWeight.Medium)
              .fontColor(this.palette.ink);
            Text(botV2Strings(this.lang()).noResourcesGrantedBody.replace('{name}', bot.name))
              .fontSize(scaledFont(13, this.store.textSizeIndex))
              .fontColor(this.palette.ink3)
              .textAlign(TextAlign.Center);
            if (this.online()) {
              Button(botV2Strings(this.lang()).addResourceTitle, { type: ButtonType.Normal })
                .height(38)
                .padding({ left: 16, right: 16 })
                .fontSize(scaledFont(13.5, this.store.textSizeIndex))
                .fontWeight(FontWeight.Medium)
                .fontColor(this.palette.primaryInk)
                .backgroundColor(this.palette.primaryBg)
                .borderRadius(11)
                .onClick((): void => { this.addResourceOpen = true; });
            }
          }
          .width('100%')
          .padding(22)
          .backgroundColor(this.palette.card)
          .borderRadius(15)
          .border({ width: 0.5, color: this.palette.line });
        }
      } else {
        ForEach(this.grants(bot), (grant: BotGrant) => {
          ListItem() {
            Row({ space: 10 }) {
              KettuIcon({
                icon: grant.kind === 'ssh' ? 'terminal' : (grant.kind === 'computer' ? 'computer' : 'folder'),
                iconSize: 16,
                tint: grant.kind === 'folder' || grant.kind === 'project' ? this.palette.folder : this.palette.ink2,
              });
              Column({ space: 2 }) {
                Text(botGrantDisplayName(grant))
                  .fontSize(scaledFont(14, this.store.textSizeIndex))
                  .fontWeight(FontWeight.Medium)
                  .fontColor(this.palette.ink)
                  .maxLines(1)
                  .textOverflow({ overflow: TextOverflow.Ellipsis });
                if (grant.kind !== 'ssh' && grant.hostName !== undefined && grant.hostName.length > 0) {
                  Text(grant.hostName)
                    .fontSize(scaledFont(11.5, this.store.textSizeIndex))
                    .fontColor(this.palette.ink3);
                }
              }
              .layoutWeight(1)
              .alignItems(HorizontalAlign.Start);

              Row({ space: 4 }) {
                if (grant.kind === 'ssh') {
                  BotSshLevelPill({
                    level: grant.level,
                    palette: this.palette,
                    lang: this.lang(),
                    textSizeIndex: this.store.textSizeIndex,
                  });
                } else {
                  BotGrantLevelPill({
                    level: grant.level,
                    palette: this.palette,
                    lang: this.lang(),
                    textSizeIndex: this.store.textSizeIndex,
                  });
                }
                KettuIcon({ icon: 'chevron-down', iconSize: 11, tint: this.palette.faint });
              }
              .bindMenu((): void => { this.GrantLevelMenu(bot, grant); });
            }
            .width('100%')
            .padding({ left: 13, right: 13, top: 12, bottom: 12 })
            .backgroundColor(this.palette.card)
            .borderRadius(14)
            .border({ width: 0.5, color: this.palette.line });
          }
          .swipeAction({
            end: { builder: (): void => { this.GrantSwipeRemove(bot, grant); } },
          });
        }, (g: BotGrant): string => `${botGrantId(g)}-${g.level}`);
      }

      ListItem() { Column().height(28); }
    }
    .layoutWeight(1)
    .width('100%')
    .padding({ left: 14, right: 14, top: 8 })
    .scrollBar(BarState.Off)
    .edgeEffect(EdgeEffect.Spring);
  }

  @Builder
  private CollabTab(bot: BotView) {
    List({ space: 10 }) {
      // Bot-to-Bot collaboration
      ListItem() {
        Column({ space: 0 }) {
          Row({ space: 10 }) {
            Column({ space: 2 }) {
              Text(botV2Strings(this.lang()).acceptHandoffsLabel)
                .fontSize(scaledFont(14, this.store.textSizeIndex))
                .fontColor(this.palette.ink);
              Text(botV2Strings(this.lang()).acceptHandoffsBody)
                .fontSize(scaledFont(12, this.store.textSizeIndex))
                .fontColor(this.palette.ink3);
            }
            .layoutWeight(1)
            .alignItems(HorizontalAlign.Start);
            Toggle({ type: ToggleType.Switch, isOn: this.collab(bot).acceptHandoffs })
              .selectedColor(this.palette.control)
              .enabled(this.online())
              .onChange((v: boolean): void => this.updateCollab(bot, v, undefined, undefined));
          }
          .width('100%')
          .padding(14);

          Divider().color(this.palette.lineSubtle).strokeWidth(0.5).margin({ left: 14 });

          Row({ space: 10 }) {
            Column({ space: 2 }) {
              Text(botV2Strings(this.lang()).privateBotLabel)
                .fontSize(scaledFont(14, this.store.textSizeIndex))
                .fontColor(this.palette.ink);
              Text(botV2Strings(this.lang()).privateBotBody)
                .fontSize(scaledFont(12, this.store.textSizeIndex))
                .fontColor(this.palette.ink3);
            }
            .layoutWeight(1)
            .alignItems(HorizontalAlign.Start);
            Toggle({ type: ToggleType.Switch, isOn: this.collab(bot).isPrivate })
              .selectedColor(this.palette.control)
              .enabled(this.online())
              .onChange((v: boolean): void => this.updateCollab(bot, undefined, v, undefined));
          }
          .width('100%')
          .padding(14);

          if (this.peerBots().length > 0) {
            Divider().color(this.palette.lineSubtle).strokeWidth(0.5).margin({ left: 14 });
            Column({ space: 8 }) {
              Text(this.collab(bot).isPrivate
                ? botV2Strings(this.lang()).collabAllowExceptions
                : botV2Strings(this.lang()).collabBlockExceptions)
                .fontSize(scaledFont(12, this.store.textSizeIndex))
                .fontColor(this.palette.ink3)
                .width('100%');
              Flex({ wrap: FlexWrap.Wrap }) {
                ForEach(this.peerBots(), (peer: BotView) => {
                  Text(peer.name)
                    .fontSize(scaledFont(12.5, this.store.textSizeIndex))
                    .fontWeight(this.collab(bot).exceptions.includes(peer.id) ? FontWeight.Medium : FontWeight.Normal)
                    .fontColor(this.collab(bot).exceptions.includes(peer.id) ? this.palette.primaryInk : this.palette.ink2)
                    .padding({ left: 10, right: 10, top: 5, bottom: 5 })
                    .margin({ right: 6, bottom: 6 })
                    .backgroundColor(this.collab(bot).exceptions.includes(peer.id) ? this.palette.primaryBg : this.palette.subtle)
                    .borderRadius(999)
                    .onClick((): void => { if (this.online()) this.toggleCollabException(bot, peer.id); });
                }, (p: BotView): string => `peer-${p.id}`);
              }
              .width('100%');
            }
            .width('100%')
            .padding(14);
          }
        }
        .width('100%')
        .backgroundColor(this.palette.card)
        .borderRadius(15)
        .border({ width: 0.5, color: this.palette.line });
      }

      // Notifications
      ListItem() {
        Column({ space: 0 }) {
          Text(botV2Strings(this.lang()).notificationsHeader)
            .fontSize(scaledFont(12, this.store.textSizeIndex))
            .fontWeight(FontWeight.Medium)
            .fontColor(this.palette.ink3)
            .padding({ left: 14, right: 14, top: 12, bottom: 4 })
            .width('100%');

          Row() {
            Text(botV2Strings(this.lang()).notifyWhenWaiting)
              .fontSize(scaledFont(14, this.store.textSizeIndex))
              .fontColor(this.palette.ink)
              .layoutWeight(1);
            Toggle({ type: ToggleType.Switch, isOn: this.notify(bot).waiting })
              .selectedColor(this.palette.control)
              .enabled(this.online())
              .onChange((v: boolean): void => this.updateNotify(bot, v, undefined, undefined));
          }
          .width('100%')
          .padding({ left: 14, right: 14, top: 9, bottom: 9 });

          Divider().color(this.palette.lineSubtle).strokeWidth(0.5).margin({ left: 14 });

          Row() {
            Text(botV2Strings(this.lang()).notifyWhenDone)
              .fontSize(scaledFont(14, this.store.textSizeIndex))
              .fontColor(this.palette.ink)
              .layoutWeight(1);
            Toggle({ type: ToggleType.Switch, isOn: this.notify(bot).done })
              .selectedColor(this.palette.control)
              .enabled(this.online())
              .onChange((v: boolean): void => this.updateNotify(bot, undefined, v, undefined));
          }
          .width('100%')
          .padding({ left: 14, right: 14, top: 9, bottom: 9 });

          Divider().color(this.palette.lineSubtle).strokeWidth(0.5).margin({ left: 14 });

          Row() {
            Text(botV2Strings(this.lang()).notifyWhenFailed)
              .fontSize(scaledFont(14, this.store.textSizeIndex))
              .fontColor(this.palette.ink)
              .layoutWeight(1);
            Toggle({ type: ToggleType.Switch, isOn: this.notify(bot).failed })
              .selectedColor(this.palette.control)
              .enabled(this.online())
              .onChange((v: boolean): void => this.updateNotify(bot, undefined, undefined, v));
          }
          .width('100%')
          .padding({ left: 14, right: 14, top: 9, bottom: 11 });
        }
        .width('100%')
        .backgroundColor(this.palette.card)
        .borderRadius(15)
        .border({ width: 0.5, color: this.palette.line });
      }

      // Recent handoffs
      if ((bot.handoffs ?? []).length > 0) {
        ListItem() {
          Column({ space: 8 }) {
            Text(botV2Strings(this.lang()).recentHandoffsHeader)
              .fontSize(scaledFont(12, this.store.textSizeIndex))
              .fontWeight(FontWeight.Medium)
              .fontColor(this.palette.ink3)
              .width('100%');
            ForEach((bot.handoffs ?? []).slice(0, 10), (ho: BotHandoffView) => {
              Row({ space: 8 }) {
                Column()
                  .width(7)
                  .height(7)
                  .borderRadius(3.5)
                  .backgroundColor(ho.status === 'completed'
                    ? this.palette.ok
                    : (ho.status === 'failed' ? this.palette.dangerStrong : this.palette.online));
                Column({ space: 1 }) {
                  Text(ho.title)
                    .fontSize(scaledFont(13.5, this.store.textSizeIndex))
                    .fontColor(this.palette.ink)
                    .maxLines(1);
                  Text(relativeTimeText(ho.createdAt, this.lang()))
                    .fontSize(scaledFont(11.5, this.store.textSizeIndex))
                    .fontColor(this.palette.ink3);
                }
                .layoutWeight(1)
                .alignItems(HorizontalAlign.Start);
              }
              .width('100%');
            }, (ho: BotHandoffView): string => ho.id);
          }
          .width('100%')
          .padding(14)
          .backgroundColor(this.palette.card)
          .borderRadius(15)
          .border({ width: 0.5, color: this.palette.line });
        }
      }

      ListItem() { Column().height(28); }
    }
    .layoutWeight(1)
    .width('100%')
    .padding({ left: 14, right: 14, top: 8 })
    .scrollBar(BarState.Off)
    .edgeEffect(EdgeEffect.Spring);
  }

  @Builder
  private EntriesTab(bot: BotView) {
    List({ space: 10 }) {
      // Channels
      ListItem() {
        Text(botV2Strings(this.lang()).channelsSection)
          .fontSize(scaledFont(12, this.store.textSizeIndex))
          .fontWeight(FontWeight.Medium)
          .fontColor(this.palette.ink3)
          .padding({ left: 4, top: 4 });
      }

      if (this.hostChannels().length === 0) {
        ListItem() {
          Text(botV2Strings(this.lang()).noChannelsInstalled)
            .fontSize(scaledFont(13.5, this.store.textSizeIndex))
            .fontColor(this.palette.ink3)
            .width('100%')
            .padding(16)
            .backgroundColor(this.palette.card)
            .borderRadius(14)
            .border({ width: 0.5, color: this.palette.line });
        }
      } else {
        ForEach(this.hostChannels(), (ch: BotChannelView) => {
          ListItem() {
            Row({ space: 10 }) {
              BotPluginIconTile({
                channel: ch,
                tileSize: 34,
                radius: 9,
                palette: this.palette,
                lang: this.lang(),
                isDark: this.isDark,
              });
              Column({ space: 2 }) {
                Text(botChannelTitle(ch, this.lang()))
                  .fontSize(scaledFont(14.5, this.store.textSizeIndex))
                  .fontWeight(FontWeight.Medium)
                  .fontColor(this.palette.ink);
                Text(botChannelEffectiveMode(ch) === 'connections'
                  ? (botChannelConnectionFor(ch, bot.id)?.identity?.label ??
                    (botChannelConnectionFor(ch, bot.id) !== undefined
                      ? botV2Strings(this.lang()).channelConnectedStatus
                      : botV2Strings(this.lang()).channelNotConnectedStatus))
                  : (ch.state === 'connected'
                    ? botV2Strings(this.lang()).channelConnectedStatus
                    : botV2Strings(this.lang()).channelNotConnectedStatus))
                  .fontSize(scaledFont(12, this.store.textSizeIndex))
                  .fontColor(this.palette.ink3);
              }
              .layoutWeight(1)
              .alignItems(HorizontalAlign.Start);
              KettuIcon({ icon: 'chevron-right', iconSize: 12, tint: this.palette.faint });
            }
            .width('100%')
            .padding(12)
            .backgroundColor(this.palette.card)
            .borderRadius(14)
            .border({ width: 0.5, color: this.palette.line })
            .onClick((): void => this.onOpenChannel(this.hostId, bot.id, ch.channelKey));
          }
        }, (ch: BotChannelView): string => `ch-${ch.channelKey}-${ch.state}`);
      }

      // Webhooks
      ListItem() {
        Row() {
          Text(botV2Strings(this.lang()).webhooksHeader)
            .fontSize(scaledFont(12, this.store.textSizeIndex))
            .fontWeight(FontWeight.Medium)
            .fontColor(this.palette.ink3)
            .layoutWeight(1);
          if (this.online()) {
            Row({ space: 4 }) {
              KettuIcon({ icon: 'plus', iconSize: 13, tint: this.palette.control });
              Text(botV2Strings(this.lang()).newWebhookAction)
                .fontSize(scaledFont(12.5, this.store.textSizeIndex))
                .fontWeight(FontWeight.Medium)
                .fontColor(this.palette.control);
            }
            .onClick((): void => { this.newWebhookOpen = true; });
          }
        }
        .width('100%')
        .padding({ left: 4, right: 4, top: 8 });
      }

      if ((bot.webhooks ?? []).length === 0) {
        ListItem() {
          Text(botV2Strings(this.lang()).noWebhooksYet)
            .fontSize(scaledFont(13.5, this.store.textSizeIndex))
            .fontColor(this.palette.ink3)
            .width('100%')
            .padding(16)
            .backgroundColor(this.palette.card)
            .borderRadius(14)
            .border({ width: 0.5, color: this.palette.line });
        }
      } else {
        ForEach(bot.webhooks ?? [], (wh: BotWebhook) => {
          ListItem() {
            Row({ space: 10 }) {
              Column()
                .width(8)
                .height(8)
                .borderRadius(4)
                .backgroundColor(wh.enabled ? this.palette.online : this.palette.disabled);
              Column({ space: 2 }) {
                Text(wh.name)
                  .fontSize(scaledFont(14.5, this.store.textSizeIndex))
                  .fontWeight(FontWeight.Medium)
                  .fontColor(this.palette.ink);
                Text(`${grantLevelShort(wh.maxLevel, this.lang())}${wh.project !== undefined ? ` · ${wh.project.name}` : ''}`)
                  .fontSize(scaledFont(12, this.store.textSizeIndex))
                  .fontColor(this.palette.ink3);
              }
              .layoutWeight(1)
              .alignItems(HorizontalAlign.Start);
              KettuIcon({ icon: 'chevron-right', iconSize: 12, tint: this.palette.faint });
            }
            .width('100%')
            .padding(13)
            .backgroundColor(this.palette.card)
            .borderRadius(14)
            .border({ width: 0.5, color: this.palette.line })
            .onClick((): void => this.onOpenWebhook(this.hostId, bot.id, wh.id));
          }
        }, (wh: BotWebhook): string => `wh-${wh.id}-${wh.enabled}-${wh.name}`);
      }

      ListItem() { Column().height(28); }
    }
    .layoutWeight(1)
    .width('100%')
    .padding({ left: 14, right: 14, top: 8 })
    .scrollBar(BarState.Off)
    .edgeEffect(EdgeEffect.Spring);
  }

  @Builder
  private AdvancedTab(bot: BotView) {
    List({ space: 10 }) {
      // 可选防跑飞限额（默认全无限制，可按需切到具体档位）
      ListItem() {
        Column({ space: 0 }) {
          Text(botV2Strings(this.lang()).guardrailsAndLimits)
            .fontSize(scaledFont(12, this.store.textSizeIndex))
            .fontWeight(FontWeight.Medium)
            .fontColor(this.palette.ink3)
            .padding({ left: 14, right: 14, top: 12, bottom: 4 })
            .width('100%');

          this.LimitOptionRow(
            bot,
            'concurrent',
            botV2Strings(this.lang()).maxConcurrentLabel,
            botV2Strings(this.lang()).maxConcurrentHint,
          );
          Divider().color(this.palette.lineSubtle).strokeWidth(0.5).margin({ left: 14 });
          this.LimitOptionRow(
            bot,
            'daily',
            botV2Strings(this.lang()).maxDailyLabel,
            botV2Strings(this.lang()).maxDailyHint,
          );
          Divider().color(this.palette.lineSubtle).strokeWidth(0.5).margin({ left: 14 });
          this.LimitOptionRow(
            bot,
            'time',
            botV2Strings(this.lang()).timeLimitLabel,
            botV2Strings(this.lang()).timeLimitHint,
          );
          Divider().color(this.palette.lineSubtle).strokeWidth(0.5).margin({ left: 14 });
          this.LimitOptionRow(
            bot,
            'rounds',
            botV2Strings(this.lang()).unattendedRoundsLabel,
            botV2Strings(this.lang()).unattendedRoundsHint,
          );
        }
        .width('100%')
        .backgroundColor(this.palette.card)
        .borderRadius(15)
        .border({ width: 0.5, color: this.palette.line });
      }

      // Lifecycle actions
      ListItem() {
        Column({ space: 0 }) {
          // Pause / Resume
          Row({ space: 10 }) {
            KettuIcon({ icon: bot.paused ? 'play' : 'pause', iconSize: 16, tint: this.palette.ink2 });
            Text(bot.paused
              ? botV2Strings(this.lang()).resumeNamedBot.replace('{name}', bot.name)
              : botV2Strings(this.lang()).pauseNamedBot.replace('{name}', bot.name))
              .fontSize(scaledFont(14, this.store.textSizeIndex))
              .fontColor(this.palette.ink)
              .layoutWeight(1);
          }
          .width('100%')
          .padding(14)
          .onClick((): void => {
            if (this.online()) void this.store.setBotPaused(this.hostId, bot.id, !bot.paused).catch(() => {});
          });

          Divider().color(this.palette.lineSubtle).strokeWidth(0.5).margin({ left: 14 });

          // Export .zip
          Row({ space: 10 }) {
            KettuIcon({ icon: 'download', iconSize: 16, tint: this.palette.ink2 });
            Text(this.exporting ? '...' : botV2Strings(this.lang()).exportBotZipAction)
              .fontSize(scaledFont(14, this.store.textSizeIndex))
              .fontColor(this.palette.ink)
              .layoutWeight(1);
          }
          .width('100%')
          .padding(14)
          .onClick((): void => { void this.exportZip(); });

          if (this.otherOnlineHosts().length > 0) {
            Divider().color(this.palette.lineSubtle).strokeWidth(0.5).margin({ left: 14 });
            Row({ space: 10 }) {
              KettuIcon({ icon: 'computer', iconSize: 16, tint: this.palette.ink2 });
              Text(botV2Strings(this.lang()).moveHomeComputerAction)
                .fontSize(scaledFont(14, this.store.textSizeIndex))
                .fontColor(this.palette.ink)
                .layoutWeight(1);
              KettuIcon({ icon: 'chevron-down', iconSize: 12, tint: this.palette.faint });
            }
            .width('100%')
            .padding(14)
            .bindMenu(this.MoveHomeMenu);
          }

          Divider().color(this.palette.lineSubtle).strokeWidth(0.5).margin({ left: 14 });

          // Reset default chat
          Row({ space: 10 }) {
            KettuIcon({ icon: 'refresh', iconSize: 16, tint: this.palette.warning });
            Text(botV2Strings(this.lang()).resetDefaultChatAction)
              .fontSize(scaledFont(14, this.store.textSizeIndex))
              .fontColor(this.palette.warning)
              .layoutWeight(1);
          }
          .width('100%')
          .padding(14)
          .onClick((): void => { if (this.online()) this.confirmResetDefaultChat(); });
        }
        .width('100%')
        .backgroundColor(this.palette.card)
        .borderRadius(15)
        .border({ width: 0.5, color: this.palette.line });
      }

      // Delete Bot
      ListItem() {
        Button(botV2Strings(this.lang()).deleteNamedBotAction.replace('{name}', bot.name), { type: ButtonType.Normal })
          .width('100%')
          .height(44)
          .fontSize(scaledFont(14.5, this.store.textSizeIndex))
          .fontWeight(FontWeight.Medium)
          .fontColor(this.palette.dangerStrong)
          .backgroundColor(this.palette.dangerTint)
          .borderRadius(14)
          .enabled(this.online())
          .onClick((): void => { this.deleteSheetOpen = true; });
      }

      ListItem() { Column().height(28); }
    }
    .layoutWeight(1)
    .width('100%')
    .padding({ left: 14, right: 14, top: 8 })
    .scrollBar(BarState.Off)
    .edgeEffect(EdgeEffect.Spring);
  }

  build() {
    Stack({ alignContent: Alignment.Bottom }) {
      Column({ space: 0 }) {
        // Top bar
        Row({ space: 10 }) {
          Button() {
            KettuIcon({ icon: 'back', iconSize: 19, tint: this.palette.ink });
          }
          .type(ButtonType.Circle)
          .width(38)
          .height(38)
          .backgroundColor(this.palette.card)
          .border({ width: 0.5, color: this.palette.line })
          .onClick((): void => this.onBack());

          Column({ space: 1 }) {
            Text(botV2Strings(this.lang()).botSettings)
              .fontSize(scaledFont(16, this.store.textSizeIndex))
              .fontWeight(FontWeight.Medium)
              .fontColor(this.palette.ink);
            if (this.bot() !== undefined) {
              Text(this.bot()!.name)
                .fontSize(scaledFont(12, this.store.textSizeIndex))
                .fontColor(this.palette.ink3);
            }
          }
          .layoutWeight(1)
          .alignItems(HorizontalAlign.Start);
        }
        .width('100%')
        .padding({ left: 14, right: 14, top: Math.max(10, this.topInset + 6), bottom: 8 });

        // 5 horizontal capsule tabs
        Scroll() {
          Row({ space: 6 }) {
            ForEach(SETTINGS_TABS, (t: BotSettingsTab) => {
              Text(this.tabLabel(t))
                .fontSize(scaledFont(13, this.store.textSizeIndex))
                .fontWeight(this.activeTab === t ? FontWeight.Medium : FontWeight.Normal)
                .fontColor(this.activeTab === t ? this.palette.primaryInk : this.palette.ink2)
                .padding({ left: 13, right: 13, top: 7, bottom: 7 })
                .backgroundColor(this.activeTab === t ? this.palette.primaryBg : this.palette.card)
                .borderRadius(999)
                .border({ width: 0.5, color: this.activeTab === t ? this.palette.primaryBg : this.palette.line })
                .onClick((): void => { this.activeTab = t; });
            }, (t: BotSettingsTab): string => t);
          }
          .padding({ left: 14, right: 14, bottom: 6 });
        }
        .scrollable(ScrollDirection.Horizontal)
        .scrollBar(BarState.Off)
        .width('100%');

        if (this.bot() === undefined) {
          Column({ space: 8 }) {
            KettuIcon({ icon: 'bot', iconSize: 36, tint: this.palette.ink3 });
            Text(botStrings(this.lang()).botNotFound)
              .fontSize(scaledFont(17, this.store.textSizeIndex))
              .fontColor(this.palette.ink);
          }
          .layoutWeight(1)
          .width('100%')
          .justifyContent(FlexAlign.Center);
        } else if (this.activeTab === 'role') {
          this.RoleTab(this.bot()!);
        } else if (this.activeTab === 'resources') {
          this.ResourcesTab(this.bot()!);
        } else if (this.activeTab === 'collab') {
          this.CollabTab(this.bot()!);
        } else if (this.activeTab === 'entries') {
          this.EntriesTab(this.bot()!);
        } else {
          this.AdvancedTab(this.bot()!);
        }
      }
      .width('100%')
      .height('100%');

      if (this.avatarPickerOpen && this.bot() !== undefined) {
        BotAvatarPickerSheet({
          store: this.store,
          hostId: this.hostId,
          botId: this.botId,
          botName: this.bot()!.name,
          initialAvatar: this.bot()!.avatar,
          currentCustomImageUrl: this.store.botAvatars[`${this.hostId}/${this.botId}`] ?? '',
          palette: this.palette,
          lang: this.lang(),
          isDark: this.isDark,
          onDismiss: (): void => { this.avatarPickerOpen = false; },
          onPickAvatar: (avatar: BotAvatar): void => { void this.patchBot({ avatar }); },
          onPhotoUploaded: (): void => {},
        });
      }

      if (this.addResourceOpen && this.bot() !== undefined) {
        BotAddResourceSheet({
          store: this.store,
          hostId: this.hostId,
          existingGrants: this.grants(this.bot()!),
          palette: this.palette,
          lang: this.lang(),
          onDismiss: (): void => { this.addResourceOpen = false; },
          onAddGrants: (added: BotGrant[]): void => this.addGrants(this.bot()!, added),
        });
      }

      if (this.deleteSheetOpen && this.bot() !== undefined) {
        BotDeleteSheet({
          store: this.store,
          hostId: this.hostId,
          bot: this.bot()!,
          palette: this.palette,
          lang: this.lang(),
          onDismiss: (): void => { this.deleteSheetOpen = false; },
          onDeleted: (): void => this.onDeleted(),
        });
      }

      if (this.newWebhookOpen) {
        BotNewWebhookSheet({
          store: this.store,
          hostId: this.hostId,
          botId: this.botId,
          palette: this.palette,
          lang: this.lang(),
          onDismiss: (): void => { this.newWebhookOpen = false; },
          onCreated: (res: BotWebhookSecretResult): void => { this.createdWebhookSecret = res; },
        });
      }

      if (this.createdWebhookSecret !== null) {
        BotWebhookSecretSheet({
          url: this.createdWebhookSecret.url,
          secret: this.createdWebhookSecret.secret,
          palette: this.palette,
          lang: this.lang(),
          textSizeIndex: this.store.textSizeIndex,
          onDismiss: (): void => { this.createdWebhookSecret = null; },
          onCopied: (msg: string): void => this.store.showToast(msg, '', undefined, 'copy'),
        });
      }
    }
    .width('100%')
    .height('100%')
    .backgroundColor(this.palette.desk);
  }
}
