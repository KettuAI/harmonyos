// OAuth contract shared with Kettu for Android.
export const ACCOUNT_ORIGIN: string = 'https://www.kettu.sh';
// shortcut: Android's registered mobile OAuth client, replace when a HarmonyOS registration is available.
export const ACCOUNT_CLIENT_ID: string = 'kettu-android';
export const ACCOUNT_REDIRECT_URI: string = 'sh.kettu.android:/signin/callback';

export interface AccountClient {
  kind: string;
  name: string;
  os: string;
  arch: string;
  version: string;
}

export interface AccountProfile {
  id: string;
  email: string;
  name?: string | null;
}

export interface AccountPlan {
  id: string;
  name: string;
  maxDevices: number;
  storageBytes: number;
}

export interface AccountUsage {
  devices: number;
  storageBytes: number;
}

export interface AccountReading {
  account: AccountProfile;
  subscription: AccountSubscription;
  plan?: AccountPlan | null;
  usage?: AccountUsage | null;
}

interface AccountSubscription {
  status: string;
}

export interface AccountTokens {
  accessToken: string;
  refreshToken: string;
  expiresAt: number;
}

export interface AccountRelayToken {
  token: string;
  expiresAt: number;
}

export interface AccountResponse {
  status: number;
  body: string;
}

export interface AccountTransport {
  request(path: string, method: string, headers: Record<string, string>, body: string): Promise<AccountResponse>;
}

interface TokenResponse {
  access_token: string;
  refresh_token: string;
  expires_in: number;
}

interface ServiceFailure {
  error?: string;
  reason?: string;
}

export class AccountError extends Error {
  code: string;
  reason: string;

  constructor(code: string, reason: string = '') {
    // Only stable local codes may reach the UI or diagnostics.
    super('Account request failed');
    this.code = code;
    this.reason = reason;
  }
}

export function accountForm(fields: Record<string, string>): string {
  return Object.keys(fields).map((key: string) =>
    `${encodeURIComponent(key)}=${encodeURIComponent(fields[key])}`).join('&');
}

function nonempty(value: string): boolean {
  return typeof value === 'string' && value.length > 0;
}

function count(value: number): boolean {
  return Number.isSafeInteger(value) && value >= 0;
}

export function validAccount(reading: AccountReading): boolean {
  return reading !== null && typeof reading === 'object' &&
    reading.account !== null && typeof reading.account === 'object' &&
    nonempty(reading.account.id) && nonempty(reading.account.email) &&
    (reading.account.name === undefined || reading.account.name === null || typeof reading.account.name === 'string') &&
    reading.subscription !== null && typeof reading.subscription === 'object' && nonempty(reading.subscription.status) &&
    (reading.plan === undefined || reading.plan === null ||
      (nonempty(reading.plan.id) && nonempty(reading.plan.name) && count(reading.plan.maxDevices) && count(reading.plan.storageBytes))) &&
    (reading.usage === undefined || reading.usage === null ||
      (count(reading.usage.devices) && count(reading.usage.storageBytes)));
}

export class AccountService {
  private transport: AccountTransport;
  private now: () => number;

  constructor(transport: AccountTransport, now: () => number = Date.now) {
    this.transport = transport;
    this.now = now;
  }

  signInUrl(challenge: string, state: string, client: AccountClient, language: string): string {
    const normalized: AccountClient = {
      kind: 'android',
      name: client.name.trim().slice(0, 100) || 'unknown',
      os: client.os.trim().slice(0, 40) || 'unknown',
      arch: client.arch.trim().slice(0, 40) || 'unknown',
      version: client.version.slice(0, 40),
    };
    const fields: Record<string, string> = {
      client_id: ACCOUNT_CLIENT_ID,
      redirect_uri: ACCOUNT_REDIRECT_URI,
      code_challenge: challenge,
      code_challenge_method: 'S256',
      state: state,
      client_info: JSON.stringify(normalized),
    };
    return `${ACCOUNT_ORIGIN}${language === 'zh-CN' ? '/zh-CN' : ''}/signin/app/?${accountForm(fields)}`;
  }

  async exchange(code: string, verifier: string): Promise<AccountTokens> {
    const fields: Record<string, string> = {
      grant_type: 'authorization_code', client_id: ACCOUNT_CLIENT_ID,
      redirect_uri: ACCOUNT_REDIRECT_URI, code: code, code_verifier: verifier,
    };
    return this.tokens(fields);
  }

  async refresh(refreshToken: string): Promise<AccountTokens> {
    const fields: Record<string, string> = {
      grant_type: 'refresh_token', client_id: ACCOUNT_CLIENT_ID, refresh_token: refreshToken,
    };
    return this.tokens(fields);
  }

  async revoke(refreshToken: string): Promise<void> {
    const fields: Record<string, string> = {
      token: refreshToken, token_type_hint: 'refresh_token', client_id: ACCOUNT_CLIENT_ID,
    };
    await this.form('/api/oauth/revoke', fields);
  }

  async me(accessToken: string, language: string): Promise<AccountReading> {
    const headers: Record<string, string> = { Authorization: `Bearer ${accessToken}`, 'Accept-Language': language };
    const reading = JSON.parse(await this.send('/api/v1/me', 'GET', headers, '')) as AccountReading;
    if (!validAccount(reading)) {
      throw new AccountError('service');
    }
    // Keep only fields consumed by the app in secure persistence and UI state.
    const profile: AccountProfile = { id: reading.account.id, email: reading.account.email, name: reading.account.name };
    const plan: AccountPlan | null = reading.plan ? {
      id: reading.plan.id, name: reading.plan.name,
      maxDevices: reading.plan.maxDevices, storageBytes: reading.plan.storageBytes,
    } : null;
    const usage: AccountUsage | null = reading.usage ? {
      devices: reading.usage.devices, storageBytes: reading.usage.storageBytes,
    } : null;
    return { account: profile, subscription: { status: reading.subscription.status }, plan: plan, usage: usage };
  }

  async relayToken(accessToken: string): Promise<AccountRelayToken> {
    const headers: Record<string, string> = { Authorization: `Bearer ${accessToken}` };
    const result = JSON.parse(await this.send('/api/v1/relay/token', 'POST', headers, '')) as AccountRelayToken;
    if (result === null || !nonempty(result.token) || result.token.length > 4096 ||
      !count(result.expiresAt) || result.expiresAt <= this.now()) {
      throw new AccountError('service');
    }
    return result;
  }

  private async tokens(fields: Record<string, string>): Promise<AccountTokens> {
    const result = JSON.parse(await this.form('/api/oauth/token', fields)) as TokenResponse;
    if (result === null || !nonempty(result.access_token) || !nonempty(result.refresh_token) ||
      typeof result.expires_in !== 'number' || !Number.isFinite(result.expires_in) || result.expires_in < 0) {
      throw new AccountError('service');
    }
    return {
      accessToken: result.access_token, refreshToken: result.refresh_token,
      expiresAt: this.now() + Math.max(0, result.expires_in - 60) * 1000,
    };
  }

  private async form(path: string, fields: Record<string, string>): Promise<string> {
    const headers: Record<string, string> = { 'Content-Type': 'application/x-www-form-urlencoded' };
    return this.send(path, 'POST', headers, accountForm(fields));
  }

  private async send(path: string, method: string, headers: Record<string, string>, body: string): Promise<string> {
    headers['Accept'] = 'application/json';
    let response: AccountResponse;
    try {
      response = await this.transport.request(path, method, headers, body);
    } catch {
      throw new AccountError('network');
    }
    if (response.status >= 200 && response.status < 300) {
      return response.body;
    }
    let failure: ServiceFailure;
    try {
      failure = JSON.parse(response.body) as ServiceFailure;
    } catch {
      throw new AccountError('service');
    }
    const codes: string[] = ['invalid_grant', 'invalid_token', 'account_disabled', 'device_limit'];
    const code = failure !== null && typeof failure.error === 'string' && codes.includes(failure.error)
      ? failure.error : 'service';
    const reasons: string[] = ['signed_out_from_account_page', 'signed_out_by_admin', 'account_disabled',
      'refresh_token_reused', 'authorization_code_reused', 'expired'];
    const reason = failure !== null && typeof failure.reason === 'string' && reasons.includes(failure.reason)
      ? failure.reason : '';
    throw new AccountError(code, reason);
  }
}
