// Paired computers (hosts) management page showing direct LAN / encrypted relay transport & load.

import type { HostSummary } from '@kettu/kit';
import type { AppStore } from '../state/AppStore';
import type { ThemePalette } from '../theme/Palette';
import type { KettuStrings } from '../theme/Strings';
import { scaledFont } from '../theme/Typography';

@Component
export struct HostsView {
  @ObjectLink store: AppStore;
  @Prop palette: ThemePalette;
  @Prop strings: KettuStrings;
  onBack: () => void = () => {};

  private connectionLabel(host: HostSummary): string {
    if (host.connection === 'direct') {
      return this.strings.connectionDirect;
    }
    if (host.connection === 'relay') {
      return host.relayRegion
        ? `${this.strings.connectionRelay} (${host.relayRegion})`
        : this.strings.connectionRelay;
    }
    return this.strings.connectionOffline;
  }

  build() {
    Column({ space: 0 }) {
      Row({ space: 10 }) {
        Button('‹ ' + this.strings.back)
          .height(32)
          .fontSize(scaledFont(13.5, this.store.textSizeIndex))
          .fontColor(this.palette.control)
          .backgroundColor('transparent')
          .padding({ left: 4, right: 8 })
          .onClick(() => {
            this.onBack();
          });
        Text(this.strings.hostsTitle)
          .fontSize(scaledFont(19, this.store.textSizeIndex))
          .fontWeight(FontWeight.Bold)
          .fontColor(this.palette.ink)
          .layoutWeight(1);
        Button('+ ' + this.strings.addComputer)
          .height(34)
          .fontSize(scaledFont(13, this.store.textSizeIndex))
          .fontColor(this.palette.primaryInk)
          .backgroundColor(this.palette.primaryBg)
          .borderRadius(999)
          .padding({ left: 12, right: 12 })
          .onClick(() => {
            this.store.openPairingSheet();
          });
      }
      .width('100%')
      .padding({ left: 12, right: 16, top: 12, bottom: 10 })
      .backgroundColor(this.palette.app)
      .border({ width: { bottom: 1 }, color: this.palette.lineSubtle });

      if (this.store.listError && !this.store.demoMode) {
        Text(this.strings.sessionActionFailed).fontColor(this.palette.danger);
      }
      Scroll() {
        Column({ space: 12 }) {
          ForEach(this.store.hosts, (host: HostSummary) => {
            Column({ space: 10 }) {
              Row({ space: 10 }) {
                Circle()
                  .width(10)
                  .height(10)
                  .foregroundColor(host.connection === 'offline' ? this.palette.faint : this.palette.online);
                Column({ space: 2 }) {
                  Text(host.name)
                    .fontSize(scaledFont(16, this.store.textSizeIndex))
                    .fontWeight(600)
                    .fontColor(this.palette.ink);
                  Text(`${host.platform} · Kettu ${host.version}`)
                    .fontSize(scaledFont(12.5, this.store.textSizeIndex))
                    .fontColor(this.palette.ink3);
                }
                .alignItems(HorizontalAlign.Start)
                .layoutWeight(1);

                if (host.latencyMs !== null) {
                  Text(`${host.latencyMs} ms`)
                    .fontSize(scaledFont(12, this.store.textSizeIndex))
                    .fontColor(this.palette.success)
                    .backgroundColor(this.palette.successTint)
                    .padding({ left: 8, right: 8, top: 3, bottom: 3 })
                    .borderRadius(999);
                }
              }
              .width('100%');

              Row({ space: 8 }) {
                Text(this.connectionLabel(host))
                  .fontSize(scaledFont(12.5, this.store.textSizeIndex))
                  .fontColor(this.palette.ink2)
                  .layoutWeight(1);
                if (host.cpuPercent !== undefined && host.memoryPercent !== undefined) {
                  Text(`CPU ${host.cpuPercent}% · RAM ${host.memoryPercent}%`)
                    .fontSize(scaledFont(12, this.store.textSizeIndex))
                    .fontColor(this.palette.ink3);
                }
              }
              .width('100%');

              Row() {
                Blank();
                if (host.connection === 'offline' && !this.store.demoMode) {
                  Button(this.strings.retry)
                    .onClick(() => { void this.store.reconnect(host.id); });
                }
                Button(this.strings.unpairHost)
                  .height(30)
                  .fontSize(scaledFont(12.5, this.store.textSizeIndex))
                  .fontColor(this.palette.danger)
                  .backgroundColor(this.palette.dangerTint)
                  .borderRadius(8)
                  .padding({ left: 10, right: 10 })
                  .onClick(() => {
                    this.store.removeHost(host.id);
                  });
              }
              .width('100%');
            }
            .width('100%')
            .padding(14)
            .backgroundColor(this.palette.card)
            .borderRadius(16)
            .border({ width: 1, color: this.palette.lineSubtle });
          }, (host: HostSummary) => host.id + '/' + host.connection);
        }
        .width('100%')
        .padding(16);
      }
      .layoutWeight(1)
      .width('100%');
    }
    .width('100%')
    .height('100%')
    .backgroundColor(this.palette.desk);
  }
}
