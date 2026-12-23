// What the app opens with while it does not know yet which computers are paired, and how their
// saved records are read.

import { decodeBase64Url, parseHostRelayRoutePreference, utf8Decode } from '../../../../../kettu_kit/src/main/ets/index';
import type { PairedHost } from '../../../../../kettu_kit/src/main/ets/index';

/** Where the first read of the paired computers stands. */
export type HostsRead = 'reading' | 'ready' | 'failed';

export type LaunchPage = 'main' | 'reading' | 'failed' | 'welcome';

/** The welcome is for somebody who never finished it and, as read, has no computer. */
export function launchPage(welcomeFinished: boolean, hasHosts: boolean, read: HostsRead): LaunchPage {
  if (hasHosts) return 'main';
  if (read !== 'ready') return read;
  return welcomeFinished ? 'main' : 'welcome';
}

export interface PairedHostsRead {
  hosts: PairedHost[];
  /** Records that are there but cannot be read; they stay as they are. */
  damaged: number;
}

function pairedHost(record: Uint8Array): PairedHost {
  const host = JSON.parse(utf8Decode(record)) as PairedHost;
  if (typeof host.hostKey !== 'string' || decodeBase64Url(host.hostKey)?.length !== 32 ||
    host.id !== host.hostKey || !Array.isArray(host.addresses)) {
    throw new Error('Stored host metadata is invalid');
  }
  const preference = parseHostRelayRoutePreference(host.relayPreference);
  host.relayPreference = preference === 'follow' ? undefined : preference;
  return host;
}

/** One damaged record costs its own computer only. With none left to show, the read has failed. */
export function readPairedHosts(records: Uint8Array[]): PairedHostsRead {
  const hosts: PairedHost[] = [];
  let damaged = 0;
  for (let i = 0; i < records.length; i++) {
    try {
      hosts.push(pairedHost(records[i]));
    } catch {
      damaged++;
    }
  }
  if (damaged > 0 && hosts.length === 0) throw new Error('Stored host metadata is invalid');
  return { hosts, damaged };
}
