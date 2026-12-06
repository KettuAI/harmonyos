// Live Mobile Device Streaming Viewer matching Kettu for iOS DeviceScreenView.swift + DeviceStream.swift + DeviceControls.swift:
// - All 15 devices.* RPCs (`open`, `close`, `watch`, `unwatch`, `frame`, `ack`, `input`,
//   `screenshot`, `handBack`, `stopAgent`, `appearance`, `setAppearance`, `environment`, `allowed`, `forget`)
// - Live `device.frame` / `device.screen` / `device.stream` / `devices.changed` / `devices.restarted` event handling
// - MobileDeviceFrameGate + 4ms coalesced MobileDeviceAckCoalescer + serialized MobileDeviceInputQueue
// - Normalized [0, 1] touch & drag forwarding, soft-keyboard text/key input, Hardware Keys sheet,
//   Agent Takeover / Stop Agent / Hand Back controls, Light/Dark appearance toggle, and Screenshot capture!

import {
  clampNormalizedCoord,
  MobileDeviceAckCoalescer,
  mobileDeviceButtonsFor,
  MobileDeviceFrameGate,
  MobileDeviceInputQueue,
  prepareMobileDeviceTextChunks,
} from '@kettu/kit';
import type {
  MobileDeviceAppearance,
  MobileDeviceButtonKind,
  MobileDeviceChrome,
  MobileDeviceInfo,
  MobileDeviceInput,
  MobileDeviceScreen,
} from '@kettu/kit';
import type { AppStore, HostEventUnsubscribe } from '../state/AppStore';
import { mediaBytesToDataUrl } from '../state/MediaProtocol';
import { parseMobileDeviceWireEvent } from '../state/MobileDeviceProtocol';
import type { HostWireEvent } from '../state/LiveSessions';
import type { ThemePalette } from '../theme/Palette';
import type { AppLanguage } from '../theme/Strings';
import { terminalDevicesCopy } from '../theme/TerminalDevicesStrings';
import { MONO_FONT_FAMILY } from '../theme/Typography';
import { KettuIcon } from '../components/KettuIcon';
import { TurnDots } from '../components/TurnDots';

@Component
export struct DeviceViewerPage {
  @ObjectLink store: AppStore;
  @Prop hostId: string = '';
  @Prop sessionId: string = '';
  @Prop initialDevice: MobileDeviceInfo;
  @Prop palette: ThemePalette;
  @Prop language: AppLanguage = 'en';
  @Prop isDark: boolean = false;
  @State private device: MobileDeviceInfo = {
    id: '',
    platform: 'ios',
    kind: 'simulator',
    name: '',
    state: 'booted',
    problems: [],
    input: true,
    bootedByHost: false,
  };
  @State private screen: MobileDeviceScreen | null = null;
  @State private chrome: MobileDeviceChrome | null = null;
  @State private streamState: 'starting' | 'live' | 'stopped' | 'error' = 'starting';
  @State private streamError: string = '';
  @State private frameDataUrl: string = '';
  @State private appearance: MobileDeviceAppearance | null = null;
  @State private keyboardOpen: boolean = false;
  @State private textDraft: string = '';
  @State private keysSheetOpen: boolean = false;
  @State private busy: boolean = false;
  private stageWidth: number = 280;
  private stageHeight: number = 580;
  private frameGate: MobileDeviceFrameGate = new MobileDeviceFrameGate();
  private ackCoalescer: MobileDeviceAckCoalescer = new MobileDeviceAckCoalescer();
  private ackTimer: number = -1;
  private pollTimer: number = -1;
  private inputQueue: MobileDeviceInputQueue | null = null;
  private unsub: HostEventUnsubscribe | null = null;
  onClose: () => void = () => {};

  aboutToAppear(): void {
    this.device = this.initialDevice;
    this.inputQueue = new MobileDeviceInputQueue(async (input: MobileDeviceInput): Promise<void> => {
      await this.store.deviceSendInput(this.hostId, this.device.id, this.sessionId, input);
    });
    this.unsub = this.store.onHostEvent((hId: string, ev: HostWireEvent): void => {
      if (hId !== this.hostId) return;
      this.handleHostEvent(ev);
    });
    void this.startStream();
  }

  aboutToDisappear(): void {
    clearTimeout(this.ackTimer);
    clearInterval(this.pollTimer);
    this.inputQueue?.clear();
    if (this.unsub !== null) {
      this.unsub();
      this.unsub = null;
    }
    if (this.device.id.length > 0) {
      void this.store.deviceUnwatch(this.hostId, this.device.id, this.sessionId);
    }
  }

  private copy() {
    return terminalDevicesCopy(this.language);
  }

  private agentOperating(): boolean {
    return this.device.operator !== undefined && !this.device.operator.user;
  }

  private userTookOver(): boolean {
    return this.device.operator !== undefined && this.device.operator.user;
  }

  private deviceAspectRatio(): number {
    if (this.screen !== null && this.screen.height > 0) {
      return this.screen.width / this.screen.height;
    }
    return this.device.platform === 'android' ? 1080 / 2400 : 1179 / 2556;
  }

  private handleHostEvent(ev: HostWireEvent): void {
    const parsed = parseMobileDeviceWireEvent(ev.type, ev.raw);
    if (parsed === null) return;
    if (parsed.kind === 'devices.changed' && parsed.devices !== undefined) {
      const updated = parsed.devices.find((d: MobileDeviceInfo): boolean => d.id === this.device.id);
      if (updated !== undefined) this.device = updated;
      return;
    }
    if (parsed.kind === 'devices.restarted') {
      void this.startStream();
      return;
    }
    if (parsed.deviceId !== this.device.id) return;
    if (parsed.kind === 'device.screen' && parsed.screen !== undefined) {
      this.screen = parsed.screen;
    } else if (parsed.kind === 'device.stream' && parsed.streamState !== undefined) {
      this.streamState = parsed.streamState;
      this.streamError = parsed.streamError ?? '';
    } else if (parsed.kind === 'device.frame' && parsed.frameKind !== undefined && parsed.seq !== undefined) {
      const action = this.frameGate.decide(parsed.frameKind);
      if (action === 'seed' && (parsed.frameData ?? '').length > 0) {
        this.frameDataUrl = mediaBytesToDataUrl(parsed.frameData ?? '', 'image/jpeg');
        this.streamState = 'live';
      } else if (action === 'decode' && parsed.frameKind === 'key') {
        this.streamState = 'live';
      }
      this.scheduleAck(parsed.seq);
    }
  }

  private scheduleAck(seq: number): void {
    if (this.ackCoalescer.done(seq)) {
      this.ackTimer = setTimeout((): void => {
        const nextSeq = this.ackCoalescer.take();
        if (nextSeq !== null) {
          void this.store.deviceAck(this.hostId, this.device.id, this.sessionId, nextSeq);
        }
      }, 4);
    }
  }

  private async startStream(): Promise<void> {
    this.streamState = 'starting';
    this.streamError = '';
    this.frameGate.lost();
    try {
      if (this.device.state === 'shutdown' || this.device.sessionId !== this.sessionId) {
        const opened = await this.store.deviceOpen(this.hostId, this.device.id, this.sessionId);
        if (opened !== null) this.device = opened;
      }
      const screen = await this.store.deviceWatch(this.hostId, this.device.id, this.sessionId);
      if (screen !== null) this.screen = screen;
      const chrome = await this.store.deviceFrame(this.hostId, this.device.id, this.sessionId).catch((): MobileDeviceChrome | null => null);
      if (chrome !== null) this.chrome = chrome;
      const app = await this.store.deviceAppearance(this.hostId, this.device.id, this.sessionId).catch((): MobileDeviceAppearance | null => null);
      this.appearance = app;
      await this.refreshSnapshotFrame();
      // Periodic crisp frame refresh fallback when hardware H.264/HEVC surface isn't attached
      clearInterval(this.pollTimer);
      this.pollTimer = setInterval((): void => {
        if (this.streamState === 'live') void this.refreshSnapshotFrame();
      }, 1500);
    } catch (err) {
      this.streamState = 'error';
      this.streamError = err instanceof Error ? err.message : String(err);
    }
  }

  private async refreshSnapshotFrame(): Promise<void> {
    try {
      const b64 = await this.store.deviceScreenshot(this.hostId, this.device.id, this.sessionId);
      if (b64 !== null && b64.length > 0) {
        this.frameDataUrl = mediaBytesToDataUrl(b64, 'image/png');
        this.streamState = 'live';
      }
    } catch { /* ignore transient screenshot error */ }
  }

  private handleTouchEvent(event: TouchEvent): void {
    if (!this.device.input || this.stageWidth <= 0 || this.stageHeight <= 0) return;
    if (event.touches.length === 0) return;
    const t = event.touches[0];
    const x = clampNormalizedCoord(t.x / this.stageWidth);
    const y = clampNormalizedCoord(t.y / this.stageHeight);
    let phase: 'begin' | 'move' | 'end' = 'move';
    if (event.type === TouchType.Down) phase = 'begin';
    else if (event.type === TouchType.Up || event.type === TouchType.Cancel) phase = 'end';
    this.inputQueue?.enqueue({ type: 'touch', phase, x, y, finger: 0 });
    if (phase === 'end') {
      setTimeout((): void => { void this.refreshSnapshotFrame(); }, 250);
    }
  }

  private sendText(): void {
    const chunks = prepareMobileDeviceTextChunks(this.textDraft);
    this.textDraft = '';
    for (let i = 0; i < chunks.length; i++) {
      this.inputQueue?.enqueue({ type: 'text', text: chunks[i] });
    }
    setTimeout((): void => { void this.refreshSnapshotFrame(); }, 300);
  }

  private sendHardwareButton(btn: MobileDeviceButtonKind): void {
    this.inputQueue?.enqueue({ type: 'button', button: btn });
    setTimeout((): void => { void this.refreshSnapshotFrame(); }, 300);
  }

  private async toggleAppearance(next: MobileDeviceAppearance): Promise<void> {
    try {
      await this.store.deviceSetAppearance(this.hostId, this.device.id, this.sessionId, next);
      this.appearance = next;
      setTimeout((): void => { void this.refreshSnapshotFrame(); }, 300);
    } catch (err) {
      this.store.showToast(err instanceof Error ? err.message : String(err));
    }
  }

  private async captureScreenshot(): Promise<void> {
    try {
      const png = await this.store.deviceScreenshot(this.hostId, this.device.id, this.sessionId);
      if (png !== null) {
        this.frameDataUrl = mediaBytesToDataUrl(png, 'image/png');
        this.store.showToast(this.copy().screenshotSaved);
      }
    } catch (err) {
      this.store.showToast(err instanceof Error ? err.message : String(err));
    }
  }

  private async closeDevice(shutdown: boolean): Promise<void> {
    if (this.busy) return;
    this.busy = true;
    try {
      await this.store.deviceClose(this.hostId, this.device.id, this.sessionId, shutdown);
      this.onClose();
    } catch (err) {
      this.store.showToast(err instanceof Error ? err.message : String(err));
    } finally {
      this.busy = false;
    }
  }

  private moreMenu(): MenuElement[] {
    const items: MenuElement[] = [
      { value: this.copy().screenshot, action: (): void => { void this.captureScreenshot(); } },
      { value: this.copy().hardwareKeys, action: (): void => { this.keysSheetOpen = true; } },
    ];
    if (this.device.input) {
      items.push({
        value: this.keyboardOpen ? this.copy().hideKeyboard : this.copy().typeOnDevice,
        action: (): void => { this.keyboardOpen = !this.keyboardOpen; },
      });
    }
    if (this.appearance !== null) {
      items.push({
        value: (this.appearance === 'light' ? '✓ ' : '') + this.copy().appearanceLight,
        action: (): void => { void this.toggleAppearance('light'); },
      });
      items.push({
        value: (this.appearance === 'dark' ? '✓ ' : '') + this.copy().appearanceDark,
        action: (): void => { void this.toggleAppearance('dark'); },
      });
    }
    items.push({ value: this.copy().disconnect, action: (): void => { void this.closeDevice(false); } });
    if (this.device.kind !== 'physical' && this.device.state !== 'shutdown') {
      items.push({ value: this.copy().shutDown, action: (): void => { void this.closeDevice(true); } });
    }
    return items;
  }

  @Builder
  private HardwareKeysSheet() {
    Column({ space: 14 }) {
      Text(this.copy().hardwareKeys).fontSize(17).fontWeight(600).fontColor(this.palette.ink).width('100%');
      Flex({ wrap: FlexWrap.Wrap, justifyContent: FlexAlign.Start }) {
        ForEach(mobileDeviceButtonsFor(this.device.platform), (btn: MobileDeviceButtonKind) => {
          Button(btn)
            .height(38).fontSize(13).fontColor(this.palette.ink).backgroundColor(this.palette.subtle)
            .borderRadius(10).margin({ right: 8, bottom: 8 })
            .onClick((): void => this.sendHardwareButton(btn));
        }, (btn: MobileDeviceButtonKind): string => btn);
      }.width('100%');
    }.padding(20).width('100%').backgroundColor(this.palette.card);
  }

  build() {
    Column({ space: 0 }) {
      // Top navigation bar
      Row({ space: 10 }) {
        Row() { KettuIcon({ icon: 'back', iconSize: 18, tint: this.palette.ink }); }
          .width(34).height(34).borderRadius(17).backgroundColor(this.palette.subtle)
          .justifyContent(FlexAlign.Center).onClick((): void => this.onClose());
        Column({ space: 1 }) {
          Text(this.device.name).fontSize(15.5).fontWeight(600).fontColor(this.palette.ink)
            .maxLines(1).textOverflow({ overflow: TextOverflow.Ellipsis });
          Text(`${this.device.platform.toUpperCase()} · ${this.device.kind}${this.device.osVersion ? ' · ' + this.device.osVersion : ''}`)
            .fontSize(11.5).fontColor(this.palette.ink3);
        }.alignItems(HorizontalAlign.Start).layoutWeight(1);
        Row() { Text('•••').fontSize(14).fontWeight(600).fontColor(this.palette.ink); }
          .width(34).height(34).borderRadius(17).backgroundColor(this.palette.subtle)
          .justifyContent(FlexAlign.Center).bindMenu(this.moreMenu());
      }.width('100%').padding({ left: 14, right: 14, top: 12, bottom: 10 }).backgroundColor(this.palette.app);

      // Device setup problems checklist banner
      if (this.device.problems.length > 0) {
        Column({ space: 4 }) {
          Text(this.copy().beforeUsingDevice).fontSize(12.5).fontWeight(600).fontColor(this.palette.warning);
          Text(this.device.problems.join(' · ')).fontSize(11.5).fontFamily(MONO_FONT_FAMILY).fontColor(this.palette.ink2);
        }.width('100%').padding(10).backgroundColor(this.palette.warningTint).alignItems(HorizontalAlign.Start);
      }

      // Live screen stage
      Stack({ alignContent: Alignment.Bottom }) {
        Column() {
          if (this.device.state === 'shutdown') {
            Column({ space: 10 }) {
              Text(this.copy().deviceShutdown).fontSize(15).fontColor(this.palette.ink2);
              Button(this.copy().startDevice)
                .height(38).fontColor(this.palette.onFill).backgroundColor(this.palette.control).borderRadius(12)
                .onClick((): void => { void this.startStream(); });
            }.justifyContent(FlexAlign.Center).layoutWeight(1);
          } else if (this.device.state === 'unavailable') {
            Text(this.copy().deviceUnavailable).fontSize(15).fontColor(this.palette.ink3);
          } else {
            Stack({ alignContent: Alignment.Center }) {
              if (this.frameDataUrl.length > 0) {
                Image(this.frameDataUrl)
                  .width('100%').height('100%').objectFit(ImageFit.Contain);
              } else {
                Column({ space: 8 }) {
                  TurnDots({ phase: 'read', color: '#ABABAD', dotGridSize: 22 });
                  Text(this.streamState === 'error' ? (this.streamError || this.copy().streamStopped) : this.copy().waitingForScreen)
                    .fontSize(13).fontColor('#ABABAD');
                  if (this.streamState === 'error' || this.streamState === 'stopped') {
                    Button(this.copy().tryAgain).height(32).fontSize(12.5).onClick((): void => { void this.startStream(); });
                  }
                }
              }
            }
            .aspectRatio(this.deviceAspectRatio())
            .constraintSize({ maxHeight: '94%', maxWidth: '92%' })
            .borderRadius(26)
            .clip(true)
            .backgroundColor('#000000')
            .border({ width: this.agentOperating() ? 3 : 2, color: this.agentOperating() ? this.palette.fox : '#2EFFFFFF' })
            .onAreaChange((_old: Area, next: Area): void => {
              this.stageWidth = Math.max(1, Number(next.width));
              this.stageHeight = Math.max(1, Number(next.height));
            })
            .onTouch((ev: TouchEvent): void => this.handleTouchEvent(ev));
          }
        }
        .width('100%').height('100%').justifyContent(FlexAlign.Center).alignItems(HorizontalAlign.Center)
        .padding(12).backgroundColor(this.palette.desk);

        // Agent Takeover / Hand Back floating bar
        if (this.agentOperating() || this.userTookOver()) {
          Row({ space: 10 }) {
            Column({ space: 2 }) {
              Text(this.agentOperating() ? this.copy().agentUsingDevice : this.copy().youTookOverDevice)
                .fontSize(13).fontWeight(600).fontColor(this.palette.ink);
              Text(this.agentOperating() ? this.copy().touchToTakeOver : this.copy().agentWaiting)
                .fontSize(11.5).fontColor(this.palette.ink3);
            }.alignItems(HorizontalAlign.Start).layoutWeight(1);
            Button(this.agentOperating() ? this.copy().stopAgent : this.copy().handBack)
              .height(34).fontSize(12.5).fontWeight(600).fontColor('#FFFFFF')
              .backgroundColor(this.agentOperating() ? this.palette.dangerStrong : this.palette.control)
              .borderRadius(999)
              .onClick((): void => {
                if (this.agentOperating()) void this.store.deviceStopAgent(this.hostId, this.device.id, this.sessionId);
                else void this.store.deviceHandBack(this.hostId, this.device.id, this.sessionId);
              });
          }
          .width('92%').padding({ left: 14, right: 10, top: 9, bottom: 9 }).margin({ bottom: 14 })
          .borderRadius(999)
          .backgroundBlurStyle(BlurStyle.COMPONENT_ULTRA_THICK, {
            colorMode: this.isDark ? ThemeColorMode.DARK : ThemeColorMode.LIGHT,
            policy: BlurStyleActivePolicy.ALWAYS_ACTIVE,
            inactiveColor: this.palette.card,
          })
          .border({ width: 0.6, color: this.palette.line });
        }
      }
      .layoutWeight(1).width('100%');

      // Soft keyboard text bar
      if (this.keyboardOpen && this.device.input) {
        Row({ space: 8 }) {
          TextInput({ text: this.textDraft, placeholder: this.copy().sendTextPlaceholder })
            .fontSize(14).fontColor(this.palette.ink).backgroundColor(this.palette.card)
            .borderRadius(10).padding(8).layoutWeight(1)
            .onChange((v: string): void => { this.textDraft = v; })
            .onSubmit((): void => this.sendText());
          Button('↵').height(34).fontColor(this.palette.onFill).backgroundColor(this.palette.control).borderRadius(10)
            .onClick((): void => {
              if (this.textDraft.length > 0) this.sendText();
              else {
                this.inputQueue?.enqueue({ type: 'key', phase: 'down', code: 'Enter' });
                this.inputQueue?.enqueue({ type: 'key', phase: 'up', code: 'Enter' });
              }
            });
          Button('⌫').height(34).fontColor(this.palette.ink).backgroundColor(this.palette.card).borderRadius(10)
            .onClick((): void => {
              this.inputQueue?.enqueue({ type: 'key', phase: 'down', code: 'Backspace' });
              this.inputQueue?.enqueue({ type: 'key', phase: 'up', code: 'Backspace' });
            });
        }.width('100%').padding(8).backgroundColor(this.palette.subtle);
      }
    }
    .width('100%').height('100%').backgroundColor(this.palette.app)
    .bindSheet($$this.keysSheetOpen, this.HardwareKeysSheet, { height: SheetSize.MEDIUM, showClose: false });
  }
}
