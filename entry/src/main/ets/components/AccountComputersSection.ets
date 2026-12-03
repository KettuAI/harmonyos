// "On your account" device rows, shared by the Computers page and onboarding's pair step:
// computers the account knows, ranked by what this device can do with them, with the
// quick-connect button that starts the discovery pairing.

import type { AccountComputer, HostSignal } from '@kettu/kit';
import { AccountViewState, initialAccountState } from '@kettu/kit';
import { ACCOUNT_STATE_KEY } from '../state/AccountState';
import { ACCOUNT_COMPUTERS_KEY, AccountComputersState, emptyAccountComputers } from '../state/AccountComputers';
import type { AppStore } from '../state/AppStore';
import type { ThemePalette } from '../theme/Palette';
import type { KettuStrings } from '../theme/Strings';
import { sessionStrings } from '../theme/SessionStrings';
import { KettuType, scaledFont } from '../theme/Typography';
import { ConnectionMark } from './ConnectionMark';
import { HostMarkTile, platformDisplayName } from './HostIcon';
import { KettuIcon } from './KettuIcon';
import { TurnDots } from './TurnDots';

@Component
export struct AccountComputersSection {
  @StorageLink(ACCOUNT_STATE_KEY) account: AccountViewState = initialAccountState();
  @StorageLink(ACCOUNT_COMPUTERS_KEY) devices: AccountComputersState = emptyAccountComputers();
  @ObjectLink store: AppStore;
  @Prop palette: ThemePalette;
  @Prop strings: KettuStrings;

  private platformRaw(computer: AccountComputer): string {
    if (computer.platform !== undefined && computer.platform.length > 0) {
      return computer.platform;
    }
    if (computer.client !== undefined && computer.client.os.length > 0) {
      return computer.client.os;
    }
    return '';
  }

  private unaddedComputers(): AccountComputer[] {
    return this.devices.computers.filter((row: AccountComputer): boolean => row.state.kind !== 'added');
  }

  private signalOf(computer: AccountComputer): HostSignal {
    return computer.state.kind === 'connect' ? 'connected' : 'offline';
  }

  private statusLine(computer: AccountComputer): string {
    const os = platformDisplayName(this.platformRaw(computer));
    if (computer.state.kind === 'connect') {
      return os.length > 0 ? `${this.strings.acctOnlineRegionHint} · ${os}` : this.strings.acctOnlineRegionHint;
    }
    if (computer.state.kind === 'remoteOff') {
      return this.strings.acctRemoteOff;
    }
    return this.strings.acctOffline;
  }

  build() {
    Column() {
      if (this.account.status === 'signedIn' &&
        (this.devices.status === 'loading' || this.devices.status === 'unavailable' ||
          this.unaddedComputers().length > 0)) {
        Column({ space: 0 }) {
          Row({ space: 6 }) {
            Text(this.strings.acctDevicesTitle)
              .fontSize(scaledFont(KettuType.section.size, this.store.textSizeIndex))
              .fontWeight(FontWeight.Medium)
              .fontColor(this.palette.ink3);
            if (this.unaddedComputers().length > 0) {
              Text(`${this.unaddedComputers().length}`)
                .fontSize(scaledFont(KettuType.section.size, this.store.textSizeIndex))
                .fontWeight(FontWeight.Regular)
                .fontColor(this.palette.faint);
            }
            Blank();
            Row({ space: 5 }) {
              if (this.devices.status === 'loading') {
                TurnDots({
                  color: this.palette.control,
                  dotGridSize: 13,
                  reduceMotion: this.store.reduceMotion,
                });
              } else {
                KettuIcon({ icon: 'refresh', iconSize: 13, tint: this.palette.control });
              }
              Text(this.strings.acctRefresh)
                .fontSize(scaledFont(KettuType.facts.size, this.store.textSizeIndex))
                .fontWeight(FontWeight.Medium)
                .fontColor(this.devices.status === 'loading' ? this.palette.disabled : this.palette.control);
            }
            .padding({ left: 8, right: 4, top: 2, bottom: 2 })
            .enabled(this.devices.status !== 'loading')
            .accessibilityGroup(true)
            .accessibilityText(this.strings.acctRefresh)
            .onClick(() => {
              if (this.devices.status !== 'loading') {
                void this.store.refreshDevices();
              }
            });
          }
          .width('100%')
          .alignItems(VerticalAlign.Center)
          .padding({ left: 14, right: 10, bottom: 7 });

          Column() {
            if (this.devices.status === 'loading') {
              Row({ space: 10 }) {
                TurnDots({
                  color: this.palette.ink3,
                  dotGridSize: 16,
                  reduceMotion: this.store.reduceMotion,
                });
                Text(sessionStrings(this.strings.language).loading)
                  .fontSize(scaledFont(14, this.store.textSizeIndex))
                  .fontColor(this.palette.ink3);
              }
              .width('100%')
              .padding({ left: 14, right: 14, top: 14, bottom: 14 });
            } else if (this.devices.status === 'unavailable') {
              Row({ space: 12 }) {
                Text(this.strings.acctUnreachable)
                  .fontSize(scaledFont(14, this.store.textSizeIndex))
                  .fontColor(this.palette.ink3)
                  .layoutWeight(1);
                Text(this.strings.retry)
                  .fontSize(scaledFont(13, this.store.textSizeIndex))
                  .fontWeight(FontWeight.Medium)
                  .fontColor(this.palette.ink)
                  .padding({ left: 12, right: 12, top: 6, bottom: 6 })
                  .backgroundColor(this.palette.subtle)
                  .borderRadius(8)
                  .border({ width: 0.5, color: this.palette.line })
                  .onClick(() => {
                    void this.store.refreshDevices();
                  });
              }
              .width('100%')
              .padding({ left: 14, right: 14, top: 13, bottom: 13 });
            }

            ForEach(this.unaddedComputers(), (computer: AccountComputer, index: number) => {
              if (index > 0 || this.devices.status === 'loading' || this.devices.status === 'unavailable') {
                Divider()
                  .color(this.palette.lineSubtle)
                  .strokeWidth(0.5)
                  .margin({ left: 66 });
              }
              Row({ space: 12 }) {
                HostMarkTile({
                  platform: this.platformRaw(computer),
                  palette: this.palette,
                  tileSize: 40,
                  tileRadius: 11,
                  iconSize: 20,
                  dimmed: computer.state.kind !== 'connect',
                });
                Column({ space: 3 }) {
                  Text(computer.name)
                    .fontSize(scaledFont(16, this.store.textSizeIndex))
                    .fontWeight(FontWeight.Medium)
                    .fontColor(computer.state.kind === 'connect' ? this.palette.ink : this.palette.ink2)
                    .maxLines(1)
                    .textOverflow({ overflow: TextOverflow.Ellipsis });
                  Row({ space: 6 }) {
                    ConnectionMark({
                      signal: this.signalOf(computer),
                      palette: this.palette,
                      dotSize: 8,
                    });
                    Text(this.statusLine(computer))
                      .fontSize(scaledFont(13.5, this.store.textSizeIndex))
                      .fontColor(computer.state.kind === 'connect' ? this.palette.ink2 : this.palette.ink3)
                      .maxLines(1)
                      .textOverflow({ overflow: TextOverflow.Ellipsis })
                      .layoutWeight(1);
                  }
                  .width('100%');
                }
                .alignItems(HorizontalAlign.Start)
                .layoutWeight(1);

                if (computer.state.kind === 'connect') {
                  Button(this.strings.acctConnect)
                    .height(32)
                    .fontSize(scaledFont(13.5, this.store.textSizeIndex))
                    .fontWeight(FontWeight.Medium)
                    .fontColor(this.palette.primaryInk)
                    .padding({ left: 14, right: 14 })
                    .backgroundColor(this.palette.primaryBg)
                    .borderRadius(999)
                    .onClick(() => {
                      void this.store.pairWithComputer(computer);
                    });
                }
              }
              .width('100%')
              .padding({ left: 14, right: 14, top: 12, bottom: 12 });
            }, (computer: AccountComputer) => `${computer.id}/${computer.state.kind}/${computer.name}`);
          }
          .width('100%')
          .borderRadius(18)
          .backgroundColor(this.palette.card)
          .border({ width: 0.5, color: this.palette.line })
          .clip(true);
        }
        .width('100%')
        .alignItems(HorizontalAlign.Start);
      }
    }
    .width('100%');
  }
}
