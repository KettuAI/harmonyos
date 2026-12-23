// How a computer is reached, in words and as a dot, for every place that names one.

import type { HostSignal, HostSummary } from '@kettu/kit';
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

function formatOfflineDuration(sinceMs: number | undefined, lang: AppLanguage, nowMs: number): string {
  if (sinceMs === undefined || sinceMs <= 0) return '';
  const diffMin = Math.max(0, Math.floor((nowMs - sinceMs) / 60000));
  if (diffMin < 1) return lang === 'zh-CN' ? '刚刚' : 'just now';
  if (diffMin < 60) return lang === 'zh-CN' ? `${diffMin} 分钟` : `${diffMin} min`;
  const hrs = Math.floor(diffMin / 60);
  if (hrs < 24) return lang === 'zh-CN' ? `${hrs} 小时` : `${hrs}h`;
  const d = new Date(sinceMs);
  return `${d.getMonth() + 1}/${d.getDate()}`;
}

/** Live reach subtitle matching unified hi-fi wording ("Local network", "Official relay · Region", "Your relay", "Update Kettu to connect"). */
export function pickerConnectionText(
  host: HostSummary,
  offlineSince: number | undefined,
  lang: AppLanguage,
  nowMs: number,
): string {
  const ps = projectStrings(lang);
  if (hostNeedsKettuUpdate(host)) {
    return ps.needsKettuUpdate;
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
  if (sig === 'reconnecting') {
    const dur = formatOfflineDuration(offlineSince, lang, nowMs);
    return dur.length > 0 ? `${ps.reconnectingDots} · ${dur}` : ps.reconnectingDots;
  }
  const since = formatOfflineDuration(offlineSince, lang, nowMs);
  return since.length > 0 ? ps.offlineSince.replace('{when}', since) : ps.offline;
}

function formatCompactRelative(sinceMs: number, strings: KettuStrings, nowMs: number): string {
  const diffSec = Math.max(0, Math.floor((nowMs - sinceMs) / 1000));
  if (diffSec < 60) return strings.homeNow;
  if (diffSec < 3600) return strings.homeMinutes.replace('%d', String(Math.floor(diffSec / 60)));
  if (diffSec < 86400) return strings.homeHoursAgo.replace('%d', String(Math.floor(diffSec / 3600)));
  return strings.homeDays.replace('%d', String(Math.floor(diffSec / 86400)));
}

/** The shortest wording, for a heading that shares its line with a long computer name. */
export function compactHeaderConnection(
  host: HostSummary,
  offlineSince: number | undefined,
  strings: KettuStrings,
  nowMs: number = Date.now(),
): string {
  const ps = projectStrings(strings.language);
  if (hostNeedsKettuUpdate(host)) {
    return strings.homeUpdateNeeded;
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
    return ps.reconnectingDots;
  }
  if (sig === 'unreachable') {
    return ps.cantConnect;
  }
  if (offlineSince !== undefined && offlineSince > 0) {
    const rel = formatCompactRelative(offlineSince, strings, nowMs);
    return strings.homeHeaderOfflineSince.replace('{when}', rel);
  }
  return ps.offline;
}

/** Live signal dot, or amber update-needed dot when the computer runs an outdated Kettu version. */
@Component
export struct ComputerDot {
  @Prop host: HostSummary;
  @Prop palette: ThemePalette;
  @Prop dotSize: number = 7;

  build() {
    if (hostNeedsKettuUpdate(this.host)) {
      Column()
        .width(this.dotSize)
        .height(this.dotSize)
        .borderRadius(this.dotSize / 2)
        .backgroundColor(this.palette.limitWarn)
        .accessibilityLevel('no');
    } else {
      ConnectionMark({
        signal: hostSignalOf(this.host),
        palette: this.palette,
        dotSize: this.dotSize,
      });
    }
  }
}
