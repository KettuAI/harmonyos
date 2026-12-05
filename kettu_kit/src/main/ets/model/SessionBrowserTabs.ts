// Session browser tabs reported by desktop windows (`browser.tabs` RPC and event),
// ported 1:1 from Kettu for iOS SessionBrowserTabs.swift.

export type BrowserTabOpener = 'agent' | 'user' | 'other';

export interface SessionBrowserTab {
  id: string;
  url?: string;
  title?: string;
  active: boolean;
  by: BrowserTabOpener;
  allowed: boolean;
}

export function browserTabDisplayName(tab: SessionBrowserTab): string {
  if (tab.title !== undefined && tab.title.length > 0) return tab.title;
  if (tab.url !== undefined && tab.url.length > 0) return tab.url;
  return tab.id;
}

/** Extracts the compact alphanumeric surface token segment after the last `:`, up to 8 chars. */
export function browserTabShortId(id: string): string {
  const colon = id.lastIndexOf(':');
  const tail = colon >= 0 ? id.substring(colon + 1) : id;
  let out = '';
  for (let i = 0; i < tail.length && out.length < 8; i++) {
    const code = tail.charCodeAt(i);
    const isDigit = code >= 48 && code <= 57;
    const isUpper = code >= 65 && code <= 90;
    const isLower = code >= 97 && code <= 122;
    if (isDigit || isUpper || isLower) {
      out += tail.charAt(i);
    }
  }
  return out;
}

export function browserTabMention(tab: SessionBrowserTab): string {
  return `page:${browserTabShortId(tab.id)}`;
}

export function browserTabMentionToken(tab: SessionBrowserTab): string {
  return `@${browserTabMention(tab)}`;
}

/** Formats an HTTP/HTTPS URL without its scheme and without a bare trailing `/`. */
export function formatBrowserTabAddress(raw: string | undefined): string | null {
  if (raw === undefined || raw.length === 0) return null;
  const match = /^(https?):\/\/([^/?#]+)(.*)$/i.exec(raw.trim());
  if (match === null) return null;
  const scheme = match[1].toLowerCase();
  let authority = match[2];
  const rest = match[3];
  const atIndex = authority.lastIndexOf('@');
  if (atIndex >= 0) {
    authority = authority.substring(atIndex + 1);
  }
  if (authority.length === 0) return null;
  // Strip default ports (:80 for http, :443 for https)
  if (!authority.startsWith('[')) {
    const colon = authority.lastIndexOf(':');
    if (colon > 0) {
      const port = authority.substring(colon + 1);
      if ((scheme === 'http' && port === '80') || (scheme === 'https' && port === '443')) {
        authority = authority.substring(0, colon);
      }
    }
  }
  if (rest.length === 0 || rest === '/') {
    return authority;
  }
  return authority + rest;
}

export function browserTabSubtitle(tab: SessionBrowserTab): string | null {
  const address = formatBrowserTabAddress(tab.url) ?? (tab.url && tab.url.length > 0 ? tab.url : null);
  if (address === null || address === browserTabDisplayName(tab)) return null;
  return address;
}

export function browserTabMatches(tab: SessionBrowserTab, query: string): boolean {
  const needle = query.trim().toLowerCase();
  if (needle.length === 0) return true;
  const haystack = `${browserTabDisplayName(tab)}\n${tab.url ?? ''}\n${browserTabMention(tab)}\npage browser tab`.toLowerCase();
  return haystack.includes(needle);
}

/** Parses raw JSON array items from `browser.tabs` RPC or live event into typed tabs. */
export function parseSessionBrowserTabs(rawList: unknown): SessionBrowserTab[] {
  if (!Array.isArray(rawList)) return [];
  const tabs: SessionBrowserTab[] = [];
  for (const item of rawList) {
    if (item === null || typeof item !== 'object' || Array.isArray(item)) continue;
    const rec = item as Record<string, unknown>;
    const id = typeof rec['id'] === 'string' ? rec['id'] : '';
    if (id.length === 0) continue;
    const rawUrl = typeof rec['url'] === 'string' && rec['url'].length > 0 ? rec['url'] : undefined;
    const rawTitle = typeof rec['title'] === 'string' && rec['title'].length > 0 ? rec['title'] : undefined;
    const active = rec['active'] === true;
    const rawBy = rec['by'];
    const by: BrowserTabOpener = rawBy === 'agent' ? 'agent' : rawBy === 'user' ? 'user' : 'other';
    const allowed = rec['allowed'] !== false;
    tabs.push({ id, url: rawUrl, title: rawTitle, active, by, allowed });
  }
  return tabs;
}
