// New session's composer, part for part as Kettu for iOS's NewSessionView draws it: the field's
// card in a tray — the task box, +, the mode chip, the model chip and the send face — and under
// it the tray's row, naming the computer, the project and where the session works.
// ComposerMenuLayer is the matching overlay the page draws over everything: the mode, model,
// computer and project menus in cards right at their buttons, as on iOS.

import { camera } from '@kit.CameraKit';
import type { BotGrantLevel, ConfigChoice, SessionCommand, SessionConfig } from '@kettu/kit';
import { activeSpeed, isBooleanOption, shownEffortName, ultracodeOn } from '@kettu/kit';
import type { HostSummary, SessionSummary } from '@kettu/kit';
import type { LiveAgent, LiveProject } from '../state/LiveSessions';
import type { DraftTile } from '../state/AttachmentDraft';
import type { AttachmentSource } from '../state/AttachmentPicker';
import type { ThemePalette } from '../theme/Palette';
import type { KettuStrings } from '../theme/Strings';
import { sessionStrings } from '../theme/SessionStrings';
import { scaledFont } from '../theme/Typography';
import { KettuIcon } from './KettuIcon';
import { HostIcon } from './HostIcon';
import { ConnectionMark } from './ConnectionMark';
import { TurnDots } from './TurnDots';
import { DashedFolder, OnlineMark, TrayItem } from './ComposerParts';
import { ProjectIconMark } from './ProjectIconMark';
import { isFullAccessMode, ModeMenuCard, modeIconOf } from './ModeMenuCard';
import { ModelMenuCard } from './ModelMenuCard';
import type { MenuStrings } from './ModelMenuCard';
import { AttachmentTray } from './AttachmentTray';
import { attachmentsReady } from '../state/AttachmentDraft';
import { BOTTOM_INSET_KEY } from '../entryability/EntryAbility';

export type ComposerCardKind = 'none' | 'mode' | 'model' | 'computer' | 'project' | 'commands';

/** Where the rows the menus anchor to are, in window coordinates, in vp. */
export interface ComposerGeometry {
  controlsY: number;
  trayItemY: number;
  composerY: number;
}

/** The composer's send button: gray while there is nothing to send, the blue tint once there is. */
@Component
struct SendFace {
  @Prop ready: boolean = false;
  @Prop starting: boolean = false;
  @Prop palette: ThemePalette;

  build() {
    Stack({ alignContent: Alignment.Center }) {
      if (this.starting) {
        TurnDots({ phase: 'chase', color: this.palette.ink3, dotGridSize: 16 });
      } else {
        KettuIcon({ icon: 'send-up', iconSize: 17, tint: this.ready ? this.palette.primaryInk : this.palette.threadFaint });
      }
    }
    .width(34)
    .height(34)
    .borderRadius(17)
    .backgroundColor(this.ready ? this.palette.primaryBg : this.palette.selected);
  }
}

@Component
export struct NewSessionComposer {
  @StorageProp(BOTTOM_INSET_KEY) bottomInset: number = 0;
  editor: TextAreaController = new TextAreaController();
  @Prop text: string = '';
  @Prop parent: SessionSummary | undefined = undefined;
  @Prop returnToSend: boolean = false;
  @Prop items: DraftTile[] = [];
  @Prop canAttach: boolean = false;
  @Prop enabledState: boolean = false;
  @Prop palette: ThemePalette;
  @Prop strings: KettuStrings;
  @Prop textSizeIndex: number = 2;
  @Prop isDark: boolean = false;
  @Prop host: HostSummary | undefined = undefined;
  @Prop project: LiveProject | undefined = undefined;
  @Prop noProject: boolean = false;
  @Prop hostsCount: number = 0;
  @Prop agents: LiveAgent[] = [];
  @Prop agentId: string = '';
  @Prop config: SessionConfig[] = [];
  @Prop starting: boolean = false;
  @Prop openCard: ComposerCardKind = 'none';
  @Prop worktreeLabel: string = '';
  @Prop worktreeActive: boolean = false;
  @Prop canPickWorktree: boolean = false;
  @Prop workflowName: string = '';
  @Prop hasWorkflows: boolean = false;
  onText: (text: string) => void = () => {};
  onRemoveAttachment: (key: string) => void = () => {};
  onSend: () => void = () => {};
  onCardToggle: (kind: ComposerCardKind) => void = () => {};
  onTapWorktree: () => void = () => {};
  onTapWorkflow: () => void = () => {};
  onGeometry: (geometry: ComposerGeometry) => void = () => {};
  private controlsY: number = 0;
  private trayItemY: number = 0;
  private composerY: number = 0;

  private modeOption(): SessionConfig | undefined {
    return this.config.find((option: SessionConfig): boolean => option.category === 'mode' && !isBooleanOption(option));
  }

  private modelOption(): SessionConfig | undefined {
    return this.config.find((option: SessionConfig): boolean => option.category === 'model' && !isBooleanOption(option));
  }

  private canStart(): boolean {
    return this.enabledState && !this.starting && attachmentsReady(this.items);
  }

  private measure(): void {
    this.onGeometry({ controlsY: this.controlsY, trayItemY: this.trayItemY, composerY: this.composerY });
  }

  build() {
    Column() {
      Column({ space: 0 }) {
        if (this.items.length > 0) {
          AttachmentTray({
            items: this.items, palette: this.palette, strings: this.strings, textSizeIndex: this.textSizeIndex,
            onRemoveAttachment: (key: string): void => this.onRemoveAttachment(key),
          });
        }
        TextArea({ placeholder: this.parent === undefined ? this.strings.nsDescribeTask :
          (this.strings.language === 'zh-CN' ? '要它做什么？' : 'What should it do?'), text: this.text, controller: this.editor })
          .fontSize(scaledFont(16, this.textSizeIndex))
          .fontColor(this.palette.ink)
          .placeholderColor(this.palette.faint)
          .backgroundColor(Color.Transparent)
          .enterKeyType(this.returnToSend ? EnterKeyType.Send : EnterKeyType.NEW_LINE)
          .constraintSize({ minHeight: 53, maxHeight: 160 })
          .width('100%')
          .padding({ left: 14, right: 14, bottom: 2 })
          .onTouch((event: TouchEvent): void => event.stopPropagation())
          .onSubmit((): void => { if (this.returnToSend && this.canStart()) this.onSend(); })
          .onChange((value: string): void => this.onText(value));
        Row({ space: 4 }) {
          this.AttachButton();
          if (this.workflowName.length > 0) {
            Row({ space: 5 }) {
              KettuIcon({ icon: 'flowchart', iconSize: 13, tint: this.palette.fox });
              Text(this.workflowName)
                .fontSize(scaledFont(13, this.textSizeIndex))
                .fontWeight(FontWeight.Medium)
                .fontColor(this.palette.fox)
                .maxLines(1)
                .textOverflow({ overflow: TextOverflow.Ellipsis })
                .constraintSize({ maxWidth: 130 });
              KettuIcon({ icon: 'chevron-down', iconSize: 11, tint: this.palette.fox });
            }
            .height(30)
            .padding({ left: 9, right: 8 })
            .borderRadius(15)
            .backgroundColor(this.palette.attTint)
            .alignItems(VerticalAlign.Center)
            .onClick((): void => this.onTapWorkflow());
          } else {
            this.ModeChip();
            if (this.hasWorkflows) {
              Stack({ alignContent: Alignment.Center }) {
                KettuIcon({ icon: 'flowchart', iconSize: 15, tint: this.palette.threadMuted });
              }
              .width(30)
              .height(30)
              .borderRadius(15)
              .backgroundColor(this.palette.subtle)
              .onClick((): void => this.onTapWorkflow());
            }
          }
          Row() {
            if (this.workflowName.length === 0) {
              this.ModelChip();
            }
          }
          .layoutWeight(1)
          .justifyContent(FlexAlign.End);
          Row() {
            SendFace({ ready: this.enabledState && !this.starting && attachmentsReady(this.items), starting: this.starting, palette: this.palette });
          }
          .onClick(() => {
            if (this.canStart()) this.onSend();
          })
          .enabled(this.enabledState && !this.starting && attachmentsReady(this.items))
          .accessibilityText(this.strings.nsStartSession);
        }
        .width('100%')
        .padding({ left: 8, right: 8, bottom: 8 })
        .onAreaChange((_old: Area, next: Area): void => {
          this.controlsY = Number(next.globalPosition.y);
          this.measure();
        });
      }
      .width('100%')
      .padding({ top: 7 })
      .backgroundColor(this.palette.card)
      .borderRadius(25)
      .border({ width: 0.5, color: this.palette.line })
      .shadow({ radius: 6, color: '#12000000', offsetY: 2 })
      .clip(true);

      // The tray's row: the computer, the project and where the session works.
      if (this.parent !== undefined) {
        Row({ space: 5 }) {
          Stack({ alignContent: Alignment.TopEnd }) {
            HostIcon({ platform: this.host?.platform ?? '', iconSize: 14, tint: this.palette.ink3 });
            ConnectionMark({ signal: this.host?.signal ?? (this.host && this.host.connection !== 'offline' ? 'connected' : 'offline'),
              palette: this.palette, dotSize: 5 }).offset({ x: 3, y: -3 });
          }.margin({ right: 3 });
          Text(this.host?.name ?? this.parent.hostName)
            .fontSize(scaledFont(12.5, this.textSizeIndex)).fontColor(this.palette.ink3)
            .maxLines(1).textOverflow({ overflow: TextOverflow.Ellipsis }).constraintSize({ maxWidth: '28%' });
          Text('/').fontSize(13).fontColor(this.palette.faint);
          ProjectIconMark({ icon: this.project?.icon, markSize: 15, fallbackKind: this.parent.scratch ? 'dashed' : 'folder',
            defaultIconTint: this.palette.iconInk, palette: this.palette });
          Text(this.parent.scratch ? this.strings.nsNoProject : this.parent.projectName)
            .fontSize(scaledFont(12.5, this.textSizeIndex)).fontColor(this.palette.ink2)
            .maxLines(1).textOverflow({ overflow: TextOverflow.Ellipsis }).constraintSize({ maxWidth: '25%' });
          if (this.parent.branch) {
            KettuIcon({ icon: 'branch', iconSize: 13, tint: this.palette.ink3 });
            Text(this.parent.branch)
              .fontSize(scaledFont(12.5, this.textSizeIndex)).fontColor(this.palette.ink2)
              .maxLines(1).textOverflow({ overflow: TextOverflow.Ellipsis }).ellipsisMode(EllipsisMode.CENTER)
              .layoutWeight(1).textAlign(TextAlign.End);
          }
        }
        .width('100%').constraintSize({ minHeight: 34 }).padding({ left: 16, right: 16 });
      } else {
        this.LocationPickerRow();
      }
    }
    .width('100%')
    .padding({ left: 8, right: 8, bottom: 2 })
    .margin({ bottom: this.bottomInset })
    .borderRadius(30)
    .backgroundColor(this.palette.tray)
    .onAreaChange((_old: Area, next: Area): void => {
      this.composerY = Number(next.globalPosition.y);
      this.measure();
    });
  }

  // MARK: The controls

  @Builder
  private LocationPickerRow() {
    Row({ space: 14 }) {
      Row() {
        TrayItem({
          title: this.host?.name ?? this.strings.nsNoComputer,
          icon: this.host?.platform === 'win32' ? 'windows' : 'computer',
          picks: true,
          palette: this.palette,
          textSizeIndex: this.textSizeIndex,
          enabledState: this.hostsCount > 0,
          onTap: (): void => this.onCardToggle('computer'),
        });
      }
      .onAreaChange((_old: Area, next: Area): void => {
        this.trayItemY = Number(next.globalPosition.y);
        this.measure();
      });
      Row({ space: 6 }) {
        ProjectIconMark({
          icon: this.noProject || this.project === undefined ? undefined : this.project.icon,
          markSize: 15,
          fallbackKind: this.noProject || this.project === undefined ? 'dashed' : 'folder',
          repo: this.project !== undefined && (this.project.isRepository === true ||
            (this.project.repositories !== undefined && this.project.repositories.length > 0)),
          defaultIconTint: this.palette.ink3,
          palette: this.palette,
        });
        Text(this.noProject || this.project === undefined ? this.strings.nsNoProject : this.project.name)
          .fontSize(scaledFont(12.5, this.textSizeIndex))
          .fontWeight(FontWeight.Medium)
          .fontColor(this.palette.ink2)
          .maxLines(1)
          .textOverflow({ overflow: TextOverflow.Ellipsis });
        KettuIcon({ icon: 'chevron-down', iconSize: 11, tint: this.palette.faint });
      }
      .layoutWeight(1)
      .opacity(this.host === undefined ? 0.45 : 1)
      .onClick((): void => {
        if (this.host !== undefined) this.onCardToggle('project');
      });
      Row({ space: 5 }) {
        KettuIcon({
          icon: 'branch',
          iconSize: 13,
          tint: this.worktreeActive ? this.palette.control : this.palette.ink3,
        });
        Text(this.worktreeLabel.length > 0 ? this.worktreeLabel : this.strings.nsLocal)
          .fontSize(scaledFont(12.5, this.textSizeIndex))
          .fontWeight(FontWeight.Medium)
          .fontColor(this.worktreeActive ? this.palette.control : this.palette.ink2)
          .maxLines(1)
          .textOverflow({ overflow: TextOverflow.Ellipsis })
          .constraintSize({ maxWidth: 108 });
        if (this.canPickWorktree) {
          KettuIcon({
            icon: 'chevron-down',
            iconSize: 11,
            tint: this.worktreeActive ? this.palette.control : this.palette.faint,
          });
        }
      }
      .opacity(this.canPickWorktree ? 1 : 0.65)
      .onClick((): void => {
        if (this.canPickWorktree) this.onTapWorktree();
      });
    }
    .width('100%')
    .constraintSize({ minHeight: 34 })
    .padding({ left: 18, right: 18 })
    .alignItems(VerticalAlign.Center);
  }

  @Builder
  private AttachButton() {
    Row() {
      KettuIcon({ icon: 'plus', iconSize: 20, tint: this.palette.threadMuted });
    }
    .width(34)
    .height(34)
    .justifyContent(FlexAlign.Center)
    .borderRadius(10)
    .backgroundColor(this.openCard === 'commands' ? this.palette.subtle : Color.Transparent)
    .onClick(() => this.onCardToggle('commands'))
    .accessibilityText(sessionStrings(this.strings.language).addAttachment);
  }

  @Builder
  private ModeChip() {
    if (this.modeOption() !== undefined) {
      Row({ space: 4 }) {
        KettuIcon({
          icon: modeIconOf(this.modeChipValue(), this.modeChipName()),
          iconSize: 18,
          tint: isFullAccessMode(this.modeChipValue(), this.modeChipName()) ? this.palette.dangerStrong : this.palette.ink,
        });
        Text(this.modeChipName())
          .fontSize(14)
          .fontWeight(FontWeight.Medium)
          .fontColor(isFullAccessMode(this.modeChipValue(), this.modeChipName()) ? this.palette.dangerStrong : this.palette.ink)
          .maxLines(1)
          .textOverflow({ overflow: TextOverflow.Ellipsis })
          .constraintSize({ maxWidth: 90 });
      }
      .constraintSize({ minHeight: 34 })
      .padding({ left: 4, right: 4 })
      .borderRadius(10)
      .backgroundColor(this.openCard === 'mode' ? this.palette.subtle : Color.Transparent)
      .onClick(() => this.onCardToggle('mode'))
      .accessibilityText(this.strings.nsPermissionMode);
    }
  }

  private modeChipValue(): string {
    const option = this.modeOption();
    return typeof option?.value === 'string' ? option.value : '';
  }

  private modeChipName(): string {
    const option = this.modeOption();
    if (option === undefined) return '';
    const choice = option.choices.find((item: ConfigChoice): boolean => item.value === option.value);
    return choice?.name ?? String(option.value);
  }

  @Builder
  private ModelChip() {
    if (this.agentId.length > 0) {
      Row({ space: 4 }) {
        OnlineMark({
          agentId: this.agentId,
          agentName: this.agents.find((agent: LiveAgent): boolean => agent.id === this.agentId)?.name ?? this.agentId,
          markSize: 16,
          online: this.host !== undefined,
          isDark: this.isDark,
          cardColor: this.palette.card,
        });
        Text(this.modelChipName())
          .fontSize(14)
          .fontWeight(FontWeight.Medium)
          .fontColor(this.palette.ink)
          .maxLines(1)
          .textOverflow({ overflow: TextOverflow.Ellipsis })
          .flexShrink(1);
        if (this.speedBadge() !== null) {
          Row({ space: 2.5 }) {
            KettuIcon({ icon: 'bolt', iconSize: 11, tint: this.speedBadge() === 'ultrafast' ? this.palette.warning : this.palette.control });
            Text(this.speedLabel())
              .fontSize(11)
              .fontWeight(FontWeight.Medium)
              .fontColor(this.speedBadge() === 'ultrafast' ? this.palette.warning : this.palette.control);
          }
          .padding({ left: 5, right: 5 })
          .height(18)
          .borderRadius(5)
          .backgroundColor(this.speedBadge() === 'ultrafast' ? this.palette.warningTint : this.palette.controlTint);
        } else if (this.effortName().length > 0 && !ultracodeOn(this.config)) {
          Text(this.effortName())
            .fontSize(14)
            .fontColor(this.palette.threadMuted)
            .maxLines(1)
            .textOverflow({ overflow: TextOverflow.Ellipsis })
            .constraintSize({ maxWidth: 50 });
        }
        KettuIcon({ icon: 'chevron-down', iconSize: 14, tint: this.palette.threadFaint });
      }
      .constraintSize({ minHeight: 34 })
      .padding({ left: 4, right: 4 })
      .borderRadius(10)
      .clip(true)
      .backgroundColor(this.openCard === 'model' ? this.palette.subtle : Color.Transparent)
      .onClick(() => this.onCardToggle('model'))
      .accessibilityText(this.strings.nsModel);
    }
  }

  private modelChipName(): string {
    const option = this.modelOption();
    if (option === undefined) {
      return this.agents.find((agent: LiveAgent): boolean => agent.id === this.agentId)?.name ?? this.agentId;
    }
    const choice = option.choices.find((item: ConfigChoice): boolean => item.value === option.value);
    return choice?.name ?? String(option.value);
  }

  private speedBadge(): string | null {
    const speed = activeSpeed(this.config);
    if (speed === null) return null;
    return speed.ultrafast ? 'ultrafast' : 'fast';
  }

  private speedLabel(): string {
    return activeSpeed(this.config)?.label ?? '';
  }

  private effortName(): string {
    const effort = this.config.find((option: SessionConfig): boolean => option.category === 'thought_level' && !isBooleanOption(option));
    if (effort === undefined) return '';
    return shownEffortName(effort) ?? '';
  }
}

/**
 * The floating menu cards over the page, right at their buttons: a tap outside closes them, and
 * the light shade covers the page while the model menu is open. Rendered by the page as a sibling
 * over the composer, since the cards reach over everything the page shows.
 */
@Component
export struct ComposerMenuLayer {
  @State cameraAvailable: boolean = false;
  @Prop @Watch('checkCamera') card: ComposerCardKind = 'none';
  @Prop geometry: ComposerGeometry;
  @Prop palette: ThemePalette;
  @Prop strings: KettuStrings;
  @Prop textSizeIndex: number = 2;
  @Prop isDark: boolean = false;
  @Prop topBarHeight: number = 108;
  @Prop host: HostSummary | undefined = undefined;
  @Prop onlineHosts: HostSummary[] = [];
  @Prop project: LiveProject | undefined = undefined;
  @Prop noProject: boolean = false;
  @Prop projectsList: LiveProject[] = [];
  @Prop agents: LiveAgent[] = [];
  @Prop agentId: string = '';
  @Prop config: SessionConfig[] = [];
  @Prop commands: SessionCommand[] = [];
  @Prop canAttach: boolean = false;
  @Prop botChatCeiling: BotGrantLevel | '' = '';
  @Prop modeFooterNote: string = '';
  @Prop modeFooterActionTitle: string = '';
  onModeFooterAction: () => void = () => {};
  onPick: (id: string, value: string | boolean) => void = () => {};
  onChooseHost: (hostId: string) => void = () => {};
  @Prop canBrowse: boolean = false;
  onBrowseFolder: () => void = () => {};
  onChooseProject: (path: string | null) => void = () => {};
  onChooseAgent: (agentId: string) => void = () => {};
  onPickCommand: (command: SessionCommand) => void = () => {};
  onPickAttachment: (source: AttachmentSource) => void = () => {};
  onClose: () => void = () => {};
  @State overlayGlobalY: number = 0;
  @State overlayHeight: number = 0;
  @State overlayWidth: number = 0;

  private modeOption(): SessionConfig | undefined {
    return this.config.find((option: SessionConfig): boolean => option.category === 'mode' && !isBooleanOption(option));
  }

  /** Room above the card's bottom edge before the page's top bar. */
  private menuRoom(anchorMargin: number): number {
    if (this.overlayHeight <= 0) return 320;
    const anchorY = this.overlayGlobalY + this.overlayHeight - anchorMargin;
    return Math.max(160, anchorY - (this.overlayGlobalY + this.topBarHeight + 8));
  }

  private modeBottomMargin(): number {
    if (this.overlayHeight <= 0 || this.geometry.controlsY <= 0) return 90;
    return Math.max(16, this.overlayGlobalY + this.overlayHeight - this.geometry.controlsY + 7);
  }

  private trayBottomMargin(): number {
    if (this.overlayHeight <= 0 || this.geometry.trayItemY <= 0) return 60;
    return Math.max(16, this.overlayGlobalY + this.overlayHeight - this.geometry.trayItemY + 4);
  }

  build() {
    if (this.card !== 'none') {
      Stack({ alignContent: Alignment.Bottom }) {
        // The light shade over the page while the model menu is open, stopping at the composer.
        if (this.card === 'model') {
          Column()
            .width('100%')
            .height(Math.max(0, this.geometry.composerY - this.overlayGlobalY))
            .position({ x: 0, y: 0 })
            .backgroundColor(this.isDark ? '#61000000' : '#1A000000')
            .hitTestBehavior(HitTestMode.Transparent);
        }
        // A tap anywhere outside the card closes it without passing the tap on.
        Column()
          .width('100%')
          .height('100%')
          .backgroundColor('#01000000')
          .onClick(() => this.onClose());
        if (this.card === 'mode') {
          this.ModeCardLayer();
        } else if (this.card === 'model') {
          this.ModelCardLayer();
        } else if (this.card === 'computer') {
          this.ComputerCardLayer();
        } else if (this.card === 'commands') {
          this.CommandsCardLayer();
        } else {
          this.ProjectCardLayer();
        }
      }
      .width('100%')
      .height('100%')
      .transition(TransitionEffect.OPACITY)
      .onClick(() => this.onClose())
      .onAreaChange((_old: Area, next: Area): void => {
        this.overlayGlobalY = Number(next.globalPosition.y);
        this.overlayHeight = Number(next.height);
        this.overlayWidth = Number(next.width);
      });
    }
  }

  // MARK: The cards

  @Builder
  private ModeCardLayer() {
    Stack({ alignContent: Alignment.BottomStart }) {
      Column() {
        if (this.modeOption() !== undefined) {
          ModeMenuCard({
            option: this.modeOption() as SessionConfig,
            palette: this.palette,
            textSizeIndex: this.textSizeIndex,
            cardMaxHeight: this.menuRoom(this.modeBottomMargin()) - 12,
            heading: this.strings.nsPermissionMode,
            botAgentId: this.agentId,
            botChatCeiling: this.botChatCeiling,
            footerNote: this.modeFooterNote,
            footerActionTitle: this.modeFooterActionTitle,
            onFooterAction: (): void => {
              this.onClose();
              this.onModeFooterAction();
            },
            onPick: (value: string): void => {
              const option = this.modeOption();
              if (option !== undefined) this.onPick(option.id, value);
              this.onClose();
            },
          });
        }
      }
      .width(Math.max(200, Math.min(330, this.overlayWidth - 24)))
      .borderRadius(20)
      .backgroundColor(this.palette.raised)
      .border({ width: 0.5, color: this.palette.line })
      .shadow({ radius: 28, color: '#33000000', offsetY: 16 })
      .clip(true)
      .constraintSize({ maxHeight: this.menuRoom(this.modeBottomMargin()) });
    }
    .width('100%')
    .height('100%')
    .padding({ left: 44, right: 12, bottom: this.modeBottomMargin() });
  }

  @Builder
  private ModelCardLayer() {
    Stack({ alignContent: Alignment.BottomEnd }) {
      Column() {
        ModelMenuCard({
          options: this.config,
          agents: this.agents,
          agentId: this.agentId,
          hostName: this.host?.name ?? '',
          palette: this.palette,
          textSizeIndex: this.textSizeIndex,
          isDark: this.isDark,
          cardMaxHeight: this.menuRoom(this.modeBottomMargin()) - 12,
          strings: this.menuStrings(),
          onPick: (id: string, value: string | boolean): void => {
            this.onPick(id, value);
          },
          onSwitchAgent: (picked: string): void => {
            this.onClose();
            this.onChooseAgent(picked);
          },
          onClose: (): void => this.onClose(),
        });
      }
      .width(Math.max(200, Math.min(440, this.overlayWidth - 24)))
      .borderRadius(20)
      .backgroundColor(this.palette.raised)
      .border({ width: 0.5, color: this.palette.line })
      .shadow({ radius: 28, color: '#33000000', offsetY: 16 })
      .clip(true)
      .constraintSize({ maxHeight: this.menuRoom(this.modeBottomMargin()) });
    }
    .width('100%')
    .height('100%')
    .padding({ left: 12, right: 12, bottom: this.modeBottomMargin() });
  }

  /** Attachments and slash commands share the card at the + button. */
  @Builder
  private CommandsCardLayer() {
    Stack({ alignContent: Alignment.BottomStart }) {
      Column() {
        Scroll() {
          Column() {
            this.AttachmentRow('photos', sessionStrings(this.strings.language).photos, 'artifacts');
            this.AttachmentRow('camera', sessionStrings(this.strings.language).camera, 'camera');
            this.AttachmentRow('files', sessionStrings(this.strings.language).files, 'folder');
            Divider().color(this.palette.line).margin({ top: 6, bottom: 6 });
            if (this.commands.length === 0) {
              Text(sessionStrings(this.strings.language).noCommands)
                .fontSize(scaledFont(14, this.textSizeIndex))
                .fontColor(this.palette.ink3)
                .width('100%')
                .textAlign(TextAlign.Center)
                .padding({ top: 18, bottom: 18 });
            }
            ForEach(this.commands, (command: SessionCommand) => {
              this.CommandRow(command);
            }, (command: SessionCommand): string => command.name);
          }
          .width('100%')
          .alignItems(HorizontalAlign.Start);
        }
        .scrollBar(BarState.Off)
        .constraintSize({ maxHeight: this.menuRoom(this.modeBottomMargin()) - 12 })
        .width('100%');
      }
      .width(Math.max(220, Math.min(330, this.overlayWidth - 24)))
      .padding(6)
      .borderRadius(20)
      .backgroundColor(this.palette.raised)
      .border({ width: 0.5, color: this.palette.line })
      .shadow({ radius: 28, color: '#33000000', offsetY: 16 })
      .clip(true)
      .constraintSize({ maxHeight: this.menuRoom(this.modeBottomMargin()) });
    }
    .width('100%')
    .height('100%')
    .padding({ left: 12, right: 12, bottom: this.modeBottomMargin() });
  }

  checkCamera(): void {
    if (this.card !== 'commands') return;
    const context = this.getUIContext().getHostContext();
    try {
      this.cameraAvailable = context !== undefined && canIUse('SystemCapability.Multimedia.Camera.Core') &&
        camera.getCameraManager(context).getSupportedCameras().length > 0;
    } catch {
      this.cameraAvailable = false;
    }
  }

  @Builder
  private AttachmentRow(source: AttachmentSource, label: string, icon: string) {
    Row({ space: 11 }) {
      KettuIcon({ icon: icon, iconSize: 18, tint: this.palette.iconInk });
      Text(label)
        .fontSize(scaledFont(16, this.textSizeIndex))
        .fontColor(this.palette.ink)
        .layoutWeight(1);
    }
    .width('100%')
    .constraintSize({ minHeight: 44 })
    .padding({ left: 12, right: 12, top: 8, bottom: 8 })
    .borderRadius(12)
    .opacity(this.canAttach && (source !== 'camera' || this.cameraAvailable) ? 1 : 0.45)
    .enabled(this.canAttach && (source !== 'camera' || this.cameraAvailable))
    .accessibilityText(label)
    .accessibilityDescription(this.canAttach ? '' : sessionStrings(this.strings.language).attachmentsUnavailable)
    .onClick((): void => {
      if (!this.canAttach) return;
      this.onClose();
      this.onPickAttachment(source);
    });
  }

  @Builder
  private CommandRow(command: SessionCommand) {
    Column({ space: 2 }) {
      Text(`/${command.name}`)
        .fontSize(scaledFont(16, this.textSizeIndex))
        .fontWeight(FontWeight.Medium)
        .fontColor(this.palette.ink)
        .maxLines(1)
        .textOverflow({ overflow: TextOverflow.Ellipsis })
        .width('100%');
      if (command.description.length > 0) {
        Text(command.description)
          .fontSize(scaledFont(13, this.textSizeIndex))
          .fontColor(this.palette.ink3)
          .maxLines(2)
          .textOverflow({ overflow: TextOverflow.Ellipsis })
          .width('100%');
      }
    }
    .width('100%')
    .alignItems(HorizontalAlign.Start)
    .constraintSize({ minHeight: 42 })
    .padding({ left: 12, right: 12, top: 8, bottom: 8 })
    .borderRadius(12)
    .onClick(() => {
      this.onClose();
      this.onPickCommand(command);
    });
  }

  private menuStrings(): MenuStrings {
    return {
      model: this.strings.nsModel,
      speed: this.strings.nsSpeed,
      quality: this.strings.nsQuality,
      cost: this.strings.nsCost,
      moreModels: this.strings.nsMoreModels,
      searchModels: this.strings.nsSearchModels,
      noModelsMatch: this.strings.nsNoModelsMatch,
      switchAgent: this.strings.nsSwitchAgent,
      agentsOn: this.strings.nsAgentsOn,
      varies: this.strings.nsVaries,
      footFrom: this.strings.nsFrom,
    };
  }

  @Builder
  private ComputerCardLayer() {
    Stack({ alignContent: Alignment.BottomStart }) {
      Column() {
        Scroll() {
          Column() {
            ForEach(this.onlineHosts, (host: HostSummary) => {
              Row({ space: 11 }) {
                KettuIcon({ icon: host.platform === 'win32' ? 'windows' : 'computer', iconSize: 18, tint: this.palette.iconInk })
                  .width(20);
                Text(host.name)
                  .fontSize(scaledFont(16, this.textSizeIndex))
                  .fontWeight(this.host?.id === host.id ? FontWeight.Medium : FontWeight.Regular)
                  .fontColor(this.palette.ink)
                  .maxLines(1)
                  .textOverflow({ overflow: TextOverflow.Ellipsis })
                  .layoutWeight(1);
                if (this.host?.id === host.id) {
                  KettuIcon({ icon: 'check', iconSize: 16, tint: this.palette.control });
                }
              }
              .width('100%')
              .constraintSize({ minHeight: 48 })
              .padding({ left: 12, right: 12 })
              .borderRadius(12)
              .backgroundColor(this.host?.id === host.id ? this.palette.hover : Color.Transparent)
              .onClick(() => {
                this.onClose();
                this.onChooseHost(host.id);
              });
            }, (host: HostSummary): string => host.id);
          }
          .width('100%')
          .alignItems(HorizontalAlign.Start);
        }
        .scrollBar(BarState.Off)
        .constraintSize({ maxHeight: this.menuRoom(this.trayBottomMargin()) - 12 })
        .width('100%');
      }
      .width(Math.max(200, Math.min(420, this.overlayWidth - 24)))
      .padding(6)
      .borderRadius(20)
      .backgroundColor(this.palette.raised)
      .border({ width: 0.5, color: this.palette.line })
      .shadow({ radius: 28, color: '#33000000', offsetY: 16 })
      .clip(true)
      .constraintSize({ maxHeight: this.menuRoom(this.trayBottomMargin()) });
    }
    .width('100%')
    .height('100%')
    .padding({ left: 12, right: 12, bottom: this.trayBottomMargin() });
  }

  @Builder
  private ProjectCardLayer() {
    Stack({ alignContent: Alignment.BottomStart }) {
      Column() {
        Scroll() {
          Column() {
            this.ProjectRow(null);
            ForEach(this.projectsList, (project: LiveProject) => {
              this.ProjectRow(project);
            }, (project: LiveProject): string => project.path);
            Divider().color(this.palette.line);
            Row({ space: 11 }) {
              KettuIcon({ icon: 'folder-open', iconSize: 18, tint: this.palette.iconInk });
              Text(this.strings.nsBrowseFolder.replace('{host}', this.host?.name ?? ''))
                .fontSize(scaledFont(16, this.textSizeIndex)).fontColor(this.palette.ink)
                .maxLines(2).textOverflow({ overflow: TextOverflow.Ellipsis }).layoutWeight(1);
            }
            .width('100%').constraintSize({ minHeight: 44 }).padding({ left: 12, right: 12 })
            .enabled(this.canBrowse).opacity(this.canBrowse ? 1 : 0.5)
            .onClick(() => { this.onClose(); this.onBrowseFolder(); });
          }
          .width('100%')
          .alignItems(HorizontalAlign.Start);
        }
        .scrollBar(BarState.Off)
        .constraintSize({ maxHeight: this.menuRoom(this.trayBottomMargin()) - 12 })
        .width('100%');
      }
      .width(Math.max(200, Math.min(300, this.overlayWidth - 24)))
      .padding(6)
      .borderRadius(20)
      .backgroundColor(this.palette.raised)
      .border({ width: 0.5, color: this.palette.line })
      .shadow({ radius: 28, color: '#33000000', offsetY: 16 })
      .clip(true)
      .constraintSize({ maxHeight: this.menuRoom(this.trayBottomMargin()) });
    }
    .width('100%')
    .height('100%')
    .padding({ left: 12, right: 12, bottom: this.trayBottomMargin() });
  }

  @Builder
  private ProjectRow(project: LiveProject | null) {
    Row({ space: 11 }) {
      if (project === null) {
        DashedFolder({ markSize: 18, tint: this.palette.iconInk })
          .width(20);
      } else {
        Stack({ alignContent: Alignment.Center }) {
          ProjectIconMark({
            icon: project.icon,
            markSize: 18,
            fallbackKind: 'folder',
            repo: project.isRepository === true || (project.repositories !== undefined && project.repositories.length > 0),
            defaultIconTint: this.palette.control,
            palette: this.palette,
          });
        }
        .width(20);
      }
      Text(project === null ? this.strings.nsNoProject : project.name)
        .fontSize(scaledFont(16, this.textSizeIndex))
        .fontWeight(this.isProjectSelected(project) ? FontWeight.Medium : FontWeight.Regular)
        .fontColor(this.palette.ink)
        .maxLines(1)
        .textOverflow({ overflow: TextOverflow.Ellipsis })
        .layoutWeight(1);
      if (this.isProjectSelected(project)) {
        KettuIcon({ icon: 'check', iconSize: 16, tint: this.palette.control });
      }
    }
    .width('100%')
    .constraintSize({ minHeight: 42 })
    .padding({ left: 12, right: 12 })
    .borderRadius(12)
    .backgroundColor(this.isProjectSelected(project) ? this.palette.hover : Color.Transparent)
    .onClick(() => {
      this.onClose();
      this.onChooseProject(project === null ? null : project.path);
    });
  }

  private isProjectSelected(project: LiveProject | null): boolean {
    if (project === null) return this.noProject || this.project === undefined;
    return this.project?.path === project.path;
  }
}
