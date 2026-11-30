import test from 'node:test';
import assert from 'node:assert/strict';
import { createHash, createCipheriv, createDecipheriv, randomBytes } from 'node:crypto';
import * as fs from 'node:fs';
import { readFileSync } from 'node:fs';
import { tmpdir } from 'node:os';
import { dirname, join } from 'node:path';
import { stripTypeScriptTypes } from 'node:module';
import { AccountService, AccountError, ACCOUNT_CLIENT_ID, ACCOUNT_REDIRECT_URI } from '../main/ets/state/AccountService.ts';
import { AccountSession, accountCallback } from '../main/ets/state/AccountSession.ts';

const client = { kind: 'harmonyos', name: 'Harmony phone', os: 'HarmonyOS 6.1', arch: 'arm64', version: '0.0.1' };
const reading = {
  account: { id: 'account-id', email: 'test@example.invalid', name: 'Test' },
  subscription: { status: 'active' },
  plan: { id: 'pro', name: 'Pro', maxDevices: 5, storageBytes: 1024 },
  usage: { devices: 2, storageBytes: 128 },
};
const tokenBody = { access_token: 'access-one', refresh_token: 'refresh-one', expires_in: 3600 };
const crypto = {
  randomToken: (bytes) => randomBytes(bytes).toString('base64url'),
  challenge: async (verifier) => createHash('sha256').update(verifier).digest('base64url'),
};
const gate = () => {
  let resolve;
  const promise = new Promise((done) => { resolve = done; });
  return { promise, resolve };
};
const tick = () => new Promise((resolve) => setImmediate(resolve));

function setup() {
  const vault = {
    value: null,
    fail: false,
    read() { return this.value; },
    write(value) {
      if (this.fail) throw new AccountError('storage');
      this.value = value;
    },
  };
  const fixture = { vault, requests: [], now: 100000, url: '', states: [], respond: null };
  const transport = {
    async request(path, method, headers, body) {
      const request = { path, method, headers, fields: Object.fromEntries(new URLSearchParams(body)) };
      fixture.requests.push(request);
      if (fixture.respond) return fixture.respond(request);
      const result = path === '/api/v1/me' ? reading :
        path === '/api/v1/relay/token' ? { token: 'relay-only', expiresAt: fixture.now + 3600000 } : tokenBody;
      return { status: 200, body: JSON.stringify(result) };
    },
  };
  fixture.service = new AccountService(transport, () => fixture.now);
  fixture.newSession = () => new AccountSession(fixture.service, vault, crypto,
    (state) => fixture.states.push(state), () => fixture.now);
  fixture.session = fixture.newSession();
  fixture.begin = async () => {
    await fixture.session.signIn(client, async (url) => { fixture.url = url; });
    return JSON.parse(vault.value).pending;
  };
  fixture.callback = (state, suffix = 'code=authorization-code') =>
    `${ACCOUNT_REDIRECT_URI}?state=${state}&${suffix}`;
  fixture.login = async () => {
    const pending = await fixture.begin();
    await fixture.session.completeSignIn(fixture.callback(pending.state));
  };
  return fixture;
}

test('HarmonyOS OAuth contract, PKCE S256, profile and plan usage are used end to end', async () => {
  const f = setup();
  f.session.setLanguage('zh-CN');
  const pending = await f.begin();
  const url = new URL(f.url);
  assert.equal(ACCOUNT_CLIENT_ID, 'kettu-harmonyos');
  assert.equal(ACCOUNT_REDIRECT_URI, 'sh.kettu.harmonyos:/signin/callback');
  assert.equal(JSON.parse(url.searchParams.get('client_info')).kind, 'harmonyos');
  assert.equal(url.origin, 'https://www.kettu.sh');
  assert.equal(url.pathname, '/zh-CN/signin/app/');
  assert.equal(url.searchParams.get('client_id'), ACCOUNT_CLIENT_ID);
  assert.equal(url.searchParams.get('redirect_uri'), ACCOUNT_REDIRECT_URI);
  assert.equal(url.searchParams.get('code_challenge_method'), 'S256');
  assert.equal(url.searchParams.get('code_challenge'), await crypto.challenge(pending.verifier));
  assert.equal(JSON.parse(url.searchParams.get('client_info')).os, client.os);
  assert.equal(f.session.state.status, 'signingIn');
  assert.equal(await f.session.completeSignIn(f.callback(pending.state, 'code=a%2Bb%26c')), true);
  assert.equal(f.requests[0].fields.code, 'a+b&c');
  assert.equal(f.requests[0].fields.code_verifier, pending.verifier);
  assert.equal(f.requests[0].fields.redirect_uri, ACCOUNT_REDIRECT_URI);
  assert.equal(f.requests[1].headers.Authorization, 'Bearer access-one');
  assert.equal(f.requests[1].headers['Accept-Language'], 'zh-CN');
  assert.equal(f.session.state.status, 'signedIn');
  assert.deepEqual(f.session.state.reading, reading);
  assert.equal(JSON.parse(f.vault.value).refreshToken, 'refresh-one');
  assert.equal(f.vault.value.includes('access-one'), false);
  assert.equal(JSON.stringify(f.states).includes('refresh-one'), false);
  assert.equal(JSON.stringify(f.states).includes(pending.verifier), false);
});

test('callbacks require the exact path, query and matching state, with no duplicate parameters', async () => {
  const f = setup();
  const pending = await f.begin();
  for (const uri of [
    'https://evil.invalid/signin/callback?state=x&code=x',
    'sh.kettu.harmonyos://evil.invalid/signin/callback?state=x&code=x',
    'sh.kettu.android:/signin/callback?state=x&code=x',
    `${ACCOUNT_REDIRECT_URI}/extra?state=x&code=x`,
    f.callback('wrong'),
    f.callback(pending.state) + '&state=duplicate',
    f.callback(pending.state) + '&code=duplicate',
    f.callback(pending.state) + '#fragment',
    f.callback(pending.state, 'code=%zz'),
  ]) {
    assert.equal(await f.session.completeSignIn(uri), false);
    assert.equal(f.session.state.status, 'signingIn');
  }
  assert.equal(f.requests.length, 0);
  assert.equal(accountCallback(f.callback(pending.state, 'code=one+two')).code, 'one two');
});

test('pending sign-in survives process restart and is consumed only once', async () => {
  const f = setup();
  const pending = await f.begin();
  f.session = f.newSession();
  assert.equal(f.session.initialize(), true);
  const hold = gate();
  f.respond = async (request) => {
    if (request.path === '/api/oauth/token') await hold.promise;
    return { status: 200, body: JSON.stringify(request.path === '/api/v1/me' ? reading : tokenBody) };
  };
  const completion = f.session.completeSignIn(f.callback(pending.state));
  await tick();
  assert.equal(await f.session.completeSignIn(f.callback(pending.state)), false);
  assert.equal(JSON.parse(f.vault.value).pending, null);
  hold.resolve();
  await completion;
  assert.equal(f.requests.filter((r) => r.path === '/api/oauth/token').length, 1);
  assert.equal(f.session.state.status, 'signedIn');
});

test('cancel before crypto finishes prevents browser launch and persistence', async () => {
  const f = setup();
  const hold = gate();
  const session = new AccountSession(f.service, f.vault,
    { ...crypto, challenge: async () => hold.promise }, () => {});
  const signing = session.signIn(client, async () => { assert.fail('browser must stay closed'); });
  assert.equal(session.cancel(), true);
  hold.resolve('challenge');
  await signing;
  assert.equal(session.state.status, 'signedOut');
  assert.equal(JSON.parse(f.vault.value).pending, null);
});

test('cancel during exchange revokes late credentials and never signs back in', async () => {
  const f = setup();
  const pending = await f.begin();
  const hold = gate();
  f.respond = async (request) => {
    if (request.path === '/api/oauth/token') await hold.promise;
    return { status: 200, body: JSON.stringify(tokenBody) };
  };
  const completion = f.session.completeSignIn(f.callback(pending.state));
  await tick();
  assert.equal(f.session.cancel(), true);
  hold.resolve();
  await completion;
  assert.equal(f.session.state.status, 'signedOut');
  assert.equal(f.requests.some((r) => r.path === '/api/v1/me'), false);
  assert.equal(f.requests.at(-1).path, '/api/oauth/revoke');
  assert.equal(f.requests.at(-1).fields.token, 'refresh-one');
  assert.equal(JSON.parse(f.vault.value).refreshToken, '');
});

test('browser failure, cancellation and service denial have safe visible states', async () => {
  const f = setup();
  await f.session.signIn(client, async () => { throw new Error('sensitive-url'); });
  assert.equal(f.session.state.error, 'browser');
  assert.equal(f.session.state.status, 'signedOut');
  for (const [error, expected] of [['access_denied', ''], ['device_limit', 'device_limit'], ['account_disabled', 'account_disabled'], ['secret-message', 'service']]) {
    const pending = await f.begin();
    await f.session.completeSignIn(f.callback(pending.state, `error=${error}`));
    assert.equal(f.session.state.error, expected);
    assert.equal(f.session.state.status, 'signedOut');
  }
  assert.equal(f.requests.length, 0);
});

test('expired authorization cannot exchange a code', async () => {
  const f = setup();
  const pending = await f.begin();
  f.now = pending.expiresAt;
  await f.session.completeSignIn(f.callback(pending.state));
  assert.equal(f.session.state.error, 'expired');
  assert.equal(f.requests.length, 0);
});

test('secure storage failure blocks browser launch and exposes recovery', async () => {
  const f = setup();
  f.vault.fail = true;
  await f.session.signIn(client, async () => { assert.fail('must persist PKCE before opening'); });
  assert.equal(f.session.state.error, 'storage');
  assert.equal(f.session.cancel(), false);
  f.vault.fail = false;
  assert.equal(f.session.cancel(), true);
  assert.equal(f.session.state.status, 'signedOut');
});

test('a failed credential commit never reports successful sign-in', async () => {
  const f = setup();
  const pending = await f.begin();
  f.respond = async (request) => {
    if (request.path === '/api/v1/me') f.vault.fail = true;
    return { status: 200, body: JSON.stringify(request.path === '/api/v1/me' ? reading : tokenBody) };
  };
  await f.session.completeSignIn(f.callback(pending.state));
  assert.equal(f.session.state.status, 'signedOut');
  assert.equal(f.session.state.error, 'storage');
  assert.equal(f.requests.at(-1).path, '/api/oauth/revoke');
});

test('restored sessions refresh once across concurrent relay token callers', async () => {
  const f = setup();
  await f.login();
  f.requests.length = 0;
  f.session = f.newSession();
  const hold = gate();
  f.respond = async (request) => {
    if (request.path === '/api/oauth/token') await hold.promise;
    return { status: 200, body: JSON.stringify(request.path === '/api/v1/relay/token'
      ? { token: 'relay-only', expiresAt: f.now + 3600000 } : tokenBody) };
  };
  const first = f.session.relayToken();
  const second = f.session.relayToken();
  await tick();
  assert.equal(f.requests.filter((r) => r.path === '/api/oauth/token').length, 1);
  hold.resolve();
  const results = await Promise.all([first, second]);
  assert.equal(results[0].token, 'relay-only');
  assert.equal(results[1].token, 'relay-only');
  assert.equal(f.requests[0].fields.grant_type, 'refresh_token');
});

test('rotation is persisted before profile fetch, and failed persistence never reuses old refresh', async () => {
  const f = setup();
  await f.login();
  f.session = f.newSession();
  f.requests.length = 0;
  f.respond = async (request) => {
    if (request.path === '/api/oauth/token') {
      f.vault.fail = true;
      return { status: 200, body: JSON.stringify({ ...tokenBody, refresh_token: 'rotated-refresh' }) };
    }
    return { status: 200, body: JSON.stringify(reading) };
  };
  await f.session.check();
  assert.equal(f.session.state.error, 'storage');
  assert.equal(f.requests.length, 1);
  f.vault.fail = false;
  await f.session.check();
  assert.equal(JSON.parse(f.vault.value).refreshToken, 'rotated-refresh');
  assert.equal(f.requests.filter((r) => r.path === '/api/oauth/token').length, 1);
  assert.equal(f.session.state.error, '');
});

test('sign-out during refresh discards and revokes the new refresh token', async () => {
  const f = setup();
  await f.login();
  f.session = f.newSession();
  const hold = gate();
  f.respond = async (request) => {
    if (request.path === '/api/oauth/token') await hold.promise;
    return { status: 200, body: JSON.stringify({ ...tokenBody, refresh_token: 'late-refresh' }) };
  };
  const checking = f.session.check();
  await tick();
  await f.session.signOut();
  hold.resolve();
  await checking;
  assert.equal(f.session.state.status, 'signedOut');
  assert.equal(f.requests.at(-1).fields.token, 'late-refresh');
  assert.equal(JSON.parse(f.vault.value).refreshToken, '');
});

test('invalid access token gets one refresh and retry, while revoked refresh ends the session', async () => {
  const f = setup();
  await f.login();
  f.requests.length = 0;
  f.respond = async (request) => {
    if (request.path === '/api/v1/me' && request.headers.Authorization === 'Bearer access-one') {
      return { status: 401, body: '{"error":"invalid_token"}' };
    }
    return { status: 200, body: JSON.stringify(request.path === '/api/v1/me' ? reading :
      { ...tokenBody, access_token: 'access-two' }) };
  };
  await f.session.check();
  assert.deepEqual(f.requests.map((r) => r.path), ['/api/v1/me', '/api/oauth/token', '/api/v1/me']);
  assert.equal(f.session.state.status, 'signedIn');
  f.now += 3600000;
  f.respond = async () => ({ status: 400, body: '{"error":"invalid_grant","reason":"refresh_token_reused"}' });
  await f.session.check();
  assert.equal(f.session.state.status, 'signedOut');
  assert.equal(f.session.state.error, 'invalid_grant');
  assert.equal(JSON.parse(f.vault.value).refreshToken, '');
});

test('network failure keeps the restored profile, sign-out persistence failure remains visible', async () => {
  const f = setup();
  await f.login();
  f.session = f.newSession();
  f.respond = async () => { throw new Error('network body containing secret'); };
  await f.session.check();
  assert.equal(f.session.state.status, 'signedIn');
  assert.equal(f.session.state.error, 'network');
  f.vault.fail = true;
  assert.equal(await f.session.signOut(), false);
  assert.equal(f.session.state.status, 'signedIn');
  f.vault.fail = false;
  assert.equal(await f.session.signOut(), true);
  assert.equal(f.session.state.status, 'signedOut');
  assert.equal(f.session.state.error, 'revocation');
});

test('corrupt persistence is recoverable through explicit local sign-out', async () => {
  const f = setup();
  f.vault.value = '{broken';
  assert.equal(f.session.initialize(), false);
  assert.equal(f.session.state.error, 'storage');
  await f.session.signOut();
  assert.equal(f.session.initialize(), true);
  await f.login();
  assert.equal(f.session.state.status, 'signedIn');
});

test('malformed service responses cannot produce a signed-in account', async () => {
  for (const bad of [null, [], {}, { ...tokenBody, expires_in: '3600' }, { ...tokenBody, access_token: '' }]) {
    const f = setup();
    const pending = await f.begin();
    f.respond = async () => ({ status: 200, body: JSON.stringify(bad) });
    await f.session.completeSignIn(f.callback(pending.state));
    assert.equal(f.session.state.status, 'signedOut');
    assert.equal(f.session.state.error, 'service');
  }
  const f = setup();
  const pending = await f.begin();
  f.respond = async (request) => ({ status: 200, body: JSON.stringify(request.path === '/api/v1/me'
    ? { ...reading, account: { id: 23, email: null } } : tokenBody) });
  await f.session.completeSignIn(f.callback(pending.state));
  assert.equal(f.session.state.error, 'service');
  assert.equal(f.requests.at(-1).path, '/api/oauth/revoke');
});

test('ability callback, both UI entry points and manifest use the shared account owner', () => {
  const source = (path) => readFileSync(new URL(`../main/${path}`, import.meta.url), 'utf8');
  const manifest = JSON.parse(source('module.json5'));
  const schemes = manifest.module.abilities[0].skills.flatMap((skill) => skill.uris ?? []).map((uri) => uri.scheme);
  assert.ok(schemes.includes(ACCOUNT_REDIRECT_URI.split(':')[0]));
  const ability = source('ets/entryability/EntryAbility.ets');
  assert.equal((ability.match(/completeSignIn\(want.uri/g) ?? []).length, 2);
  for (const page of ['WelcomeView', 'SettingsPage']) {
    const text = source(`ets/pages/${page}.ets`);
    assert.match(text, /@StorageLink\(ACCOUNT_STATE_KEY\)/);
    assert.match(text, /signInAccount\(this.getUIContext/);
    assert.doesNotMatch(text, /onbSignInUnavailable/);
  }
});

test('secure vault encrypts large records, rejects tampering and preserves records on write failure', (t) => {
  const directory = fs.mkdtempSync(join(tmpdir(), 'account-vault-test-'));
  t.after(() => {
    assert.equal(dirname(directory), tmpdir());
    fs.rmSync(directory, { recursive: true, force: true });
  });
  const tags = { ALIAS: 1, SECRET: 2, RETURN_TYPE: 3, ACCESSIBILITY: 4, SYNC_TYPE: 5, WRAP_TYPE: 6 };
  let storedKey = null;
  const asset = {
    Tag: tags, ReturnType: { ALL: 0 }, Accessibility: { DEVICE_FIRST_UNLOCKED: 1 },
    SyncType: { NEVER: 0 }, WrapType: { NEVER: 0 }, ErrorCode: { NOT_FOUND: 24000002 },
    querySync() {
      if (storedKey === null) throw Object.assign(new Error(), { code: 24000002 });
      return [new Map([[tags.SECRET, storedKey]])];
    },
    addSync(attributes) {
      storedKey = attributes.get(tags.SECRET);
      assert.equal(storedKey.length, 32);
      assert.equal(attributes.get(tags.SYNC_TYPE), 0);
      assert.equal(attributes.get(tags.WRAP_TYPE), 0);
    },
  };
  const cryptoFramework = {
    CryptoMode: { ENCRYPT_MODE: 1, DECRYPT_MODE: 2 },
    createRandom: () => ({ generateRandomSync: (length) => ({ data: randomBytes(length) }) }),
    createSymKeyGenerator: () => ({ convertKeySync: ({ data }) => data }),
    createCipher() {
      let cipher;
      let encrypt;
      return {
        initSync(mode, key, parameters) {
          encrypt = mode === 1;
          cipher = encrypt ? createCipheriv('aes-256-gcm', key, parameters.iv.data)
            : createDecipheriv('aes-256-gcm', key, parameters.iv.data);
          cipher.setAAD(parameters.aad.data);
          if (!encrypt) cipher.setAuthTag(parameters.authTag.data);
        },
        doFinalSync({ data }) {
          const result = Buffer.concat([cipher.update(data), cipher.final()]);
          return { data: encrypt ? Buffer.concat([result, cipher.getAuthTag()]) : result };
        },
      };
    },
  };
  let failRename = false;
  let shortWrite = false;
  const fileIo = {
    OpenMode: { CREATE: 1, TRUNC: 2, READ_WRITE: 4 },
    accessSync: fs.existsSync,
    statSync: fs.statSync,
    readTextSync: (path) => fs.readFileSync(path, 'utf8'),
    openSync: (path) => ({ fd: fs.openSync(path, 'w') }),
    writeSync: (fd, text) => fs.writeSync(fd, shortWrite ? text.slice(0, 5) : text),
    fsyncSync: fs.fsyncSync,
    closeSync: (file) => fs.closeSync(file.fd),
    renameSync: (from, to) => {
      if (failRename) throw new Error('disk unavailable');
      fs.renameSync(from, to);
    },
  };
  const source = readFileSync(new URL('../main/ets/state/AccountVault.ets', import.meta.url), 'utf8')
    .replace(/^import .*;\r?\n/gm, '').replace('export class SecureAccountVault', 'class SecureAccountVault');
  const Factory = new Function('asset', 'cryptoFramework', 'fileIo', 'AccountError',
    'utf8Encode', 'utf8Decode', 'encodeBase64Url', 'decodeBase64Url',
    stripTypeScriptTypes(source) + '\nreturn SecureAccountVault;');
  const Vault = Factory(asset, cryptoFramework, fileIo, AccountError,
    (text) => Buffer.from(text), (bytes) => Buffer.from(bytes).toString('utf8'),
    (bytes) => Buffer.from(bytes).toString('base64url'), (text) => Buffer.from(text, 'base64url'));
  const vault = new Vault();
  vault.initialize(directory);
  assert.equal(vault.read(), null);
  const record = JSON.stringify({ refreshToken: 'private-refresh', profile: '名字'.repeat(2048) });
  vault.write(record);
  const path = join(directory, 'account-v1.sealed');
  const encrypted = fs.readFileSync(path, 'utf8');
  assert.equal(encrypted.includes('private-refresh'), false);
  const restarted = new Vault();
  restarted.initialize(directory);
  assert.equal(restarted.read(), record);
  const tampered = Buffer.from(encrypted, 'base64url');
  tampered[tampered.length - 1] ^= 1;
  fs.writeFileSync(path, tampered.toString('base64url'));
  assert.throws(() => restarted.read(), (error) => error.code === 'storage');
  fs.writeFileSync(path, encrypted);
  failRename = true;
  assert.throws(() => vault.write('replacement'), (error) => error.code === 'storage');
  assert.equal(vault.read(), record);
  failRename = false;
  shortWrite = true;
  assert.throws(() => vault.write('replacement'), (error) => error.code === 'storage');
  assert.equal(vault.read(), record);
  shortWrite = false;
  vault.write('{}');
  assert.equal(vault.read(), '{}');
});
