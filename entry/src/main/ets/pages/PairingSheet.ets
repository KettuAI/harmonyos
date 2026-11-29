// Pairing modal sheet supporting QR scan (@kit.ScanKit), pairing link paste, and 6-digit verification code.

import { scanBarcode, scanCore } from '@kit.ScanKit';
import type { AppStore } from '../state/AppStore';
import type { ThemePalette } from '../theme/Palette';
import type { KettuStrings } from '../theme/Strings';
import { MONO_FONT_FAMILY, scaledFont } from '../theme/Typography';

@Component
export struct PairingSheet {
  @ObjectLink store: AppStore;
  @Prop palette: ThemePalette;
  @Prop strings: KettuStrings;
  @State linkInput: string = '';

  private async launchQrScanner(): Promise<void> {
    const context = this.getUIContext().getHostContext();
    if (context === undefined) {
      return;
    }
    if (canIUse('SystemCapability.Multimedia.Scan.ScanBarcode')) {
      try {
        const options: scanBarcode.ScanOptions = {
          scanTypes: [scanCore.ScanType.QR_CODE],
          enableMultiMode: false,
          enableAlbum: true,
        };
        const result = await scanBarcode.startScanForResult(context, options);
        if (result.originalValue && result.originalValue.length > 0) {
          this.linkInput = result.originalValue;
          await this.store.submitPairingLink(result.originalValue);
        }
      } catch {
        // User cancelled or simulator lacks camera; manual link paste remains available.
      }
    }
  }

  build() {
    Column({ space: 18 }) {
      Row() {
        Text(this.strings.pairTitle)
          .fontSize(scaledFont(20, this.store.textSizeIndex))
          .fontWeight(FontWeight.Bold)
          .fontColor(this.palette.ink)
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

      if (this.store.pairing.step === 'verifying') {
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

          Text(this.strings.pairCodeHint)
            .fontSize(scaledFont(13.5, this.store.textSizeIndex))
            .fontColor(this.palette.ink2)
            .textAlign(TextAlign.Center);

          Button(this.strings.pairDone)
            .width('100%')
            .height(46)
            .fontColor(this.palette.onFill)
            .backgroundColor(this.palette.inkFill)
            .borderRadius(12)
            .onClick(() => {
              this.store.closePairingSheet();
            });
        }
        .width('100%')
        .alignItems(HorizontalAlign.Center)
        .padding({ top: 12, bottom: 12 });
      } else {
        if (canIUse('SystemCapability.Multimedia.Scan.ScanBarcode')) {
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
          Text(this.strings.pairInvalidLink)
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
      }
    }
    .width('100%')
    .padding(20)
    .backgroundColor(this.palette.card)
    .borderRadius({ topLeft: 24, topRight: 24 });
  }
}
