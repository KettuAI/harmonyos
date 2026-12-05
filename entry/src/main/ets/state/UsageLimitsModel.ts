// Plan-card arithmetic and reset confirmation state, ported from Kettu for iOS.

export interface UsageLimitsWindow {
  window: string;
  label: string;
  usedPercent?: number | null;
  resetsAt?: number | null;
  state: string;
  observedAt: number;
}

export interface UsageLimitsBalance {
  label: string;
  amount: number;
  currency: string;
}

export interface UsageLimitsCredit {
  id: string;
  until?: number | null;
}

export interface UsageLimitsResets {
  count: number;
  each?: UsageLimitsCredit[] | null;
  observedAt: number;
}

export interface UsageLimitsAccount {
  kind: string;
  label: string;
  email?: string | null;
  tier?: string | null;
}

export interface UsageLimitsProviderUsage {
  state: string;
  limits: UsageLimitsWindow[];
  balances: UsageLimitsBalance[];
  observedAt: number;
  error?: string | null;
}

export interface UsageLimitsProvider {
  id: string;
  name: string;
  usage?: UsageLimitsProviderUsage | null;
}

export interface UsageLimitsCapabilities {
  reports?: boolean;
}

export interface UsageLimitsAgent {
  id: string;
  name: string;
  harnessId?: string | null;
  harnessName?: string | null;
  registered?: boolean;
  disabled?: boolean;
  account?: UsageLimitsAccount | null;
  capabilities?: UsageLimitsCapabilities | null;
  limits: UsageLimitsWindow[];
  balances?: UsageLimitsBalance[] | null;
  providers?: UsageLimitsProvider[] | null;
  resets?: UsageLimitsResets | null;
  resetsError?: string | null;
}

export interface UsageLimitsHost {
  id: string;
  name: string;
  connected: boolean;
  agents: UsageLimitsAgent[];
  usedAgentIds?: string[];
}

export interface UsageLimitsPlace {
  hostId: string;
  hostName: string;
  agentId: string;
  agentName: string;
  harnessName: string;
  connected: boolean;
}

export interface UsageLimitsAccountResets extends UsageLimitsResets {
  hostId: string;
  agentId: string;
  connected: boolean;
  error?: string | null;
}

export type UsageLimitsReadState = 'ready' | 'reading' | 'notYet' | 'failed';

export interface UsageLimitsCard {
  id: string;
  key: string;
  hostId: string;
  agentId: string;
  name: string;
  plan: string | null;
  tier: string | null;
  email: string | null;
  limits: UsageLimitsWindow[];
  balances: UsageLimitsBalance[];
  resets: UsageLimitsAccountResets | null;
  state: UsageLimitsReadState;
  readAt: number | null;
  readOn: string | null;
  places: UsageLimitsPlace[];
  provider: boolean;
}

export interface UsageLimitsCards {
  cards: UsageLimitsCard[];
  unreported: UsageLimitsAgent[];
}

export type PlanLimitDisplayMode = 'used' | 'left';

export function usageLimitsShownPercent(window: UsageLimitsCardWindow, mode: PlanLimitDisplayMode = 'used'): number {
  const used = window.reached ? 100 : Math.min(100, Math.max(0, window.percent));
  return mode === 'left' ? Math.max(0, 100 - used) : used;
}

export interface UsageLimitsCardWindow {
  limit: UsageLimitsWindow;
  percent: number;
  reached: boolean;
  level: 'ok' | 'warn' | 'bad';
}

export interface UsageLimitsGroup {
  scope: string | null;
  windows: UsageLimitsCardWindow[];
}

export interface UsageLimitsFullest {
  card: UsageLimitsCard;
  title: string;
  window: UsageLimitsCardWindow;
}

interface UsageLimitsReading {
  limits: UsageLimitsWindow[];
  readAt: number;
  hostId: string;
}

export type UsageLimitsRefresh = (hostId: string, agentId: string) => Promise<void>;
export type UsageLimitsSpend = (hostId: string, agentId: string, creditId: string, requestId: string) => Promise<string>;

export function usageLimitsAccountKey(agent: UsageLimitsAgent): string | null {
  const account = agent.account;
  const email = account?.email?.trim().toLowerCase();
  if (account?.kind !== 'account' || !email) return null;
  return [agent.harnessId ?? agent.id.split('~')[0], email, account.label, account.tier ?? ''].join('\n');
}

function planTier(account: UsageLimitsAccount | null | undefined): string | null {
  if (account?.kind !== 'account') return null;
  const plan = account.label.trim().split(/\s+/).slice(1).join(' ');
  if (!plan) return null;
  const extra = account.tier?.trim() ?? '';
  const max = /^(.*\b)max(?:\s+(\d+x))?$/i.exec(plan);
  const multiplier = (max?.[2] ?? extra).toLowerCase();
  if (max && ['5x', '10x', '20x'].includes(multiplier)) {
    return max[1] + (multiplier === '5x' ? 'Max' : 'Ultra');
  }
  return !extra || plan.toLowerCase().includes(extra.toLowerCase()) || /\bultra$/i.test(plan) ? plan : `${plan} ${extra}`;
}

function lastRead(limits: UsageLimitsWindow[]): number | null {
  return limits.length === 0 ? null : Math.max(...limits.map(limit => limit.observedAt));
}

function accountResets(agent: UsageLimitsAgent, host: UsageLimitsHost): UsageLimitsAccountResets | null {
  if (!agent.resets && !agent.resetsError) return null;
  return {
    count: agent.resets?.count ?? 0,
    each: agent.resets?.each?.slice().sort((a, b) => (a.until ?? Infinity) - (b.until ?? Infinity)),
    observedAt: agent.resets?.observedAt ?? 0,
    error: agent.resetsError,
    hostId: host.id, agentId: agent.id, connected: host.connected,
  };
}

/** Pass all hosts separately when the page filters computers, so newer readings remain authoritative. */
export function usageLimitsCards(hosts: UsageLimitsHost[], allHosts: UsageLimitsHost[] = hosts,
  reads: Map<string, UsageLimitsReadState> = new Map()): UsageLimitsCards {
  const readings = new Map<string, UsageLimitsReading>();
  for (const host of allHosts) {
    for (const agent of host.agents) {
      const key = usageLimitsAccountKey(agent);
      const readAt = lastRead(agent.limits);
      if (key !== null && readAt !== null && (readings.get(key)?.readAt ?? -Infinity) < readAt) {
        readings.set(key, { limits: agent.limits, readAt: readAt, hostId: host.id });
      }
    }
  }
  const cards: UsageLimitsCard[] = [];
  const unreported: UsageLimitsAgent[] = [];
  for (const host of hosts) {
    for (const agent of host.agents) {
      if (agent.registered === false || agent.disabled === true) continue;
      const place: UsageLimitsPlace = {
        hostId: host.id, hostName: host.name, connected: host.connected,
        agentId: agent.id, agentName: agent.name, harnessName: agent.harnessName ?? agent.name,
      };
      const used = host.usedAgentIds?.includes(agent.id) === true;
      if (agent.providers && (agent.harnessId ?? agent.id.split('~')[0]) === 'opencode') {
        const before = cards.length;
        for (const provider of agent.providers) {
          const usage = provider.usage;
          if (!usage || (usage.limits.length === 0 && usage.balances.length === 0 && usage.state !== 'error')) continue;
          const id = `${agent.id}:${provider.id}`;
          cards.push({
            id: id, key: `${host.id}/${id}`, hostId: host.id, agentId: agent.id,
            name: provider.name, plan: provider.name, tier: null, email: null,
            limits: usage.limits, balances: usage.balances, resets: null,
            state: usage.state === 'error' ? 'failed' : 'ready',
            readAt: lastRead(usage.limits) ?? usage.observedAt, readOn: host.id, places: [place], provider: true,
          });
        }
        if (cards.length === before && used) unreported.push(agent);
        continue;
      }
      const accountKey = usageLimitsAccountKey(agent);
      const reading = accountKey === null ? undefined : readings.get(accountKey);
      const limits = reading?.limits ?? agent.limits;
      const balances = agent.balances ?? [];
      if (limits.length === 0 && balances.length === 0) {
        if (!used) continue;
        if (agent.account?.kind === 'api_key' || agent.account?.kind === 'gateway' || agent.capabilities?.reports !== true) {
          unreported.push(agent);
          continue;
        }
      }
      const id = accountKey === null ? agent.id : `account:${accountKey}`;
      const existing = accountKey === null ? undefined : cards.find(card => card.id === id);
      const resets = accountResets(agent, host);
      if (existing) {
        existing.places.push(place);
        if (resets && (!existing.resets || resets.observedAt > existing.resets.observedAt)) existing.resets = resets;
        continue;
      }
      const key = accountKey === null ? `${host.id}/${id}` : id;
      const read = reads.get(key);
      const state: UsageLimitsReadState = read === 'failed' ? 'failed' :
        limits.length > 0 || balances.length > 0 ? 'ready' : read === 'reading' ? 'reading' : 'notYet';
      const tier = planTier(agent.account);
      cards.push({
        id: id, key: key, hostId: host.id, agentId: agent.id, name: agent.name,
        plan: tier === null ? null : `${agent.account?.label.trim().split(/\s+/)[0]} ${tier}`,
        tier: tier, email: agent.account?.email ?? null, limits: limits, balances: balances,
        resets: resets, state: state, readAt: lastRead(limits), readOn: reading?.hostId ?? host.id,
        places: [place], provider: false,
      });
    }
  }
  return { cards: cards, unreported: unreported };
}

export function usageLimitsTitle(card: UsageLimitsCard, cards: UsageLimitsCard[]): string {
  if (card.provider) return card.plan ?? card.name;
  if (card.plan && cards.filter(other => other.plan === card.plan).length === 1) return card.plan;
  if (new Set(card.places.map(place => place.agentName)).size > 1 && card.email) return card.email;
  return card.name;
}

export function usageLimitsHeading(card: UsageLimitsCard, cards: UsageLimitsCard[]): string {
  if (card.provider) return card.plan ?? card.name;
  return cards.filter(other => !other.provider && other.name === card.name).length > 1 && card.email ? card.email : card.name;
}

export function usageLimitsLength(window: string): number | null {
  if (window === 'five_hour' || window === 'rolling' || window.startsWith('five_hour_')) return 18000000;
  if (window === 'seven_day' || window === 'weekly' || window.startsWith('seven_day_')) return 604800000;
  if (window === 'monthly') return 2592000000;
  if (window === 'annual') return 31536000000;
  const match = /^(\d+(?:\.\d+)?)_(minute|hour|day)$/.exec(window);
  if (!match) return null;
  const unit = match[2] === 'minute' ? 60000 : match[2] === 'hour' ? 3600000 : 86400000;
  return Number(match[1]) * unit;
}

export function usageLimitsScope(limit: UsageLimitsWindow): string | null {
  const match = /^(?:seven_day|five_hour)_(.+)$/.exec(limit.window);
  if (!match) return null;
  const parts = limit.label.split(' · ');
  const scope = (parts.length > 1 ? parts.slice(1).join(' · ') : match[1].replace(/_/g, ' '))
    .replace(/ models$/i, '').replace(/\s+\d+(?:\.\d+)*$/, '');
  return scope.charAt(0).toUpperCase() + scope.slice(1);
}

export function usageLimitsWindows(limits: UsageLimitsWindow[], now: number): UsageLimitsCardWindow[] {
  return limits.filter(limit => limit.usedPercent !== null && limit.usedPercent !== undefined)
    .slice().sort((a, b) => {
      const length = (usageLimitsLength(b.window) ?? -1) - (usageLimitsLength(a.window) ?? -1);
      return length || Number(usageLimitsScope(a) !== null) - Number(usageLimitsScope(b) !== null);
    }).map(limit => {
      const stale = limit.resetsAt !== null && limit.resetsAt !== undefined && limit.resetsAt <= now;
      const percent = stale ? 0 : Math.round(limit.usedPercent ?? 0);
      const reached = limit.resetsAt !== null && limit.resetsAt !== undefined && !stale &&
        (limit.state === 'reached' || percent >= 100);
      const level: 'ok' | 'warn' | 'bad' = stale ? 'ok' : limit.state === 'reached' || percent >= 90 ? 'bad' : percent >= 70 ? 'warn' : 'ok';
      const result: UsageLimitsCardWindow = { limit: limit, percent: percent, reached: reached, level: level };
      return result;
    });
}

export function usageLimitsGroups(limits: UsageLimitsWindow[], now: number): UsageLimitsGroup[] {
  const windows = usageLimitsWindows(limits, now);
  const ordered = windows.filter(window => usageLimitsScope(window.limit) === null)
    .concat(windows.filter(window => usageLimitsScope(window.limit) !== null));
  const groups: UsageLimitsGroup[] = [];
  for (const window of ordered) {
    const scope = usageLimitsScope(window.limit);
    const found = groups.find(group => group.scope === scope);
    if (found) found.windows.push(window);
    else groups.push({ scope: scope, windows: [window] });
  }
  return groups;
}

export function usageLimitsWide(card: UsageLimitsCard, now: number): boolean {
  return usageLimitsGroups(card.limits, now).some(group => group.scope !== null && group.windows.length > 1);
}

export function usageLimitsFullest(cards: UsageLimitsCard[], now: number): UsageLimitsFullest | null {
  const candidates: UsageLimitsFullest[] = [];
  for (const card of cards) {
    const title = usageLimitsTitle(card, cards);
    for (const window of usageLimitsWindows(card.limits, now)) {
      candidates.push({ card: card, title: title, window: window });
    }
  }
  const weekly = candidates.filter(item => usageLimitsLength(item.window.limit.window) === 604800000);
  const choices = weekly.length > 0 ? weekly : candidates;
  choices.sort((a, b) => Number(b.window.reached) - Number(a.window.reached) || b.window.percent - a.window.percent);
  return choices[0] ?? null;
}

export interface UsageLimitsModelOptionChoice {
  value: string;
  name: string;
  description?: string;
}

export interface UsageLimitsModelOption {
  value: string | boolean;
  choices: UsageLimitsModelOptionChoice[];
}

export interface UsageLimitsAgentReading {
  agent: UsageLimitsAgent | null;
  limits: UsageLimitsWindow[];
}

export function usageLimitsModelKey(limit: UsageLimitsWindow): string | null {
  const match = /^(?:seven_day|five_hour)_(.+)$/.exec(limit.window);
  return match ? match[1] : null;
}

function asciiWords(texts: string[]): Set<string> {
  const words = new Set<string>();
  for (const part of texts.join(' ').toLowerCase().split(/[^a-z0-9]+/)) {
    if (part.length > 0) words.add(part);
  }
  return words;
}

/**
 * Windows that hold back a session on the selected model option (1:1 port of iOS `[PlanLimit].holding`).
 * A per-model window counts only on a model that names it; a window naming none of the menu's models
 * counts for all of them.
 */
export function usageLimitsHolding(limits: UsageLimitsWindow[], option: UsageLimitsModelOption | undefined): UsageLimitsWindow[] {
  if (!option || typeof option.value !== 'string' || option.choices.length === 0) return limits;
  const current = option.choices.find(choice => choice.value === option.value);
  if (!current) return limits;
  const knownTexts: string[] = [];
  for (const choice of option.choices) {
    knownTexts.push(choice.value, choice.name);
  }
  const known = asciiWords(knownTexts);
  const own = asciiWords([current.value, current.name, current.description ?? '']);
  return limits.filter(limit => {
    const key = usageLimitsModelKey(limit);
    if (!key) return true;
    const names = key.split('_').filter(part => part.length > 0);
    if (names.length === 0 || !names.every(name => known.has(name))) return true;
    return names.every(name => own.has(name));
  });
}

/** The fullest window, a reached window first (1:1 port of iOS `[PlanLimit].tightest`). */
export function usageLimitsTightest(limits: UsageLimitsWindow[], now: number): UsageLimitsCardWindow | null {
  const windows = usageLimitsWindows(limits, now);
  if (windows.length === 0) return null;
  let best = windows[0];
  for (let i = 1; i < windows.length; i++) {
    const candidate = windows[i];
    if (candidate.reached !== best.reached ? candidate.reached : candidate.percent > best.percent) {
      best = candidate;
    }
  }
  return best;
}

/**
 * Resolves the agent and its newest account-scoped plan limits across all known hosts
 * (1:1 port of iOS `PlanReadings.limits(of:)`). Returns empty limits when the agent does not report limits.
 */
export function usageLimitsForAgent(hosts: UsageLimitsHost[], hostId: string, agentId: string): UsageLimitsAgentReading {
  const host = hosts.find(item => item.id === hostId);
  const agent = host?.agents.find(item => item.id === agentId) ?? null;
  if (!agent) return { agent: null, limits: [] };
  const key = usageLimitsAccountKey(agent);
  if (key === null) return { agent, limits: agent.limits };
  let bestLimits = agent.limits;
  let bestReadAt = lastRead(agent.limits) ?? -Infinity;
  for (const candidateHost of hosts) {
    for (const candidate of candidateHost.agents) {
      if (usageLimitsAccountKey(candidate) !== key) continue;
      const readAt = lastRead(candidate.limits);
      if (readAt !== null && readAt > bestReadAt) {
        bestReadAt = readAt;
        bestLimits = candidate.limits;
      }
    }
  }
  return { agent, limits: bestLimits };
}

export function usageLimitsBalanceOnly(card: UsageLimitsCard): boolean {
  return card.limits.length === 0 && card.balances.length > 0 && card.state !== 'failed';
}

export function usageLimitsSpendable(resets: UsageLimitsAccountResets | null, now: number = Date.now()): boolean {
  return resets !== null && resets.count > 0 && resets.each?.some(credit => (credit.until ?? Infinity) > now) === true;
}

export async function refreshUsageLimits(card: UsageLimitsCard, refresh: UsageLimitsRefresh): Promise<boolean> {
  const places = card.places.filter(place => place.connected).slice()
    .sort((a, b) => Number(b.hostId === card.hostId) - Number(a.hostId === card.hostId));
  for (const place of places) {
    try {
      await refresh(place.hostId, place.agentId);
      return true;
    } catch {
      // An account may still be readable on another connected computer.
    }
  }
  return false;
}

/** One confirmation owns one idempotency key per credit, including after a lost response. */
export class UsageLimitsResetRequest {
  creditId: string = '';
  requestId: string = '';
  spending: boolean = false;
  completed: boolean = false;
  private readonly requestIds: Map<string, string> = new Map();

  select(creditId: string, newId: () => string): void {
    if (this.spending || this.completed || this.creditId === creditId) return;
    const requestId = this.requestIds.get(creditId) ?? newId().toLowerCase();
    this.requestIds.set(creditId, requestId);
    this.creditId = creditId;
    this.requestId = requestId;
  }

  async spend(resets: UsageLimitsAccountResets, send: UsageLimitsSpend): Promise<string> {
    if (this.spending || this.completed) return 'pending';
    if (!resets.connected) throw new Error('offline');
    if (!this.requestId || resets.count <= 0 || !resets.each?.some(credit => credit.id === this.creditId)) return 'no_credit';
    // An expired credit may have been accepted before a reply was lost; the host resolves the retry.
    this.spending = true;
    try {
      const code = await send(resets.hostId, resets.agentId, this.creditId, this.requestId);
      this.completed = code === 'reset';
      return code;
    } finally {
      this.spending = false;
    }
  }
}
