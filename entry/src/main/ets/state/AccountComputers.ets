// The account's device list on the entry side: `GET /v1/hosts` across the main relay
// and active verified regional relays (including bare-IP SPKI-pinned nodes), merged with
// the account's clients and published as one snapshot.

import { http } from '@kit.NetworkKit';
import {
  AccountComputer, AccountHost, AccountHostRelay, collectAccountHosts, isValidPin, KnownHostRef,
  mergeAccountComputers, parseHttpOrigin, pinnedHttpGet, RELAY_URL, trustedRelay,
} from '@kettu/kit';
import { accountSession } from './AccountState';
import { relayRegions } from './RelayRegionStore';

export const ACCOUNT_COMPUTERS_KEY: string = 'kettu_account_computers';
let refreshGeneration: number = 0;
let publishedAccount: string | undefined;
let publishedSession: number | undefined;

export interface AccountComputersState {
  /** loading: never asked or asking now; ready: merged rows are current;
   * unavailable: the relay did not answer; signedOut: no valid sign-in. */
  status: 'loading' | 'ready' | 'unavailable' | 'signedOut';
  computers: AccountComputer[];
}

export function emptyAccountComputers(): AccountComputersState {
  return { status: 'loading', computers: [] };
}

interface HostsResponse {
  status: number;
  body: string;
}

/**
 * Fetches `GET /v1/hosts` from a verified relay origin. When `allowRegional` is false,
 * only the fixed main relay is permitted (so legacy account access credentials can never
 * leave `RELAY_URL`). When `allowRegional` is true (scoped relay token only), trusted
 * regional domains and SPKI-pinned bare-IP nodes from the verified region list are allowed.
 */
async function fetchHosts(
  origin: string,
  token: string,
  allowRegional: boolean = false,
  pin?: string
): Promise<HostsResponse | null> {
  if (!allowRegional) {
    if (origin !== RELAY_URL) {
      return null;
    }
  } else if (origin !== RELAY_URL) {
    if (pin !== undefined) {
      const verifiedPin = relayRegions.officialPinOf(origin);
      if (!isValidPin(pin) || verifiedPin !== pin) {
        return null;
      }
      const headers: Record<string, string> = {
        'Authorization': `Bearer ${token}`,
        'Accept': 'application/json',
      };
      const pinned = await pinnedHttpGet(origin, '/v1/hosts', pin, headers, 10000);
      if (pinned === null) {
        return null;
      }
      const result: HostsResponse = { status: pinned.status, body: pinned.body };
      return result;
    }
    const parsed = parseHttpOrigin(origin);
    if (parsed === null || parsed.origin !== origin || !trustedRelay(origin, RELAY_URL)) {
      return null;
    }
  }
  const request = http.createHttp();
  try {
    const response = await request.request(origin + '/v1/hosts', {
      method: http.RequestMethod.GET,
      header: { 'Authorization': `Bearer ${token}`, 'Accept': 'application/json' },
      expectDataType: http.HttpDataType.STRING,
      usingCache: false,
      maxRedirects: 0,
      maxLimit: 64 * 1024,
      connectTimeout: 10000,
      readTimeout: 10000,
    });
    const result: HostsResponse = { status: response.responseCode, body: response.result as string };
    return result;
  } catch {
    return null;
  } finally {
    request.destroy();
  }
}

/** Refreshes and publishes the account's computers, returning the discovered hosts for
 * offline relay auto-heal. `known` are this device's paired hosts for the merge; a refresh
 * without a token is unavailable rather than signed out when the account is still signed in. */
export async function refreshAccountComputers(known: KnownHostRef[]): Promise<AccountHost[] | null> {
  const generation = ++refreshGeneration;
  const session = accountSession.sessionGeneration;
  const account = accountSession.state.reading?.account.id;
  if (accountSession.state.status !== 'signedIn' || account === undefined) {
    publishedAccount = undefined;
    publishedSession = undefined;
    publish({ status: 'signedOut', computers: [] });
    return null;
  }
  const current = (): boolean => generation === refreshGeneration && session === accountSession.sessionGeneration &&
    accountSession.state.status === 'signedIn' && accountSession.state.reading?.account.id === account;
  const publishNow = publishedAccount === account && publishedSession === session
    ? AppStorage.get<AccountComputersState>(ACCOUNT_COMPUTERS_KEY) ?? emptyAccountComputers()
    : emptyAccountComputers();
  publishedAccount = account;
  publishedSession = session;
  if (publishNow.computers.length === 0) {
    publish({ status: 'loading', computers: [] });
  }
  const clientsReading = accountSession.clients();
  const mainNode: AccountHostRelay = { url: RELAY_URL };
  const discoveryNodes: AccountHostRelay[] = relayRegions.relayOn
    ? relayRegions.discoveryEndpoints()
    : [mainNode];
  const hasRegional = discoveryNodes.some((node: AccountHostRelay): boolean => node.url !== RELAY_URL);
  const canUseScoped = hasRegional && relayRegions.supportsRelayTokens !== false;
  let usedScoped = false;
  let credential: string | null = null;
  if (relayRegions.relayOn) {
    if (canUseScoped) {
      const scoped = await accountSession.relayToken();
      if (scoped !== null) {
        credential = scoped.token;
        usedScoped = true;
      }
    }
    if (credential === null && current() && relayRegions.relayOn) {
      credential = await relayRegions.mainCredential();
    }
  }
  const clients = await clientsReading;
  if (!current()) return null;
  let listed: AccountHost[] | null = null;
  if (credential !== null && relayRegions.relayOn) {
    const queryNodes: AccountHostRelay[] = usedScoped ? discoveryNodes : [mainNode];
    const pinByOrigin: Map<string, string> = new Map();
    for (let i = 0; i < queryNodes.length; i++) {
      const node = queryNodes[i];
      if (node.pin !== undefined) {
        pinByOrigin.set(node.url, node.pin);
      }
    }
    const fetchNode = (origin: string, tok: string): Promise<HostsResponse | null> =>
      fetchHosts(origin, tok, usedScoped, usedScoped ? pinByOrigin.get(origin) : undefined);
    // Query all verified account relays (including paired hosts for merge and auto-heal).
    let result = await collectAccountHosts(queryNodes, credential, [], fetchNode);
    if (result.kind === 'signedOut' && current() && relayRegions.relayOn) {
      const renewed: string | null = usedScoped
        ? ((await accountSession.relayToken(credential))?.token ?? null)
        : await relayRegions.mainCredential(credential);
      if (!current()) return null;
      if (renewed !== null && renewed !== credential && relayRegions.relayOn) {
        result = await collectAccountHosts(queryNodes, renewed, [], fetchNode);
      }
    }
    if (result.kind === 'listed') {
      listed = result.hosts;
    }
  }
  if (!current()) return null;
  if (!relayRegions.relayOn) listed = null;
  const rows = clients === null ? publishNow.computers : mergeAccountComputers(listed, clients, known, account);
  publish({
    status: listed === null || clients === null ? 'unavailable' : 'ready',
    computers: rows,
  });
  return listed;
}

function publish(state: AccountComputersState): void {
  AppStorage.setOrCreate<AccountComputersState>(ACCOUNT_COMPUTERS_KEY, state);
}
