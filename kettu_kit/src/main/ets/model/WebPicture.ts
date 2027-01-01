// The pictures on the web that a reply shows. The computer gets one and keeps it with the session;
// this device asks the computer, never the site, and by itself only for one whose address is no risk.

import { addressRisk } from './AddressRisk';

export interface WebPicture {
  /** As it goes to the computer. */
  address: string;
  /** What the reply calls it; empty when it does not say. */
  alt: string;
}

/** Why a picture did not come. */
export type RemoteImageFailure =
  /** The site answered with an error. */
  | 'status'
  | 'timeout'
  | 'too_large'
  /** What came is no picture Kettu shows. */
  | 'unsupported'
  | 'unreachable'
  /** The address, or one it leads to, is not on the public web. */
  | 'refused'
  /** It came, but could not be written to the computer's disk. */
  | 'storage';

/** What the computer says of a picture. */
export interface RemoteImageAnswer {
  /** `unloaded`: no kept copy and nothing more was asked for, or the user stopped it. */
  state: 'saved' | 'unloaded' | 'failed';
  /** Names the kept copy of a saved one. */
  hash?: string;
  mimeType?: string;
  /** In pixels; absent for a format whose header does not tell. */
  width?: number;
  height?: number;
  reason?: RemoteImageFailure;
  /** The error the site answered with. */
  status?: number;
}

/**
 * The most pictures of one reply that load by themselves. Many of them can spell a text with what is
 * asked for, one character each, which no single address shows.
 */
export const WEB_PICTURES_PER_REPLY = 20;

const LONGEST_ADDRESS = 2048;
/** A host with a user or an address in brackets does not match, as neither is ever shown. */
const ADDRESS_RE = /^(https?):\/\/([^/?#\\@:[\]]+)(?::(\d*))?([^?#]*)/i;
/** Names that never lead to the public web: those of a home or an office network, and those with a use of their own. */
const PRIVATE_SUFFIXES: Set<string> = new Set([
  'localhost', 'local', 'internal', 'localdomain', 'lan', 'home', 'corp', 'intranet', 'private',
  'localnet', 'test', 'arpa', 'onion', 'invalid', 'alt',
]);
const BADGE_HOSTS: Set<string> = new Set(['img.shields.io', 'badgen.net', 'flat.badgen.net', 'badge.fury.io']);
const BADGE_PATH_RE = /\/badges?(?:[/.]|$)/i;
/** Also the letters of other scripts, which the computer writes in their ASCII form. */
const LABEL_RE = /^[a-z0-9_\u00c0-\u1fff\u2c00-\u2dff\u3040-\ufdff-]+$/;
const FAILURES: Set<string> = new Set([
  'status', 'timeout', 'too_large', 'unsupported', 'unreachable', 'refused', 'storage',
]);

interface AddressOfPicture {
  scheme: string;
  host: string;
  port: string;
  path: string;
}

function partsOf(address: string): AddressOfPicture | null {
  const match = ADDRESS_RE.exec(address);
  if (match === null) return null;
  const path = match[4];
  // After a port comes the path, never more of the host.
  if (path.length > 0 && path[0] !== '/') return null;
  return { scheme: match[1].toLowerCase(), host: match[2].toLowerCase(), port: match[3] ?? '', path };
}

function isPublicName(host: string): boolean {
  const name = host.endsWith('.') ? host.slice(0, -1) : host;
  const labels = name.split('.');
  const last = labels[labels.length - 1];
  // An IPv4 address ends in a number, also written in hex, and an IPv6 one has colons.
  if (labels.length < 2 || name.length > 253 || PRIVATE_SUFFIXES.has(last)) return false;
  if (/^(?:\d*|0x.*)$/.test(last)) return false;
  return labels.every((label: string): boolean => label.length <= 63 && LABEL_RE.test(label));
}

/**
 * The picture at a destination as a reply writes it. Null for one to leave as a link: a badge, or one
 * the computer would refuse, which asks for http or https at its own port, by the name of a host on
 * the public web, without a user. SVG is left out by its name, since it is refused too.
 */
export function webPictureAt(destination: string, alt: string): WebPicture | null {
  const written = destination.trim().replace(/ /g, '%20');
  // eslint-disable-next-line no-control-regex
  if (written.length > LONGEST_ADDRESS || /[\u0000-\u001f\u007f]/.test(written)) return null;
  const parts = partsOf(written);
  if (parts === null) return null;
  if (parts.port.length > 0 && parts.port !== (parts.scheme === 'https' ? '443' : '80')) return null;
  // Wide forms of letters, digits and dots name the same host as the plain ones.
  const host = parts.host.normalize('NFKC').replace(/\u3002/g, '.').toLowerCase();
  if (!isPublicName(host) || /\.svgz?$/i.test(parts.path)) return null;
  if (BADGE_HOSTS.has(host) || host.startsWith('badges.') || BADGE_PATH_RE.test(parts.path)) return null;
  const from = parts.scheme.length + 3;
  return { address: written.slice(0, from) + host + written.slice(from + parts.host.length), alt };
}

/** The name of a picture's host. */
export function webPictureHost(picture: WebPicture): string {
  return partsOf(picture.address)?.host ?? '';
}

/** The file its address names, still escaped; empty when it names none. */
export function webPictureFile(picture: WebPicture): string {
  const path = partsOf(picture.address)?.path ?? '';
  return path.slice(path.lastIndexOf('/') + 1);
}

/**
 * The pictures of a reply that load by themselves as far as their number goes: the first many of
 * those whose address is no risk, each address once.
 */
export function firstWebPictures(addresses: string[]): Set<string> {
  const kept = new Set<string>();
  for (const address of addresses) {
    if (kept.size >= WEB_PICTURES_PER_REPLY) break;
    if (!kept.has(address) && addressRisk(address) === null) kept.add(address);
  }
  return kept;
}

/** Reads the computer's answer to `links.image`. */
export function parseRemoteImageAnswer(raw: unknown): RemoteImageAnswer {
  const answer = (raw ?? {}) as Record<string, unknown>;
  const size = (value: unknown): number | undefined =>
    typeof value === 'number' && value > 0 ? value : undefined;
  if (answer['state'] === 'saved' && typeof answer['hash'] === 'string' && typeof answer['mimeType'] === 'string') {
    return {
      state: 'saved',
      hash: answer['hash'],
      mimeType: answer['mimeType'],
      width: size(answer['width']),
      height: size(answer['height']),
    };
  }
  if (answer['state'] === 'failed') {
    const reason = typeof answer['reason'] === 'string' && FAILURES.has(answer['reason'])
      ? answer['reason'] as RemoteImageFailure : 'unreachable';
    return { state: 'failed', reason, status: size(answer['status']) };
  }
  return { state: 'unloaded' };
}
