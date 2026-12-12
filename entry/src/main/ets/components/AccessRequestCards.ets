// Access & interactive control cards in the session thread:
// - DeviceAccessCard & DeviceAccessLine (with Revoke)
// - SurfaceAccessCard & SurfaceAccessLine (with Revoke)
// - HostRequestCard & HostRequestLine (browser_origin, computer_app, computer_setup)
// - ControlAskCard, ControlAskLine, and ControlNoteDivider
// Ported from Kettu for iOS DeviceAccessCard.swift, WaitingCards.swift, RecordLines.swift,
// ComputerCards.swift, and ControlCards.swift.

import { stepTime } from '@kettu/kit';
import type {
  ComputerAppChoice,
  ComputerSetupStep,
  ControlAskAnswer,
  ControlAskEntry,
  ControlNoteEntry,
  DeviceAccessChoice,
  DeviceAccessEntry,
  HostRequestEntry,
  SiteAccessChoice,
  SurfaceAccessChoice,
  SurfaceAccessEntry,
} from '@kettu/kit';
import type { ThemePalette } from '../theme/Palette';
import type { AppLanguage } from '../theme/Strings';
import { requestStrings } from '../theme/RequestStrings';
import { MONO_FONT_FAMILY, scaledFont } from '../theme/Typography';
import { KettuIcon } from './KettuIcon';
import {
  RequestAgentHeading,
  RequestCountdown,
  RequestDoneLine,
  RequestReasonBar,
  RequestWaitingFooter,
} from './RequestCardParts';

// MARK: Device Access

@Component
export struct DeviceAccessCard {
  @Prop entry: DeviceAccessEntry;
  @Prop agentId: string = '';
  @Prop agentName: string = '';
  @Prop running: boolean = false;
  @Prop online: boolean = true;
  @Prop answersInDock: boolean = false;
  @Prop palette: ThemePalette;
  @Prop lang: AppLanguage = 'en';
  @Prop textSizeIndex: number = 2;
  @Prop isDark: boolean = false;
  @State busy: boolean = false;
  onAnswer: (entryId: string, decision: DeviceAccessChoice) => Promise<void> = async () => {};
  onRevoke: (deviceId: string) => Promise<void> = async () => {};

  private async submit(choice: DeviceAccessChoice): Promise<void> {
    if (!this.online || this.busy) return;
    this.busy = true;
    try { await this.onAnswer(this.entry.id, choice); } finally { this.busy = false; }
  }

  private async revoke(): Promise<void> {
    if (!this.online || this.busy) return;
    this.busy = true;
    try { await this.onRevoke(this.entry.deviceId); } finally { this.busy = false; }
  }

  private settledText(): string {
    const s = requestStrings(this.lang);
    const dev = this.entry.deviceName;
    if (this.entry.revoked === true) return s.deviceRevoked.replace('{device}', dev);
    if (this.entry.decision === 'session') return s.deviceAllowedSession.replace('{device}', dev);
    if (this.entry.decision === 'always') return s.deviceAllowedAlways.replace('{device}', dev);
    if (this.entry.decision === 'timeout') return `${s.timedOut} · ${dev}`;
    return s.deviceDenied.replace('{device}', dev);
  }

  private canRevoke(): boolean {
    return this.entry.decision === 'session' && this.entry.revoked !== true && this.running && this.online;
  }

  build() {
    if (this.entry.decision !== undefined) {
      RequestDoneLine({
        icon: this.entry.revoked === true || this.entry.decision === 'deny' || this.entry.decision === 'timeout'
          ? 'x-circle' : 'check-circle',
        tone: this.entry.revoked === true || this.entry.decision === 'timeout'
          ? 'muted' : (this.entry.decision === 'deny' ? 'danger' : 'ok'),
        text: this.settledText(),
        deviceName: this.entry.device?.name ?? '',
        trailingLabel: this.canRevoke() ? requestStrings(this.lang).revoke : '',
        trailingDanger: true,
        trailingDisabled: this.busy,
        palette: this.palette,
        textSizeIndex: this.textSizeIndex,
        onTrailingClick: (): void => { void this.revoke(); },
      });
    } else {
      Column({ space: 0 }) {
        Column({ space: 8 }) {
          RequestAgentHeading({
            icon: 'phone',
            title: requestStrings(this.lang).useDeviceAsk
              .replace('{agent}', this.agentName || this.agentId || 'Agent')
              .replace('{device}', this.entry.deviceName),
            palette: this.palette,
            textSizeIndex: this.textSizeIndex,
            isDark: this.isDark,
          });
          Text(requestStrings(this.lang).useDeviceBody)
            .fontSize(scaledFont(13.5, this.textSizeIndex))
            .fontColor(this.palette.ink2)
            .width('100%');
          if (!this.answersInDock && (this.entry.expiresAt ?? 0) > 0) {
            RequestCountdown({
              expiresAt: this.entry.expiresAt ?? 0,
              palette: this.palette,
              lang: this.lang,
              textSizeIndex: this.textSizeIndex,
            });
          }
        }
        .width('100%')
        .padding(12);

        if (!this.answersInDock) {
          Divider().color(this.palette.line).strokeWidth(0.5);
          Column({ space: 6 }) {
            Button(requestStrings(this.lang).allowForSession)
              .width('100%')
              .height(38)
              .fontSize(scaledFont(13.5, this.textSizeIndex))
              .fontWeight(FontWeight.Medium)
              .fontColor(this.palette.primaryInk)
              .backgroundColor(this.palette.primaryBg)
              .borderRadius(10)
              .enabled(this.online && !this.busy)
              .onClick((): void => { void this.submit('session'); });
            Row({ space: 8 }) {
              Button(requestStrings(this.lang).dontAllow)
                .layoutWeight(1)
                .height(36)
                .fontSize(scaledFont(13, this.textSizeIndex))
                .fontColor(this.palette.danger)
                .backgroundColor(this.palette.dangerTint)
                .borderRadius(10)
                .enabled(this.online && !this.busy)
                .onClick((): void => { void this.submit('deny'); });
              Button(requestStrings(this.lang).alwaysAllow)
                .layoutWeight(1)
                .height(36)
                .fontSize(scaledFont(13, this.textSizeIndex))
                .fontColor(this.palette.ink)
                .backgroundColor(this.palette.subtle)
                .borderRadius(10)
                .enabled(this.online && !this.busy)
                .onClick((): void => { void this.submit('always'); });
            }
            .width('100%');
          }
          .width('100%')
          .padding(10);
        } else {
          Divider().color(this.palette.lineSubtle).strokeWidth(0.5);
          RequestWaitingFooter({
            expiresAt: this.entry.expiresAt ?? 0,
            palette: this.palette,
            lang: this.lang,
            textSizeIndex: this.textSizeIndex,
          });
        }
      }
      .width('100%')
      .backgroundColor(this.palette.card)
      .borderRadius(16)
      .border({ width: 1, color: this.palette.attRing });
    }
  }
}

// MARK: Surface Access (User Terminal / Browser Tab)

@Component
export struct SurfaceAccessCard {
  @Prop entry: SurfaceAccessEntry;
  @Prop running: boolean = false;
  @Prop online: boolean = true;
  @Prop answersInDock: boolean = false;
  @Prop palette: ThemePalette;
  @Prop lang: AppLanguage = 'en';
  @Prop textSizeIndex: number = 2;
  @Prop isDark: boolean = false;
  @State busy: boolean = false;
  onAnswer: (entryId: string, decision: SurfaceAccessChoice) => Promise<void> = async () => {};
  onRevokeTerminal: (terminalId: string) => Promise<void> = async () => {};

  private async submit(choice: SurfaceAccessChoice): Promise<void> {
    if (!this.online || this.busy) return;
    this.busy = true;
    try { await this.onAnswer(this.entry.id, choice); } finally { this.busy = false; }
  }

  private async revoke(): Promise<void> {
    if (!this.online || this.busy) return;
    this.busy = true;
    try { await this.onRevokeTerminal(this.entry.targetId); } finally { this.busy = false; }
  }

  private isTerminalRename(): boolean {
    return this.entry.surface === 'terminal' && this.entry.rename !== undefined && this.entry.rename.length > 0;
  }

  private titleText(): string {
    const s = requestStrings(this.lang);
    if (this.isTerminalRename()) {
      return s.surfaceRenameTitle
        .replace('{name}', this.entry.targetName)
        .replace('{rename}', this.entry.rename ?? '');
    }
    return (this.entry.surface === 'terminal' ? s.useTerminalTitle : s.useTabTitle)
      .replace('{name}', this.entry.targetName);
  }

  private settledText(): string {
    const s = requestStrings(this.lang);
    const name = this.entry.targetName;
    if (this.isTerminalRename()) {
      if (this.entry.decision === 'allow') {
        return s.surfaceRenamedLine.replace('{rename}', this.entry.rename ?? name);
      }
      if (this.entry.decision === 'timeout') return `${s.timedOut} · ${name}`;
      return s.surfaceKeptNameLine.replace('{name}', name);
    }
    if (this.entry.revoked === true) return s.surfaceRevokedLine.replace('{name}', name);
    if (this.entry.decision === 'allow') return s.surfaceAllowedLine.replace('{name}', name);
    if (this.entry.decision === 'timeout') return `${s.timedOut} · ${name}`;
    return s.surfaceDeniedLine.replace('{name}', name);
  }

  private canRevoke(): boolean {
    return !this.isTerminalRename() && this.entry.surface === 'terminal' && this.entry.decision === 'allow' &&
      this.entry.revoked !== true && this.running && this.online;
  }

  build() {
    if (this.entry.decision !== undefined) {
      RequestDoneLine({
        icon: this.entry.decision === 'allow' && this.entry.revoked !== true ? 'check-circle' : 'x-circle',
        tone: this.entry.decision === 'allow' && this.entry.revoked !== true
          ? 'ok' : (this.entry.decision === 'deny' ? 'danger' : 'muted'),
        text: this.settledText(),
        deviceName: this.entry.device?.name ?? '',
        trailingLabel: this.canRevoke() ? requestStrings(this.lang).revoke : '',
        trailingDanger: true,
        trailingDisabled: this.busy,
        palette: this.palette,
        textSizeIndex: this.textSizeIndex,
        onTrailingClick: (): void => { void this.revoke(); },
      });
    } else {
      Column({ space: 0 }) {
        Column({ space: 8 }) {
          RequestAgentHeading({
            icon: this.entry.surface === 'terminal' ? 'terminal' : 'browser',
            title: this.titleText(),
            badgeText: requestStrings(this.lang).openedByYou,
            palette: this.palette,
            textSizeIndex: this.textSizeIndex,
            isDark: this.isDark,
          });
          if (!this.isTerminalRename()) {
            Text(this.entry.readOnly === true
              ? requestStrings(this.lang).surfaceReadOnly
              : requestStrings(this.lang).surfaceReadWrite)
              .fontSize(scaledFont(13.5, this.textSizeIndex))
              .fontColor(this.palette.ink2)
              .width('100%');
          }
          if (this.entry.rename !== undefined && this.entry.rename.length > 0) {
            Text(requestStrings(this.lang).surfaceRenameNote.replace('{name}', this.entry.rename))
              .fontSize(scaledFont(12.5, this.textSizeIndex))
              .fontColor(this.palette.ink3)
              .width('100%');
          }
        }
        .width('100%')
        .padding(12);

        if (!this.answersInDock) {
          Divider().color(this.palette.line).strokeWidth(0.5);
          Row({ space: 8 }) {
            Button(this.isTerminalRename()
              ? requestStrings(this.lang).surfaceKeepNameAction
              : requestStrings(this.lang).dontAllow)
              .layoutWeight(1)
              .height(38)
              .fontSize(scaledFont(13.5, this.textSizeIndex))
              .fontColor(this.isTerminalRename() ? this.palette.ink : this.palette.danger)
              .backgroundColor(this.isTerminalRename() ? this.palette.subtle : this.palette.dangerTint)
              .borderRadius(10)
              .enabled(this.online && !this.busy)
              .onClick((): void => { void this.submit('deny'); });
            Button(this.isTerminalRename()
              ? requestStrings(this.lang).surfaceRenameAction
              : requestStrings(this.lang).allowForSession)
              .layoutWeight(1)
              .height(38)
              .fontSize(scaledFont(13.5, this.textSizeIndex))
              .fontWeight(FontWeight.Medium)
              .fontColor(this.palette.primaryInk)
              .backgroundColor(this.palette.primaryBg)
              .borderRadius(10)
              .enabled(this.online && !this.busy)
              .onClick((): void => { void this.submit('allow'); });
          }
          .width('100%')
          .padding(10);
        } else {
          Divider().color(this.palette.lineSubtle).strokeWidth(0.5);
          RequestWaitingFooter({
            expiresAt: this.entry.expiresAt ?? 0,
            palette: this.palette,
            lang: this.lang,
            textSizeIndex: this.textSizeIndex,
          });
        }
      }
      .width('100%')
      .backgroundColor(this.palette.card)
      .borderRadius(16)
      .border({ width: 1, color: this.palette.attRing });
    }
  }
}

// MARK: Host Request (Browser Origin, Computer App, Computer Setup)

@Component
export struct HostRequestCard {
  @Prop entry: HostRequestEntry;
  @Prop agentId: string = '';
  @Prop agentName: string = '';
  @Prop hostName: string = '';
  @Prop online: boolean = true;
  @Prop answersInDock: boolean = false;
  @Prop palette: ThemePalette;
  @Prop lang: AppLanguage = 'en';
  @Prop textSizeIndex: number = 2;
  @Prop isDark: boolean = false;
  @State busy: boolean = false;
  onAnswerSite: (entryId: string, decision: SiteAccessChoice) => Promise<void> = async () => {};
  onAnswerApp: (entryId: string, decision: ComputerAppChoice) => Promise<void> = async () => {};
  onDeclineSetup: (entryId: string) => Promise<void> = async () => {};

  private stepLabel(step: ComputerSetupStep): string {
    const s = requestStrings(this.lang);
    if (step === 'enable') return s.setupStepEnable;
    if (step === 'accessibility') return s.setupStepAccessibility;
    return s.setupStepScreenRecording;
  }

  private settledText(): string {
    const s = requestStrings(this.lang);
    const ans = this.entry.answer;
    if (this.entry.subjectKind === 'site') {
      const origin = this.entry.origin ?? '';
      if (ans === 'session') return s.siteAllowedSession.replace('{origin}', origin);
      if (ans === 'project') return s.siteAllowedProject.replace('{origin}', origin);
      if (ans === 'timeout') return `${s.timedOut} · ${origin}`;
      return `${s.denied} · ${origin}`;
    }
    if (this.entry.subjectKind === 'app') {
      const app = this.entry.appName ?? '';
      if (ans === 'session') return s.appAllowedSession.replace('{app}', app);
      if (ans === 'always') return s.appAllowedAlways.replace('{app}', app);
      if (ans === 'timeout') return `${s.timedOut} · ${app}`;
      return `${s.denied} · ${app}`;
    }
    return ans === 'ready'
      ? s.setupReady.replace('{host}', this.hostName)
      : s.setupDeclined;
  }

  private settledPositive(): boolean {
    const a = this.entry.answer;
    return a === 'session' || a === 'project' || a === 'always' || a === 'ready';
  }

  private async runSite(choice: SiteAccessChoice): Promise<void> {
    if (!this.online || this.busy) return;
    this.busy = true;
    try { await this.onAnswerSite(this.entry.id, choice); } finally { this.busy = false; }
  }

  private async runApp(choice: ComputerAppChoice): Promise<void> {
    if (!this.online || this.busy) return;
    this.busy = true;
    try { await this.onAnswerApp(this.entry.id, choice); } finally { this.busy = false; }
  }

  private async runDeclineSetup(): Promise<void> {
    if (!this.online || this.busy) return;
    this.busy = true;
    try { await this.onDeclineSetup(this.entry.id); } finally { this.busy = false; }
  }

  build() {
    if (this.entry.answer !== undefined) {
      RequestDoneLine({
        icon: this.settledPositive() ? 'check-circle' : 'x-circle',
        tone: this.settledPositive() ? 'ok' : (this.entry.answer === 'deny' ? 'danger' : 'muted'),
        text: this.settledText(),
        deviceName: this.entry.device?.name ?? '',
        palette: this.palette,
        textSizeIndex: this.textSizeIndex,
      });
    } else {
      Column({ space: 0 }) {
        Column({ space: 8 }) {
          RequestAgentHeading({
            icon: this.entry.subjectKind === 'site' ? 'globe'
              : (this.entry.subjectKind === 'app' ? 'browser' : 'laptop'),
            title: this.entry.subjectKind === 'site'
              ? requestStrings(this.lang).openSiteTitle.replace('{origin}', this.entry.origin ?? '')
              : this.entry.subjectKind === 'app'
                ? requestStrings(this.lang).useAppTitle
                    .replace('{app}', this.entry.appName ?? '')
                    .replace('{host}', this.hostName)
                : requestStrings(this.lang).computerSetupTitle.replace('{host}', this.hostName),
            palette: this.palette,
            textSizeIndex: this.textSizeIndex,
            isDark: this.isDark,
          });

          if (this.entry.subjectKind === 'site') {
            Text(this.entry.origin ?? '')
              .fontSize(scaledFont(13, this.textSizeIndex))
              .fontFamily(MONO_FONT_FAMILY)
              .fontColor(this.palette.ink)
              .padding({ left: 10, right: 10, top: 8, bottom: 8 })
              .backgroundColor(this.palette.codeBlock)
              .borderRadius(10)
              .width('100%');
            Text(requestStrings(this.lang).openSiteBody
              .replace('{agent}', this.agentName || this.agentId || 'Agent')
              .replace('{host}', this.hostName))
              .fontSize(scaledFont(13, this.textSizeIndex))
              .fontColor(this.palette.ink2)
              .width('100%');
          } else if (this.entry.subjectKind === 'app') {
            Text(requestStrings(this.lang).useAppBody
              .replace('{agent}', this.agentName || this.agentId || 'Agent')
              .replace('{host}', this.hostName))
              .fontSize(scaledFont(13.5, this.textSizeIndex))
              .fontColor(this.palette.ink2)
              .width('100%');
          } else {
            Text(requestStrings(this.lang).computerSetupBody.replace('{host}', this.hostName))
              .fontSize(scaledFont(13.5, this.textSizeIndex))
              .fontColor(this.palette.ink2)
              .width('100%');
            if (this.entry.steps.length > 0) {
              Column({ space: 6 }) {
                ForEach(this.entry.steps, (step: ComputerSetupStep) => {
                  Row({ space: 8 }) {
                    KettuIcon({
                      icon: this.entry.done.includes(step) ? 'check-circle' : 'circle',
                      iconSize: 15,
                      tint: this.entry.done.includes(step) ? this.palette.ok : this.palette.ink3,
                    });
                    Text(this.stepLabel(step))
                      .fontSize(scaledFont(13, this.textSizeIndex))
                      .fontColor(this.entry.done.includes(step) ? this.palette.ink3 : this.palette.ink)
                      .layoutWeight(1);
                  }
                  .width('100%')
                  .alignItems(VerticalAlign.Center);
                }, (step: ComputerSetupStep): string => step);
              }
              .width('100%')
              .padding(10)
              .backgroundColor(this.palette.subtle)
              .borderRadius(11);
            }
          }
        }
        .width('100%')
        .padding(12);

        if (!this.answersInDock) {
          Divider().color(this.palette.line).strokeWidth(0.5);
          Column({ space: 6 }) {
            if (this.entry.subjectKind === 'computer_setup') {
              Button(requestStrings(this.lang).notNow)
                .width('100%')
                .height(36)
                .fontSize(scaledFont(13.5, this.textSizeIndex))
                .fontColor(this.palette.ink)
                .backgroundColor(this.palette.subtle)
                .borderRadius(10)
                .enabled(this.online && !this.busy)
                .onClick((): void => { void this.runDeclineSetup(); });
            } else {
              Button(requestStrings(this.lang).allowForSession)
                .width('100%')
                .height(38)
                .fontSize(scaledFont(13.5, this.textSizeIndex))
                .fontWeight(FontWeight.Medium)
                .fontColor(this.palette.primaryInk)
                .backgroundColor(this.palette.primaryBg)
                .borderRadius(10)
                .enabled(this.online && !this.busy)
                .onClick((): void => {
                  if (this.entry.subjectKind === 'site') void this.runSite('session');
                  else void this.runApp('session');
                });
              Row({ space: 8 }) {
                Button(requestStrings(this.lang).dontAllow)
                  .layoutWeight(1)
                  .height(36)
                  .fontSize(scaledFont(13, this.textSizeIndex))
                  .fontColor(this.palette.danger)
                  .backgroundColor(this.palette.dangerTint)
                  .borderRadius(10)
                  .enabled(this.online && !this.busy)
                  .onClick((): void => {
                    if (this.entry.subjectKind === 'site') void this.runSite('deny');
                    else void this.runApp('deny');
                  });
                Button(requestStrings(this.lang).alwaysAllow)
                  .layoutWeight(1)
                  .height(36)
                  .fontSize(scaledFont(13, this.textSizeIndex))
                  .fontColor(this.palette.ink)
                  .backgroundColor(this.palette.subtle)
                  .borderRadius(10)
                  .enabled(this.online && !this.busy)
                  .onClick((): void => {
                    if (this.entry.subjectKind === 'site') void this.runSite('project');
                    else void this.runApp('always');
                  });
              }
              .width('100%');
            }
          }
          .width('100%')
          .padding(10);
        } else {
          Divider().color(this.palette.lineSubtle).strokeWidth(0.5);
          RequestWaitingFooter({
            expiresAt: this.entry.expiresAt ?? 0,
            palette: this.palette,
            lang: this.lang,
            textSizeIndex: this.textSizeIndex,
          });
        }
      }
      .width('100%')
      .backgroundColor(this.palette.card)
      .borderRadius(16)
      .border({ width: 1, color: this.palette.attRing });
    }
  }
}

// MARK: Control Ask & Control Note

@Component
export struct ControlAskCard {
  @Prop entry: ControlAskEntry;
  @Prop hostName: string = '';
  @Prop online: boolean = true;
  @Prop answersInDock: boolean = false;
  @Prop palette: ThemePalette;
  @Prop lang: AppLanguage = 'en';
  @Prop textSizeIndex: number = 2;
  @Prop isDark: boolean = false;
  @State busy: boolean = false;
  onAnswer: (entryId: string, outcome: ControlAskAnswer) => Promise<void> = async () => {};

  private surfaceIcon(): string {
    if (this.entry.surface === 'browser') return 'browser';
    if (this.entry.surface === 'device') return 'phone';
    if (this.entry.surface === 'terminal') return 'terminal';
    return 'laptop';
  }

  private stepTitle(): string {
    const s = requestStrings(this.lang);
    let base = s.controlOther;
    if (this.entry.step === 'sign_in') base = s.controlSignIn;
    else if (this.entry.step === 'code') base = s.controlCode;
    else if (this.entry.step === 'check') base = s.controlCheck;
    return this.entry.target !== undefined && this.entry.target.length > 0 ? `${base} · ${this.entry.target}` : base;
  }

  private async submit(outcome: ControlAskAnswer): Promise<void> {
    if (!this.online || this.busy) return;
    this.busy = true;
    try { await this.onAnswer(this.entry.id, outcome); } finally { this.busy = false; }
  }

  private settledText(): string {
    const s = requestStrings(this.lang);
    if (this.entry.outcome === 'done') return s.controlDoneLine.replace('{step}', this.stepTitle());
    if (this.entry.outcome === 'skipped') return s.controlSkippedLine.replace('{step}', this.stepTitle());
    return s.controlEndedLine;
  }

  build() {
    if (this.entry.outcome !== undefined) {
      RequestDoneLine({
        icon: this.entry.outcome === 'done' ? 'check-circle' : 'minus-circle',
        tone: this.entry.outcome === 'done' ? 'ok' : 'muted',
        text: this.settledText(),
        deviceName: this.entry.device?.name ?? '',
        palette: this.palette,
        textSizeIndex: this.textSizeIndex,
      });
    } else {
      Column({ space: 0 }) {
        Column({ space: 8 }) {
          RequestAgentHeading({
            icon: this.surfaceIcon(),
            title: this.stepTitle(),
            palette: this.palette,
            textSizeIndex: this.textSizeIndex,
            isDark: this.isDark,
          });
          if (this.entry.reason.length > 0) {
            RequestReasonBar({ reason: this.entry.reason, palette: this.palette, textSizeIndex: this.textSizeIndex });
          }
          Text(requestStrings(this.lang).controlComputerNote.replace('{host}', this.hostName))
            .fontSize(scaledFont(12.5, this.textSizeIndex))
            .fontColor(this.palette.ink3)
            .width('100%');
        }
        .width('100%')
        .padding(12);

        if (!this.answersInDock) {
          Divider().color(this.palette.line).strokeWidth(0.5);
          Row({ space: 8 }) {
            Button(requestStrings(this.lang).skip)
              .layoutWeight(1)
              .height(38)
              .fontSize(scaledFont(13.5, this.textSizeIndex))
              .fontColor(this.palette.ink2)
              .backgroundColor(this.palette.subtle)
              .borderRadius(10)
              .enabled(this.online && !this.busy)
              .onClick((): void => { void this.submit('skipped'); });
            Button(requestStrings(this.lang).done)
              .layoutWeight(1)
              .height(38)
              .fontSize(scaledFont(13.5, this.textSizeIndex))
              .fontWeight(FontWeight.Medium)
              .fontColor(this.palette.primaryInk)
              .backgroundColor(this.palette.primaryBg)
              .borderRadius(10)
              .enabled(this.online && !this.busy)
              .onClick((): void => { void this.submit('done'); });
          }
          .width('100%')
          .padding(10);
        } else {
          Divider().color(this.palette.lineSubtle).strokeWidth(0.5);
          RequestWaitingFooter({ palette: this.palette, lang: this.lang, textSizeIndex: this.textSizeIndex });
        }
      }
      .width('100%')
      .backgroundColor(this.palette.card)
      .borderRadius(16)
      .border({ width: 1, color: this.palette.attRing });
    }
  }
}

@Component
export struct ControlNoteDivider {
  @Prop entry: ControlNoteEntry;
  @Prop palette: ThemePalette;
  @Prop lang: AppLanguage = 'en';
  @Prop textSizeIndex: number = 2;

  private labelText(): string {
    const s = requestStrings(this.lang);
    if (this.entry.event === 'paused') {
      return s.controlPaused.replace('{app}', this.entry.app ?? this.entry.surface);
    }
    return s.controlHandedBack
      .replace('{surface}', this.entry.surface)
      .replace('{time}', stepTime(this.entry.durationMs ?? 0, this.lang === 'zh-CN'));
  }

  build() {
    Row({ space: 8 }) {
      Divider().layoutWeight(1).color(this.palette.lineSubtle).strokeWidth(0.5);
      Text(this.labelText())
        .fontSize(scaledFont(12, this.textSizeIndex))
        .fontColor(this.palette.threadFaint)
        .maxLines(1);
      Divider().layoutWeight(1).color(this.palette.lineSubtle).strokeWidth(0.5);
    }
    .width('100%')
    .padding({ top: 4, bottom: 4 })
    .alignItems(VerticalAlign.Center);
  }
}
