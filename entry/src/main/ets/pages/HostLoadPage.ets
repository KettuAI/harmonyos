// Live Host Load & Power monitoring page (1:1 port of HostLoadPage.swift, iOS PR #1).

import type { LiveLoadState } from '@kettu/kit';
import type { AppStore } from '../state/AppStore';
import type { ThemePalette } from '../theme/Palette';
import type { KettuStrings } from '../theme/Strings';
import { hostAdminStrings } from '../theme/HostAdminStrings';
import { scaledFont } from '../theme/Typography';
import { HostLoadPowerCard, HostLoadSparkline, HostLoadTiles } from '../components/HostLoadParts';
import { KettuIcon } from '../components/KettuIcon';
import { PageTitleBar } from '../components/PageTitleBar';
import { TurnDots } from '../components/TurnDots';
import { BOTTOM_INSET_KEY } from '../entryability/EntryAbility';

@Component
export struct HostLoadPage {
  @StorageProp(BOTTOM_INSET_KEY) bottomInset: number = 0;
  @ObjectLink store: AppStore;
  @Prop hostId: string = '';
  @Prop palette: ThemePalette;
  @Prop isDark: boolean = false;
  @Prop strings: KettuStrings;
  onBack: () => void = () => {};

  aboutToAppear(): void {
    this.store.startWatchingHostLoad(this.hostId);
  }

  aboutToDisappear(): void {
    this.store.stopWatchingHostLoad(this.hostId);
  }

  private loadState(): LiveLoadState | undefined {
    const _rev = this.store.hostLoadRevision;
    void _rev;
    return this.store.hostLoadByHost[this.hostId];
  }

  build() {
    Column() {
      PageTitleBar({
        title: hostAdminStrings(this.strings.language).loadTitle,
        backLabel: hostAdminStrings(this.strings.language).back,
        palette: this.palette,
        isDark: this.isDark,
        textStep: this.store.textSizeIndex,
        onBack: (): void => this.onBack(),
      });

      Scroll() {
        Column({ space: 14 }) {
          if (!this.store.isHostLoadSupported(this.hostId)) {
            Row({ space: 10 }) {
              KettuIcon({ icon: 'info', iconSize: 18, tint: this.palette.ink3 });
              Text(hostAdminStrings(this.strings.language).loadUnsupported)
                .fontSize(scaledFont(14, this.store.textSizeIndex))
                .fontColor(this.palette.ink2)
                .layoutWeight(1);
            }
            .padding(14)
            .borderRadius(14)
            .backgroundColor(this.palette.card)
            .border({ width: 0.5, color: this.palette.line })
            .width('100%');
          } else if (this.loadState() === undefined) {
            Column({ space: 10 }) {
              TurnDots({ phase: 'read', color: this.palette.control, dotGridSize: 22 });
              Text(hostAdminStrings(this.strings.language).loadWaiting)
                .fontSize(scaledFont(13.5, this.store.textSizeIndex))
                .fontColor(this.palette.ink3);
            }
            .padding({ top: 48 })
            .alignItems(HorizontalAlign.Center)
            .width('100%');
          } else {
            if (this.loadState()!.load.container) {
              Row({ space: 6 }) {
                KettuIcon({ icon: 'server', iconSize: 14, tint: this.palette.control });
                Text(hostAdminStrings(this.strings.language).loadContainerBadge)
                  .fontSize(scaledFont(12, this.store.textSizeIndex))
                  .fontWeight(600)
                  .fontColor(this.palette.control);
              }
              .padding({ left: 10, right: 10, top: 4, bottom: 4 })
              .borderRadius(12)
              .backgroundColor(this.palette.controlTint);
            }

            HostLoadTiles({
              load: this.loadState()!.load,
              palette: this.palette,
              language: this.strings.language,
              textSizeIndex: this.store.textSizeIndex,
            });

            HostLoadPowerCard({
              load: this.loadState()!.load,
              palette: this.palette,
              language: this.strings.language,
              textSizeIndex: this.store.textSizeIndex,
            });

            HostLoadSparkline({
              readings: this.loadState()!.readings,
              palette: this.palette,
              language: this.strings.language,
              textSizeIndex: this.store.textSizeIndex,
            });
          }
        }
        .alignItems(HorizontalAlign.Start)
        .padding({ left: 16, right: 16, top: 12, bottom: 32 + this.bottomInset })
        .width('100%');
      }
      .layoutWeight(1)
      .scrollBar(BarState.Off);
    }
    .width('100%')
    .height('100%')
    .backgroundColor(this.palette.desk);
  }
}
