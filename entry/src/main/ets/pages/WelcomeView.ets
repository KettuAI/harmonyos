// First-run onboarding ported 1:1 from Kettu for Android WelcomeScreen:
// step 1 – paper snow stage with the fox, agent tiles and greeting bubble, language pill,
//          Source Serif title and thumb-reachable Sign in / Continue without an account;
// step 2 – "Pair your computer" (local mode, 3 / 3) with QR scan and pasted pairing link.

import { pasteboard } from '@kit.BasicServicesKit';
import { isShortPairingCode, parsePairingLink } from '@kettu/kit';
import type { AppStore, LanguagePreference } from '../state/AppStore';
import { scanPairingQr } from '../state/PairingScanner';
import { ACCOUNT_STATE_KEY, accountMessage, accountSession, confirmAccountSignOut, openAccountDevices,
  signInAccount } from '../state/AccountState';
import { AccountViewState, initialAccountState } from '@kettu/kit';
import type { ThemePalette } from '../theme/Palette';
import type { KettuStrings } from '../theme/Strings';
import { KettuType, MONO_FONT_FAMILY, scaledFont, SERIF_FONT_FAMILY } from '../theme/Typography';
import { KettuButton } from '../components/KettuControls';
import { KettuIcon } from '../components/KettuIcon';
import { OnboardingSnowStage } from '../components/OnboardingSnowStage';
import { AccountComputersSection } from '../components/AccountComputersSection';
import { OwnRelayDiscoveryCard } from '../components/OwnRelayDiscoveryCard';

interface AgentTileSpec {
  media: Resource;
  mediaDark: Resource;
  angle: number;
}

const TILE_SIZE: number = 46;
const FOX_SIZE: number = 196;

@Component
export struct WelcomeView {
  @StorageLink(ACCOUNT_STATE_KEY) @Watch('accountChanged') account: AccountViewState = initialAccountState();
  @ObjectLink store: AppStore;
  @Prop palette: ThemePalette;
  @Prop strings: KettuStrings;
  @Prop isDark: boolean = false;
  @Prop topInset: number = 0;
  @Prop bottomInset: number = 0;
  @State stageWidth: number = 360;
  @State bubbleWidth: number = 120;
  @State pairingInput: string = '';
  @State pairingError: string = '';

  aboutToAppear(): void {
    this.accountChanged();
    void this.store.refreshOwnRelayDevices();
  }

  private accountChanged(): void {
    if (this.account.status === 'signedIn') {
      this.store.onboardingStep = 'pair';
      void this.store.refreshDevices();
    }
  }

  private isZh(): boolean {
    return this.strings.youTitle === '你';
  }

  private tiles: AgentTileSpec[] = [
    { media: $r('app.media.agent_claude_code'), mediaDark: $r('app.media.agent_claude_code_dark'), angle: -6 },
    { media: $r('app.media.agent_codex'), mediaDark: $r('app.media.agent_codex_dark'), angle: 5 },
    { media: $r('app.media.agent_opencode'), mediaDark: $r('app.media.agent_opencode_dark'), angle: 4 },
    { media: $r('app.media.agent_copilot'), mediaDark: $r('app.media.agent_copilot_dark'), angle: -5 },
    { media: $r('app.media.agent_gemini'), mediaDark: $r('app.media.agent_gemini_dark'), angle: -3 },
    { media: $r('app.media.agent_pi'), mediaDark: $r('app.media.agent_pi_dark'), angle: 6 },
  ];

  private ts(base: number): number {
    return scaledFont(base, this.store.textSizeIndex);
  }

  private languageLabel(): string {
    switch (this.store.languagePreference) {
      case 'en':
        return 'English';
      case 'zh-CN':
        return '简体中文';
      default:
        return this.strings.languageSystem;
    }
  }

  // Top-left corner of each agent tile inside the 340vp welcome stage (Android paddings).
  private tilePosition(index: number): Position {
    const w = this.stageWidth;
    const h = 340;
    switch (index) {
      case 0:
        return { x: 26, y: 88 };
      case 1:
        return { x: w - 26 - TILE_SIZE, y: 112 };
      case 2:
        return { x: 18, y: h / 2 + 20 - TILE_SIZE / 2 };
      case 3:
        return { x: w - 20 - TILE_SIZE, y: h / 2 + 28 - TILE_SIZE / 2 };
      case 4:
        return { x: 34, y: h - 32 - TILE_SIZE };
      default:
        return { x: w - 34 - TILE_SIZE, y: h - 32 - TILE_SIZE };
    }
  }

  private submitPairing(raw: string): void {
    const trimmed = raw.trim();
    if (parsePairingLink(trimmed) === null && !isShortPairingCode(trimmed)) {
      this.pairingError = this.strings.onbInvalidCode;
      return;
    }
    this.pairingError = '';
    this.store.openPairingSheet();
    void this.store.submitPairingLink(trimmed);
  }

  private async scan(): Promise<void> {
    const scanned = await scanPairingQr(this.getUIContext().getHostContext());
    if (scanned !== null) {
      this.pairingInput = scanned;
      this.submitPairing(scanned);
    }
  }

  private async pasteFromClipboard(): Promise<void> {
    try {
      const data = await pasteboard.getSystemPasteboard().getData();
      const text = data.getPrimaryText();
      if (text !== undefined && text !== null && text.trim().length > 0) {
        this.pairingInput = text.trim();
        this.pairingError = '';
      }
    } catch {
      // Clipboard empty or unreadable; nothing to paste.
    }
  }

  build() {
    Stack({ alignContent: Alignment.TopStart }) {
      Column() {
        if (this.store.onboardingStep === 'welcome') {
          this.WelcomeStage();
          this.WelcomeContent();
        } else {
          this.PairStage();
          this.PairContent();
        }
      }
      .width('100%')
      .height('100%');

      if (this.store.onboardingStep === 'pair') {
        this.BackButton();
      } else {
        Row() {
          Blank();
          this.LanguagePill();
        }
        .width('100%')
        .padding({ top: this.topInset + 8, right: 16 });
      }
    }
    .width('100%')
    .height('100%')
    .backgroundColor(this.palette.app);
  }

  // ---------- Step 1 ----------

  @Builder
  private WelcomeStage() {
    Column() {
    OnboardingSnowStage({
      dark: this.isDark,
      pageColor: this.palette.app,
      showNearHill: true,
      stageHeight: 340,
    }) {
      this.AgentTile(this.tiles[0], this.tilePosition(0));
      this.AgentTile(this.tiles[1], this.tilePosition(1));
      this.AgentTile(this.tiles[2], this.tilePosition(2));
      this.AgentTile(this.tiles[3], this.tilePosition(3));
      this.AgentTile(this.tiles[4], this.tilePosition(4));
      this.AgentTile(this.tiles[5], this.tilePosition(5));

      Image($r('app.media.onboarding_fox'))
        .width(FOX_SIZE)
        .height(FOX_SIZE)
        .objectFit(ImageFit.Contain)
        .position({ x: (this.stageWidth - FOX_SIZE) / 2, y: 340 - 14 - FOX_SIZE });

      Text(this.strings.onbGreeting)
        .fontSize(this.ts(KettuType.buttonSmall.size))
        .fontWeight(FontWeight.Medium)
        .fontColor(this.palette.ink)
        .padding({ left: 12, right: 12, top: 6, bottom: 6 })
        .backgroundColor(this.palette.card)
        .borderRadius({ topLeft: 14, topRight: 14, bottomRight: 14, bottomLeft: 4 })
        .border({ width: 0.5, color: this.palette.line, radius: { topLeft: 14, topRight: 14, bottomRight: 14, bottomLeft: 4 } })
        .shadow({ radius: 12, color: '#24000000', offsetY: 3 })
        .onAreaChange((_o, n) => {
          this.bubbleWidth = Number(n.width);
        })
        .position({ x: this.stageWidth / 2 + 76 - this.bubbleWidth / 2, y: 340 / 2 - 30 - 15 });
    }
    }
    .width('100%')
    .onAreaChange((_o, n) => {
      this.stageWidth = Number(n.width);
    })
    .transition(TransitionEffect.OPACITY.animation({ duration: 380 }));
  }

  @Builder
  private AgentTile(tile: AgentTileSpec, position: Position) {
    Stack() {
      Image(this.isDark ? tile.mediaDark : tile.media)
        .width(24)
        .height(24)
        .objectFit(ImageFit.Contain);
    }
    .width(TILE_SIZE)
    .height(TILE_SIZE)
    .backgroundColor(this.palette.card)
    .borderRadius(14)
    .border({ width: 0.5, color: this.palette.line })
    .shadow({ radius: 16, color: '#331E325A', offsetY: 4 })
    .rotate({ angle: tile.angle })
    .position(position);
  }

  @Builder
  private LanguagePill() {
    Row({ space: 5 }) {
      KettuIcon({ icon: 'language', iconSize: 16, tint: this.palette.ink });
      Text(this.languageLabel())
        .fontSize(this.ts(KettuType.buttonSmall.size))
        .fontWeight(FontWeight.Medium)
        .fontColor(this.palette.ink);
      KettuIcon({ icon: 'chevron-down', iconSize: 13, tint: this.palette.ink3 });
    }
    .padding({ left: 12, right: 12, top: 8, bottom: 8 })
    .backgroundColor(this.withAlpha(this.palette.card, 0.88))
    .borderRadius(999)
    .border({ width: 0.5, color: this.palette.line })
    .bindMenu(this.LanguageMenu());
  }

  @Builder
  private LanguageMenu() {
    Menu() {
      this.LanguageItem('system', this.strings.languageSystem);
      this.LanguageItem('en', 'English');
      this.LanguageItem('zh-CN', '简体中文');
    }
    .backgroundColor(this.palette.raised);
  }

  @Builder
  private LanguageItem(code: LanguagePreference, label: string) {
    MenuItem({ content: label })
      .selected(this.store.languagePreference === code)
      .selectIcon(true)
      .contentFontColor(this.palette.ink)
      .onChange((selected: boolean) => {
        if (selected) {
          this.store.setLanguagePreference(code);
        }
      })
      .onClick(() => {
        this.store.setLanguagePreference(code);
      });
  }

  @Builder
  private WelcomeContent() {
    Column() {
      Scroll() {
        Column() {
          Text(this.strings.onbWelcomeTitle)
            .fontFamily(SERIF_FONT_FAMILY)
            .fontSize(this.ts(30))
            .lineHeight(this.ts(36))
            .fontColor(this.palette.ink)
            .width('100%');
          Text(this.strings.onbWelcomeSubtitle)
            .fontSize(this.ts(KettuType.body.size))
            .lineHeight(this.ts(KettuType.body.lineHeight))
            .fontColor(this.palette.ink2)
            .width('100%')
            .margin({ top: 10 });
          Row({ space: 12 }) {
            this.HighlightBadge('globe', this.strings.onbAnyNetwork);
            this.HighlightBadge('lock', this.strings.onbEncrypted);
          }
          .width('100%')
          .margin({ top: 18 });
        }
        .width('100%')
        .alignItems(HorizontalAlign.Start);
      }
      .layoutWeight(1)
      .width('100%')
      .align(Alignment.Top)
      .scrollBar(BarState.Off)
      .edgeEffect(EdgeEffect.Spring);

      Column({ space: 8 }) {
        if (accountMessage(this.account, this.isZh()).length > 0) {
          Text(accountMessage(this.account, this.isZh()))
            .fontSize(this.ts(KettuType.facts.size))
            .fontColor(this.account.error.length > 0 ? this.palette.dangerStrong : this.palette.ink2)
            .width('100%');
        }
        KettuButton({
          text: this.account.status === 'signedIn' ? (this.isZh() ? '继续' : 'Continue') :
            this.account.status === 'signingIn' ? this.strings.actionCancel : this.strings.onbSignIn,
          icon: 'external',
          palette: this.palette,
          textSizeIndex: this.store.textSizeIndex,
          onTap: () => {
            if (this.account.status === 'signedIn') {
              this.store.onboardingStep = 'pair';
            } else if (this.account.status === 'signingIn') {
              accountSession.cancel();
            } else {
              void signInAccount(this.getUIContext().getHostContext(), this.isZh() ? 'zh-CN' : 'en', this.store.chosenDeviceName);
            }
          },
        });
        if (this.account.error === 'storage') {
          KettuButton({
            text: this.isZh() ? '清除本机登录信息' : 'Clear saved sign-in',
            buttonStyle: 'subtle', palette: this.palette, textSizeIndex: this.store.textSizeIndex,
            onTap: () => { void accountSession.signOut(); },
          });
        }
        if (this.account.error === 'device_limit' || this.account.error === 'revocation') {
          KettuButton({
            text: this.isZh() ? '在 kettu.sh 管理设备' : 'Manage devices on kettu.sh',
            buttonStyle: 'subtle', palette: this.palette, textSizeIndex: this.store.textSizeIndex,
            onTap: () => {
              void openAccountDevices(this.getUIContext().getHostContext(), this.isZh()).catch(() => {
                this.getUIContext().getPromptAction().showToast({
                  message: this.isZh() ? '无法打开账号网页' : 'Could not open the account page',
                });
              });
            },
          });
        }
        KettuButton({
          text: this.account.status === 'signedIn' ? (this.isZh() ? '退出登录' : 'Sign out') : this.strings.onbContinueLocal,
          buttonStyle: 'subtle',
          palette: this.palette,
          textSizeIndex: this.store.textSizeIndex,
          onTap: () => {
            if (this.account.status === 'signedIn') {
              void confirmAccountSignOut(this.getUIContext(), this.isZh()).catch(() => {
                try {
                  this.getUIContext().getPromptAction().showToast({
                    message: this.isZh() ? '无法弹出退出确认框，请重试' : 'Could not open sign-out confirmation',
                  });
                } catch {
                  // 忽略提示弹窗自身异常
                }
              });
            } else if (accountSession.cancel()) {
              this.store.onboardingStep = 'pair';
              void this.store.refreshOwnRelayDevices();
            }
          },
        });
        Row({ space: 6 }) {
          KettuIcon({ icon: 'shield-check', iconSize: 14, tint: this.palette.ink3 });
          Text(this.strings.onbFooter)
            .fontSize(this.ts(KettuType.facts.size))
            .fontColor(this.palette.ink3);
        }
        .margin({ top: 4 });
      }
      .width('100%')
      .alignItems(HorizontalAlign.Center)
      .padding({ top: 8, bottom: 14 + this.bottomInset });
    }
    .layoutWeight(1)
    .width('100%')
    .constraintSize({ maxWidth: 520 })
    .padding({ left: 24, right: 24 })
    .transition(TransitionEffect.OPACITY.animation({ duration: 420, curve: Curve.EaseOut })
      .combine(TransitionEffect.translate({ y: 24 })));
  }

  @Builder
  private HighlightBadge(icon: string, label: string) {
    Row({ space: 6 }) {
      KettuIcon({ icon: icon, iconSize: 14, tint: this.palette.ink2 });
      Text(label)
        .fontSize(this.ts(KettuType.facts.size))
        .fontColor(this.palette.ink2)
        .maxLines(1)
        .textOverflow({ overflow: TextOverflow.Ellipsis })
        .layoutWeight(1);
    }
    .layoutWeight(1)
    .padding({ left: 10, right: 10, top: 8, bottom: 8 })
    .backgroundColor(this.palette.subtle)
    .borderRadius(10);
  }

  // ---------- Step 2: Pair your computer ----------

  @Builder
  private BackButton() {
    Stack() {
      KettuIcon({ icon: 'back', iconSize: 18, tint: this.palette.ink });
    }
    .width(38)
    .height(38)
    .margin({ left: 16, top: this.topInset + 8 })
    .backgroundColor(this.withAlpha(this.palette.card, 0.86))
    .borderRadius(19)
    .border({ width: 0.5, color: this.palette.line })
    .onClick(() => {
      this.store.onboardingStep = 'welcome';
    });
  }

  @Builder
  private PairStage() {
    Column() {
    OnboardingSnowStage({
      dark: this.isDark,
      pageColor: this.palette.app,
      showNearHill: true,
      stageHeight: 252,
    }) {
      Column() {
        Row({ space: 5 }) {
          ForEach([0, 1, 2], (i: number) => {
            Row().width(6).height(6).borderRadius(3).backgroundColor(this.palette.lineStrong);
          }, (i: number) => `dot-${i}`);
        }
        .width('100%');
        Stack() {
          KettuIcon({ icon: 'scan', iconSize: 40, tint: this.palette.ink });
        }
        .width(72)
        .height(72)
        .margin({ top: 10 })
        .backgroundColor(this.palette.subtle)
        .borderRadius(12)
        .border({ width: 0.5, color: this.palette.line });
        Text(this.strings.onbRemoteAccess)
          .fontSize(this.ts(KettuType.tag.size))
          .fontWeight(FontWeight.Medium)
          .fontColor(this.palette.ink3)
          .margin({ top: 10 });
      }
      .width(236)
      .padding(14)
      .backgroundColor(this.palette.card)
      .borderRadius(16)
      .border({ width: 0.5, color: this.palette.line })
      .shadow({ radius: 22, color: '#29000000', offsetY: 6 })
      .rotate({ angle: -3 })
      .margin({ top: this.topInset });
    }
    }
    .width('100%')
    .transition(TransitionEffect.OPACITY.animation({ duration: 380 }));
  }

  @Builder
  private ProgressRow(current: number, total: number) {
    Row({ space: 8 }) {
      Row({ space: 4 }) {
        ForEach([1, 2, 3], (i: number) => {
          Row()
            .height(6)
            .width(i === current ? 16 : 6)
            .borderRadius(3)
            .backgroundColor(i === current ? this.palette.ink : this.palette.lineStrong);
        }, (i: number) => `progress-${i}`);
      }
      Text(`${current} / ${total}`)
        .fontSize(this.ts(KettuType.facts.size))
        .fontColor(this.palette.ink3);
    }
  }

  @Builder
  private PairContent() {
    Column() {
      Scroll() {
        Column() {
          this.ProgressRow(3, 3);
          Text(this.strings.onbPairTitle)
            .fontFamily(SERIF_FONT_FAMILY)
            .fontSize(this.ts(28))
            .lineHeight(this.ts(34))
            .fontColor(this.palette.ink)
            .width('100%')
            .margin({ top: 12 });
          Text(this.strings.onbPairBody)
            .fontSize(this.ts(KettuType.body.size))
            .lineHeight(this.ts(KettuType.body.lineHeight))
            .fontColor(this.palette.ink2)
            .width('100%')
            .margin({ top: 8 });

          Column() {
            AccountComputersSection({
              store: this.store,
              palette: this.palette,
              strings: this.strings,
            });
          }
          .width('100%')
          .margin({ top: 14 });

          Column() {
            KettuButton({
              text: this.strings.onbScanCode,
              icon: 'scan',
              palette: this.palette,
              textSizeIndex: this.store.textSizeIndex,
              onTap: () => {
                void this.scan();
              },
            });
          }
          .width('100%')
          .margin({ top: 16 });

          this.PasteCard();

          // 引导页免账号模式下同样支持粘贴自建中继链接进行发现与配对。
          Column() {
            OwnRelayDiscoveryCard({
              store: this.store,
              palette: this.palette,
              strings: this.strings,
              compact: true,
            });
          }
          .width('100%')
          .margin({ top: 12 });

          Text(this.account.status === 'signedIn'
            ? (this.isZh() ? '已登录 Kettu 账号' : 'Signed in to Kettu') : this.strings.onbLocalNoPush)
            .fontSize(this.ts(KettuType.facts.size))
            .lineHeight(this.ts(KettuType.facts.lineHeight))
            .fontColor(this.palette.ink3)
            .width('100%')
            .margin({ top: 10 });
        }
        .width('100%')
        .alignItems(HorizontalAlign.Start);
      }
      .layoutWeight(1)
      .width('100%')
      .align(Alignment.Top)
      .scrollBar(BarState.Off)
      .edgeEffect(EdgeEffect.Spring);

      Column() {
        KettuButton({
          text: this.strings.onbSkip,
          buttonStyle: 'subtle',
          palette: this.palette,
          textSizeIndex: this.store.textSizeIndex,
          onTap: () => {
            this.store.finishOnboarding();
          },
        });
      }
      .width('100%')
      .padding({ top: 8, bottom: 14 + this.bottomInset });
    }
    .layoutWeight(1)
    .width('100%')
    .constraintSize({ maxWidth: 520 })
    .padding({ left: 24, right: 24 })
    .transition(TransitionEffect.OPACITY.animation({ duration: 420, curve: Curve.EaseOut })
      .combine(TransitionEffect.translate({ y: 24 })));
  }

  @Builder
  private PasteCard() {
    Column() {
      Row() {
        Text(this.strings.onbPasteLink)
          .fontSize(this.ts(KettuType.section.size))
          .fontWeight(FontWeight.Medium)
          .fontColor(this.palette.ink3)
          .layoutWeight(1);
        // Reading the pasteboard on HarmonyOS NEXT needs the PasteButton security component.
        PasteButton({ text: PasteDescription.PASTE, buttonType: ButtonType.Normal })
          .fontSize(this.ts(KettuType.buttonSmall.size))
          .fontWeight(FontWeight.Medium)
          .fontColor(this.palette.primaryInk)
          .backgroundColor(this.palette.card)
          .borderRadius(8)
          .padding({ left: 8, right: 8, top: 4, bottom: 4 })
          .onClick((_event: ClickEvent, result: PasteButtonOnClickResult) => {
            if (result === PasteButtonOnClickResult.SUCCESS) {
              void this.pasteFromClipboard();
            }
          });
      }
      .width('100%');

      TextArea({ placeholder: 'K7M9-P4X2 / https://kettu.sh/pair#...', text: this.pairingInput })
        .fontFamily(MONO_FONT_FAMILY)
        .fontSize(this.ts(KettuType.code.size))
        .fontColor(this.palette.ink)
        .placeholderColor(this.palette.faint)
        .placeholderFont({ size: this.ts(KettuType.code.size), family: MONO_FONT_FAMILY })
        .caretColor(this.palette.control)
        .backgroundColor(this.palette.subtle)
        .borderRadius(10)
        .border({ width: 0.5, color: this.palette.line })
        .padding(12)
        .constraintSize({ minHeight: 12 * 2 + this.ts(KettuType.code.lineHeight) * 2 })
        .maxLines(4)
        .width('100%')
        .margin({ top: 8 })
        .onChange((value: string) => {
          this.pairingInput = value;
          this.pairingError = '';
        });

      if (this.pairingError.length > 0) {
        Text(this.pairingError)
          .fontSize(this.ts(KettuType.facts.size))
          .fontColor(this.palette.dangerStrong)
          .width('100%')
          .margin({ top: 8 });
      }

      Column() {
        KettuButton({
          text: this.strings.onbPairComputer,
          icon: 'link',
          buttonStyle: 'subtle',
          enabledState: this.pairingInput.trim().length > 0,
          palette: this.palette,
          textSizeIndex: this.store.textSizeIndex,
          onTap: () => {
            this.submitPairing(this.pairingInput);
          },
        });
      }
      .width('100%')
      .margin({ top: 12 });
    }
    .width('100%')
    .margin({ top: 14 })
    .padding(14)
    .backgroundColor(this.palette.card)
    .borderRadius(14)
    .border({ width: 0.5, color: this.palette.line });
  }

  private withAlpha(hex: string, alpha: number): string {
    const raw = hex.replace('#', '');
    const rgb = raw.length === 8 ? raw.substring(2) : raw;
    const a = Math.round(alpha * 255).toString(16).padStart(2, '0').toUpperCase();
    return `#${a}${rgb}`;
  }
}
