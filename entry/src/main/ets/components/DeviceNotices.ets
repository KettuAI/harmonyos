// This device's part of the Notifications page: whether the system lets Kettu notify, and what it notifies about.
// The welcome's last step changes the same choices.

import { common } from '@kit.AbilityKit';
import {
  emptyNotificationSnapshot, NOTIFICATION_STATE_KEY, notificationController, NotificationSnapshot,
} from '../state/NotificationController';
import type { ThemePalette } from '../theme/Palette';
import { ProvidersThemesCopy, providersThemesStrings } from '../theme/ProvidersThemesStrings';
import type { AppLanguage } from '../theme/Strings';
import { systemTabletStrings, SystemTabletStrings } from '../theme/SystemTabletStrings';
import { scaledFont } from '../theme/Typography';
import { KettuIcon } from './KettuIcon';
import { SoftSwitch } from './SoftSwitch';

@Component
struct NoticeSwitch {
  @Prop icon: string = '';
  @Prop title: string = '';
  @Prop note: string = '';
  @Prop on: boolean = false;
  @Prop palette: ThemePalette;
  @Prop textSizeIndex: number = 2;
  onSet: (on: boolean) => void = () => {};

  build() {
    Row({ space: 12 }) {
      Stack() {
        KettuIcon({ icon: this.icon, iconSize: 20, tint: this.palette.iconInk });
      }
      .width(24);
      Column({ space: 2 }) {
        Text(this.title)
          .fontSize(scaledFont(16, this.textSizeIndex))
          .fontColor(this.palette.ink);
        Text(this.note)
          .fontSize(scaledFont(12.5, this.textSizeIndex))
          .lineHeight(scaledFont(17, this.textSizeIndex))
          .fontColor(this.palette.ink3);
      }
      .alignItems(HorizontalAlign.Start)
      .layoutWeight(1);
      Toggle({ type: ToggleType.Switch, isOn: this.on })
        .contentModifier(new SoftSwitch(this.palette.switchOn, this.palette.track))
        .accessibilityText(this.title)
        .onChange((on: boolean): void => {
          if (on !== this.on) this.onSet(on);
        });
    }
    .width('100%')
    .padding({ left: 14, right: 14, top: 10, bottom: 10 });
  }
}

@Component
export struct DeviceNotices {
  @StorageLink(NOTIFICATION_STATE_KEY) notices: NotificationSnapshot = emptyNotificationSnapshot();
  @Prop palette: ThemePalette;
  @Prop lang: AppLanguage = 'en';
  @Prop textSizeIndex: number = 2;
  private reading: number = -1;

  aboutToAppear(): void {
    void notificationController.refreshPermission();
  }

  aboutToDisappear(): void {
    clearInterval(this.reading);
  }

  // The system's page opens over this one and tells nothing when it closes or when the answer changes.
  private openSystemSettings(): void {
    void notificationController.openSystemSettings(this.host());
    clearInterval(this.reading);
    this.reading = setInterval((): void => {
      void notificationController.refreshPermission();
    }, 1000);
  }

  private w(): ProvidersThemesCopy {
    return providersThemesStrings(this.lang);
  }

  private s(): SystemTabletStrings {
    return systemTabletStrings(this.lang);
  }

  private host(): common.UIAbilityContext | undefined {
    return this.getUIContext().getHostContext() as common.UIAbilityContext | undefined;
  }

  private refused(): boolean {
    return !this.notices.enabled && this.notices.permissionRequested;
  }

  @Builder
  private Pill(label: string, act: () => void) {
    Text(label)
      .fontSize(scaledFont(14, this.textSizeIndex))
      .fontWeight(FontWeight.Medium)
      .fontColor(this.palette.onFill)
      .padding({ left: 14, right: 14, top: 7, bottom: 7 })
      .borderRadius(999)
      .backgroundColor(this.palette.inkFill)
      .accessibilityRole(AccessibilityRoleType.BUTTON)
      .onClick((): void => act());
  }

  @Builder
  private Rule() {
    Divider().color(this.palette.lineSubtle).strokeWidth(0.5).margin({ left: 50 });
  }

  @Builder
  private Permission() {
    if (this.refused()) {
      Row({ space: 12 }) {
        Stack() {
          KettuIcon({ icon: 'bell-off', iconSize: 20, tint: this.palette.att });
        }
        .width(24);
        Column({ space: 3 }) {
          Text(this.w().noticeOffTitle)
            .fontSize(scaledFont(16, this.textSizeIndex))
            .fontWeight(FontWeight.Medium)
            .fontColor(this.palette.ink);
          Text(this.w().noticeOffNote)
            .fontSize(scaledFont(13, this.textSizeIndex))
            .lineHeight(scaledFont(18, this.textSizeIndex))
            .fontColor(this.palette.ink2);
          Row() {
            this.Pill(this.w().noticeOpenSettings, (): void => this.openSystemSettings());
          }
          .margin({ top: 7 });
        }
        .alignItems(HorizontalAlign.Start)
        .layoutWeight(1);
      }
      .width('100%')
      .padding({ left: 14, right: 14, top: 13, bottom: 13 })
      .alignItems(VerticalAlign.Top)
      .borderRadius(16)
      .backgroundColor(this.palette.attTint)
      .border({ width: 0.5, color: this.palette.attRing });
    } else if (!this.notices.enabled) {
      Row({ space: 12 }) {
        Stack() {
          KettuIcon({ icon: 'bell', iconSize: 20, tint: this.palette.iconInk });
        }
        .width(24);
        Column({ space: 2 }) {
          Text(this.w().noticeAskTitle)
            .fontSize(scaledFont(16, this.textSizeIndex))
            .fontColor(this.palette.ink);
          Text(this.w().noticeAskNote)
            .fontSize(scaledFont(12.5, this.textSizeIndex))
            .lineHeight(scaledFont(17, this.textSizeIndex))
            .fontColor(this.palette.ink3);
        }
        .alignItems(HorizontalAlign.Start)
        .layoutWeight(1);
        this.Pill(this.w().noticeTurnOn, (): void => {
          void notificationController.requestPermission(this.host());
        });
      }
      .width('100%')
      .padding({ left: 14, right: 14, top: 11, bottom: 11 })
      .borderRadius(16)
      .backgroundColor(this.palette.card)
      .border({ width: 0.5, color: this.palette.line });
    }
  }

  build() {
    Column({ space: 10 }) {
      this.Permission();
      Column() {
        NoticeSwitch({
          icon: 'hand', title: this.s().onbNotifRowRequestsTitle, note: this.s().onbNotifRowRequestsSub,
          on: this.notices.prefs.requests, palette: this.palette, textSizeIndex: this.textSizeIndex,
          onSet: (on: boolean): void => notificationController.setRequestsEnabled(on),
        });
        this.Rule();
        NoticeSwitch({
          icon: 'check-circle', title: this.s().onbNotifRowFinishedTitle, note: this.s().onbNotifRowFinishedSub,
          on: this.notices.prefs.turnEnded, palette: this.palette, textSizeIndex: this.textSizeIndex,
          onSet: (on: boolean): void => notificationController.setTurnEndedEnabled(on),
        });
        this.Rule();
        NoticeSwitch({
          icon: 'alert', title: this.s().onbNotifRowErrorsTitle, note: this.s().onbNotifRowErrorsSub,
          on: this.notices.prefs.errors, palette: this.palette, textSizeIndex: this.textSizeIndex,
          onSet: (on: boolean): void => notificationController.setErrorsEnabled(on),
        });
        this.Rule();
        NoticeSwitch({
          icon: 'phone', title: this.s().onbNotifRowLiveTitle, note: this.s().onbNotifRowLiveSub,
          on: this.notices.prefs.liveUpdates, palette: this.palette, textSizeIndex: this.textSizeIndex,
          onSet: (on: boolean): void => notificationController.setLiveUpdatesEnabled(on),
        });
        this.Rule();
        NoticeSwitch({
          icon: 'chat', title: this.w().noticeDetails, note: this.w().noticeDetailsNote,
          on: this.notices.prefs.showDetails, palette: this.palette, textSizeIndex: this.textSizeIndex,
          onSet: (on: boolean): void => notificationController.setShowDetails(on),
        });
        if (this.notices.enabled) {
          this.Rule();
          Row({ space: 12 }) {
            Stack() {
              KettuIcon({ icon: 'settings', iconSize: 20, tint: this.palette.iconInk });
            }
            .width(24);
            Text(this.w().noticeSystemRow)
              .fontSize(scaledFont(16, this.textSizeIndex))
              .fontColor(this.palette.ink)
              .layoutWeight(1);
            Text(this.w().noticeSystemValue)
              .fontSize(scaledFont(13.5, this.textSizeIndex))
              .fontColor(this.palette.ink3);
            KettuIcon({ icon: 'external', iconSize: 14, tint: this.palette.faint });
          }
          .width('100%')
          .padding({ left: 14, right: 14, top: 13, bottom: 13 })
          .accessibilityGroup(true)
          .onClick((): void => this.openSystemSettings());
        }
      }
      .width('100%')
      .borderRadius(16)
      .clip(true)
      .backgroundColor(this.palette.card)
      .border({ width: 0.5, color: this.palette.line });
      Text(this.refused() ? this.w().noticeOffFooter : this.w().noticeRunningNote)
        .fontSize(scaledFont(12.5, this.textSizeIndex))
        .lineHeight(scaledFont(18, this.textSizeIndex))
        .fontColor(this.palette.ink3)
        .width('100%')
        .padding({ left: 6, right: 6 });
    }
    .width('100%');
  }
}
