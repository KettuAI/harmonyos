// Host General Settings Page (1:1 port of GeneralSettingsPage.swift):
// - Prompt suggestions, session titles and Workflows toggles
// - Default agent
// - When idle sessions let their agent go (`sessions.idleRelease` says the rule in force)
// - Shell and the folder worktrees go to
// - Whether Kettu's cloud features are on, which only the computer itself changes

import {
  DEFAULT_IDLE_COMPACT_LEAD_MINUTES,
  DEFAULT_IDLE_COMPACT_MIN_PERCENT,
  IDLE_COMPACT_LEAD_MINUTES,
  IDLE_COMPACT_MIN_PERCENTS,
} from '@kettu/kit';
import type { HostSettings, IdleReleaseRule, IdleReleaseState, RichAgentStatus } from '@kettu/kit';
import type { AppStore } from '../state/AppStore';
import { friendlyErrorWords } from '../state/ErrorWords';
import type { ThemePalette } from '../theme/Palette';
import { providersThemesStrings } from '../theme/ProvidersThemesStrings';
import type { KettuStrings } from '../theme/Strings';
import { hostAdminStrings } from '../theme/HostAdminStrings';
import { MONO_FONT_FAMILY, scaledFont } from '../theme/Typography';
import { PageTitleBar } from '../components/PageTitleBar';
import { SettingChoices } from '../components/SettingChoices';
import type { SettingChoice } from '../components/SettingChoices';
import { SettingSwitch } from '../components/SettingSwitch';
import { showAppToast } from '../components/ToastOverlay';
import { BOTTOM_INSET_KEY } from '../entryability/EntryAbility';

@Component
export struct HostGeneralSettingsPage {
  @StorageProp(BOTTOM_INSET_KEY) bottomInset: number = 0;
  @ObjectLink store: AppStore;
  @Prop hostId: string = '';
  @Prop palette: ThemePalette;
  @Prop isDark: boolean = false;
  @Prop strings: KettuStrings;
  onBack: () => void = () => {};

  @State shellPathDraft: string = '';
  @State worktreeDirDraft: string = '';
  @State idleState: IdleReleaseState | null = null;
  @State saving: boolean = false;
  /** Why the computer did not take a field, shown under it until the next Save. */
  @State shellProblem: string = '';
  @State worktreeProblem: string = '';

  aboutToAppear(): void {
    void this.load();
  }

  private async load(): Promise<void> {
    await this.store.loadHostAdminCore(this.hostId);
    const st = this.settings();
    if (st !== undefined) {
      this.shellPathDraft = st.terminal.shellPath;
      this.worktreeDirDraft = st.git.worktreeRoot;
    }
    await this.loadIdleRule();
  }

  private async loadIdleRule(): Promise<void> {
    try {
      this.idleState = await this.store.fetchIdleRelease(this.hostId) ?? null;
    } catch {
      // Computers without it show only the choice.
    }
  }

  private settings(): HostSettings | undefined {
    const _rev = this.store.hostAdminRevision;
    void _rev;
    return this.store.hostSettingsByHost[this.hostId];
  }

  private enabledAgents(): RichAgentStatus[] {
    const _rev = this.store.hostAdminRevision;
    void _rev;
    const all = this.store.hostRichAgentsByHost[this.hostId] ?? [];
    const out: RichAgentStatus[] = [];
    for (let i = 0; i < all.length; i++) {
      if (all[i].enabled) out.push(all[i]);
    }
    return out;
  }

  /** Beside the agents: asking, and on computers that know it, the one used last. */
  private defaultAgentChoices(): SettingChoice[] {
    const choices: SettingChoice[] = [
      { value: 'ask', label: providersThemesStrings(this.strings.language).askEachTimeLabel },
    ];
    if (this.settings()?.general.defaultAgentUnset !== undefined) {
      choices.push({ value: 'last', label: hostAdminStrings(this.strings.language).generalLastUsedAgent });
    }
    for (const agent of this.enabledAgents()) choices.push({ value: agent.id, label: agent.name });
    return choices;
  }

  private defaultAgentChoice(): string {
    const general = this.settings()?.general;
    if (general === undefined) return '';
    return general.defaultAgent.length > 0 ? general.defaultAgent : general.defaultAgentUnset ?? 'ask';
  }

  private async setDefaultAgent(choice: string): Promise<void> {
    const unset = choice === 'ask' || choice === 'last';
    await this.store.updateHostSettingsPatch(this.hostId, {
      general: {
        defaultAgent: unset ? null : choice,
        defaultAgentUnset: unset && this.settings()?.general.defaultAgentUnset !== undefined ? choice : undefined,
      },
    });
  }

  private async setIdleRelease(release: string): Promise<void> {
    await this.store.updateHostSettingsPatch(this.hostId, { idleSessions: { release } });
    await this.loadIdleRule();
  }

  private idleCompactMinPercentChoices(): SettingChoice[] {
    const out: SettingChoice[] = [];
    for (let i = 0; i < IDLE_COMPACT_MIN_PERCENTS.length; i++) {
      const percent = IDLE_COMPACT_MIN_PERCENTS[i];
      out.push({ value: `${percent}`, label: `${percent}%` });
    }
    return out;
  }

  private idleCompactLeadMinuteChoices(): SettingChoice[] {
    const template = hostAdminStrings(this.strings.language).generalIdleCompactLeadOption;
    const out: SettingChoice[] = [];
    for (let i = 0; i < IDLE_COMPACT_LEAD_MINUTES.length; i++) {
      const minutes = IDLE_COMPACT_LEAD_MINUTES[i];
      out.push({ value: `${minutes}`, label: template.replace('{minutes}', `${minutes}`) });
    }
    return out;
  }

  private async setIdleCompact(compact: boolean): Promise<void> {
    await this.store.updateHostSettingsPatch(this.hostId, { idleSessions: { compact } });
  }

  private async setIdleCompactMinPercent(raw: string): Promise<void> {
    const parsed = Number(raw);
    if (!IDLE_COMPACT_MIN_PERCENTS.includes(parsed)) return;
    await this.store.updateHostSettingsPatch(this.hostId, { idleSessions: { compactMinPercent: parsed } });
  }

  private async setIdleCompactLeadMinutes(raw: string): Promise<void> {
    const parsed = Number(raw);
    if (!IDLE_COMPACT_LEAD_MINUTES.includes(parsed)) return;
    await this.store.updateHostSettingsPatch(this.hostId, { idleSessions: { compactLeadMinutes: parsed } });
  }

  private async setIdleCompactShortCache(compactShortCache: boolean): Promise<void> {
    await this.store.updateHostSettingsPatch(this.hostId, { idleSessions: { compactShortCache } });
  }

  private idleRuleLine(rule: IdleReleaseRule): string {
    return hostAdminStrings(this.strings.language).generalIdleRule
      .replace('{out}', `${rule.outOfView}`).replace('{in}', `${rule.inView}`);
  }

  private problemText(error: Error): string {
    const copy = hostAdminStrings(this.strings.language);
    if (error.message === 'offline') return copy.hostOfflineNotice;
    return friendlyErrorWords(error, this.strings.language, copy.generalRefused);
  }

  /** Each field is saved for itself, so one the computer refuses does not hold back the other. */
  private async saveTextFields(): Promise<void> {
    const st = this.settings();
    if (this.saving || st === undefined) return;
    this.saving = true;
    this.shellProblem = '';
    this.worktreeProblem = '';
    // The answer would be behind the keyboard.
    this.getUIContext().getFocusController().clearFocus();
    const copy = hostAdminStrings(this.strings.language);
    const refused: string[] = [];
    const shell = this.shellPathDraft.trim();
    if (shell !== st.terminal.shellPath) {
      try {
        await this.store.setHostShellPath(this.hostId, shell);
      } catch (error) {
        this.shellProblem = this.problemText(error as Error);
        refused.push(copy.generalShellPath);
      }
    }
    const root = this.worktreeDirDraft.trim();
    if (root !== st.git.worktreeRoot) {
      try {
        await this.store.updateHostSettingsPatch(this.hostId, { git: { worktreeRoot: root.length > 0 ? root : null } });
      } catch (error) {
        this.worktreeProblem = this.problemText(error as Error);
        refused.push(copy.generalWorktreeDir);
      }
    }
    this.saving = false;
    if (refused.length === 0) {
      showAppToast(copy.generalSaved, '', undefined, 'check-circle');
    } else {
      showAppToast(copy.generalNotSaved.replace('{fields}', refused.join(', ')), '', undefined, 'alert');
    }
  }

  build() {
    Column() {
      PageTitleBar({
        title: hostAdminStrings(this.strings.language).generalTitle,
        backLabel: hostAdminStrings(this.strings.language).back,
        palette: this.palette,
        isDark: this.isDark,
        textStep: this.store.textSizeIndex,
        onBack: (): void => this.onBack(),
      });

      Scroll() {
        Column({ space: 16 }) {
          if (this.settings() !== undefined) {
            // Core toggles
            Column() {
              Row({ space: 10 }) {
                Column({ space: 2 }) {
                  Text(hostAdminStrings(this.strings.language).generalPromptSuggestions)
                    .fontSize(scaledFont(15, this.store.textSizeIndex)).fontColor(this.palette.ink);
                  Text(hostAdminStrings(this.strings.language).generalPromptSuggestionsHint)
                    .fontSize(scaledFont(12, this.store.textSizeIndex)).fontColor(this.palette.ink3);
                }.alignItems(HorizontalAlign.Start).layoutWeight(1);
                SettingSwitch({
                  on: this.settings()?.general.promptSuggestions !== false,
                  onColor: this.palette.switchOn, track: this.palette.track,
                  onSet: async (isOn: boolean): Promise<void> => {
                    await this.store.updateHostSettingsPatch(this.hostId, { general: { promptSuggestions: isOn } });
                  },
                });
              }.padding({ left: 14, right: 14, top: 10, bottom: 10 }).width('100%');

              Divider().color(this.palette.lineSubtle).margin({ left: 14 });

              Row({ space: 10 }) {
                Column({ space: 2 }) {
                  Text(providersThemesStrings(this.strings.language).sessionTitlesLabel)
                    .fontSize(scaledFont(15, this.store.textSizeIndex)).fontColor(this.palette.ink);
                  Text(providersThemesStrings(this.strings.language).sessionTitlesSub)
                    .fontSize(scaledFont(12, this.store.textSizeIndex)).fontColor(this.palette.ink3);
                }.alignItems(HorizontalAlign.Start).layoutWeight(1);
                SettingSwitch({
                  on: this.settings()?.general.sessionTitles !== false,
                  onColor: this.palette.switchOn, track: this.palette.track,
                  onSet: async (isOn: boolean): Promise<void> => {
                    await this.store.updateHostSettingsPatch(this.hostId, { general: { sessionTitles: isOn } });
                  },
                });
              }.padding({ left: 14, right: 14, top: 10, bottom: 10 }).width('100%');

              if (this.settings()!.workflow !== undefined) {
                Divider().color(this.palette.lineSubtle).margin({ left: 14 });
                Row() {
                  Text(hostAdminStrings(this.strings.language).generalWorkflowsEnabled)
                    .fontSize(scaledFont(15, this.store.textSizeIndex)).fontColor(this.palette.ink).layoutWeight(1);
                  SettingSwitch({
                    on: this.settings()?.workflow?.enabled === true,
                    onColor: this.palette.switchOn, track: this.palette.track,
                    onSet: async (isOn: boolean): Promise<void> => {
                      await this.store.updateHostSettingsPatch(this.hostId, { workflow: { enabled: isOn } });
                    },
                  });
                }.padding({ left: 14, right: 14, top: 10, bottom: 10 }).width('100%');
              }

              if (this.settings()!.cloud !== undefined) {
                Divider().color(this.palette.lineSubtle).margin({ left: 14 });
                Row() {
                  Column({ space: 2 }) {
                    Text(hostAdminStrings(this.strings.language).generalCloudEnabled)
                      .fontSize(scaledFont(15, this.store.textSizeIndex)).fontColor(this.palette.ink);
                    Text(hostAdminStrings(this.strings.language).generalOnComputerOnly)
                      .fontSize(scaledFont(12, this.store.textSizeIndex)).fontColor(this.palette.ink3);
                  }.alignItems(HorizontalAlign.Start).layoutWeight(1);
                  Text(this.settings()?.cloud?.enabled === true
                    ? hostAdminStrings(this.strings.language).generalOn : hostAdminStrings(this.strings.language).generalOff)
                    .fontSize(scaledFont(14, this.store.textSizeIndex)).fontColor(this.palette.ink3);
                }.padding({ left: 14, right: 14, top: 10, bottom: 10 }).width('100%');
              }
            }
            .borderRadius(14).backgroundColor(this.palette.card)
            .border({ width: 0.5, color: this.palette.line }).width('100%');

            // Default agent picker (Ask each time / enabled agents)
            Column({ space: 8 }) {
              Text(providersThemesStrings(this.strings.language).defaultAgentLabel)
                .fontSize(scaledFont(12.5, this.store.textSizeIndex)).fontWeight(600)
                .fontColor(this.palette.ink3).padding({ left: 4 });
              SettingChoices({
                choices: this.defaultAgentChoices(),
                value: this.defaultAgentChoice(),
                palette: this.palette, textStep: this.store.textSizeIndex,
                onPick: (choice: string): Promise<void> => this.setDefaultAgent(choice),
              });
              Text(providersThemesStrings(this.strings.language).defaultAgentFooter)
                .fontSize(scaledFont(12, this.store.textSizeIndex)).fontColor(this.palette.ink3).padding({ left: 4 });
            }.alignItems(HorizontalAlign.Start).width('100%');

            if ((this.settings()?.idleSessions?.release ?? '').length > 0) {
              Column({ space: 8 }) {
                Text(hostAdminStrings(this.strings.language).generalIdleRelease)
                  .fontSize(scaledFont(15, this.store.textSizeIndex)).fontColor(this.palette.ink);
                if (this.idleState?.rule !== undefined) {
                  Text(this.idleRuleLine(this.idleState.rule))
                    .fontSize(scaledFont(12, this.store.textSizeIndex)).fontColor(this.palette.ink3);
                }
                SettingChoices({
                  choices: [
                    { value: 'auto', label: hostAdminStrings(this.strings.language).generalIdleAuto },
                    { value: 'custom', label: hostAdminStrings(this.strings.language).generalIdleCustom },
                    { value: 'never', label: hostAdminStrings(this.strings.language).generalIdleNever },
                  ],
                  value: this.settings()?.idleSessions?.release ?? '',
                  palette: this.palette, textStep: this.store.textSizeIndex,
                  onPick: (release: string): Promise<void> => this.setIdleRelease(release),
                });
              }
              .alignItems(HorizontalAlign.Start)
              .padding(14).borderRadius(14).backgroundColor(this.palette.card)
              .border({ width: 0.5, color: this.palette.line }).width('100%');
            }

            if (this.settings()?.idleSessions?.compact !== undefined) {
              Column({ space: 10 }) {
                Row({ space: 10 }) {
                  Column({ space: 4 }) {
                    Text(hostAdminStrings(this.strings.language).generalIdleCompact)
                      .fontSize(scaledFont(15, this.store.textSizeIndex)).fontColor(this.palette.ink);
                    Text(hostAdminStrings(this.strings.language).generalIdleCompactDesc)
                      .fontSize(scaledFont(12, this.store.textSizeIndex)).fontColor(this.palette.ink3);
                  }.alignItems(HorizontalAlign.Start).layoutWeight(1);
                  SettingSwitch({
                    on: this.settings()?.idleSessions?.compact === true,
                    onColor: this.palette.switchOn, track: this.palette.track,
                    language: this.strings.language,
                    onSet: async (isOn: boolean): Promise<void> => {
                      await this.setIdleCompact(isOn);
                    },
                  });
                }.width('100%');

                Text(hostAdminStrings(this.strings.language).generalIdleCompactSupport)
                  .fontSize(scaledFont(12, this.store.textSizeIndex)).fontColor(this.palette.ink3);

                if (this.settings()?.idleSessions?.compact === true) {
                  if (this.settings()?.idleSessions?.compactMinPercent !== undefined) {
                    Divider().color(this.palette.lineSubtle);
                    Column({ space: 6 }) {
                      Text(hostAdminStrings(this.strings.language).generalIdleCompactMinPercent)
                        .fontSize(scaledFont(14, this.store.textSizeIndex)).fontColor(this.palette.ink);
                      Text(hostAdminStrings(this.strings.language).generalIdleCompactMinPercentDesc)
                        .fontSize(scaledFont(12, this.store.textSizeIndex)).fontColor(this.palette.ink3);
                      SettingChoices({
                        choices: this.idleCompactMinPercentChoices(),
                        value: `${this.settings()?.idleSessions?.compactMinPercent ?? DEFAULT_IDLE_COMPACT_MIN_PERCENT}`,
                        palette: this.palette, textStep: this.store.textSizeIndex,
                        onPick: (raw: string): Promise<void> => this.setIdleCompactMinPercent(raw),
                      });
                    }.alignItems(HorizontalAlign.Start).width('100%');
                  }

                  if (this.settings()?.idleSessions?.compactLeadMinutes !== undefined) {
                    Divider().color(this.palette.lineSubtle);
                    Column({ space: 6 }) {
                      Text(hostAdminStrings(this.strings.language).generalIdleCompactLeadMinutes)
                        .fontSize(scaledFont(14, this.store.textSizeIndex)).fontColor(this.palette.ink);
                      Text(hostAdminStrings(this.strings.language).generalIdleCompactLeadMinutesDesc)
                        .fontSize(scaledFont(12, this.store.textSizeIndex)).fontColor(this.palette.ink3);
                      SettingChoices({
                        choices: this.idleCompactLeadMinuteChoices(),
                        value: `${this.settings()?.idleSessions?.compactLeadMinutes ?? DEFAULT_IDLE_COMPACT_LEAD_MINUTES}`,
                        palette: this.palette, textStep: this.store.textSizeIndex,
                        onPick: (raw: string): Promise<void> => this.setIdleCompactLeadMinutes(raw),
                      });
                    }.alignItems(HorizontalAlign.Start).width('100%');
                  }

                  if (this.settings()?.idleSessions?.compactShortCache !== undefined) {
                    Divider().color(this.palette.lineSubtle);
                    Row({ space: 10 }) {
                      Column({ space: 2 }) {
                        Text(hostAdminStrings(this.strings.language).generalIdleCompactShortCache)
                          .fontSize(scaledFont(14, this.store.textSizeIndex)).fontColor(this.palette.ink);
                        Text(hostAdminStrings(this.strings.language).generalIdleCompactShortCacheDesc)
                          .fontSize(scaledFont(12, this.store.textSizeIndex)).fontColor(this.palette.ink3);
                      }.alignItems(HorizontalAlign.Start).layoutWeight(1);
                      SettingSwitch({
                        on: this.settings()?.idleSessions?.compactShortCache === true,
                        onColor: this.palette.switchOn, track: this.palette.track,
                        language: this.strings.language,
                        onSet: async (isOn: boolean): Promise<void> => {
                          await this.setIdleCompactShortCache(isOn);
                        },
                      });
                    }.width('100%');
                  }
                }
              }
              .alignItems(HorizontalAlign.Start)
              .padding(14).borderRadius(14).backgroundColor(this.palette.card)
              .border({ width: 0.5, color: this.palette.line }).width('100%');
            }

            // Shell & worktree folder
            Column({ space: 12 }) {
              Column({ space: 4 }) {
                Text(hostAdminStrings(this.strings.language).generalShellPath)
                  .fontSize(scaledFont(12, this.store.textSizeIndex)).fontColor(this.palette.ink3);
                TextInput({ text: this.shellPathDraft, placeholder: hostAdminStrings(this.strings.language).generalShellOwn })
                  .height(40).borderRadius(10).backgroundColor(this.palette.subtle)
                  .fontFamily(MONO_FONT_FAMILY).fontSize(scaledFont(12.5, this.store.textSizeIndex))
                  .fontColor(this.palette.ink)
                  .onChange((v: string): void => { this.shellPathDraft = v; });
                Text(this.shellProblem.length > 0 ? this.shellProblem : hostAdminStrings(this.strings.language).generalShellHint)
                  .fontSize(scaledFont(12, this.store.textSizeIndex))
                  .fontColor(this.shellProblem.length > 0 ? this.palette.danger : this.palette.ink3);
              }.alignItems(HorizontalAlign.Start).width('100%');

              Column({ space: 4 }) {
                Text(hostAdminStrings(this.strings.language).generalWorktreeDir)
                  .fontSize(scaledFont(12, this.store.textSizeIndex)).fontColor(this.palette.ink3);
                TextInput({ text: this.worktreeDirDraft, placeholder: hostAdminStrings(this.strings.language).generalWorktreeBeside })
                  .height(40).borderRadius(10).backgroundColor(this.palette.subtle)
                  .fontFamily(MONO_FONT_FAMILY).fontSize(scaledFont(13, this.store.textSizeIndex))
                  .fontColor(this.palette.ink)
                  .onChange((v: string): void => { this.worktreeDirDraft = v; });
                Text(this.worktreeProblem.length > 0 ? this.worktreeProblem : hostAdminStrings(this.strings.language).generalWorktreeHint)
                  .fontSize(scaledFont(12, this.store.textSizeIndex))
                  .fontColor(this.worktreeProblem.length > 0 ? this.palette.danger : this.palette.ink3);
              }.alignItems(HorizontalAlign.Start).width('100%');

              Button(this.saving ? hostAdminStrings(this.strings.language).loading : hostAdminStrings(this.strings.language).save)
                .width('100%').height(42).borderRadius(12)
                .fontSize(scaledFont(14.5, this.store.textSizeIndex)).fontWeight(600)
                .fontColor('#FFFFFF').backgroundColor(this.palette.control)
                .enabled(!this.saving)
                .onClick((): void => { void this.saveTextFields(); });
            }
            .padding(14).borderRadius(14).backgroundColor(this.palette.card)
            .border({ width: 0.5, color: this.palette.line }).width('100%');
          }
        }
        .padding({ left: 16, right: 16, top: 12, bottom: 32 + this.bottomInset })
        .width('100%');
      }
      .align(Alignment.Top)
      .layoutWeight(1)
      .scrollBar(BarState.Off);
    }
    .width('100%')
    .height('100%')
    .backgroundColor(this.palette.desk);
  }
}
