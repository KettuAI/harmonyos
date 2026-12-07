// The account's device list: `GET /v1/hosts` across relays merged with the account's
// clients, each computer once, ranked for what this device can do with it.

import { decodeBase64Url } from '../crypto/BaseEncoding';
import type { ListedClient } from './AccountClient';
import { isComputerClient } from './AccountClient';
import type { PairedHost } from './HostConnection';
import type { HostRelay } from './ProtocolTypes';
import { isRelayHostId, parseRelayHosts, RELAY_URL, trustedRelay } from './Relay';
import { ownRelayEndpoint } from './RelayRegions';

/** How long a computer that last used the account counts as on, in milliseconds. */
export const ACCOUNT_ACTIVE_WINDOW_MS = 5 * 60 * 1000;

/** One verified relay node returned from account discovery, preserving optional SPKI pin. */
export interface AccountHostRelay {
  url: string;
  pin?: string;
}

/** A computer of the account this device may pair with, with the relays that listed it. */
export interface AccountHost {
  relayId: string;
  /** The host's X25519 public key in base64url, as `/v1/hosts` lists it. */
  publicKey: string;
  name: string;
  /** As Node.js names it: `darwin`, `win32` or `linux`. */
  platform: string;
  /** The relays that listed it, in the order to try them. */
  relays: string[];
  /** Verified relay endpoints (preserving optional SPKI pins for bare-IP nodes) in dial order. */
  relayEndpoints?: AccountHostRelay[];
}

/** What this device needs of a paired host to merge: its key, its name, its account tag. */
export interface KnownHostRef {
  id: string;
  publicKey: string;
  name: string;
  platform: string;
  account?: string;
}

export type AccountComputerState =
  | { kind: 'connect'; host: AccountHost }
  | { kind: 'added'; hostId: string }
  | { kind: 'remoteOff' }
  | { kind: 'offline'; lastSeen: number | null };

/** One computer signed in to the account, with where it stands for this device. */
export interface AccountComputer {
  /** The relay's id for a listed computer, else the account's id of its client. */
  id: string;
  name: string;
  /** As Node.js names it, for a listed computer; undefined for one only the account knows. */
  platform: string | undefined;
  /** The account's client of it, undefined for one only the relay lists. */
  client: ListedClient | undefined;
  state: AccountComputerState;
}

export type AccountHostsResult =
  | { kind: 'listed'; hosts: AccountHost[] }
  | { kind: 'signedOut' }
  | { kind: 'unavailable' };

/** A GET of `{origin}/v1/hosts` with the bearer token: its status and body text, null when nothing answered. */
export type HostsFetch = (origin: string, token: string) => Promise<{ status: number; body: string } | null>;

function sameName(a: string, b: string): boolean {
  return a.toLowerCase() === b.toLowerCase();
}

function rankOf(state: AccountComputerState): number {
  switch (state.kind) {
    case 'connect': return 0;
    case 'added': return 1;
    case 'remoteOff': return 2;
    case 'offline': return 3;
  }
}

/**
 * Reads `GET /v1/hosts` with this device's token from each relay in order, and keeps the
 * computers this device has not paired with, each once with every relay that listed it.
 * `signedOut` when no relay answered a valid list but one refused the token with 401;
 * `unavailable` when no relay answered at all.
 */
export async function collectAccountHosts(
  relays: ReadonlyArray<string | AccountHostRelay>,
  token: string,
  pairedKeys: string[],
  fetch: HostsFetch
): Promise<AccountHostsResult> {
  const answers: ({ hosts: AccountHost[] | null; refused: boolean; index: number })[] =
    await Promise.all(relays.map(async (entry: string | AccountHostRelay, index: number) => {
      const origin = typeof entry === 'string' ? entry : entry.url;
      const pin = typeof entry === 'string' ? undefined : entry.pin;
      const response = await fetch(origin, token).catch((): null => null);
      if (response === null) {
        return { hosts: null, refused: false, index };
      }
      if (response.status !== 200) {
        return { hosts: null, refused: response.status === 401, index };
      }
      let parsed: unknown;
      try {
        parsed = JSON.parse(response.body);
      } catch {
        return { hosts: null, refused: false, index };
      }
      const rows = parseRelayHosts(parsed);
      if (rows === null) {
        return { hosts: null, refused: false, index };
      }
      const hosts: AccountHost[] = rows.map((row): AccountHost => {
        const endpoint: AccountHostRelay = pin !== undefined ? { url: origin, pin } : { url: origin };
        return {
          relayId: row.id,
          publicKey: row.key,
          name: row.name,
          platform: row.platform,
          relays: [origin],
          relayEndpoints: [endpoint],
        };
      });
      return { hosts, refused: false, index };
    }));
  if (!answers.some((answer) => answer.hosts !== null)) {
    return answers.some((answer) => answer.refused) ? { kind: 'signedOut' } : { kind: 'unavailable' };
  }
  const paired = new Set<string>(pairedKeys);
  const byId = new Map<string, AccountHost>();
  const order: string[] = [];
  answers.sort((a, b) => a.index - b.index);
  for (const answer of answers) {
    if (answer.hosts === null) {
      continue;
    }
    for (const host of answer.hosts) {
      if (paired.has(host.publicKey)) {
        continue;
      }
      const existing = byId.get(host.relayId);
      if (existing !== undefined) {
        if (!existing.relays.includes(host.relays[0])) {
          existing.relays.push(host.relays[0]);
          const nextEndpoint = host.relayEndpoints !== undefined && host.relayEndpoints.length > 0
            ? host.relayEndpoints[0]
            : { url: host.relays[0] };
          if (existing.relayEndpoints === undefined) {
            existing.relayEndpoints = [{ url: existing.relays[0] }];
          }
          existing.relayEndpoints.push(nextEndpoint);
        }
        continue;
      }
      byId.set(host.relayId, host);
      order.push(host.relayId);
    }
  }
  return { kind: 'listed', hosts: order.map((id) => byId.get(id) as AccountHost) };
}

export interface HealedHostResult {
  host: PairedHost;
  changed: boolean;
}

/**
 * Computes updated official relay metadata for an already-paired offline host matched by
 * same-account discovery (`publicKey === saved.hostKey`), preserving any owner-hosted relay.
 */
export function healPairedHostRelay(saved: PairedHost, discovered: AccountHost): HealedHostResult | null {
  if (decodeBase64Url(discovered.publicKey) === null || discovered.publicKey !== saved.hostKey) {
    return null;
  }
  if (!isRelayHostId(discovered.relayId) || discovered.relays.length === 0) {
    return null;
  }
  const officialUrls: string[] = [];
  for (let i = 0; i < discovered.relays.length; i++) {
    const url = discovered.relays[i];
    if (trustedRelay(url, RELAY_URL) && !officialUrls.includes(url)) {
      officialUrls.push(url);
    }
  }
  if (saved.relay !== undefined) {
    for (let i = 0; i < saved.relay.urls.length; i++) {
      const url = saved.relay.urls[i];
      if (trustedRelay(url, RELAY_URL) && !officialUrls.includes(url)) {
        officialUrls.push(url);
      }
    }
  }
  if (officialUrls.length === 0) {
    officialUrls.push(RELAY_URL);
  }
  const existingOwn = saved.relay !== undefined ? ownRelayEndpoint(saved.relay, RELAY_URL) : null;
  const nextRelay: HostRelay = { id: discovered.relayId, urls: officialUrls };
  if (existingOwn !== null) {
    nextRelay.own = existingOwn.pin !== undefined
      ? { url: existingOwn.url, pin: existingOwn.pin }
      : { url: existingOwn.url };
  }
  const nextLastRelay = discovered.relays[0];
  const prevRelay = saved.relay;
  const sameUrls = prevRelay !== undefined &&
    prevRelay.urls.length === nextRelay.urls.length &&
    prevRelay.urls.every((u: string, i: number): boolean => u === nextRelay.urls[i]);
  const sameOwn = (prevRelay?.own?.url ?? null) === (nextRelay.own?.url ?? null) &&
    (prevRelay?.own?.pin ?? null) === (nextRelay.own?.pin ?? null);
  const changed = prevRelay === undefined ||
    prevRelay.id !== nextRelay.id ||
    prevRelay.pin !== undefined ||
    !sameUrls ||
    !sameOwn ||
    saved.lastRelay !== nextLastRelay;
  const updated: PairedHost = {
    id: saved.id,
    hostKey: saved.hostKey,
    name: saved.name,
    platform: saved.platform,
    version: saved.version,
    route: saved.route,
    addresses: saved.addresses,
    relay: nextRelay,
    lastRelay: nextLastRelay,
    lastRelayOwn: false,
  };
  if (saved.account !== undefined) {
    updated.account = saved.account;
  }
  if (saved.relayPreference !== undefined) {
    updated.relayPreference = saved.relayPreference;
  }
  return { host: updated, changed };
}

/**
 * Every computer of the account once: those the relay lists, then those only the account
 * knows, matched to the relay's by name since the two keep no shared id. A computer this
 * device knows is added whatever else is said of it. Connect comes first, then what is
 * added, then what is on but not listed, then what is away.
 * - `listed`: what the relay lists, the known ones included; null when it could not be asked.
 * - `clients`: the account's signed-in clients; those not computers and this one are left out.
 * - `known`: the hosts this device has, of which a listed one matches by its key and a client
 *   by its name; one whose welcome named `account` is added even when neither lists it.
 */
export function mergeAccountComputers(
  listed: AccountHost[] | null,
  clients: ListedClient[],
  known: KnownHostRef[],
  account: string | null = null,
  now: number = Date.now()
): AccountComputer[] {
  const computers = clients.filter((client) => isComputerClient(client) && !client.current);
  const rows: AccountComputer[] = [];
  const matched = new Set<string>();
  for (const host of listed ?? []) {
    const client = computers.find((candidate) => !matched.has(candidate.id) && sameName(candidate.name, host.name));
    if (client !== undefined) {
      matched.add(client.id);
    }
    // Base64url is canonical: valid keys compare as strings.
    const knownHost = decodeBase64Url(host.publicKey) === null ? undefined : known.find(
      (candidate) => decodeBase64Url(candidate.publicKey) !== null && candidate.publicKey === host.publicKey);
    rows.push({
      id: host.relayId, name: host.name, platform: host.platform, client,
      state: knownHost !== undefined ? { kind: 'added', hostId: knownHost.id } : { kind: 'connect', host },
    });
  }
  const addedHosts = new Set<string>();
  for (const row of rows) {
    if (row.state.kind === 'added') {
      addedHosts.add(row.state.hostId);
    }
  }
  for (const client of computers) {
    if (matched.has(client.id)) {
      continue;
    }
    // One row a name, as two sign-ins of one computer share it.
    if (rows.some((row) => sameName(row.name, client.name))) {
      continue;
    }
    let state: AccountComputerState;
    const knownHost = known.find((candidate) => sameName(candidate.name, client.name));
    if (knownHost !== undefined) {
      state = { kind: 'added', hostId: knownHost.id };
      addedHosts.add(knownHost.id);
    } else if (client.lastUsedAt !== null && now - client.lastUsedAt <= ACCOUNT_ACTIVE_WINDOW_MS && listed !== null) {
      state = { kind: 'remoteOff' };
    } else {
      state = { kind: 'offline', lastSeen: client.lastUsedAt };
    }
    rows.push({ id: client.id, name: client.name, platform: undefined, client, state });
  }
  if (account !== null) {
    for (const host of known) {
      if (host.account !== account || addedHosts.has(host.id)) {
        continue;
      }
      if (rows.some((row) => sameName(row.name, host.name))) {
        continue;
      }
      rows.push({
        id: host.id, name: host.name, platform: host.platform, client: undefined,
        state: { kind: 'added', hostId: host.id },
      });
    }
  }
  return rows
    .map((row, index) => ({ row, index }))
    .sort((a, b) => {
      const diff = rankOf(a.row.state) - rankOf(b.row.state);
      return diff !== 0 ? diff : a.index - b.index;
    })
    .map((entry) => entry.row);
}
