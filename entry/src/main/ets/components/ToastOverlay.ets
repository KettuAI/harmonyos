// Reusable dark pill toast overlay ported 1:1 from Kettu for iOS ToastView.swift.
// Supports an optional leading icon, message text, optional action/Undo button, and auto-dismissal.

import { WINDOW_WIDTH_KEY } from '../entryability/EntryAbility';
import type { ThemePalette } from '../theme/Palette';
import { scaledFont } from '../theme/Typography';
import { KettuIcon } from './KettuIcon';

export const APP_TOAST_KEY: string = 'kettu.appToast';

export interface AppToastPayload {
  id: number;
  message: string;
  icon: string;
  actionLabel: string;
  seconds: number;
}

const EMPTY_TOAST: AppToastPayload = {
  id: 0,
  message: '',
  icon: '',
  actionLabel: '',
  seconds: 4,
};

let toastSeq: number = 1;
let activeToastAction: (() => void) | undefined = undefined;
let activeToastTimer: number = -1;

export function emptyAppToast(): AppToastPayload {
  return EMPTY_TOAST;
}

/** Shows a global dark-pill toast lifted above the bottom bar, with an optional action/Undo button. */
export function showAppToast(
  message: string,
  actionLabel: string = '',
  onAction?: () => void,
  icon: string = '',
  seconds: number = 4,
): void {
  clearTimeout(activeToastTimer);
  const id = ++toastSeq;
  activeToastAction = onAction;
  const payload: AppToastPayload = {
    id,
    message,
    icon,
    actionLabel,
    seconds: Math.max(1.5, seconds),
  };
  AppStorage.setOrCreate<AppToastPayload>(APP_TOAST_KEY, payload);
  activeToastTimer = setTimeout((): void => {
    const current = AppStorage.get<AppToastPayload>(APP_TOAST_KEY);
    if (current !== undefined && current.id === id) {
      dismissAppToast();
    }
  }, Math.round(payload.seconds * 1000));
}

export function runAppToastAction(): void {
  const fn = activeToastAction;
  dismissAppToast();
  if (fn !== undefined) {
    fn();
  }
}

export function dismissAppToast(): void {
  clearTimeout(activeToastTimer);
  activeToastTimer = -1;
  activeToastAction = undefined;
  AppStorage.setOrCreate<AppToastPayload>(APP_TOAST_KEY, EMPTY_TOAST);
}

@Component
export struct ToastOverlay {
  @StorageLink(APP_TOAST_KEY) toast: AppToastPayload = emptyAppToast();
  @Prop palette: ThemePalette;
  @Prop textSizeIndex: number = 2;
  @Prop bottomOffset: number = 90;
  @StorageProp(WINDOW_WIDTH_KEY) windowWidth: number = 360;

  private actionWidth(): number {
    if (this.toast.actionLabel.length === 0) return 0;
    const size = this.getUIContext().getMeasureUtils().measureTextSize({
      textContent: this.toast.actionLabel,
      fontSize: scaledFont(14.5, this.textSizeIndex),
      fontWeight: FontWeight.Medium,
      maxLines: 1,
    });
    return Math.ceil(this.getUIContext().px2vp(Number(size.width ?? 0))) + 24;
  }

  /** What the message may take: a row as wide as its content does not shrink a long text by itself. */
  private messageWidth(): number {
    const pill = Math.min(this.windowWidth - 48, 560);
    return Math.max(80, pill - 32 - (this.toast.icon.length > 0 ? 26 : 0) - this.actionWidth());
  }

  build() {
    if (this.toast.id > 0 && this.toast.message.length > 0) {
      Row({ space: 9 }) {
        if (this.toast.icon.length > 0) {
          KettuIcon({ icon: this.toast.icon, iconSize: 17, tint: this.palette.toastInk });
        }
        Text(this.toast.message)
          .fontSize(scaledFont(14.5, this.textSizeIndex))
          .fontColor(this.palette.toastInk)
          .maxLines(2)
          .textOverflow({ overflow: TextOverflow.Ellipsis })
          .padding({ top: 6, bottom: 6 })
          .constraintSize({ maxWidth: this.messageWidth() });
        if (this.toast.actionLabel.length > 0) {
          Button(this.toast.actionLabel, { type: ButtonType.Normal })
            .fontSize(scaledFont(14.5, this.textSizeIndex))
            .fontWeight(FontWeight.Medium)
            .fontColor('#FFFFFF')
            .backgroundColor(Color.Transparent)
            .constraintSize({ minHeight: 44 })
            .flexShrink(0)
            .padding({ left: 8, right: 4 })
            .onClick((): void => runAppToastAction());
        }
      }
      .alignItems(VerticalAlign.Center)
      .constraintSize({ minHeight: 44, maxWidth: Math.min(this.windowWidth - 48, 560) })
      .padding({ left: 16, right: this.toast.actionLabel.length > 0 ? 12 : 16, top: 0, bottom: 0 })
      .backgroundColor(this.palette.toast)
      .borderRadius(999)
      .shadow({ radius: 18, color: '#660A1018', offsetY: 10 })
      .margin({ bottom: this.bottomOffset })
      .onClick((): void => {
        if (this.toast.actionLabel.length === 0) {
          dismissAppToast();
        }
      });
    }
  }
}
