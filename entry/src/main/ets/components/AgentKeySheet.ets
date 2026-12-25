// Agent & Harness modal sheets (1:1 port of AgentKeySheet.swift & HarnessLogPage.swift):
// - AgentKeySheet: enter & save API key for an agent or provider
// - HarnessLogSheet: inspect live install/update task output lines & cancel
// - AddAgentSheet: add an agent to a harness of the host

import { pasteboard } from '@kit.BasicServicesKit';
import { isAgentNameTooLong, normalizedAgentName } from '@kettu/kit';
import type { AgentTaskInfo, RichAgentStatus } from '@kettu/kit';
import type { ThemePalette } from '../theme/Palette';
import { providersThemesStrings } from '../theme/ProvidersThemesStrings';
import type { AppLanguage } from '../theme/Strings';
import { hostAdminStrings } from '../theme/HostAdminStrings';
import { MONO_FONT_FAMILY, scaledFont } from '../theme/Typography';
import { KettuIcon } from './KettuIcon';
import { friendlyErrorWords } from '../state/ErrorWords';
import { showAppToast } from './ToastOverlay';
import { TurnDots } from './TurnDots';

@Component
export struct AgentKeySheet {
  @Prop title: string = '';
  @Prop envName: string = '';
  @Prop palette: ThemePalette;
  @Prop language: AppLanguage = 'en';
  @Prop textSizeIndex: number = 2;
  onSave: (key: string) => Promise<void> = async () => {};
  onClose: () => void = () => {};

  @State draft: string = '';
  @State saving: boolean = false;
  @State errorText: string = '';

  private async submit(): Promise<void> {
    const clean = this.draft.trim();
    if (clean.length === 0 || this.saving) return;
    this.saving = true;
    this.errorText = '';
    try {
      await this.onSave(clean);
      this.onClose();
    } catch (err) {
      this.errorText = friendlyErrorWords(err, this.language);
    } finally {
      this.saving = false;
    }
  }

  build() {
    Column({ space: 14 }) {
      Row() {
        Text(this.title || hostAdminStrings(this.language).agentSetApiKey)
          .fontSize(scaledFont(17, this.textSizeIndex))
          .fontWeight(600)
          .fontColor(this.palette.ink);
        Blank();
        Button(hostAdminStrings(this.language).cancel)
          .height(32).padding({ left: 12, right: 12 })
          .fontSize(scaledFont(13, this.textSizeIndex))
          .fontColor(this.palette.ink2).backgroundColor(this.palette.subtle).borderRadius(16)
          .onClick((): void => this.onClose());
      }
      .width('100%');

      if (this.envName.length > 0) {
        Text(this.envName)
          .fontSize(scaledFont(12.5, this.textSizeIndex))
          .fontFamily(MONO_FONT_FAMILY)
          .fontColor(this.palette.ink3)
          .width('100%');
      }

      TextInput({ text: this.draft, placeholder: hostAdminStrings(this.language).agentKeyPlaceholder })
        .type(InputType.Password)
        .fontSize(scaledFont(14.5, this.textSizeIndex))
        .fontColor(this.palette.ink)
        .backgroundColor(this.palette.card)
        .borderRadius(12)
        .border({ width: 0.75, color: this.palette.line })
        .height(44)
        .padding({ left: 12, right: 12 })
        .onChange((val: string): void => { this.draft = val; });

      if (this.errorText.length > 0) {
        Text(this.errorText)
          .fontSize(scaledFont(12.5, this.textSizeIndex))
          .fontColor(this.palette.dangerStrong)
          .width('100%');
      }

      Button(this.saving ? hostAdminStrings(this.language).loading : hostAdminStrings(this.language).save)
        .width('100%')
        .height(44)
        .borderRadius(14)
        .fontSize(scaledFont(15, this.textSizeIndex))
        .fontWeight(600)
        .fontColor('#FFFFFF')
        .backgroundColor(this.draft.trim().length > 0 ? this.palette.control : this.palette.disabled)
        .enabled(this.draft.trim().length > 0 && !this.saving)
        .onClick((): void => { void this.submit(); });
    }
    .padding(16)
    .backgroundColor(this.palette.desk)
    .width('100%');
  }
}

@Component
export struct HarnessLogSheet {
  @Prop agentName: string = '';
  @Prop task: AgentTaskInfo;
  @Prop palette: ThemePalette;
  @Prop language: AppLanguage = 'en';
  @Prop textSizeIndex: number = 2;
  onCancelTask: () => void = () => {};
  onRetry?: () => void;
  onClose: () => void = () => {};

  private copyLog(): void {
    const content = this.task.lines.join('\n').trim();
    if (content.length === 0) return;
    try {
      const board = pasteboard.getSystemPasteboard();
      const data = pasteboard.createData(pasteboard.MIMETYPE_TEXT_PLAIN, content);
      void board.setData(data).then((): void => {
        showAppToast(hostAdminStrings(this.language).copied, '', undefined, 'copy');
      }).catch((): void => {});
    } catch {
      // Ignore clipboard failure.
    }
  }

  build() {
    Column({ space: 12 }) {
      Row({ space: 8 }) {
        if (this.task.status === 'running') {
          TurnDots({ phase: 'chase', color: this.palette.control, dotGridSize: 16 });
        }
        Text(this.agentName.length > 0
          ? `${this.agentName} · ${hostAdminStrings(this.language).agentTaskLogTitle}`
          : hostAdminStrings(this.language).agentTaskLogTitle)
          .fontSize(scaledFont(16, this.textSizeIndex))
          .fontWeight(600)
          .fontColor(this.palette.ink)
          .layoutWeight(1)
          .maxLines(1);
        Button(hostAdminStrings(this.language).close)
          .height(30).padding({ left: 10, right: 10 })
          .fontSize(scaledFont(12.5, this.textSizeIndex))
          .fontColor(this.palette.ink2).backgroundColor(this.palette.subtle).borderRadius(15)
          .onClick((): void => this.onClose());
      }
      .width('100%');

      if (this.task.message !== undefined && this.task.message.length > 0) {
        Text(friendlyErrorWords(this.task.message, this.language))
          .fontSize(scaledFont(13, this.textSizeIndex))
          .fontColor(this.task.status === 'failed' ? this.palette.dangerStrong : this.palette.ink2)
          .width('100%');
      }

      Scroll() {
        Column({ space: 2 }) {
          ForEach(this.task.lines, (line: string, idx: number) => {
            Text(line)
              .fontSize(scaledFont(11.5, this.textSizeIndex))
              .fontFamily(MONO_FONT_FAMILY)
              .fontColor(this.palette.ink)
              .width('100%');
          }, (_line: string, idx: number): string => `${idx}`);
        }
        .alignItems(HorizontalAlign.Start)
        .padding(12)
        .width('100%');
      }
      .align(Alignment.Top)
      .layoutWeight(1)
      .backgroundColor(this.palette.codeBlock)
      .borderRadius(12)
      .border({ width: 0.5, color: this.palette.line });

      Row({ space: 10 }) {
        if (this.task.lines.length > 0) {
          Button(providersThemesStrings(this.language).harnessCopyLog)
            .layoutWeight(1)
            .height(42)
            .borderRadius(12)
            .fontSize(scaledFont(14, this.textSizeIndex))
            .fontWeight(FontWeight.Medium)
            .fontColor(this.palette.ink)
            .backgroundColor(this.palette.subtle)
            .onClick((): void => this.copyLog());
        }
        if (this.task.status === 'running') {
          Button(hostAdminStrings(this.language).agentCancelTask)
            .layoutWeight(1)
            .height(42)
            .borderRadius(12)
            .fontSize(scaledFont(14, this.textSizeIndex))
            .fontWeight(600)
            .fontColor(this.palette.dangerStrong)
            .backgroundColor(this.palette.dangerTint)
            .onClick((): void => this.onCancelTask());
        } else if (this.task.status === 'failed' && this.onRetry !== undefined) {
          Button(providersThemesStrings(this.language).harnessRetryInstall)
            .layoutWeight(1)
            .height(42)
            .borderRadius(12)
            .fontSize(scaledFont(14, this.textSizeIndex))
            .fontWeight(600)
            .fontColor('#FFFFFF')
            .backgroundColor(this.palette.control)
            .onClick((): void => {
              if (this.onRetry !== undefined) this.onRetry();
            });
        }
      }
      .width('100%');
    }
    .padding(16)
    .backgroundColor(this.palette.desk)
    .width('100%')
    .height('100%');
  }
}

@Component
export struct AddAgentSheet {
  @Prop palette: ThemePalette;
  @Prop language: AppLanguage = 'en';
  @Prop textSizeIndex: number = 2;
  /** The harnesses an agent can be added to, by their own agents. */
  @Prop harnesses: RichAgentStatus[] = [];
  onAdd: (harnessId: string, name: string, folder: string | null) => Promise<void> = async () => {};
  onClose: () => void = () => {};

  @State harnessId: string = '';
  @State name: string = '';
  @State folder: string = '';
  @State saving: boolean = false;
  @State errorText: string = '';

  aboutToAppear(): void {
    this.harnessId = this.harnesses[0]?.harnessId ?? '';
  }

  private canAdd(): boolean {
    return this.harnessId.length > 0 && normalizedAgentName(this.name) !== null && !this.saving;
  }

  private async submit(): Promise<void> {
    const cleanName = normalizedAgentName(this.name);
    if (cleanName === null || !this.canAdd()) return;
    this.saving = true;
    this.errorText = '';
    const folder = this.folder.trim();
    try {
      await this.onAdd(this.harnessId, cleanName, folder.length > 0 ? folder : null);
      this.onClose();
    } catch (err) {
      this.errorText = friendlyErrorWords(err, this.language, hostAdminStrings(this.language).agentAddFailed);
    } finally {
      this.saving = false;
    }
  }

  build() {
    Column({ space: 12 }) {
      Row() {
        Text(hostAdminStrings(this.language).agentAddCustom)
          .fontSize(scaledFont(17, this.textSizeIndex))
          .fontWeight(600)
          .fontColor(this.palette.ink);
        Blank();
        Button(hostAdminStrings(this.language).cancel)
          .height(32).padding({ left: 12, right: 12 })
          .fontSize(scaledFont(13, this.textSizeIndex))
          .fontColor(this.palette.ink2).backgroundColor(this.palette.subtle).borderRadius(16)
          .onClick((): void => this.onClose());
      }
      .width('100%');

      Column({ space: 6 }) {
        Text(hostAdminStrings(this.language).agentAddHarness)
          .fontSize(scaledFont(12, this.textSizeIndex)).fontColor(this.palette.ink3);
        Flex({ wrap: FlexWrap.Wrap }) {
          ForEach(this.harnesses, (harness: RichAgentStatus) => {
            Button(harness.harnessName ?? harness.name)
              .constraintSize({ minHeight: 32 }).padding({ left: 12, right: 12, top: 5, bottom: 5 }).borderRadius(16)
              .margin({ right: 6, bottom: 6 })
              .fontSize(scaledFont(13, this.textSizeIndex))
              .fontColor(this.harnessId === harness.harnessId ? '#FFFFFF' : this.palette.ink2)
              .backgroundColor(this.harnessId === harness.harnessId ? this.palette.control : this.palette.subtle)
              .onClick((): void => { this.harnessId = harness.harnessId; });
          }, (harness: RichAgentStatus): string => harness.harnessId);
        }
        .width('100%');
      }
      .alignItems(HorizontalAlign.Start)
      .width('100%');

      TextInput({ text: this.name, placeholder: hostAdminStrings(this.language).agentCustomName })
        .height(44).borderRadius(12).backgroundColor(this.palette.card)
        .fontColor(this.palette.ink).fontSize(scaledFont(14.5, this.textSizeIndex))
        .onChange((v: string): void => { this.name = v; });
      if (isAgentNameTooLong(this.name)) {
        Text(hostAdminStrings(this.language).agentNameTooLong)
          .fontSize(scaledFont(12, this.textSizeIndex)).fontColor(this.palette.dangerStrong).width('100%');
      }

      TextInput({ text: this.folder, placeholder: hostAdminStrings(this.language).agentAddFolder })
        .height(44).borderRadius(12).backgroundColor(this.palette.card)
        .fontColor(this.palette.ink).fontSize(scaledFont(14, this.textSizeIndex))
        .onChange((v: string): void => { this.folder = v; });
      Text(hostAdminStrings(this.language).agentAddFolderNote)
        .fontSize(scaledFont(12, this.textSizeIndex)).fontColor(this.palette.ink3).width('100%');

      if (this.errorText.length > 0) {
        Text(this.errorText)
          .fontSize(scaledFont(12.5, this.textSizeIndex))
          .fontColor(this.palette.dangerStrong)
          .width('100%');
      }

      Button(this.saving ? hostAdminStrings(this.language).loading : hostAdminStrings(this.language).add)
        .width('100%').height(44).borderRadius(14)
        .fontSize(scaledFont(15, this.textSizeIndex)).fontWeight(600)
        .fontColor('#FFFFFF')
        .backgroundColor(this.canAdd() ? this.palette.control : this.palette.disabled)
        .enabled(this.canAdd())
        .onClick((): void => { void this.submit(); });
    }
    .padding(16)
    .backgroundColor(this.palette.desk)
    .width('100%');
  }
}
