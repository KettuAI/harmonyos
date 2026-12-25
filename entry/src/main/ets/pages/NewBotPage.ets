// Push-style NewBotPage creation wizard — 1:1 port of Kettu for iOS NewBotPage.swift (PRs #130, #142):
// - Top bar: Back button, "New Bot" title, trailing "Examples" menu (3 BOT_EXAMPLE_SPECS templates).
// - Identity card: Tappable BotAvatarView (BotAvatarPickerSheet), Name + auto-derived @handle + summary.
// - Home computer + Agent / Model / Effort (respecting noLevels) + Default chat level.
// - Initial Resources (BotAddResourceSheet) + ROLE.md instructions.
// - Supports NewBotPrefill (from bot_change "Edit first"): after creating, confirms the pending
//   bot_change entry via answerBotChange(..., 'confirm', undefined, created.id) and navigates to BotPage.

import { LengthMetrics } from '@kit.ArkUI';
import {
  BOT_DEFAULT_CHAT_LEVEL,
  BOT_EXAMPLE_SPECS,
  botGrantDisplayName,
  botGrantId,
  defaultBotAvatar,
  mergeBotGrants,
  modelNameOnly,
  sanitizeBotHandleInput,
  standardBotLimits,
} from '@kettu/kit';
import type {
  BotAvatar,
  BotDraft,
  BotExampleSpec,
  BotGrant,
  BotGrantLevel,
  BotLimits,
  BotView,
  ConfigChoice,
  HostSummary,
  ModelWords,
  NamedModelChoice,
} from '@kettu/kit';
import type { AppStore } from '../state/AppStore';
import { friendlyErrorWords } from '../state/ErrorWords';
import type { AgentStartOptions, LiveAgent } from '../state/LiveSessions';
import type { ThemePalette } from '../theme/Palette';
import type { AppLanguage, KettuStrings } from '../theme/Strings';
import { botStrings } from '../theme/BotStrings';
import {
  botExampleDescription,
  botExampleRoleMarkdown,
  botExampleTitle,
  botV2Strings,
  deriveBotHandle,
  grantLevelShort,
} from '../theme/BotV2Strings';
import type { NewBotPrefill } from '../theme/BotV2Strings';
import { MONO_FONT_FAMILY, scaledFont } from '../theme/Typography';
import { BotAddResourceSheet } from '../components/BotAddResourceSheet';
import { BotAvatarPickerSheet } from '../components/BotAvatarPickerSheet';
import { BotAvatarView } from '../components/BotAvatarView';
import { BotMiniTag } from '../components/BotBadges';
import { BotGrantLevelPill, BotSshLevelPill } from '../components/BotV2Parts';
import { ChoiceMenu } from '../components/ChoiceMenu';
import type { ChoiceMenuItem } from '../components/ChoiceMenu';
import { KettuIcon } from '../components/KettuIcon';
import { TurnDots } from '../components/TurnDots';
import { BOTTOM_INSET_KEY } from '../entryability/EntryAbility';
import { BackArrow } from '../components/BackStep';
import { ModelMenuItem, ModelNameLine } from '../components/ComposerParts';

@Component
export struct NewBotPage {
  @ObjectLink store: AppStore;
  @Prop initialHostId: string = '';
  @Prop prefill: NewBotPrefill | null = null;
  @Prop palette: ThemePalette;
  @Prop strings: KettuStrings;
  @Prop isDark: boolean = false;
  @Prop topInset: number = 0;
  @StorageProp(BOTTOM_INSET_KEY) bottomInset: number = 0;

  onBack: () => void = () => {};
  onCreated: (hostId: string, botId: string) => void = () => {};

  @State step: 'pick' | 'form' = 'pick';
  @State hostId: string = '';
  @State name: string = '';
  @State handle: string = '';
  @State handleEditedManually: boolean = false;
  @State description: string = '';
  @State avatar: BotAvatar = defaultBotAvatar();
  @State agentId: string = '';
  @State model: string = '';
  @State effort: string = '';
  @State chatLevel: BotGrantLevel = BOT_DEFAULT_CHAT_LEVEL;
  @State grants: BotGrant[] = [];
  @State roleMarkdown: string = '';
  @State limits: BotLimits = standardBotLimits();

  @State avatarPickerOpen: boolean = false;
  @State addResourceOpen: boolean = false;
  @State creating: boolean = false;
  @State createError: string = '';

  aboutToAppear(): void {
    const hosts = this.onlineHosts();
    if (this.initialHostId.length > 0) {
      this.hostId = this.initialHostId;
    } else if (hosts.length > 0) {
      this.hostId = hosts[0].id;
    } else if (this.store.hosts.length > 0) {
      this.hostId = this.store.hosts[0].id;
    }

    if (this.prefill !== null) {
      this.step = 'form';
      this.name = this.prefill.name;
      this.handle = this.prefill.handle;
      this.handleEditedManually = this.prefill.handle.length > 0;
      this.description = this.prefill.description;
      this.avatar = this.prefill.avatar;
      this.agentId = this.prefill.agentId;
      this.model = this.prefill.model ?? '';
      this.effort = this.prefill.effort ?? '';
      this.grants = this.prefill.grants.slice();
      this.roleMarkdown = this.prefill.roleMarkdown;
      // 显式拷贝可选限额（含 null），避免共享预填对象引用
      this.limits = {
        maxConcurrent: this.prefill.limits.maxConcurrent,
        maxDaily: this.prefill.limits.maxDaily,
        timeLimitMinutes: this.prefill.limits.timeLimitMinutes,
        maxUnattendedRounds: this.prefill.limits.maxUnattendedRounds,
      };
      this.chatLevel = this.prefill.chatLevel ?? BOT_DEFAULT_CHAT_LEVEL;
    }

    if (this.hostId.length > 0) {
      this.seedDefaultAgentIfEmpty();
      void this.store.refreshAgentOptions(this.hostId);
      void this.store.refreshBotTargets(this.hostId);
    }
  }

  private lang(): AppLanguage {
    return this.strings.language;
  }

  private onlineHosts(): HostSummary[] {
    return this.store.hosts.filter((h: HostSummary): boolean => this.store.isHostConnected(h.id));
  }

  private hostAgents(): LiveAgent[] {
    return this.store.hostAgentsByHost[this.hostId] ?? [];
  }

  private seedDefaultAgentIfEmpty(): void {
    if (this.agentId.length > 0) return;
    const def = this.store.defaultStartAgentForHost(this.hostId);
    if (def !== undefined) {
      this.agentId = def.id;
    } else if (this.hostAgents().length > 0) {
      this.agentId = this.hostAgents()[0].id;
    }
  }

  private applyExample(spec: BotExampleSpec): void {
    this.name = botExampleTitle(spec.id, this.lang());
    this.handle = spec.defaultHandle;
    this.handleEditedManually = true;
    this.description = botExampleDescription(spec.id, this.lang());
    this.avatar = spec.avatar;
    this.chatLevel = spec.defaultChatLevel;
    this.limits = {
      maxConcurrent: spec.limits.maxConcurrent,
      maxDaily: spec.limits.maxDaily,
      timeLimitMinutes: spec.limits.timeLimitMinutes,
      maxUnattendedRounds: spec.limits.maxUnattendedRounds,
    };
    this.roleMarkdown = botExampleRoleMarkdown(spec.id, this.lang());
    this.step = 'form';
  }

  private startBlank(): void {
    this.name = '';
    this.handle = '';
    this.handleEditedManually = false;
    this.description = '';
    this.avatar = defaultBotAvatar();
    this.chatLevel = BOT_DEFAULT_CHAT_LEVEL;
    this.limits = standardBotLimits();
    this.roleMarkdown = '';
    this.step = 'form';
  }

  private agentOpt(): AgentStartOptions | undefined {
    return (this.store.agentOptionsByHost[this.hostId] ?? [])
      .find((o: AgentStartOptions): boolean => o.agentId === this.agentId);
  }

  private modelChoices(): ConfigChoice[] {
    return this.agentOpt()?.config.find((c): boolean => c.category === 'model')?.choices ?? [];
  }

  private effortChoices(): ConfigChoice[] {
    const opt = this.agentOpt();
    if (opt === undefined) return [];
    if (this.model.length > 0 && opt.noLevels !== undefined && opt.noLevels.includes(this.model)) {
      return [];
    }
    return opt.config.find((c): boolean => c.category === 'thought_level')?.choices ?? [];
  }

  private currentModelWords(): ModelWords {
    if (this.model.length === 0) return modelNameOnly(botV2Strings(this.lang()).agentDefault);
    return this.store.modelWordsFor(this.hostId, this.agentId, this.model);
  }

  private currentEffortLabel(): string {
    if (this.effort.length === 0) return botV2Strings(this.lang()).agentDefault;
    const hit = this.effortChoices().find((c: ConfigChoice): boolean => c.value === this.effort);
    return hit !== undefined ? hit.name : this.effort;
  }

  private canCreate(): boolean {
    return !this.creating &&
      this.hostId.length > 0 &&
      this.store.isHostConnected(this.hostId) &&
      this.name.trim().length > 0 &&
      this.agentId.length > 0;
  }

  private async submitCreate(): Promise<void> {
    if (!this.canCreate()) return;
    this.creating = true;
    this.createError = '';
    try {
      const draft: BotDraft = {
        name: this.name.trim(),
        handle: sanitizeBotHandleInput(this.handle.length > 0 ? this.handle : deriveBotHandle(this.name)),
        description: this.description.trim(),
        avatar: this.avatar,
        agentId: this.agentId,
        model: this.model.length > 0 ? this.model : undefined,
        effort: this.effort.length > 0 && this.effortChoices().length > 0 ? this.effort : undefined,
        grants: this.grants,
        limits: this.limits,
        roleMarkdown: this.roleMarkdown,
        chatLevel: this.chatLevel,
      };
      const created: BotView = await this.store.createBot(this.hostId, draft);
      if (this.prefill !== null && this.prefill.sourceSessionId !== undefined && this.prefill.sourceEntryId !== undefined) {
        try {
          await this.store.answerBotChange(
            this.prefill.sourceSessionId,
            this.prefill.sourceEntryId,
            'confirm',
            undefined,
            created.id,
          );
        } catch { /* host may have already settled */ }
      }
      this.onCreated(this.hostId, created.id);
    } catch (error) {
      this.createError = friendlyErrorWords(error, this.lang());
    } finally {
      this.creating = false;
    }
  }

  @Builder
  private ExamplesMenu() {
    Menu() {
      ForEach(BOT_EXAMPLE_SPECS, (spec: BotExampleSpec) => {
        MenuItem({ content: botExampleTitle(spec.id, this.lang()) })
          .onClick((): void => this.applyExample(spec));
      }, (s: BotExampleSpec): string => s.id);
    }
  }

  private hostMenuItems(): ChoiceMenuItem[] {
    return this.onlineHosts().map((h: HostSummary): ChoiceMenuItem => ({
      key: `nh-${h.id}`,
      label: h.name,
      selected: this.hostId === h.id,
      action: (): void => {
        this.hostId = h.id;
        this.agentId = '';
        this.model = '';
        this.effort = '';
        this.seedDefaultAgentIfEmpty();
        void this.store.refreshAgentOptions(h.id);
        void this.store.refreshBotTargets(h.id);
      },
    }));
  }

  @Builder
  private HostMenu() {
    ChoiceMenu({ items: this.hostMenuItems(), lang: this.lang() });
  }

  private agentMenuItems(): ChoiceMenuItem[] {
    return this.hostAgents().map((a: LiveAgent): ChoiceMenuItem => ({
      key: `na-${a.id}`,
      label: a.name,
      selected: this.agentId === a.id,
      action: (): void => {
        this.agentId = a.id;
        this.model = '';
        this.effort = '';
      },
    }));
  }

  @Builder
  private AgentMenu() {
    ChoiceMenu({ items: this.agentMenuItems(), lang: this.lang() });
  }

  @Builder
  private ModelMenu() {
    Menu() {
      MenuItem(ModelMenuItem('', modelNameOnly(botV2Strings(this.lang()).agentDefault),
        this.model.length === 0, this.palette))
        .onClick((): void => {
          this.model = '';
          this.effort = '';
        });
      ForEach(this.store.startModelWords(this.hostId, this.agentId), (c: NamedModelChoice) => {
        MenuItem(ModelMenuItem('', c.words, this.model === c.value, this.palette))
          .onClick((): void => {
            this.model = c.value;
            if (this.agentOpt()?.noLevels?.includes(c.value) === true) {
              this.effort = '';
            }
          });
      }, (c: NamedModelChoice): string => `nm-${c.value}`);
    }
  }

  private effortMenuItems(): ChoiceMenuItem[] {
    const items: ChoiceMenuItem[] = [{
      key: 'ne-default',
      label: botV2Strings(this.lang()).agentDefault,
      selected: this.effort.length === 0,
      action: (): void => { this.effort = ''; },
    }];
    const choices = this.effortChoices();
    for (let i = 0; i < choices.length; i++) {
      const c = choices[i];
      items.push({
        key: `ne-${c.value}`,
        label: c.name,
        selected: this.effort === c.value,
        action: (): void => { this.effort = c.value; },
      });
    }
    return items;
  }

  @Builder
  private EffortMenu() {
    ChoiceMenu({ items: this.effortMenuItems(), lang: this.lang() });
  }

  build() {
    Stack({ alignContent: Alignment.Bottom }) {
      Column({ space: 0 }) {
        // Top bar
        Row({ space: 10 }) {
          if (this.step === 'form' && this.prefill === null) {
            Row({ space: 4 }) {
              BackArrow({ iconSize: 16, tint: this.palette.ink, onBack: (): void => { this.step = 'pick'; } });
              Text(botV2Strings(this.lang()).templatesBackLabel)
                .fontSize(scaledFont(13.5, this.store.textSizeIndex))
                .fontWeight(FontWeight.Medium)
                .fontColor(this.palette.ink);
            }
            .height(36)
            .padding({ left: 10, right: 12 })
            .backgroundColor(this.palette.card)
            .borderRadius(18)
            .border({ width: 0.5, color: this.palette.line })
            .onClick((): void => { this.step = 'pick'; });
          } else {
            Button() {
              BackArrow({ iconSize: 19, tint: this.palette.ink, onBack: (): void => this.onBack() });
            }
            .type(ButtonType.Circle)
            .width(38)
            .height(38)
            .backgroundColor(this.palette.card)
            .border({ width: 0.5, color: this.palette.line })
            .onClick((): void => this.onBack());
          }

          Text(botStrings(this.lang()).newBot)
            .fontSize(scaledFont(16.5, this.store.textSizeIndex))
            .fontWeight(FontWeight.Medium)
            .fontColor(this.palette.ink)
            .layoutWeight(1);

          if (this.step === 'form') {
            Button({ type: ButtonType.Normal }) {
              Row({ space: 5 }) {
                if (this.creating) {
                  TurnDots({ phase: 'chase', color: this.palette.primaryInk, dotGridSize: 12, reduceMotion: this.store.reduceMotion });
                }
                Text(botStrings(this.lang()).createAction)
                  .fontSize(scaledFont(13.5, this.store.textSizeIndex))
                  .fontWeight(FontWeight.Medium)
                  .fontColor(this.palette.primaryInk);
              }
            }
            .height(34)
            .padding({ left: 14, right: 14 })
            .backgroundColor(this.palette.primaryBg)
            .borderRadius(999)
            .enabled(this.canCreate())
            .opacity(this.canCreate() ? 1 : 0.45)
            .onClick((): void => { void this.submitCreate(); });
          }
        }
        .width('100%')
        .padding({ left: 14, right: 14, top: Math.max(10, this.topInset + 6), bottom: 8 })
        .alignItems(VerticalAlign.Center);

        if (this.step === 'pick') {
          // Step 1: Lives on + 3 Template cards + Start blank
          List({ space: 10 }) {
            ListItem() {
              Row({ space: 8 }) {
                KettuIcon({ icon: 'computer', iconSize: 16, tint: this.palette.ink2 });
                Text(botV2Strings(this.lang()).livesOn)
                  .fontSize(scaledFont(14, this.store.textSizeIndex))
                  .fontColor(this.palette.ink);
                Text(this.store.hostById(this.hostId)?.name ?? this.hostId)
                  .fontSize(scaledFont(13.5, this.store.textSizeIndex))
                  .fontColor(this.palette.ink3)
                  .textAlign(TextAlign.End)
                  .maxLines(1)
                  .textOverflow({ overflow: TextOverflow.Ellipsis })
                  .layoutWeight(1);
                KettuIcon({ icon: 'chevron-down', iconSize: 12, tint: this.palette.faint });
              }
              .width('100%')
              .padding({ left: 14, right: 14, top: 13, bottom: 13 })
              .backgroundColor(this.palette.card)
              .borderRadius(15)
              .border({ width: 0.5, color: this.palette.line })
              .bindMenu(this.HostMenu);
            }

            ListItem() {
              Text(botStrings(this.lang()).startFromTemplate)
                .fontSize(scaledFont(12.5, this.store.textSizeIndex))
                .fontWeight(FontWeight.Medium)
                .fontColor(this.palette.ink3)
                .padding({ left: 4, top: 4 });
            }

            ForEach(BOT_EXAMPLE_SPECS, (spec: BotExampleSpec) => {
              ListItem() {
                Row({ space: 12 }) {
                  BotAvatarView({
                    avatar: spec.avatar,
                    avatarSize: 44,
                    fallbackName: botExampleTitle(spec.id, this.lang()),
                    palette: this.palette,
                    isDark: this.isDark,
                    quiet: true,
                    reduceMotion: this.store.reduceMotion,
                  });
                  Column({ space: 4 }) {
                    Text(botExampleTitle(spec.id, this.lang()))
                      .fontSize(scaledFont(15, this.store.textSizeIndex))
                      .fontWeight(FontWeight.Medium)
                      .fontColor(this.palette.ink);
                    Text(botExampleDescription(spec.id, this.lang()))
                      .fontSize(scaledFont(12.5, this.store.textSizeIndex))
                      .fontColor(this.palette.ink3)
                      .maxLines(2)
                      .textOverflow({ overflow: TextOverflow.Ellipsis });
                    Row({ space: 6 }) {
                      BotMiniTag({
                        text: grantLevelShort(spec.defaultChatLevel, this.lang()),
                        palette: this.palette,
                        textSizeIndex: this.store.textSizeIndex,
                      });
                      BotMiniTag({
                        text: `@${spec.defaultHandle}`,
                        palette: this.palette,
                        textSizeIndex: this.store.textSizeIndex,
                      });
                    }
                    .margin({ top: 2 });
                  }
                  .layoutWeight(1)
                  .alignItems(HorizontalAlign.Start);

                  KettuIcon({ icon: 'chevron-right', iconSize: 12, tint: this.palette.faint });
                }
                .width('100%')
                .padding(14)
                .backgroundColor(this.palette.card)
                .borderRadius(15)
                .border({ width: 0.5, color: this.palette.line })
                .alignItems(VerticalAlign.Center)
                .onClick((): void => this.applyExample(spec));
              }
            }, (spec: BotExampleSpec): string => `tpl-${spec.id}`);

            ListItem() {
              Button({ type: ButtonType.Normal }) {
                Row({ space: 6 }) {
                  KettuIcon({ icon: 'plus', iconSize: 15, tint: this.palette.ink });
                  Text(botV2Strings(this.lang()).startBlankAction)
                    .fontSize(scaledFont(14.5, this.store.textSizeIndex))
                    .fontWeight(FontWeight.Medium)
                    .fontColor(this.palette.ink);
                }
              }
              .width('100%')
              .height(46)
              .backgroundColor(this.palette.card)
              .borderRadius(14)
              .border({ width: 0.5, color: this.palette.line })
              .margin({ top: 4 })
              .onClick((): void => this.startBlank());
            }

            ListItem() { Column().height(28 + this.bottomInset); }
          }
          .layoutWeight(1)
          .width('100%')
          .padding({ left: 14, right: 14 })
          .scrollBar(BarState.Off)
          .edgeEffect(EdgeEffect.Spring);
        } else {
        List({ space: 10 }) {
          // Identity card
          ListItem() {
            Column({ space: 12 }) {
              Row({ space: 14 }) {
                Stack({ alignContent: Alignment.BottomEnd }) {
                  BotAvatarView({
                    avatar: this.avatar,
                    avatarSize: 58,
                    fallbackName: this.name || 'Bot',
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
                .onClick((): void => { this.avatarPickerOpen = true; });

                Column({ space: 6 }) {
                  TextInput({ text: this.name, placeholder: botStrings(this.lang()).namePlaceholder })
                    .fontSize(scaledFont(15, this.store.textSizeIndex))
                    .fontWeight(FontWeight.Medium)
                    .fontColor(this.palette.ink)
                    .backgroundColor(this.palette.subtle)
                    .borderRadius(10)
                    .height(38)
                    .onChange((v: string): void => {
                      this.name = v;
                      if (!this.handleEditedManually) {
                        this.handle = deriveBotHandle(v);
                      }
                    });

                  Row({ space: 4 }) {
                    Text('@')
                      .fontSize(scaledFont(13.5, this.store.textSizeIndex))
                      .fontColor(this.palette.ink3);
                    TextInput({ text: this.handle, placeholder: 'handle' })
                      .fontSize(scaledFont(13.5, this.store.textSizeIndex))
                      .fontFamily(MONO_FONT_FAMILY)
                      .fontColor(this.palette.ink)
                      .backgroundColor(Color.Transparent)
                      .layoutWeight(1)
                      .height(34)
                      .padding(0)
                      .onChange((v: string): void => {
                        this.handle = sanitizeBotHandleInput(v);
                        this.handleEditedManually = true;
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

              TextInput({ text: this.description, placeholder: botStrings(this.lang()).oneLineRolePlaceholder })
                .fontSize(scaledFont(14, this.store.textSizeIndex))
                .fontColor(this.palette.ink)
                .backgroundColor(this.palette.subtle)
                .borderRadius(10)
                .height(40)
                .onChange((v: string): void => { this.description = v; });
            }
            .width('100%')
            .padding(14)
            .backgroundColor(this.palette.card)
            .borderRadius(15)
            .border({ width: 0.5, color: this.palette.line });
          }

          // Home computer + Agent / Model / Effort
          ListItem() {
            Column({ space: 0 }) {
              Row({ space: 8 }) {
                Text(botV2Strings(this.lang()).homeComputerLabel)
                  .fontSize(scaledFont(14, this.store.textSizeIndex))
                  .fontColor(this.palette.ink);
                Text(this.store.hostById(this.hostId)?.name ?? this.hostId)
                  .fontSize(scaledFont(13.5, this.store.textSizeIndex))
                  .fontColor(this.palette.ink3)
                  .textAlign(TextAlign.End)
                  .maxLines(1)
                  .textOverflow({ overflow: TextOverflow.Ellipsis })
                  .layoutWeight(1);
                KettuIcon({ icon: 'chevron-down', iconSize: 12, tint: this.palette.faint });
              }
              .width('100%')
              .padding({ left: 14, right: 14, top: 13, bottom: 13 })
              .bindMenu(this.HostMenu);

              Divider().color(this.palette.lineSubtle).strokeWidth(0.5).margin({ left: 14 });

              Row({ space: 8 }) {
                Text(botV2Strings(this.lang()).agentLabel)
                  .fontSize(scaledFont(14, this.store.textSizeIndex))
                  .fontColor(this.palette.ink);
                Text(this.store.agentNameForHost(this.hostId, this.agentId))
                  .fontSize(scaledFont(13.5, this.store.textSizeIndex))
                  .fontColor(this.palette.ink3)
                  .textAlign(TextAlign.End)
                  .maxLines(1)
                  .textOverflow({ overflow: TextOverflow.Ellipsis })
                  .layoutWeight(1);
                KettuIcon({ icon: 'chevron-down', iconSize: 12, tint: this.palette.faint });
              }
              .width('100%')
              .padding({ left: 14, right: 14, top: 13, bottom: 13 })
              .bindMenu(this.AgentMenu);

              if (this.modelChoices().length > 0) {
                Divider().color(this.palette.lineSubtle).strokeWidth(0.5).margin({ left: 14 });
                Flex({ alignItems: ItemAlign.Center, space: { main: LengthMetrics.vp(8) } }) {
                  Text(botV2Strings(this.lang()).modelLabel)
                    .fontSize(scaledFont(14, this.store.textSizeIndex))
                    .fontColor(this.palette.ink)
                    .flexGrow(1)
                    .flexShrink(0);
                  ModelNameLine({
                    words: this.currentModelWords(),
                    textSize: scaledFont(13.5, this.store.textSizeIndex),
                    nameColor: this.palette.ink2,
                    originColor: this.palette.ink3,
                  }).flexShrink(1);
                  KettuIcon({ icon: 'chevron-down', iconSize: 12, tint: this.palette.faint }).flexShrink(0);
                }
                .width('100%')
                .padding({ left: 14, right: 14, top: 13, bottom: 13 })
                .bindMenu(this.ModelMenu);
              }

              if (this.effortChoices().length > 0) {
                Divider().color(this.palette.lineSubtle).strokeWidth(0.5).margin({ left: 14 });
                Row({ space: 8 }) {
                  Text(botV2Strings(this.lang()).effortLabel)
                    .fontSize(scaledFont(14, this.store.textSizeIndex))
                    .fontColor(this.palette.ink);
                  Text(this.currentEffortLabel())
                    .fontSize(scaledFont(13.5, this.store.textSizeIndex))
                    .fontColor(this.palette.ink3)
                    .textAlign(TextAlign.End)
                    .maxLines(1)
                    .textOverflow({ overflow: TextOverflow.Ellipsis })
                    .layoutWeight(1);
                  KettuIcon({ icon: 'chevron-down', iconSize: 12, tint: this.palette.faint });
                }
                .width('100%')
                .padding({ left: 14, right: 14, top: 13, bottom: 13 })
                .bindMenu(this.EffortMenu);
              }
            }
            .width('100%')
            .backgroundColor(this.palette.card)
            .borderRadius(15)
            .border({ width: 0.5, color: this.palette.line });
          }

          // Initial resources
          ListItem() {
            Column({ space: 8 }) {
              Row() {
                Text(botV2Strings(this.lang()).resources)
                  .fontSize(scaledFont(14, this.store.textSizeIndex))
                  .fontWeight(FontWeight.Medium)
                  .fontColor(this.palette.ink)
                  .layoutWeight(1);
                Row({ space: 4 }) {
                  KettuIcon({ icon: 'plus', iconSize: 13, tint: this.palette.control });
                  Text(botV2Strings(this.lang()).addAction)
                    .fontSize(scaledFont(13, this.store.textSizeIndex))
                    .fontWeight(FontWeight.Medium)
                    .fontColor(this.palette.control);
                }
                .onClick((): void => { this.addResourceOpen = true; });
              }
              .width('100%');

              if (this.grants.length === 0) {
                Text(botV2Strings(this.lang()).newBotResourcesOptional)
                  .fontSize(scaledFont(12.5, this.store.textSizeIndex))
                  .fontColor(this.palette.ink3)
                  .width('100%');
              } else {
                ForEach(this.grants, (g: BotGrant) => {
                  Row({ space: 8 }) {
                    KettuIcon({
                      icon: g.kind === 'mcp_tool'
                        ? 'mcp'
                        : (g.kind === 'ssh' ? 'terminal' : (g.kind === 'computer' ? 'computer' : 'folder')),
                      iconSize: 14,
                      tint: this.palette.ink2,
                    });
                    Text(botGrantDisplayName(g))
                      .fontSize(scaledFont(13.5, this.store.textSizeIndex))
                      .fontColor(this.palette.ink)
                      .maxLines(1)
                      .textOverflow({ overflow: TextOverflow.Ellipsis })
                      .layoutWeight(1);
                    if (g.kind === 'mcp_tool') {
                      Text(botV2Strings(this.lang()).alwaysAllowedBadge)
                        .fontSize(scaledFont(10.5, this.store.textSizeIndex))
                        .fontWeight(FontWeight.Medium)
                        .fontColor(this.palette.control)
                        .padding({ left: 6, right: 6, top: 2, bottom: 2 })
                        .backgroundColor(this.palette.controlTint)
                        .borderRadius(999);
                    } else if (g.kind === 'ssh') {
                      BotSshLevelPill({
                        level: g.level,
                        palette: this.palette,
                        lang: this.lang(),
                        textSizeIndex: this.store.textSizeIndex,
                      });
                    } else {
                      BotGrantLevelPill({
                        level: g.level,
                        palette: this.palette,
                        lang: this.lang(),
                        textSizeIndex: this.store.textSizeIndex,
                      });
                    }
                    Stack({ alignContent: Alignment.Center }) {
                      KettuIcon({ icon: 'close', iconSize: 12, tint: this.palette.ink3 });
                    }
                    .width(24)
                    .height(24)
                    .onClick((): void => {
                      const gid = botGrantId(g);
                      this.grants = this.grants.filter((x: BotGrant): boolean => botGrantId(x) !== gid);
                    });
                  }
                  .width('100%')
                  .padding({ top: 4, bottom: 4 });
                }, (g: BotGrant): string => `ng-${botGrantId(g)}`);
              }
            }
            .width('100%')
            .padding(14)
            .backgroundColor(this.palette.card)
            .borderRadius(15)
            .border({ width: 0.5, color: this.palette.line });
          }

          // ROLE.md
          ListItem() {
            Column({ space: 6 }) {
              Text('ROLE.md')
                .fontSize(scaledFont(12, this.store.textSizeIndex))
                .fontFamily(MONO_FONT_FAMILY)
                .fontWeight(FontWeight.Medium)
                .fontColor(this.palette.ink3);
              TextArea({ text: this.roleMarkdown, placeholder: botV2Strings(this.lang()).roleMarkdownPlaceholder })
                .fontSize(scaledFont(13.5, this.store.textSizeIndex))
                .fontColor(this.palette.ink)
                .backgroundColor(this.palette.subtle)
                .borderRadius(11)
                .constraintSize({ minHeight: 110, maxHeight: 220 })
                .onChange((v: string): void => { this.roleMarkdown = v; });
            }
            .width('100%')
            .alignItems(HorizontalAlign.Start)
            .padding(14)
            .backgroundColor(this.palette.card)
            .borderRadius(15)
            .border({ width: 0.5, color: this.palette.line });
          }

          if (this.createError.length > 0) {
            ListItem() {
              Text(this.createError)
                .fontSize(scaledFont(12.5, this.store.textSizeIndex))
                .fontColor(this.palette.danger)
                .padding(12)
                .width('100%')
                .backgroundColor(this.palette.dangerTint)
                .borderRadius(12);
            }
          }

          ListItem() {
            Button({ type: ButtonType.Normal }) {
              Row({ space: 6 }) {
                if (this.creating) {
                  TurnDots({ phase: 'chase', color: this.palette.primaryInk, dotGridSize: 13, reduceMotion: this.store.reduceMotion });
                }
                Text(botStrings(this.lang()).createAction)
                  .fontSize(scaledFont(15, this.store.textSizeIndex))
                  .fontWeight(FontWeight.Medium)
                  .fontColor(this.palette.primaryInk);
              }
            }
            .width('100%')
            .height(46)
            .backgroundColor(this.palette.primaryBg)
            .borderRadius(14)
            .enabled(this.canCreate())
            .opacity(this.canCreate() ? 1 : 0.45)
            .onClick((): void => { void this.submitCreate(); });
          }

          ListItem() { Column().height(28 + this.bottomInset); }
        }
        .layoutWeight(1)
        .width('100%')
        .padding({ left: 14, right: 14 })
        .scrollBar(BarState.Off)
        .edgeEffect(EdgeEffect.Spring);
        }
      }
      .width('100%')
      .height('100%');

      if (this.avatarPickerOpen) {
        BotAvatarPickerSheet({
          store: this.store,
          hostId: this.hostId,
          botId: '',
          botName: this.name || 'Bot',
          initialAvatar: this.avatar,
          palette: this.palette,
          lang: this.lang(),
          isDark: this.isDark,
          onDismiss: (): void => { this.avatarPickerOpen = false; },
          onPickAvatar: (av: BotAvatar): void => { this.avatar = av; },
          onPhotoUploaded: (): void => {},
        });
      }

      if (this.addResourceOpen && this.hostId.length > 0) {
        BotAddResourceSheet({
          store: this.store,
          hostId: this.hostId,
          existingGrants: this.grants,
          palette: this.palette,
          lang: this.lang(),
          onDismiss: (): void => { this.addResourceOpen = false; },
          onAddGrants: (added: BotGrant[]): void => {
            this.grants = mergeBotGrants(this.grants, added);
          },
        });
      }
    }
    .width('100%')
    .height('100%')
    .backgroundColor(this.palette.desk);
  }
}
