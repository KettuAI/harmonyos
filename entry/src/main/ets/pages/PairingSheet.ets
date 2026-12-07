// Pairing modal sheet supporting QR scan (@kit.ScanKit), pairing link paste, account
// quick-connect, and the 6-digit verification code both flows share.

import type { AppStore } from '../state/AppStore';
import type { ThemePalette } from '../theme/Palette';
import type { KettuStrings } from '../theme/Strings';
import { MONO_FONT_FAMILY, scaledFont } from '../theme/Typography';
import { canScanQr, scanPairingQr } from '../state/PairingScanner';
import { KettuIcon } from '../components/KettuIcon';
import { OwnRelayDiscoveryCard } from '../components/OwnRelayDiscoveryCard';
import { TurnDots } from '../components/TurnDots';

@Component
export struct PairingSheet {
  @ObjectLink store: AppStore;
  @Prop palette: ThemePalette;
  @Prop strings: KettuStrings;
  @State linkInput: string = '';
  @Prop bottomInset: number = 0;

  private async launchQrScanner(): Promise<void> {
    const scanned = await scanPairingQr(this.getUIContext().getHostContext());
    if (scanned !== null) {
      this.linkInput = scanned;
      await this.store.submitPairingLink(scanned);
    }
  }

  /** The localized reason of a discovery pairing failure, or the link pairing error. */
  private failureText(): string {
    if (this.store.pairing.kind !== 'account') {
      return this.store.pairing.errorMessage === 'invalid_link' ? this.strings.pairInvalidLink : this.strings.pairFailed;
    }
    const isOwn = this.store.pairing.isOwnRelay === true;
    switch (this.store.pairing.failure) {
      case 'signed_out':
        return isOwn ? this.strings.pfOwnUnreachable : this.strings.pfSignedOut;
      case 'wrong_account':
        return isOwn ? this.strings.pfOwnUnreachable : this.strings.pfWrongAccount;
      case 'host_offline':
        return isOwn ? this.strings.pfOwnHostOffline : this.strings.pfHostOffline;
      case 'unreachable':
        return isOwn ? this.strings.pfOwnUnreachable : this.strings.pfUnreachable;
      case 'rejected':
        return this.strings.pfRejected;
      case 'busy':
        return this.strings.pfBusy;
      case 'cooling_down':
        return this.strings.pfCoolingDown;
      case 'update_client':
        return this.strings.pfUpdateClient;
      case 'update_host':
        return this.strings.pfUpdateHost;
      case 'other_account':
        return this.strings.pfOtherAccount;
      default:
        return this.strings.pfUnknown;
    }
  }

  private ownRelaySubtitle(): string {
    const label = (this.store.pairing.ownRelayLabel ?? '').trim();
    return this.strings.pairViaOwnRelay.replace('%s', label.length > 0 ? label : this.strings.connOwnRelay);
  }

  build() {
    Column({ space: 14 }) {
      Row() {
        Column({ space: 3 }) {
          Text(this.store.pairing.kind === 'account' ? this.strings.acctConnect : this.strings.pairTitle)
            .fontSize(scaledFont(20, this.store.textSizeIndex))
            .fontWeight(FontWeight.Bold)
            .fontColor(this.palette.ink);
          if (this.store.pairing.kind === 'account' && this.store.pairing.isOwnRelay === true) {
            Row({ space: 5 }) {
              KettuIcon({ icon: 'relay', iconSize: 13, tint: this.palette.ink3 });
              Text(this.ownRelaySubtitle())
                .fontSize(scaledFont(12.5, this.store.textSizeIndex))
                .fontColor(this.palette.ink3)
                .maxLines(1)
                .textOverflow({ overflow: TextOverflow.Ellipsis });
            }
            .alignItems(VerticalAlign.Center);
          }
        }
        .alignItems(HorizontalAlign.Start)
        .layoutWeight(1);
        Button('✕')
          .width(34)
          .height(34)
          .fontSize(15)
          .fontColor(this.palette.ink2)
          .backgroundColor(this.palette.subtle)
          .borderRadius(999)
          .onClick(() => {
            this.store.closePairingSheet();
          });
      }
      .width('100%');

      Scroll() {
        Column({ space: 16 }) {
          if (this.store.pairing.step === 'connecting') {
            TurnDots({
              color: this.palette.control,
              dotGridSize: 22,
              reduceMotion: this.store.reduceMotion,
            });
            Text(this.strings.connecting).fontColor(this.palette.ink2);
          } else if (this.store.pairing.step === 'verifying') {
            Column({ space: 14 }) {
              Text(this.strings.pairVerifying)
                .fontSize(scaledFont(16, this.store.textSizeIndex))
                .fontWeight(600)
                .fontColor(this.palette.ink);

              Text(this.store.pairing.verificationCode)
                .fontSize(38)
                .fontWeight(FontWeight.Bold)
                .fontFamily(MONO_FONT_FAMILY)
                .letterSpacing(6)
                .fontColor(this.palette.control)
                .padding({ left: 22, right: 22, top: 14, bottom: 14 })
                .backgroundColor(this.palette.controlTint)
                .borderRadius(16);

              Text(this.store.pairing.kind === 'account' ? this.strings.pairDiscoveryHint : this.strings.pairCodeHint)
                .fontSize(scaledFont(13.5, this.store.textSizeIndex))
                .fontColor(this.palette.ink2)
                .textAlign(TextAlign.Center);

              if (
                this.store.pairing.kind === 'account' &&
                (this.store.pairing.targetPlatform ?? '').toLowerCase().includes('linux')
              ) {
                Text(this.strings.pairDiscoveryDaemonHint)
                  .fontSize(scaledFont(12.5, this.store.textSizeIndex))
                  .fontColor(this.palette.ink3)
                  .textAlign(TextAlign.Center);
              }

              if (this.store.pairing.matched === true) {
                TurnDots({
                  color: this.palette.control,
                  dotGridSize: 18,
                  reduceMotion: this.store.reduceMotion,
                });
              } else {
                Button(this.strings.pairDone).width('100%').height(46)
                  .fontColor(this.palette.onFill).backgroundColor(this.palette.inkFill)
                  .onClick(() => this.store.confirmPairing());
              }
            }
            .width('100%')
            .alignItems(HorizontalAlign.Center)
            .padding({ top: 12, bottom: 12 });
          } else if (this.store.pairing.kind === 'account') {
            // The discovery flow's only remaining states are errors, since connect starts it.
            Text(this.failureText())
              .fontSize(scaledFont(13.5, this.store.textSizeIndex))
              .fontColor(this.palette.danger)
              .width('100%')
              .textAlign(TextAlign.Center);
          } else {
            if (canScanQr()) {
              Button(this.strings.pairScanQr)
                .width('100%')
                .height(48)
                .fontSize(scaledFont(15.5, this.store.textSizeIndex))
                .fontWeight(600)
                .fontColor(this.palette.primaryInk)
                .backgroundColor(this.palette.primaryBg)
                .borderRadius(14)
                .onClick(() => {
                  void this.launchQrScanner();
                });
            }

            Text(this.strings.pairPasteLink)
              .fontSize(scaledFont(13, this.store.textSizeIndex))
              .fontColor(this.palette.ink3)
              .width('100%');

            TextInput({ placeholder: this.strings.pairLinkPlaceholder, text: this.linkInput })
              .height(46)
              .fontSize(scaledFont(14, this.store.textSizeIndex))
              .fontColor(this.palette.ink)
              .placeholderColor(this.palette.faint)
              .backgroundColor(this.palette.subtle)
              .borderRadius(12)
              .padding({ left: 12, right: 12 })
              .onChange((val: string) => {
                this.linkInput = val;
              });

            if (this.store.pairing.step === 'error') {
              Text(
                this.store.pairing.errorMessage === 'invalid_link'
                  ? this.strings.pairInvalidLink
                  : this.store.pairing.errorMessage === 'code_not_found'
                    ? this.strings.pairCodeNotFound
                    : this.store.pairing.errorMessage === 'rate_limited'
                      ? this.strings.pairRateLimited
                      : this.strings.pairFailed
              )
                .fontSize(scaledFont(13, this.store.textSizeIndex))
                .fontColor(this.palette.danger)
                .width('100%');
            }

            Button(this.strings.pairConnect)
              .width('100%')
              .height(46)
              .fontSize(scaledFont(15, this.store.textSizeIndex))
              .fontWeight(FontWeight.Medium)
              .fontColor(this.palette.onFill)
              .backgroundColor(this.palette.inkFill)
              .borderRadius(12)
              .enabled(this.linkInput.trim().length > 0)
              .opacity(this.linkInput.trim().length > 0 ? 1 : 0.45)
              .onClick(() => {
                void this.store.submitPairingLink(this.linkInput);
              });

            Divider()
              .color(this.palette.lineSubtle)
              .strokeWidth(0.5);

            // 自建中继免账号发现配置入口（保存后关闭弹窗即可在电脑列表看到在线电脑）。
            OwnRelayDiscoveryCard({
              store: this.store,
              palette: this.palette,
              strings: this.strings,
              compact: true,
              onSaved: (): void => {
                this.store.closePairingSheet();
              },
            });
          }
        }
        .width('100%');
      }
      .width('100%')
      .constraintSize({ maxHeight: '80%' })
      .scrollBar(BarState.Off)
      .edgeEffect(EdgeEffect.Spring);
    }
    .width('100%')
    .padding({ left: 20, right: 20, top: 20, bottom: 20 + this.bottomInset })
    .backgroundColor(this.palette.card)
    .borderRadius({ topLeft: 24, topRight: 24 });
  }
}
