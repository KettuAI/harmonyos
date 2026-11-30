import { ACCOUNT_REDIRECT_URI, AccountError, AccountService, validAccount } from './AccountService';
import type { AccountClient, AccountReading, AccountRelayToken, AccountTokens } from './AccountService';

export interface AccountVault {
  read(): string | null;
  write(value: string): void;
}

export interface AccountCrypto {
  randomToken(bytes: number): string;
  challenge(verifier: string): Promise<string>;
}

interface PendingSignIn {
  verifier: string;
  state: string;
  expiresAt: number;
}

interface SavedAccount {
  refreshToken: string;
  reading: AccountReading | null;
  pending: PendingSignIn | null;
}

export interface AccountViewState {
  status: 'loading' | 'signedOut' | 'signingIn' | 'signedIn';
  busy: boolean;
  reading: AccountReading | null;
  error: string;
}

export function initialAccountState(): AccountViewState {
  return { status: 'loading', busy: false, reading: null, error: '' };
}

function emptyAccount(): SavedAccount {
  return { refreshToken: '', reading: null, pending: null };
}

export function accountCallback(uri: string): Record<string, string> | null {
  if (!uri.startsWith(`${ACCOUNT_REDIRECT_URI}?`) || uri.includes('#') || uri.length > 16384) {
    return null;
  }
  const result: Record<string, string> = {};
  const seen: string[] = [];
  try {
    for (const field of uri.slice(ACCOUNT_REDIRECT_URI.length + 1).split('&')) {
      const separator = field.indexOf('=');
      if (separator < 1) {
        return null;
      }
      const key = decodeURIComponent(field.slice(0, separator).replace(/\+/g, ' '));
      const value = decodeURIComponent(field.slice(separator + 1).replace(/\+/g, ' '));
      if (seen.includes(key)) {
        return null;
      }
      seen.push(key);
      if (key === 'state' || key === 'code' || key === 'error') {
        result[key] = value;
      }
    }
  } catch {
    return null;
  }
  return result;
}

export class AccountSession {
  state: AccountViewState = initialAccountState();
  private service: AccountService;
  private vault: AccountVault;
  private crypto: AccountCrypto;
  private changed: (state: AccountViewState) => void;
  private now: () => number;
  private saved: SavedAccount = emptyAccount();
  private access: AccountTokens | null = null;
  private initialized: boolean = false;
  private dirty: boolean = false;
  private generation: number = 0;
  private refreshing: Promise<string> | null = null;
  private checking: Promise<void> | null = null;
  private language: string = 'en';

  constructor(service: AccountService, vault: AccountVault, crypto: AccountCrypto,
    changed: (state: AccountViewState) => void, now: () => number = Date.now) {
    this.service = service;
    this.vault = vault;
    this.crypto = crypto;
    this.changed = changed;
    this.now = now;
  }

  initialize(): boolean {
    if (this.initialized) {
      return true;
    }
    try {
      const raw = this.vault.read();
      const saved = raw === null ? emptyAccount() : JSON.parse(raw) as SavedAccount;
      if (saved === null || typeof saved.refreshToken !== 'string' ||
        (saved.reading !== null && !validAccount(saved.reading)) ||
        (saved.refreshToken.length > 0) !== (saved.reading !== null) ||
        (saved.pending !== null && (typeof saved.pending !== 'object' ||
          typeof saved.pending.verifier !== 'string' || !/^[A-Za-z0-9_-]{43}$/.test(saved.pending.verifier) ||
          typeof saved.pending.state !== 'string' || !/^[A-Za-z0-9_-]{32}$/.test(saved.pending.state) ||
          !Number.isSafeInteger(saved.pending.expiresAt)))) {
        throw new AccountError('storage');
      }
      this.saved = saved;
      if (saved.pending !== null && saved.pending.expiresAt <= this.now()) {
        saved.pending = null;
        this.persist();
      }
      this.initialized = true;
      this.publish();
      return true;
    } catch {
      this.publish('storage');
      return false;
    }
  }

  setLanguage(language: string): void {
    this.language = language === 'zh-CN' ? 'zh-CN' : 'en';
  }

  async signIn(client: AccountClient, open: (url: string) => Promise<void>): Promise<void> {
    if (!this.initialize() || this.state.status === 'signingIn' || this.saved.reading !== null) {
      return;
    }
    const generation = ++this.generation;
    this.publish('', true, true);
    try {
      const verifier = this.crypto.randomToken(32);
      const state = this.crypto.randomToken(24);
      const challenge = await this.crypto.challenge(verifier);
      if (generation !== this.generation) {
        return;
      }
      this.saved.pending = { verifier: verifier, state: state, expiresAt: this.now() + 10 * 60 * 1000 };
      this.persist();
      this.publish();
      try {
        await open(this.service.signInUrl(challenge, state, client, this.language));
      } catch {
        throw new AccountError('browser');
      }
    } catch (error) {
      if (generation === this.generation) {
        if (this.cancel()) {
          this.publish(this.errorCode(error as Error));
        }
      }
    }
  }

  cancel(): boolean {
    if (this.state.status !== 'signingIn') {
      return true;
    }
    try {
      // Synchronous vault writes make cancellation and credential commits atomic on the UI thread.
      this.vault.write(JSON.stringify(emptyAccount()));
    } catch {
      this.publish('storage', this.state.busy, true);
      return false;
    }
    ++this.generation;
    this.saved = emptyAccount();
    this.access = null;
    this.dirty = false;
    this.publish();
    return true;
  }

  async completeSignIn(uri: string): Promise<boolean> {
    const callback = accountCallback(uri);
    if (callback === null || !this.initialize()) {
      return false;
    }
    const pending = this.saved.pending;
    if (pending === null || this.state.busy || callback['state'] !== pending.state) {
      return false;
    }
    if (pending.expiresAt <= this.now()) {
      if (this.cancel()) {
        this.publish('expired');
      }
      return true;
    }
    const generation = this.generation;
    let tokens: AccountTokens | null = null;
    try {
      // Consume before exchanging so duplicate callbacks cannot reuse the authorization code.
      this.vault.write(JSON.stringify(emptyAccount()));
      this.saved.pending = null;
      this.publish('', true, true);
      const error = callback['error'];
      if (error !== undefined) {
        throw new AccountError(error === 'access_denied' ? 'cancelled' :
          error === 'device_limit' || error === 'account_disabled' ? error : 'service');
      }
      if (!callback['code']) {
        throw new AccountError('service');
      }
      tokens = await this.service.exchange(callback['code'], pending.verifier);
      if (generation !== this.generation) {
        throw new AccountError('cancelled');
      }
      const reading = await this.service.me(tokens.accessToken, this.language);
      if (generation !== this.generation) {
        throw new AccountError('cancelled');
      }
      const saved: SavedAccount = { refreshToken: tokens.refreshToken, reading: reading, pending: null };
      try {
        this.vault.write(JSON.stringify(saved));
      } catch {
        throw new AccountError('storage');
      }
      this.saved = saved;
      this.access = tokens;
      ++this.generation;
      this.publish();
    } catch (error) {
      if (generation === this.generation) {
        this.publish(this.errorCode(error as Error));
      }
      if (tokens !== null) {
        await this.revokeUnused(tokens.refreshToken);
      }
    }
    return true;
  }

  async signOut(): Promise<boolean> {
    const token = this.saved.refreshToken;
    try {
      this.vault.write(JSON.stringify(emptyAccount()));
    } catch {
      this.publish('storage');
      return false;
    }
    const generation = ++this.generation;
    this.saved = emptyAccount();
    this.access = null;
    this.dirty = false;
    this.initialized = true;
    this.publish();
    if (token.length > 0) {
      try {
        await this.service.revoke(token);
      } catch {
        if (generation === this.generation) {
          this.publish('revocation');
        }
      }
    }
    return true;
  }

  async check(): Promise<void> {
    if (!this.initialize() || this.saved.reading === null) {
      return;
    }
    if (this.checking !== null) {
      return this.checking;
    }
    this.checking = this.checkAccount();
    try {
      await this.checking;
    } finally {
      this.checking = null;
    }
  }

  async relayToken(): Promise<AccountRelayToken | null> {
    if (!this.initialize() || this.saved.reading === null) {
      return null;
    }
    const generation = this.generation;
    try {
      let token = await this.accessToken();
      let result: AccountRelayToken;
      try {
        result = await this.service.relayToken(token);
      } catch (error) {
        if (!(error instanceof AccountError) || error.code !== 'invalid_token') {
          throw error;
        }
        token = await this.accessToken(token);
        result = await this.service.relayToken(token);
      }
      return generation === this.generation ? result : null;
    } catch (error) {
      this.handleError(error as Error, generation);
      return null;
    }
  }

  private async checkAccount(): Promise<void> {
    const generation = this.generation;
    this.publish('', true);
    try {
      let token = await this.accessToken();
      let reading: AccountReading;
      try {
        reading = await this.service.me(token, this.language);
      } catch (error) {
        if (!(error instanceof AccountError) || error.code !== 'invalid_token') {
          throw error;
        }
        token = await this.accessToken(token);
        reading = await this.service.me(token, this.language);
      }
      if (generation === this.generation) {
        this.saved.reading = reading;
        this.persist();
        this.publish();
      }
    } catch (error) {
      this.handleError(error as Error, generation);
    }
  }

  private async accessToken(refused: string = ''): Promise<string> {
    if (this.saved.reading === null) {
      throw new AccountError('cancelled');
    }
    if (this.dirty) {
      this.persist();
    }
    if (this.access !== null && this.access.accessToken !== refused && this.access.expiresAt > this.now()) {
      return this.access.accessToken;
    }
    if (this.refreshing !== null) {
      return this.refreshing;
    }
    this.refreshing = this.refreshAccess();
    try {
      return await this.refreshing;
    } finally {
      this.refreshing = null;
    }
  }

  private async refreshAccess(): Promise<string> {
    const generation = this.generation;
    const tokens = await this.service.refresh(this.saved.refreshToken);
    if (generation !== this.generation) {
      await this.revokeUnused(tokens.refreshToken);
      throw new AccountError('cancelled');
    }
    // Keep rotated credentials in memory even when persistence fails, never reuse the old refresh token.
    this.saved.refreshToken = tokens.refreshToken;
    this.access = tokens;
    this.persist();
    return tokens.accessToken;
  }

  private persist(): void {
    this.dirty = true;
    try {
      this.vault.write(JSON.stringify(this.saved));
      this.dirty = false;
    } catch {
      throw new AccountError('storage');
    }
  }

  private handleError(error: Error, generation: number): void {
    if (generation !== this.generation) {
      return;
    }
    if (error instanceof AccountError &&
      ['invalid_grant', 'invalid_token', 'account_disabled'].includes(error.code)) {
      try {
        this.vault.write(JSON.stringify(emptyAccount()));
      } catch {
        this.access = null;
        this.publish('storage');
        return;
      }
      ++this.generation;
      this.saved = emptyAccount();
      this.access = null;
      this.dirty = false;
    }
    this.publish(this.errorCode(error));
  }

  private errorCode(error: Error): string {
    return error instanceof AccountError ? (error.code === 'cancelled' ? '' : error.code) : 'service';
  }

  private async revokeUnused(token: string): Promise<void> {
    try {
      await this.service.revoke(token);
    } catch {
      // No local credential remains. Revocation can still be done from the account's devices page.
    }
  }

  private publish(error: string = '', busy: boolean = false, signingIn: boolean = false): void {
    this.state = {
      status: this.saved.reading !== null ? 'signedIn' :
        signingIn || this.saved.pending !== null ? 'signingIn' : 'signedOut',
      busy: busy, reading: this.saved.reading, error: error,
    };
    this.changed(this.state);
  }
}
