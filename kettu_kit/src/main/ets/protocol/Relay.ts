// Kettu relay wire protocol, host IDs, Ed25519 sign-in verification, and trusted-origin checks.

import {
  decodeBase32,
  decodeBase64Url,
  encodeBase32,
  encodeBase64Url,
  utf8Encode,
} from '../crypto/BaseEncoding';
import { currentCryptoPrimitives } from '../crypto/Primitives';
import type { HostRelay, OwnRelayEndpoint } from './ProtocolTypes';

export const RELAY_PROTOCOL = 1;
export const RELAY_URL = 'https://relay.kettu.sh';
export const RELAY_STAGGER_MS = 2000;
export const SIGN_IN_CONTEXT = 'kettu-relay/1';
export const MAX_RELAY_MESSAGE = 64 * 1024;
export const MAX_REGIONS = 8;
export const MAX_PROFILE_NAME = 64;
export const MAX_LISTED_HOSTS = 64;
export const HOSTS_FEATURE = 'hosts';
export const REGIONS_FEATURE = 'regions';
export const RELAY_TOKENS_FEATURE = 'relay-tokens';
export const DRAIN_FEATURE = 'drain';
export const REPORTS_FEATURE = 'reports';
export const ACCESS_KEY_FEATURE = 'access-key';

const RELAY_HOST_ID_RE = /^[a-z2-7]{26}$/;
const RELAY_TOKEN_RE = /^[A-Za-z0-9_-]{16,128}$/;
const REGION_ID_RE = /^[a-z0-9][a-z0-9-]{0,31}$/;
const PLATFORM_RE = /^[a-z0-9_-]{1,32}$/;
const CONTROL_CHAR_RE = /[\u0000-\u001f\u007f-\u009f]/;
const VERSION_RE = /^[0-9A-Za-z.+-]{1,32}$/;

const ED25519_KEY_BYTES = 32;
const ED25519_SIG_BYTES = 64;
const X25519_KEY_BYTES = 32;
const MAX_ACCESS_TOKEN = 4096;
const MAX_FEATURES = 8;
const MAX_FEATURE = 32;

export type RelayRefusal =
  | 'malformed'
  | 'unauthorized'
  | 'forbidden'
  | 'offline'
  | 'timeout'
  | 'replaced'
  | 'too_big'
  | 'too_many';

export interface RelayRegion {
  id: string;
  url: string;
  name?: string;
  pin?: string;
}

export interface RelayInfo {
  relay: 'kettu';
  protocol: number;
  regions: RelayRegion[];
  features: string[];
  version: string | null;
}

export interface RelayHostProfile {
  key: string;
  name: string;
  platform: string;
}

export interface RelayListedHost extends RelayHostProfile {
  id: string;
}

export type RelayToHost =
  | { type: 'challenge'; nonce: string }
  | { type: 'ready' }
  | { type: 'incoming'; token: string }
  | { type: 'replaced' }
  | { type: 'drain' };

export type HostToRelay =
  | { type: 'sign-in'; publicKey: string; signature: string; token: string }
  | { type: 'token'; token: string }
  | { type: 'profile'; profile: RelayHostProfile | null };

export interface DeviceToRelay {
  type: 'connect';
  token?: string;
  features?: string[];
}

export function isRelayRefusal(value: string): value is RelayRefusal {
  return (
    value === 'malformed' ||
    value === 'unauthorized' ||
    value === 'forbidden' ||
    value === 'offline' ||
    value === 'timeout' ||
    value === 'replaced' ||
    value === 'too_big' ||
    value === 'too_many'
  );
}

export function relayRefusal(code: number): RelayRefusal | null {
  switch (code) {
    case 4400:
      return 'malformed';
    case 4401:
      return 'unauthorized';
    case 4403:
      return 'forbidden';
    case 4404:
      return 'offline';
    case 4408:
      return 'timeout';
    case 4409:
      return 'replaced';
    case 1009:
      return 'too_big';
    case 4429:
      return 'too_many';
    default:
      return null;
  }
}

export function isRelayHostId(value: string): boolean {
  return RELAY_HOST_ID_RE.test(value);
}

export async function relayHostId(ed25519PublicKey: Uint8Array): Promise<string> {
  if (ed25519PublicKey.length !== ED25519_KEY_BYTES) {
    throw new RangeError('An Ed25519 public key must be 32 bytes');
  }
  const digest = await currentCryptoPrimitives().sha256(ed25519PublicKey);
  return encodeBase32(digest.subarray(0, 16));
}

export function relayIdBytes(id: string): Uint8Array | null {
  if (!RELAY_HOST_ID_RE.test(id)) {
    return null;
  }
  const decoded = decodeBase32(id);
  if (decoded === null || decoded.length !== 16) {
    return null;
  }
  return decoded;
}

export function signInText(origin: string, id: string, nonce: string): Uint8Array {
  return utf8Encode(`${SIGN_IN_CONTEXT}\n${origin}\n${id}\n${nonce}`);
}

export interface ParsedOrigin {
  protocol: string;
  hostname: string;
  port: string;
  host: string;
  origin: string;
}

/** Pure ArkTS HTTP(S) origin parser without relying on DOM URL.parse(). */
export function parseHttpOrigin(rawUrl: string): ParsedOrigin | null {
  const match = /^(https?):\/\/([^/?#]+)(?:[/?#].*)?$/i.exec(rawUrl);
  if (!match) {
    return null;
  }
  const protocol = match[1].toLowerCase() + ':';
  const authority = match[2];
  if (authority.includes('@') || authority.length === 0) {
    return null;
  }
  let hostname = '';
  let port = '';
  if (authority.startsWith('[')) {
    const closeBracket = authority.indexOf(']');
    if (closeBracket < 0) {
      return null;
    }
    hostname = authority.slice(0, closeBracket + 1).toLowerCase();
    const rest = authority.slice(closeBracket + 1);
    if (rest.length > 0) {
      if (!rest.startsWith(':')) {
        return null;
      }
      port = rest.slice(1);
    }
  } else {
    const colon = authority.lastIndexOf(':');
    if (colon >= 0) {
      hostname = authority.slice(0, colon).toLowerCase();
      port = authority.slice(colon + 1);
    } else {
      hostname = authority.toLowerCase();
    }
  }
  if (!(hostname.startsWith('[') ? /^\[[a-f0-9:.]+\]$/.test(hostname) : /^[a-z0-9._-]+$/.test(hostname))) {
    return null;
  }
  if (port.length > 0) {
    if (!/^\d+$/.test(port)) {
      return null;
    }
    const portNum = Number(port);
    if (portNum < 1 || portNum > 65535) {
      return null;
    }
    if ((protocol === 'https:' && portNum === 443) || (protocol === 'http:' && portNum === 80)) {
      port = '';
    }
  }
  const host = port.length > 0 ? `${hostname}:${port}` : hostname;
  return {
    protocol,
    hostname,
    port,
    host,
    origin: `${protocol}//${host}`,
  };
}

export function relayOrigin(url: string): string | null {
  const parsed = parseHttpOrigin(url);
  return parsed !== null ? parsed.origin : null;
}

export function relaySocketUrl(origin: string, path: string): string {
  const wsOrigin = origin.startsWith('https://')
    ? 'wss://' + origin.slice(8)
    : origin.startsWith('http://')
      ? 'ws://' + origin.slice(7)
      : origin;
  return `${wsOrigin}${path}`;
}

export function relayInfoPath(): string {
  return '/v1';
}

export function hostSocketPath(id: string): string {
  return `/v1/hosts/${id}`;
}

export function connectSocketPath(id: string): string {
  return `/v1/hosts/${id}/connect`;
}

export function acceptSocketPath(id: string, token: string): string {
  return `/v1/hosts/${id}/accept/${token}`;
}

export function trustedRelay(origin: string, main: string): boolean {
  const relay = parseHttpOrigin(origin);
  const ours = parseHttpOrigin(main);
  if (relay === null || ours === null || relay.protocol !== ours.protocol) {
    return false;
  }
  if (relay.host === ours.host) {
    return true;
  }
  const labels = ours.hostname.split('.');
  if (labels.length < 3 || /^[0-9.]+$/.test(ours.hostname)) {
    return false;
  }
  const parent = labels.slice(1).join('.');
  return relay.hostname.endsWith(`.${parent}`);
}

/** Whether a relay is solely owner-hosted (no trusted Kettu relay URL under `main`). */
export function isOwnRelay(relay: HostRelay, main: string): boolean {
  if (relay.urls.length === 0) {
    return relay.own !== undefined;
  }
  return !relay.urls.some((origin: string): boolean => trustedRelay(origin, main));
}

/** Whether a relay origin is owner-hosted rather than a trusted Kettu domain under `main`. */
export function isOwnRelayOrigin(origin: string, main: string): boolean {
  return !trustedRelay(origin, main);
}

/** The region label of a domain relay other than the main one (e.g. `hk` for `hk.relay.kettu.sh`). */
export function relayRegionLabel(origin: string, main: string): string | null {
  const relay = parseHttpOrigin(origin);
  const ours = parseHttpOrigin(main);
  if (relay === null || ours === null || relay.hostname === ours.hostname) {
    return null;
  }
  const first = relay.hostname.split('.')[0];
  return first !== undefined && first.length > 0 ? first : null;
}

/** Trusted Kettu relays to ask for a host: last joined first, then host URLs, then main. */
export function relayOriginsForHost(relay: HostRelay, main: string, lastRelay?: string): string[] {
  const list: string[] = [];
  const all = relay.urls.concat([main]);
  for (let i = 0; i < all.length; i++) {
    const url = all[i];
    if (!list.includes(url) && trustedRelay(url, main)) {
      list.push(url);
    }
  }
  if (lastRelay !== undefined) {
    const index = list.indexOf(lastRelay);
    if (index > 0) {
      list.splice(index, 1);
      list.unshift(lastRelay);
    }
  }
  return list;
}

export function relayList(main: string, regions: ReadonlyArray<RelayRegion>): RelayRegion[] {
  const origin = relayOrigin(main);
  if (origin === null) {
    return [];
  }
  let mainId = 'main';
  for (let i = 0; i < regions.length; i++) {
    if (relayOrigin(regions[i].url) === origin) {
      mainId = regions[i].id;
      break;
    }
  }
  const list: RelayRegion[] = [{ id: mainId, url: origin }];
  for (let i = 0; i < regions.length; i++) {
    const region = regions[i];
    const url = relayOrigin(region.url);
    if (url === null || !trustedRelay(url, origin)) {
      continue;
    }
    let duplicate = false;
    for (let j = 0; j < list.length; j++) {
      if (list[j].url === url) {
        duplicate = true;
        break;
      }
    }
    if (duplicate) {
      continue;
    }
    list.push({ id: region.id, url });
    if (list.length === MAX_REGIONS) {
      break;
    }
  }
  return list;
}

function parseJsonObject(text: unknown): Record<string, unknown> | null {
  if (typeof text !== 'string' || text.length > MAX_RELAY_MESSAGE) {
    return null;
  }
  try {
    const value: unknown = JSON.parse(text);
    if (typeof value !== 'object' || value === null || Array.isArray(value)) {
      return null;
    }
    return value as Record<string, unknown>;
  } catch {
    return null;
  }
}

function isProfileName(value: unknown): value is string {
  return (
    typeof value === 'string' &&
    value.length > 0 &&
    value.length <= MAX_PROFILE_NAME &&
    value.trim() === value &&
    !CONTROL_CHAR_RE.test(value)
  );
}

function isProfileKey(value: unknown): value is string {
  if (typeof value !== 'string') {
    return false;
  }
  const decoded = decodeBase64Url(value);
  return decoded !== null && decoded.length === X25519_KEY_BYTES;
}

function parseProfile(value: unknown): RelayHostProfile | null {
  if (typeof value !== 'object' || value === null || Array.isArray(value)) {
    return null;
  }
  const rec = value as Record<string, unknown>;
  const key = rec['key'];
  const name = rec['name'];
  const platform = rec['platform'];
  if (!isProfileKey(key) || !isProfileName(name)) {
    return null;
  }
  if (typeof platform !== 'string' || !PLATFORM_RE.test(platform)) {
    return null;
  }
  return { key, name, platform };
}

function isAccessToken(value: unknown): value is string {
  return typeof value === 'string' && value.length > 0 && value.length <= MAX_ACCESS_TOKEN;
}

function isRelayToken(value: unknown): value is string {
  return typeof value === 'string' && RELAY_TOKEN_RE.test(value);
}

export function parseRelayInfo(value: unknown): RelayInfo | null {
  if (typeof value !== 'object' || value === null || Array.isArray(value)) {
    return null;
  }
  const rec = value as Record<string, unknown>;
  if (rec['relay'] !== 'kettu' || rec['protocol'] !== RELAY_PROTOCOL) {
    return null;
  }
  const rawRegions = rec['regions'];
  if (rawRegions !== undefined && !Array.isArray(rawRegions)) {
    return null;
  }
  const kept: RelayRegion[] = [];
  if (Array.isArray(rawRegions)) {
    const limit = Math.min(rawRegions.length, MAX_REGIONS);
    for (let i = 0; i < limit; i++) {
      const item = rawRegions[i];
      if (typeof item !== 'object' || item === null) {
        continue;
      }
      const r = item as Record<string, unknown>;
      const id = r['id'];
      const url = r['url'];
      if (typeof id !== 'string' || !REGION_ID_RE.test(id) || typeof url !== 'string') {
        continue;
      }
      const origin = relayOrigin(url);
      if (origin !== null) {
        kept.push({ id, url: origin });
      }
    }
  }
  const offered: string[] = [];
  const rawFeatures = rec['features'];
  if (Array.isArray(rawFeatures)) {
    const limit = Math.min(rawFeatures.length, MAX_FEATURES);
    for (let i = 0; i < limit; i++) {
      const feat = rawFeatures[i];
      if (typeof feat === 'string' && feat.length > 0 && feat.length <= MAX_FEATURE) {
        offered.push(feat);
      }
    }
  }
  const rawVersion = rec['version'];
  const version =
    typeof rawVersion === 'string' && VERSION_RE.test(rawVersion) ? rawVersion : null;
  return {
    relay: 'kettu',
    protocol: RELAY_PROTOCOL,
    regions: kept,
    features: offered,
    version,
  };
}

export function parseRelayHosts(value: unknown): RelayListedHost[] | null {
  if (typeof value !== 'object' || value === null || Array.isArray(value)) {
    return null;
  }
  const rec = value as Record<string, unknown>;
  const rawHosts = rec['hosts'];
  if (!Array.isArray(rawHosts) || rawHosts.length > MAX_LISTED_HOSTS) {
    return null;
  }
  const listed: RelayListedHost[] = [];
  for (let i = 0; i < rawHosts.length; i++) {
    const entry = rawHosts[i];
    const profile = parseProfile(entry);
    if (profile === null) {
      return null;
    }
    const id = (entry as Record<string, unknown>)['id'];
    if (typeof id !== 'string' || !RELAY_HOST_ID_RE.test(id)) {
      return null;
    }
    listed.push({
      id,
      key: profile.key,
      name: profile.name,
      platform: profile.platform,
    });
  }
  return listed;
}

export function parseRelayToHost(text: unknown): RelayToHost | null {
  const message = parseJsonObject(text);
  if (message === null) {
    return null;
  }
  const msgType = message['type'];
  if (msgType === 'challenge') {
    const nonce = message['nonce'];
    return isRelayToken(nonce) ? { type: 'challenge', nonce } : null;
  }
  if (msgType === 'incoming') {
    const token = message['token'];
    return isRelayToken(token) ? { type: 'incoming', token } : null;
  }
  if (msgType === 'ready' || msgType === 'replaced' || msgType === 'drain') {
    return { type: msgType };
  }
  return null;
}

export function parseHostToRelay(text: unknown): HostToRelay | null {
  const message = parseJsonObject(text);
  if (message === null) {
    return null;
  }
  const msgType = message['type'];
  if (msgType === 'token') {
    const token = message['token'];
    return isAccessToken(token) ? { type: 'token', token } : null;
  }
  if (msgType === 'profile') {
    if (!('profile' in message)) {
      return null;
    }
    if (message['profile'] === null) {
      return { type: 'profile', profile: null };
    }
    const profile = parseProfile(message['profile']);
    return profile !== null ? { type: 'profile', profile } : null;
  }
  if (msgType !== 'sign-in') {
    return null;
  }
  const publicKey = message['publicKey'];
  const signature = message['signature'];
  const token = message['token'];
  if (typeof publicKey !== 'string' || typeof signature !== 'string') {
    return null;
  }
  const decodedKey = decodeBase64Url(publicKey);
  const decodedSig = decodeBase64Url(signature);
  if (decodedKey === null || decodedKey.length !== ED25519_KEY_BYTES) {
    return null;
  }
  if (decodedSig === null || decodedSig.length !== ED25519_SIG_BYTES) {
    return null;
  }
  if (!isAccessToken(token)) {
    return null;
  }
  return { type: 'sign-in', publicKey, signature, token };
}

export function parseDeviceToRelay(text: unknown): DeviceToRelay | null {
  const message = parseJsonObject(text);
  if (message === null || message['type'] !== 'connect') {
    return null;
  }
  const token = message['token'];
  const features = message['features'];
  const out: DeviceToRelay = { type: 'connect' };
  if (token !== undefined) {
    if (!isAccessToken(token)) {
      return null;
    }
    out.token = token;
  }
  if (features !== undefined && !Array.isArray(features)) {
    return null;
  }
  const kept: string[] = [];
  if (Array.isArray(features)) {
    const limit = Math.min(features.length, MAX_FEATURES);
    for (let i = 0; i < limit; i++) {
      const f = features[i];
      if (typeof f === 'string' && f.length > 0 && f.length <= MAX_FEATURE) {
        kept.push(f);
      }
    }
  }
  if (kept.length > 0) {
    out.features = kept;
  }
  return out;
}

/** Whether a text message from the relay on a joined device's socket is `drain`. */
export function isRelayDrainMessage(text: string): boolean {
  const message = parseJsonObject(text);
  return message !== null && message['type'] === 'drain';
}

export function connectMessage(token: string | null): DeviceToRelay {
  const out: DeviceToRelay = {
    type: 'connect',
    features: [DRAIN_FEATURE],
  };
  if (token !== null) {
    out.token = token;
  }
  return out;
}

export function parseHostRelay(value: unknown): HostRelay | null {
  if (typeof value !== 'object' || value === null || Array.isArray(value)) {
    return null;
  }
  const rec = value as Record<string, unknown>;
  const id = rec['id'];
  const rawUrls = rec['urls'];
  if (typeof id !== 'string' || !RELAY_HOST_ID_RE.test(id) || !Array.isArray(rawUrls)) {
    return null;
  }
  const urls: string[] = [];
  const limit = Math.min(rawUrls.length, MAX_REGIONS);
  for (let i = 0; i < limit; i++) {
    const u = rawUrls[i];
    if (typeof u === 'string' && relayOrigin(u) === u) {
      urls.push(u);
    }
  }
  const out: HostRelay = { id, urls };
  const pin = rec['pin'];
  if (
    typeof pin === 'string' &&
    decodeBase64Url(pin)?.length === 32 &&
    urls.length > 0 &&
    urls[0].startsWith('https:')
  ) {
    out.pin = pin;
  }
  const rawOwn = rec['own'];
  if (typeof rawOwn === 'object' && rawOwn !== null && !Array.isArray(rawOwn)) {
    const ownRec = rawOwn as Record<string, unknown>;
    const ownUrl = ownRec['url'];
    if (typeof ownUrl === 'string' && relayOrigin(ownUrl) === ownUrl) {
      const ownEndpoint: OwnRelayEndpoint = { url: ownUrl };
      const ownPin = ownRec['pin'];
      if (
        typeof ownPin === 'string' &&
        decodeBase64Url(ownPin)?.length === 32 &&
        ownUrl.startsWith('https:')
      ) {
        ownEndpoint.pin = ownPin;
      }
      out.own = ownEndpoint;
    }
  }
  return out;
}

export async function signRelayChallenge(
  ed25519Seed: Uint8Array,
  origin: string,
  id: string,
  nonce: string
): Promise<string> {
  const sig = await currentCryptoPrimitives().ed25519Sign(ed25519Seed, signInText(origin, id, nonce));
  return encodeBase64Url(sig);
}

export async function verifyRelaySignature(
  publicKey: Uint8Array,
  signature: Uint8Array,
  data: Uint8Array
): Promise<boolean> {
  return currentCryptoPrimitives().ed25519Verify(publicKey, signature, data);
}
