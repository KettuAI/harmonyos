// Reusable dark pill toast overlay ported 1:1 from Kettu for iOS ToastView.swift.
// Supports an optional leading icon, message text, optional action/Undo button, and auto-dismissal.

import type { ThemePalette } from '../theme/Palette';
import { scaledFont } from '../theme/Typography';
import { friendlyToastErrorWords } from '../state/ErrorWords';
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
let activeToastLanguage: string = 'en';

export function setAppToastLanguage(language: string): void {
  activeToastLanguage = language;
}

export function currentAppToastLanguage(): string {
  return activeToastLanguage;
}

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
  const formatted = message.trim().length > 0 ? friendlyToastErrorWords(message, activeToastLanguage) : '';
  const payload: AppToastPayload = {
    id,
    message: formatted,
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
  @Prop @Watch('onLanguageChanged') language: string = 'en';

  aboutToAppear(): void {
    setAppToastLanguage(this.language);
  }

  private onLanguageChanged(): void {
    setAppToastLanguage(this.language);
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
          .maxLines(6)
          .textOverflow({ overflow: TextOverflow.Ellipsis })
          .constraintSize({
            maxWidth: this.toast.actionLabel.length > 0
              ? '62%'
              : (this.toast.icon.length > 0 ? '76%' : '84%'),
          })
          .flexShrink(1);
        if (this.toast.actionLabel.length > 0) {
          Button(this.toast.actionLabel, { type: ButtonType.Normal })
            .fontSize(scaledFont(14.5, this.textSizeIndex))
            .fontWeight(FontWeight.Medium)
            .fontColor('#FFFFFF')
            .backgroundColor(Color.Transparent)
            .constraintSize({ minHeight: 40 })
            .padding({ left: 8, right: 4 })
            .onClick((): void => runAppToastAction());
        }
      }
      .alignItems(VerticalAlign.Center)
      .constraintSize({ minHeight: 44, maxWidth: '92%' })
      .padding({ left: 16, right: this.toast.actionLabel.length > 0 ? 12 : 18, top: 10, bottom: 10 })
      .backgroundColor(this.palette.toast)
      .borderRadius(22)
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
