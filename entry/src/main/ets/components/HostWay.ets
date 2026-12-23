// How a computer is reached, in words and as a dot, for every place that names one.

import type { HostSignal, HostSummary } from '@kettu/kit';
import { seenTime, shortSince } from '../state/HostTimes';
import type { ThemePalette } from '../theme/Palette';
import { homeWords } from '../theme/HomeWords';
import { projectStrings } from '../theme/ProjectStrings';
import type { AppLanguage, KettuStrings } from '../theme/Strings';
import { ConnectionMark } from './ConnectionMark';

export function hostNeedsKettuUpdate(host: HostSummary): boolean {
  return host.connectionReason === 'update_host';
}

function hostSignalOf(host: HostSummary): HostSignal {
  return host.signal ?? (host.connection !== 'offline' ? 'connected' : 'offline');
}

/** Live reach subtitle matching unified hi-fi wording ("Local network", "Official relay · Region", "Your relay", "Update Kettu to connect"). */
export function pickerConnectionText(
  host: HostSummary,
  offlineSince: number | undefined,
  lang: AppLanguage,
  nowMs: number,
  updating: boolean = false,
): string {
  const ps = projectStrings(lang);
  if (hostNeedsKettuUpdate(host)) {
    return ps.needsKettuUpdate;
  }
  if (updating) {
    return homeWords(lang).restartingForUpdate;
  }
  const sig = hostSignalOf(host);
  if (sig === 'connected') {
    if (host.connection === 'direct') {
      return ps.sameNetwork;
    }
    if (host.connection === 'relay') {
      if (host.relayIsOwn === true) {
        return ps.yourRelay;
      }
      if (host.relayRegion !== undefined && host.relayRegion.length > 0) {
        return ps.kettuRelayRegion.replace('{region}', host.relayRegion);
      }
      return ps.kettuRelay;
    }
    return ps.sameNetwork;
  }
  if (sig === 'connecting') {
    return ps.connectingDots;
  }
  const zh = lang === 'zh-CN';
  if (sig === 'reconnecting') {
    const minutes = offlineSince === undefined ? 0 : Math.floor((nowMs - offlineSince) / 60000);
    return minutes > 0 ? `${homeWords(lang).reconnecting} · ${minutes} ${zh ? '分钟' : 'min'}`
      : homeWords(lang).reconnecting;
  }
  if (sig === 'unreachable') {
    return ps.cantConnect;
  }
  return offlineSince !== undefined && offlineSince > 0
    ? ps.offlineSince.replace('{when}', seenTime(offlineSince, nowMs, zh)) : ps.offline;
}

/** The shortest wording, for a heading that shares its line with a long computer name. */
export function compactHeaderConnection(
  host: HostSummary,
  offlineSince: number | undefined,
  strings: KettuStrings,
  nowMs: number = Date.now(),
  updating: boolean = false,
): string {
  const ps = projectStrings(strings.language);
  if (hostNeedsKettuUpdate(host)) {
    return strings.homeUpdateNeeded;
  }
  if (updating) {
    return homeWords(strings.language).updating;
  }
  const sig = hostSignalOf(host);
  if (sig === 'connected') {
    if (host.connection === 'direct') {
      return homeWords(strings.language).lan;
    }
    if (host.connection === 'relay') {
      // Rely solely on the connection-layer relay ownership flag so official bare-IP nodes are never misclassified.
      if (host.relayIsOwn === true) {
        return ps.yourRelay;
      }
      return strings.homeHeaderRelay;
    }
    return homeWords(strings.language).lan;
  }
  if (sig === 'connecting') {
    return ps.connectingDots;
  }
  if (sig === 'reconnecting') {
    return homeWords(strings.language).reconnecting;
  }
  if (sig === 'unreachable') {
    return ps.cantConnect;
  }
  if (offlineSince !== undefined && offlineSince > 0) {
    const since = shortSince(offlineSince, nowMs, strings.language === 'zh-CN');
    return strings.homeHeaderOfflineSince.replace('{when}', since);
  }
  return ps.offline;
}

/** A connection as a dot, or an amber one while the computer's Kettu is too old to connect. */
@Component
export struct SignalDot {
  @Prop signal: HostSignal = 'offline';
  @Prop needsUpdate: boolean = false;
  @Prop palette: ThemePalette;
  @Prop dotSize: number = 7;

  build() {
    if (this.needsUpdate) {
      Column()
        .width(this.dotSize)
        .height(this.dotSize)
        .borderRadius(this.dotSize / 2)
        .backgroundColor(this.palette.limitWarn)
        .accessibilityLevel('no');
    } else {
      ConnectionMark({ signal: this.signal, palette: this.palette, dotSize: this.dotSize });
    }
  }
}

/** A computer's connection as a dot. */
@Component
export struct ComputerDot {
  @Prop host: HostSummary;
  @Prop palette: ThemePalette;
  @Prop dotSize: number = 7;

  build() {
    SignalDot({
      signal: hostSignalOf(this.host), needsUpdate: hostNeedsKettuUpdate(this.host), palette: this.palette,
      dotSize: this.dotSize,
    });
  }
}
