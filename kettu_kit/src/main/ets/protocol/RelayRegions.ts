// The signed relay region list, region speed ranking and selection, and the channel
// messages `relay.regions` / `relay.prefer` / `relay.own`, as Kettu's hosts define them.

import { concatBytes, decodeBase64Url, utf8Decode, utf8Encode } from '../crypto/BaseEncoding';
import { effectiveRtt, failurePenalty } from './PathTimes';
import { verifyRelaySignature } from './Relay';
import { parseHttpOrigin, trustedRelay } from './Relay';
import type { HostRelay, HostRelayRoutePreference, OwnRelayEndpoint } from './ProtocolTypes';

export const REGIONS_PATH = '/v1/regions';
export const PING_PATH = '/v1/ping';
/** The channel feature of hosts that send `relay.regions` and devices that read it. */
export const RELAY_REGIONS_FEATURE = 'relay-regions';
export const REGIONS_CONTEXT = 'kettu-regions/1\n';
export const MAX_LISTED_REGIONS = 16;
/** A device tells its host this many of its fastest regions. */
export const PREFERRED_REGIONS = 2;
/** Fastest active official regions raced on cold start or QR/link pairing. */
export const COLD_START_REGIONS = 3;
export const MEASURE_CONCURRENCY = 4;

/** The keys a list may be signed with, the current and the next: raw Ed25519, base64url. */
export const REGION_SIGNING_KEYS: Record<string, string> = {
  'r1': 'KzQciiotgrhYBuE9ORd809wCrytrmi_fp-zqZkpjS90',
  'r2': 'IhKnOcq-e_NDb-mUBQywPg89-eHA5YXBAjwo4M06kIA',
};

/** Service timing, in milliseconds, as the region service keeps it. */
export const REGION_TIMING = {
  /** How often the list and what the main relay offers are read again. */
  check: 10 * 60 * 1000,
  /** How soon after the last read a failed region may have the list read again. */
  retryGap: 30 * 1000,
  /** How long after the last time a region is timed again. */
  measureEvery: 4 * 60 * 60 * 1000,
  /** How soon a failed measurement is tried again. */
  retryMeasure: 5 * 60 * 1000,
  /** How long a region that said it drains is tried last. */
  drained: 2 * 60 * 1000,
  /** A ping answers within this or fails. */
  pingTimeout: 5 * 1000,
};

const MAX_REGION_RTT = 60000;
const MAX_PAYLOAD_CHARS = 16 * 1024;
const MAX_REGION_NAME = 64;
const MAX_LOCALIZED_NAMES = 16;

const KEY_ID_RE = /^[a-z0-9][a-z0-9-]{0,15}$/;
const REGION_ID_RE = /^[a-z0-9][a-z0-9-]{0,31}$/;
const LOCALE_KEY_RE = /^[a-z]{2,3}(?:-[A-Za-z0-9]{2,8}){0,2}$/;
const BASE64URL_RE = /^[A-Za-z0-9_-]+$/;
const CONTROL_CHAR_RE = /[\u0000-\u001f\u007f-\u009f]/;
const COUNTRY_RE = /^[A-Z]{2}$/;
const IPV4_RE = /^(25[0-5]|2[0-4]\d|1?\d?\d)(\.(25[0-5]|2[0-4]\d|1?\d?\d)){3}$/;

/** The list as the main relay answers it and the channel carries it. */
export interface SignedRegionList {
  /** The id of the key that signed it. */
  key: string;
  /** The list itself: base64url of its UTF-8 JSON. */
  payload: string;
  /** Ed25519 over REGIONS_CONTEXT followed by `payload` as sent, base64url. */
  signature: string;
}

export interface ListedRegion {
  id: string;
  name: string;
  /** Localized display names by BCP 47 language tag, as the list gives them. */
  names: Record<string, string>;
  /** The region's normalized origin. */
  origin: string;
  /** The base64url SHA-256 of its certificate SPKI, for a region at an IP address. */
  pin: string | null;
  state: 'active' | 'probe';
  /** Server-reported load penalty in milliseconds (0..60_000, default 0 when omitted). */
  penaltyMs: number;
}

/** A list that verified. */
export interface RegionList {
  /** Only grows across every place's list. */
  serial: number;
  regions: ListedRegion[];
}

export function regionListRegionById(list: RegionList, id: string): ListedRegion | null {
  for (let i = 0; i < list.regions.length; i++) {
    if (list.regions[i].id === id) {
      return list.regions[i];
    }
  }
  return null;
}

export function regionListRegionByOrigin(list: RegionList, origin: string): ListedRegion | null {
  for (let i = 0; i < list.regions.length; i++) {
    if (list.regions[i].origin === origin) {
      return list.regions[i];
    }
  }
  return null;
}

function objectOf(value: unknown): Record<string, unknown> | null {
  return typeof value === 'object' && value !== null && !Array.isArray(value)
    ? value as Record<string, unknown> : null;
}

function isValidName(text: string): boolean {
  if (text.length < 1 || text.length > MAX_REGION_NAME || CONTROL_CHAR_RE.test(text)) {
    return false;
  }
  return true;
}

function isPin(text: string): boolean {
  const decoded = decodeBase64Url(text);
  return decoded !== null && decoded.length === 32;
}

/** The list's three fields, or null when it is not one; nothing is verified yet. */
export function parseSignedRegionList(value: unknown): SignedRegionList | null {
  const rec = objectOf(value);
  if (rec === null) {
    return null;
  }
  const key = rec['key'];
  const payload = rec['payload'];
  const signature = rec['signature'];
  if (typeof key !== 'string' || !KEY_ID_RE.test(key) ||
    typeof payload !== 'string' || payload.length > MAX_PAYLOAD_CHARS || !BASE64URL_RE.test(payload) ||
    typeof signature !== 'string' || !BASE64URL_RE.test(signature)) {
    return null;
  }
  return { key, payload, signature };
}

/** The list a signed answer holds, when its key is one of `keys` and its signature verifies.
 * The serial is the caller's to compare; nothing here is trusted before verification. */
export async function verifySignedRegionList(
  signed: SignedRegionList,
  main: string,
  keys: Record<string, string> = REGION_SIGNING_KEYS
): Promise<RegionList | null> {
  const keyText = keys[signed.key];
  if (keyText === undefined) {
    return null;
  }
  const publicKey = decodeBase64Url(keyText);
  const signature = decodeBase64Url(signed.signature);
  const payload = decodeBase64Url(signed.payload);
  if (publicKey === null || publicKey.length !== 32 || signature === null || payload === null) {
    return null;
  }
  const data = concatBytes([utf8Encode(REGIONS_CONTEXT), utf8Encode(signed.payload)]);
  if (!await verifyRelaySignature(publicKey, signature, data)) {
    return null;
  }
  let parsed: unknown;
  try {
    parsed = JSON.parse(utf8Decode(payload));
  } catch {
    return null;
  }
  return parseRegionListPayload(parsed, main);
}

/** The list a verified payload holds, or null when it is not one; bad regions are dropped. */
export function parseRegionListPayload(value: unknown, main: string): RegionList | null {
  const rec = objectOf(value);
  if (rec === null || rec['v'] !== 1) {
    return null;
  }
  const serial = rec['serial'];
  const issuedAt = rec['issuedAt'];
  if (typeof serial !== 'number' || !Number.isSafeInteger(serial) || serial < 0 ||
    typeof issuedAt !== 'number' || !Number.isSafeInteger(issuedAt) || issuedAt < 0) {
    return null;
  }
  const entries = rec['regions'];
  if (!Array.isArray(entries)) {
    return null;
  }
  const kept: ListedRegion[] = [];
  const limit = Math.min(entries.length, MAX_LISTED_REGIONS);
  for (let i = 0; i < limit; i++) {
    const region = parseListedRegion(entries[i], main);
    if (region === null) {
      continue;
    }
    let duplicate = false;
    for (let j = 0; j < kept.length; j++) {
      if (kept[j].id === region.id || kept[j].origin === region.origin) {
        duplicate = true;
        break;
      }
    }
    if (!duplicate) {
      kept.push(region);
    }
  }
  return { serial, regions: kept };
}

function parseListedRegion(value: unknown, main: string): ListedRegion | null {
  const rec = objectOf(value);
  if (rec === null) {
    return null;
  }
  const id = rec['id'];
  const name = rec['name'];
  const state = rec['state'];
  const url = rec['url'];
  if (typeof id !== 'string' || !REGION_ID_RE.test(id) ||
    typeof name !== 'string' || !isValidName(name) ||
    (state !== 'active' && state !== 'probe') ||
    typeof url !== 'string') {
    return null;
  }
  const names: Record<string, string> = {};
  if (rec['names'] !== undefined) {
    const rawNames = objectOf(rec['names']);
    if (rawNames === null || Object.keys(rawNames).length > MAX_LOCALIZED_NAMES) {
      return null;
    }
    for (const locale of Object.keys(rawNames)) {
      const label = rawNames[locale];
      if (!LOCALE_KEY_RE.test(locale) || typeof label !== 'string' || !isValidName(label)) {
        return null;
      }
      names[locale] = label;
    }
  }
  const country = rec['country'];
  if (country !== undefined && (typeof country !== 'string' || !COUNTRY_RE.test(country))) {
    return null;
  }
  let pin: string | null = null;
  if (rec['pin'] !== undefined) {
    const given = rec['pin'];
    if (typeof given !== 'string' || !isPin(given)) {
      return null;
    }
    pin = given;
  }
  let penaltyMs = 0;
  if (rec['penaltyMs'] !== undefined) {
    const rawPenalty = rec['penaltyMs'];
    if (typeof rawPenalty !== 'number' || !Number.isSafeInteger(rawPenalty) ||
      rawPenalty < 0 || rawPenalty > MAX_REGION_RTT) {
      return null;
    }
    penaltyMs = rawPenalty;
  }
  const origin = regionOrigin(url, pin, main);
  if (origin === null) {
    return null;
  }
  return { id, name, names, origin, pin, state, penaltyMs };
}

/** Whether a URL's host is an IPv4 or a bracketed IPv6 literal. */
export function isIpHost(hostname: string): boolean {
  return IPV4_RE.test(hostname) || (hostname.startsWith('[') && hostname.endsWith(']'));
}

/** A region's origin, or null when it may not be used: with a pin, an https URL at an IP
 * address with its port given; without one, a relay under the main relay's parent domain. */
export function regionOrigin(url: string, pin: string | null, main: string): string | null {
  const parsed = parseHttpOrigin(url);
  if (parsed === null || parsed.origin !== url) {
    return null;
  }
  if (pin === null) {
    return trustedRelay(parsed.origin, main) ? parsed.origin : null;
  }
  if (parsed.protocol !== 'https:' || parsed.port === '' || !isIpHost(parsed.hostname)) {
    return null;
  }
  return parsed.origin;
}

/** The most matching display name of a region for a language tag, else its plain name. */
export function localizedRegionName(
  fallback: string,
  names: Record<string, string>,
  language: string
): string {
  const keys = Object.keys(names);
  if (keys.length === 0) {
    return fallback;
  }
  const lookup: Record<string, string> = {};
  for (const locale of keys) {
    lookup[locale.toLowerCase()] = names[locale];
  }
  const normalized = language.trim().replace(/_/g, '-').toLowerCase();
  const candidates: string[] = [];
  if (normalized.length > 0) {
    candidates.push(normalized);
    if (normalized === 'zh-tw' || normalized === 'zh-hk' || normalized === 'zh-mo' ||
      normalized.startsWith('zh-hant')) {
      candidates.push('zh-tw', 'zh-hk', 'zh-hant', 'zh-cn', 'zh-hans', 'zh');
    } else if (normalized === 'zh' || normalized.startsWith('zh-')) {
      candidates.push('zh-cn', 'zh-hans', 'zh');
    } else {
      const base = normalized.split('-')[0];
      if (base !== normalized) {
        candidates.push(base);
      }
    }
  }
  for (const candidate of candidates) {
    const matched = lookup[candidate];
    if (matched !== undefined && matched.length > 0) {
      return matched;
    }
  }
  return fallback;
}

/** User-selected relay preference across official and owner-hosted relays. */
export type RelayPreference =
  | { kind: 'auto' }
  | { kind: 'official'; id: string }
  | { kind: 'own'; origin: string };

/** The preference a stored string holds: `auto`, `official:<id>` or a bare region id.
 * Owner-hosted relay preferences keep their normalized origin. */
export function parseRelayPreference(raw: string | null | undefined): RelayPreference {
  if (raw === null || raw === undefined) {
    return { kind: 'auto' };
  }
  const text = raw.trim();
  if (text.length === 0 || text === 'auto') {
    return { kind: 'auto' };
  }
  if (text.startsWith('official:')) {
    const id = text.slice('official:'.length);
    return id.length > 0 ? { kind: 'official', id } : { kind: 'auto' };
  }
  if (text.startsWith('own:')) {
    const parsed = parseHttpOrigin(text.slice('own:'.length));
    return parsed === null ? { kind: 'auto' } : { kind: 'own', origin: parsed.origin };
  }
  return { kind: 'official', id: text };
}

export function relayPreferenceRaw(preference: RelayPreference): string {
  if (preference.kind === 'own') {
    return `own:${preference.origin}`;
  }
  return preference.kind === 'auto' ? 'auto' : `official:${preference.id}`;
}

/** The explicitly declared own endpoint, or the legacy first non-official relay. */
export function ownRelayEndpoint(relay: HostRelay, main: string): OwnRelayEndpoint | null {
  if (relay.own !== undefined) {
    return relay.own;
  }
  const url = relay.urls[0];
  return url !== undefined && !relay.urls.some((origin) => trustedRelay(origin, main))
    ? { url, pin: relay.pin } : null;
}

/** A region a host is signed in to, with the host's leg in milliseconds, null before it timed one. */
export interface HostLegRegion {
  region: ListedRegion;
  hostRtt: number | null;
  /** Optional load penalty override in milliseconds; defaults to `region.penaltyMs`. */
  penaltyMs?: number;
}

interface RankedLegEntry {
  region: ListedRegion;
  fullScore: number | null;
  deviceScore: number | null;
  unknownPenalty: number;
  order: number;
}

interface MeasuredFastestEntry {
  id: string;
  score: number;
  coolingDown: boolean;
  order: number;
}

interface ScoredEndpointEntry {
  origin: string;
  tier: number;
  fullScore: number | null;
  deviceScore: number | null;
  unknownPenalty: number;
  order: number;
}

function safePenaltyMs(value: number | undefined): number {
  return value !== undefined && Number.isFinite(value) && value > 0 ? value : 0;
}

/**
 * The host's regions in the order to try them: by composite stability score (sweet-spot
 * compressed whole-path RTT + load penalty + failure penalty), falling back to device-leg
 * composite score when the host leg is unknown, then penalty, then the host's order.
 */
export function rankRegions(
  regions: HostLegRegion[],
  deviceRtt: (region: ListedRegion) => number | null,
  failures?: (region: ListedRegion) => number
): ListedRegion[] {
  const whole: RankedLegEntry[] = regions.map((leg: HostLegRegion, order: number): RankedLegEntry => {
    const device = deviceRtt(leg.region);
    const total = device !== null && leg.hostRtt !== null ? device + leg.hostRtt : null;
    const penalty = safePenaltyMs(leg.penaltyMs !== undefined ? leg.penaltyMs : leg.region.penaltyMs);
    const failPenalty = failures !== undefined ? failurePenalty(failures(leg.region)) : 0;
    const fullScore = total !== null ? effectiveRtt(total) + penalty + failPenalty : null;
    const deviceScore = device !== null ? effectiveRtt(device) + penalty + failPenalty : null;
    return { region: leg.region, fullScore, deviceScore, unknownPenalty: penalty + failPenalty, order };
  });
  whole.sort((a: RankedLegEntry, b: RankedLegEntry): number => {
    if (a.fullScore !== null && b.fullScore !== null && a.fullScore !== b.fullScore) {
      return a.fullScore - b.fullScore;
    }
    if (a.fullScore === null && b.fullScore !== null) {
      return 1;
    }
    if (a.fullScore !== null && b.fullScore === null) {
      return -1;
    }
    if (a.deviceScore !== null && b.deviceScore !== null && a.deviceScore !== b.deviceScore) {
      return a.deviceScore - b.deviceScore;
    }
    if (a.deviceScore === null && b.deviceScore !== null) {
      return 1;
    }
    if (a.deviceScore !== null && b.deviceScore === null) {
      return -1;
    }
    if (a.unknownPenalty !== b.unknownPenalty) {
      return a.unknownPenalty - b.unknownPenalty;
    }
    return a.order - b.order;
  });
  return whole.map((entry: RankedLegEntry): ListedRegion => entry.region);
}

/**
 * This device's best active regions by `effectiveRtt(deviceRtt) + penaltyMs`, excluding regions
 * currently in repeated-failure cooldown unless all measured active regions are cooling down.
 */
export function fastestRegions(
  list: RegionList,
  deviceRtt: (region: ListedRegion) => number | null,
  limit: number = PREFERRED_REGIONS,
  isCoolingDown?: (region: ListedRegion) => boolean
): string[] {
  const measured: MeasuredFastestEntry[] = [];
  for (let i = 0; i < list.regions.length; i++) {
    const region = list.regions[i];
    if (region.state !== 'active') {
      continue;
    }
    const rtt = deviceRtt(region);
    if (rtt !== null) {
      const score = effectiveRtt(rtt) + safePenaltyMs(region.penaltyMs);
      const coolingDown = isCoolingDown !== undefined ? isCoolingDown(region) : false;
      measured.push({ id: region.id, score, coolingDown, order: measured.length });
    }
  }
  const healthy = measured.filter((entry: MeasuredFastestEntry): boolean => !entry.coolingDown);
  const pool = healthy.length > 0 ? healthy : measured;
  pool.sort((a: MeasuredFastestEntry, b: MeasuredFastestEntry): number =>
    a.score !== b.score ? a.score - b.score : a.order - b.order);
  return pool.slice(0, limit).map((entry: MeasuredFastestEntry): string => entry.id);
}

/** A `relay.regions` message of a host: its signed list and its legs to its regions, at most 8. */
export interface RelayRegionsMessage {
  list: SignedRegionList;
  regions: ({ id: string; rtt: number | null })[];
}

/** The `relay.regions` a channel message holds, or null when it is not one. Nothing is
 * verified here: the caller verifies the list before adopting it. */
export function parseRelayRegionsMessage(value: unknown): RelayRegionsMessage | null {
  const rec = objectOf(value);
  if (rec === null || rec['type'] !== 'relay.regions' || !Array.isArray(rec['regions'])) {
    return null;
  }
  const entries = rec['regions'] as unknown[];
  if (entries.length > 8) {
    return null;
  }
  const list = parseSignedRegionList(rec['list']);
  if (list === null) {
    return null;
  }
  const regions: ({ id: string; rtt: number | null })[] = [];
  for (let i = 0; i < entries.length; i++) {
    const entry = objectOf(entries[i]);
    if (entry === null) {
      return null;
    }
    const id = entry['id'];
    if (typeof id !== 'string' || !REGION_ID_RE.test(id)) {
      return null;
    }
    const rawRtt = entry['rtt'];
    let rtt: number | null;
    if (rawRtt === null || rawRtt === undefined) {
      rtt = null;
    } else if (typeof rawRtt === 'number' && Number.isSafeInteger(rawRtt) && rawRtt >= 0 && rawRtt <= MAX_REGION_RTT) {
      rtt = rawRtt;
    } else {
      return null;
    }
    if (!regions.some((region) => region.id === id)) {
      regions.push({ id, rtt });
    }
  }
  return { list, regions };
}

/** A `relay.prefer`: this device's fastest regions and the signed list they are from. */
export function buildPreferMessage(regions: string[], list: SignedRegionList): Record<string, unknown> {
  return {
    type: 'relay.prefer',
    regions: regions.slice(0, PREFERRED_REGIONS).filter((id) => REGION_ID_RE.test(id)),
    list: { key: list.key, payload: list.payload, signature: list.signature },
  };
}

export interface RelayOwnEndpoint {
  url: string;
  pin: string | null;
  rtt: number | null;
}

/** The `relay.own` a channel message holds, including its optional host leg. */
export function parseRelayOwnMessage(value: unknown): ({ own: RelayOwnEndpoint | null }) | null {
  const rec = objectOf(value);
  if (rec === null || rec['type'] !== 'relay.own' || !('own' in rec)) {
    return null;
  }
  const entry = rec['own'];
  if (entry === null) {
    return { own: null };
  }
  const own = objectOf(entry);
  if (own === null || typeof own['url'] !== 'string') {
    return null;
  }
  const parsed = parseHttpOrigin(own['url'] as string);
  if (parsed === null || parsed.origin !== own['url']) {
    return null;
  }
  let pin: string | null = null;
  if (own['pin'] !== undefined && own['pin'] !== null) {
    if (typeof own['pin'] !== 'string' || parsed.protocol !== 'https:' || !isPin(own['pin'] as string)) {
      return null;
    }
    pin = own['pin'] as string;
  }
  let rtt: number | null = null;
  const rawRtt = own['rtt'];
  if (rawRtt !== undefined && rawRtt !== null) {
    if (typeof rawRtt !== 'number' || !Number.isSafeInteger(rawRtt) || rawRtt < 0 || rawRtt > MAX_REGION_RTT) {
      return null;
    }
    rtt = rawRtt;
  }
  return { own: { url: parsed.origin, pin, rtt } };
}

/** Everything `rankedEndpoints` combines for one host. */
export interface RankedEndpointsInput {
  /** The host's regions with the host's leg, in the host's order; null before the host said. */
  hostRegions: HostLegRegion[] | null;
  /** This device's round trip to a region by its origin, in milliseconds. */
  deviceRtt: (origin: string) => number | null;
  /** The relay origins of the host's welcome, ordered as it gave them. */
  hostUrls: string[];
  /** The official main relay origin. */
  main: string;
  /** Whether the device holds a relay token: without one, only the main relay takes a token. */
  hasRelayToken: boolean;
  /** Whether the main relay takes relay tokens at all; null before it was read (taken as yes). */
  relayTokensFeature: boolean | null;
  /** Origins currently draining: tried last. */
  isDrained: (origin: string) => boolean;
  /** Origins currently in 90s drop cooldown or 15m repeated-failure cooldown: tried after healthy. */
  isCoolingDown?: (origin: string) => boolean;
  /** Recent failure count within FAILURE_WINDOW_MS for an origin, used in composite scoring. */
  recentFailures?: (origin: string) => number;
  /** Server-reported load penalty in ms for an official origin (0 for own/unknown). */
  regionPenalty?: (origin: string) => number;
  /** Whether official relays may be dialed at all. */
  includeOfficial: boolean;
  preference: RelayPreference;
  /** Resolves a region id (`main` included) to its official origin, when the device knows it. */
  officialOrigin: (id: string) => string | null;
  /** The paired host's own endpoint and this device's timing, independent of official relay use. */
  own?: OwnRelayEndpoint | null;
  ownDeviceRtt?: number | null;
  ownHostRtt?: number | null;
  /** The relay origin the host last connected through; prioritized when RTTs are unknown. */
  lastRelay?: string;
  /** Verified active region matching `lastRelay` from the current signed list, used on cold start
   * before `relay.regions` arrives so bare-IP pinned regions stripped from welcome URLs work too. */
  lastRelayRegion?: ListedRegion | null;
  /** Additional verified active regions from the current signed list (e.g. manual preference or
   * fastest measured regions) tried on cold start before `relay.regions` arrives. */
  coldStartRegions?: ListedRegion[];
  /** An origin to exclude from results (e.g. the relay currently connected during path comparison). */
  excluding?: string;
  /** Per-host route preference (`auto` | `own` | `official`), defaulting to `auto`. */
  routePreference?: HostRelayRoutePreference;
}

/**
 * The official relay endpoints to try for a host in priority order: the host's regions
 * ranked by the whole path, the host's own urls as fallbacks, draining regions last,
 * the user's selection first. Certificate-pinned regions are dialed with SPKI pinning.
 */
export function rankedEndpoints(input: RankedEndpointsInput): string[] {
  const allowed = (origins: string[]): string[] => {
    if (input.hasRelayToken) {
      return origins;
    }
    if (input.relayTokensFeature !== null && !input.relayTokensFeature) {
      return origins;
    }
    return origins.filter((origin) => origin === input.main);
  };
  const official: string[] = [];
  const unmeasuredColdStart: string[] = [];
  if (input.includeOfficial && input.hostRegions !== null && input.hasRelayToken) {
    const recentFailures = input.recentFailures;
    const ranked = rankRegions(
      input.hostRegions.filter((leg: HostLegRegion): boolean => leg.region.state === 'active'),
      (region: ListedRegion): number | null => input.deviceRtt(region.origin),
      recentFailures !== undefined
        ? (region: ListedRegion): number => recentFailures(region.origin)
        : undefined
    );
    for (const region of ranked) {
      if (region.origin !== input.excluding && !official.includes(region.origin)) {
        official.push(region.origin);
      }
    }
  } else if (input.includeOfficial && input.hostRegions === null && input.hasRelayToken) {
    if (
      input.lastRelayRegion !== undefined &&
      input.lastRelayRegion !== null &&
      input.lastRelayRegion.state === 'active' &&
      input.lastRelayRegion.origin !== input.excluding
    ) {
      official.push(input.lastRelayRegion.origin);
    }
    if (input.coldStartRegions !== undefined) {
      for (let i = 0; i < input.coldStartRegions.length; i++) {
        const region = input.coldStartRegions[i];
        if (region.state !== 'active' || region.origin === input.excluding) {
          continue;
        }
        if (input.deviceRtt(region.origin) !== null) {
          if (!official.includes(region.origin)) {
            official.push(region.origin);
          }
        } else if (!unmeasuredColdStart.includes(region.origin)) {
          unmeasuredColdStart.push(region.origin);
        }
      }
    }
  }
  const named: string[] = [];
  for (const url of input.hostUrls) {
    if (trustedRelay(url, input.main) && !named.includes(url)) {
      named.push(url);
    }
  }
  if (!named.includes(input.main) && trustedRelay(input.main, input.main)) {
    named.push(input.main);
  }
  if (input.lastRelay !== undefined) {
    const lastIndex = named.indexOf(input.lastRelay);
    if (lastIndex > 0) {
      named.splice(lastIndex, 1);
      named.unshift(input.lastRelay);
    }
  }
  for (const origin of input.includeOfficial ? allowed(named) : []) {
    if (origin !== input.excluding && !official.includes(origin)) {
      official.push(origin);
    }
  }
  for (let i = 0; i < unmeasuredColdStart.length; i++) {
    const origin = unmeasuredColdStart[i];
    if (!official.includes(origin)) {
      official.push(origin);
    }
  }
  if (input.own && input.own.url !== input.excluding && !official.includes(input.own.url)) {
    official.push(input.own.url);
  }
  if (official.length === 0) {
    return official;
  }
  const tierOf = (origin: string): number => {
    if (input.isDrained(origin)) {
      return 2;
    }
    if (input.isCoolingDown !== undefined && input.isCoolingDown(origin)) {
      return 1;
    }
    return 0;
  };
  const penaltyOf = (origin: string, isOwn: boolean): number => {
    if (isOwn) {
      return 0;
    }
    if (input.regionPenalty !== undefined) {
      return safePenaltyMs(input.regionPenalty(origin));
    }
    if (input.hostRegions !== null) {
      for (let i = 0; i < input.hostRegions.length; i++) {
        const leg = input.hostRegions[i];
        if (leg.region.origin === origin) {
          return safePenaltyMs(leg.penaltyMs !== undefined ? leg.penaltyMs : leg.region.penaltyMs);
        }
      }
    }
    if (input.lastRelayRegion !== undefined && input.lastRelayRegion !== null &&
      input.lastRelayRegion.origin === origin) {
      return safePenaltyMs(input.lastRelayRegion.penaltyMs);
    }
    if (input.coldStartRegions !== undefined) {
      for (let i = 0; i < input.coldStartRegions.length; i++) {
        if (input.coldStartRegions[i].origin === origin) {
          return safePenaltyMs(input.coldStartRegions[i].penaltyMs);
        }
      }
    }
    return 0;
  };
  const scored: ScoredEndpointEntry[] = official.map((origin: string, order: number): ScoredEndpointEntry => {
    const isOwn = input.own?.url === origin;
    const device = isOwn ? input.ownDeviceRtt ?? null : input.deviceRtt(origin);
    let hostLeg: number | null = isOwn ? input.ownHostRtt ?? null : null;
    if (!isOwn && input.hostRegions !== null) {
      for (const leg of input.hostRegions) {
        if (leg.region.origin === origin) {
          hostLeg = leg.hostRtt;
          break;
        }
      }
    }
    const full = device !== null && hostLeg !== null ? device + hostLeg : null;
    const penalty = penaltyOf(origin, isOwn);
    const failPenalty = input.recentFailures !== undefined ? failurePenalty(input.recentFailures(origin)) : 0;
    const fullScore = full !== null ? effectiveRtt(full) + penalty + failPenalty : null;
    const deviceScore = device !== null ? effectiveRtt(device) + penalty + failPenalty : null;
    return {
      origin,
      tier: tierOf(origin),
      fullScore,
      deviceScore,
      unknownPenalty: penalty + failPenalty,
      order,
    };
  });
  scored.sort((a: ScoredEndpointEntry, b: ScoredEndpointEntry): number => {
    if (a.tier !== b.tier) {
      return a.tier - b.tier;
    }
    if (a.fullScore !== null && b.fullScore !== null && a.fullScore !== b.fullScore) {
      return a.fullScore - b.fullScore;
    }
    if (a.fullScore === null && b.fullScore !== null) {
      return 1;
    }
    if (a.fullScore !== null && b.fullScore === null) {
      return -1;
    }
    if (a.deviceScore !== null && b.deviceScore !== null && a.deviceScore !== b.deviceScore) {
      return a.deviceScore - b.deviceScore;
    }
    if (a.deviceScore === null && b.deviceScore !== null) {
      return 1;
    }
    if (a.deviceScore !== null && b.deviceScore === null) {
      return -1;
    }
    if (a.unknownPenalty !== b.unknownPenalty) {
      return a.unknownPenalty - b.unknownPenalty;
    }
    return a.order - b.order;
  });
  const ordered = scored.map((entry: ScoredEndpointEntry): string => entry.origin);
  const routePref: HostRelayRoutePreference = input.routePreference ?? 'auto';
  if (routePref === 'own') {
    if (input.own !== undefined && input.own !== null) {
      const ownIndex = ordered.indexOf(input.own.url);
      if (ownIndex >= 0) {
        const ownTier = tierOf(input.own.url);
        if (ownTier === 0) {
          ordered.unshift(ordered.splice(ownIndex, 1)[0]);
          return ordered;
        }
        if (ownTier === 1) {
          const chosen = ordered.splice(ownIndex, 1)[0];
          const firstNonHealthy = ordered.findIndex((origin: string): boolean => tierOf(origin) > 0);
          if (firstNonHealthy < 0) {
            ordered.push(chosen);
          } else {
            ordered.splice(firstNonHealthy, 0, chosen);
          }
          return ordered;
        }
        return ordered;
      }
    }
  } else if (routePref === 'official') {
    if (input.own !== undefined && input.own !== null) {
      const ownIndex = ordered.indexOf(input.own.url);
      if (ownIndex >= 0 && ownIndex < ordered.length - 1) {
        ordered.push(ordered.splice(ownIndex, 1)[0]);
      }
    }
  }
  if (input.preference.kind === 'auto') {
    return ordered;
  }
  if (input.preference.kind === 'own') {
    if (routePref === 'official') {
      return ordered;
    }
    const index = ordered.indexOf(input.preference.origin);
    if (index >= 0 && input.own?.url === input.preference.origin && tierOf(input.preference.origin) === 0) {
      ordered.unshift(ordered.splice(index, 1)[0]);
    }
    return ordered;
  }
  const targetId = input.preference.id;
  const targetOrigin = input.officialOrigin(targetId);
  const index = ordered.findIndex((origin: string): boolean =>
    origin !== input.own?.url && targetOrigin !== null && origin === targetOrigin && tierOf(origin) === 0);
  if (index >= 0) {
    const chosen = ordered.splice(index, 1)[0];
    ordered.unshift(chosen);
    return ordered;
  }
  const mainHostname = parseHttpOrigin(input.main)?.hostname;
  const regionIndex = ordered.findIndex((origin: string): boolean => {
    if (origin === input.own?.url || tierOf(origin) !== 0) {
      return false;
    }
    if (targetId === 'main' && origin === input.main) {
      return true;
    }
    if (input.hostRegions !== null) {
      for (const leg of input.hostRegions) {
        if (leg.region.origin === origin && leg.region.id === targetId) {
          return true;
        }
      }
    }
    const parsed = parseHttpOrigin(origin);
    return parsed !== null && trustedRelay(origin, input.main) && !isIpHost(parsed.hostname) &&
      parsed.hostname !== mainHostname && parsed.hostname.split('.')[0] === targetId;
  });
  if (regionIndex >= 0) {
    const chosen = ordered.splice(regionIndex, 1)[0];
    ordered.unshift(chosen);
  }
  return ordered;
}

/** This device's round trip to one region in milliseconds, or null when it failed. */
export type RegionPing = (origin: string) => Promise<number | null>;

/** This device's round trips to the regions of a list, measured with bounded concurrency. */
export async function measureRoundTrips(
  origins: string[],
  ping: RegionPing,
  concurrency: number = MEASURE_CONCURRENCY
): Promise<Map<string, number | null>> {
  const times = new Map<string, number | null>();
  const queue = Array.from(new Set(origins));
  const worker = async (): Promise<void> => {
    while (queue.length > 0) {
      const origin = queue.shift();
      if (origin === undefined) {
        return;
      }
      let rtt: number | null = null;
      try {
        rtt = await ping(origin);
      } catch {
        rtt = null;
      }
      times.set(origin, rtt);
    }
  };
  const workers: Promise<void>[] = [];
  const count = Math.max(1, Math.min(concurrency, origins.length));
  for (let i = 0; i < count; i++) {
    workers.push(worker());
  }
  await Promise.all(workers);
  return times;
}

/** Maximum number of peer-forwarded signed region lists retained in cache. */
export const MAX_FORWARDED_SIGNED_LISTS = 8;

/** The persisted copy of the list, `relay-regions.json`, for a cold start. */
export interface RegionListCache {
  version: 1;
  signed: SignedRegionList | null;
  etag: string | null;
  serial: number;
  forwardedSigned?: SignedRegionList[];
}

/** The cache text a persisted list parses to, or null when it is not one. */
export function parseRegionCache(text: string): RegionListCache | null {
  let value: unknown;
  try {
    value = JSON.parse(text);
  } catch {
    return null;
  }
  const rec = objectOf(value);
  if (rec === null || rec['version'] !== 1) {
    return null;
  }
  const signed = rec['signed'] === null || rec['signed'] === undefined ? null : parseSignedRegionList(rec['signed']);
  const etag = rec['etag'];
  const serial = rec['serial'];
  if (typeof serial !== 'number' || !Number.isSafeInteger(serial) || serial < -1 ||
    (etag !== null && etag !== undefined && typeof etag !== 'string') ||
    (rec['signed'] !== null && rec['signed'] !== undefined && signed === null)) {
    return null;
  }
  const rawForwarded = rec['forwardedSigned'];
  let forwardedSigned: SignedRegionList[] | undefined = undefined;
  if (rawForwarded !== undefined && rawForwarded !== null) {
    if (!Array.isArray(rawForwarded)) {
      return null;
    }
    const kept: SignedRegionList[] = [];
    for (let i = 0; i < rawForwarded.length && kept.length < MAX_FORWARDED_SIGNED_LISTS; i++) {
      const parsedItem = parseSignedRegionList(rawForwarded[i]);
      if (parsedItem === null) {
        continue;
      }
      const duplicate = kept.some((existing: SignedRegionList): boolean =>
        existing.key === parsedItem.key &&
        existing.payload === parsedItem.payload &&
        existing.signature === parsedItem.signature
      );
      if (!duplicate) {
        kept.push(parsedItem);
      }
    }
    if (kept.length > 0) {
      forwardedSigned = kept;
    }
  }
  const out: RegionListCache = { version: 1, signed, etag: typeof etag === 'string' ? etag : null, serial };
  if (forwardedSigned !== undefined) {
    out.forwardedSigned = forwardedSigned;
  }
  return out;
}

export function serializeRegionCache(cache: RegionListCache): string {
  const payload: RegionListCache = {
    version: 1,
    signed: cache.signed === null ? null : {
      key: cache.signed.key, payload: cache.signed.payload, signature: cache.signed.signature,
    },
    etag: cache.etag,
    serial: cache.serial,
  };
  if (cache.forwardedSigned !== undefined && cache.forwardedSigned.length > 0) {
    const encoded: SignedRegionList[] = [];
    const start = Math.max(0, cache.forwardedSigned.length - MAX_FORWARDED_SIGNED_LISTS);
    for (let i = start; i < cache.forwardedSigned.length; i++) {
      const item = cache.forwardedSigned[i];
      encoded.push({ key: item.key, payload: item.payload, signature: item.signature });
    }
    payload.forwardedSigned = encoded;
  }
  return JSON.stringify(payload);
}
