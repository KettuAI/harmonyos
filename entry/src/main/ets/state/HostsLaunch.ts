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
  /** Records that are there but cannot be read; they stay as they are until somebody removes them. */
  damaged: number;
}

function pairedHost(record: Uint8Array | undefined): PairedHost {
  if (record === undefined) throw new Error('Stored host metadata is missing');
  const host = JSON.parse(utf8Decode(record)) as PairedHost;
  if (typeof host.hostKey !== 'string' || decodeBase64Url(host.hostKey)?.length !== 32 ||
    host.id !== host.hostKey || !Array.isArray(host.addresses)) {
    throw new Error('Stored host metadata is invalid');
  }
  const preference = parseHostRelayRoutePreference(host.relayPreference);
  host.relayPreference = preference === 'follow' ? undefined : preference;
  return host;
}

/** One damaged record costs its own computer only. */
export function readPairedHosts(records: Array<Uint8Array | undefined>): PairedHostsRead {
  const hosts: PairedHost[] = [];
  let damaged = 0;
  for (let i = 0; i < records.length; i++) {
    try {
      hosts.push(pairedHost(records[i]));
    } catch {
      damaged++;
    }
  }
  return { hosts, damaged };
}

/** A record as it is stored: the name it can be deleted by, and what it says. */
export interface StoredHostRecord {
  alias: Uint8Array;
  data: Uint8Array | undefined;
}

/** Removes what cannot be read and nothing else. One that fails does not keep the others, and is told at the end. */
export async function removeDamagedRecords(
  records: StoredHostRecord[], remove: (alias: Uint8Array) => Promise<void>,
): Promise<void> {
  let failure: Error | undefined = undefined;
  for (let i = 0; i < records.length; i++) {
    if (readPairedHosts([records[i].data]).damaged === 0) continue;
    try {
      await remove(records[i].alias);
    } catch (error) {
      failure = error as Error;
    }
  }
  if (failure !== undefined) throw failure as Error;
}
