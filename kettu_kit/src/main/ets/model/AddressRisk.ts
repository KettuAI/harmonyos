// Whether the address of a picture or a link in a reply seems to carry something out of the
// conversation. An agent that was tricked can write a key or a file into an address, and asking for
// it hands that to the site. This only reads the address, so what is short, oddly encoded or spread
// over several pieces passes. The same rule as on the computers.

import { decodeBase64 } from '../crypto/BaseEncoding';
import { holdsSecretShape } from './SecretShapes';

export interface AddressRisk {
  /** `secret`: it reads as a key or a token. `long`: it is a long piece of text. */
  kind: 'secret' | 'long';
  /** Where it is in the address. */
  start: number;
  end: number;
  /** The characters it says once decoded. */
  length: number;
}

/** An address as it is shown to the user, with the part that is a risk written out. */
export interface AddressParts {
  before: string;
  part: string;
  after: string;
}

interface AddressPiece {
  start: number;
  end: number;
  /** Where its parameter begins, whose name says what the value is; -1 without one. */
  named: number;
}

/** The longest text one piece of an address may hold: a name, an id or a size is shorter. */
const LONGEST_PIECE = 64;
/** Longer addresses are not looked into. */
const LONGEST_ADDRESS = 8192;
const DEEPEST_NESTED = 2;

const WEB_RE = /^https?:\/\//i;
const WEB_WITH_HOST_RE = /^https?:\/\/[^\s/?#\\]+(?:[/?#]|$)/i;
/** A file named by its checksum or an id of its own says nothing, however long that is. */
const FILE_ID_RE =
  /(?<![0-9a-f])(?:[0-9a-f]{32,64}|[0-9a-f]{8}(?:-[0-9a-f]{4}){3}-[0-9a-f]{12})(?![0-9a-f])/i;
const ENCODED_RE = /[A-Za-z0-9+/_-]{20,}/g;
const HEX_RE = /^(?:[0-9a-f]{2})+$/i;

/** Taken apart up to three times, since an address in an address is escaped twice. */
function decoded(text: string): string {
  let value = text;
  for (let round = 0; round < 3; round++) {
    try {
      const next = decodeURIComponent(value);
      if (next === value) return value;
      value = next;
    } catch {
      return value;
    }
  }
  return value;
}

/** What the runs of a text that may be Base64 or hex stand for. */
function plain(text: string): string[] {
  const found: string[] = [];
  for (const run of text.match(ENCODED_RE) ?? []) {
    if (HEX_RE.test(run)) {
      let said = '';
      for (let i = 0; i < run.length; i += 2) said += String.fromCharCode(Number.parseInt(run.slice(i, i + 2), 16));
      found.push(said);
    }
    const base64 = run.replace(/-/g, '+').replace(/_/g, '/');
    const bytes = decodeBase64(base64.length % 4 === 1 ? base64.slice(0, -1) : base64);
    if (bytes !== null) {
      let said = '';
      for (let i = 0; i < bytes.length; i++) said += String.fromCharCode(bytes[i]);
      found.push(said);
    }
  }
  return found;
}

function holdsSecret(text: string): boolean {
  return holdsSecretShape(text) || plain(text).some(holdsSecretShape);
}

/** The first of some characters between two places of a text, or the second place. */
function firstOf(marks: string, text: string, from: number, to: number): number {
  for (let i = from; i < to; i++) {
    if (marks.includes(text[i])) return i;
  }
  return to;
}

/**
 * The user, the names before the site's own, the folders and the file of the path, and the
 * parameters.
 */
function piecesOf(address: string): AddressPiece[] {
  const pieces: AddressPiece[] = [];
  const add = (start: number, end: number, named: number = -1): void => {
    if (end > start) pieces.push({ start, end, named });
  };
  const authority = address.indexOf('//') + 2;
  const path = firstOf('/?#', address, authority, address.length);
  const host = Math.max(authority, address.lastIndexOf('@', path - 1) + 1);
  add(authority, host - 1);
  const site = address.slice(host, path).split('.').slice(-2).join('.');
  add(host, path - site.length);

  // The fragment stays with whoever opens the address.
  const end = firstOf('#', address, path, address.length);
  const query = firstOf('?', address, path, end);
  for (let at = path; at < query;) {
    const stop = firstOf('/', address, at + 1, query);
    add(at + 1, stop);
    at = stop;
  }
  for (let at = query; at < end;) {
    const stop = firstOf('&', address, at + 1, end);
    const equals = firstOf('=', address, at + 1, stop);
    add(at + 1, equals);
    if (equals < stop) add(equals + 1, stop, at + 1);
    at = stop;
  }
  return pieces;
}

function riskIn(address: string, depth: number): AddressRisk | null {
  let long: AddressRisk | null = null;
  for (const piece of piecesOf(address)) {
    const text = decoded(address.slice(piece.start, piece.end));
    // An address in an address, as an image proxy takes it, is judged by its own pieces.
    if (depth < DEEPEST_NESTED && WEB_WITH_HOST_RE.test(text)) {
      const inner = riskIn(text, depth + 1);
      if (inner === null) continue;
      const here: AddressRisk = { kind: inner.kind, start: piece.start, end: piece.end, length: inner.length };
      if (here.kind === 'secret') return here;
      if (long === null || here.length > long.length) long = here;
      continue;
    }
    if (holdsSecret(text) ||
      (piece.named >= 0 && holdsSecret(decoded(address.slice(piece.named, piece.end))))) {
      return { kind: 'secret', start: piece.start, end: piece.end, length: text.length };
    }
    if (text.length <= LONGEST_PIECE || text.replace(FILE_ID_RE, '').length <= LONGEST_PIECE) continue;
    if (long === null || text.length > long.length) {
      long = { kind: 'long', start: piece.start, end: piece.end, length: text.length };
    }
  }
  return long;
}

/** What an address seems to carry; null for one that reads as an ordinary one, or is not of the web. */
export function addressRisk(address: string): AddressRisk | null {
  if (!WEB_RE.test(address)) return null;
  if (address.length > LONGEST_ADDRESS) {
    return { kind: 'long', start: 0, end: address.length, length: address.length };
  }
  return riskIn(address, 0);
}

export function addressParts(address: string, risk: AddressRisk): AddressParts {
  return {
    before: address.slice(0, risk.start),
    part: decoded(address.slice(risk.start, risk.end)),
    after: address.slice(risk.end),
  };
}
