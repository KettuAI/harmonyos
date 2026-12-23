// What the computer switcher in Home's top bar says.

import type { HostSignal, HostSummary } from '../../../../../kettu_kit/src/main/ets/index';

/** The switcher's face. Every field always has a value, also while the choice changes under it. */
export interface HomeScopeFace {
  /** Empty for all computers. */
  hostId: string;
  name: string;
  platform: string;
  signal: HostSignal;
  needsUpdate: boolean;
}

/**
 * The chosen computer, or the only one there is; all of them otherwise. A choice of a computer that
 * is no longer paired reads as all.
 */
export function homeScopeFace(hosts: ReadonlyArray<HostSummary>, pickedId: string | null): HomeScopeFace {
  const picked = pickedId === null ? undefined : hosts.find((h: HostSummary): boolean => h.id === pickedId);
  const host = picked ?? (hosts.length === 1 ? hosts[0] : undefined);
  if (host === undefined) return { hostId: '', name: '', platform: '', signal: 'offline', needsUpdate: false };
  return {
    hostId: host.id,
    name: host.name,
    platform: host.platform,
    signal: host.signal ?? (host.connection !== 'offline' ? 'connected' : 'offline'),
    needsUpdate: host.connectionReason === 'update_host',
  };
}
