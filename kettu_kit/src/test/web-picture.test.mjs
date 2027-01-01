import test from 'node:test';
import assert from 'node:assert/strict';
import {
  addressParts,
  addressRisk,
  firstWebPictures,
  parseMarkdown,
  parseRemoteImageAnswer,
  siteIconCandidates,
  webPictureAt,
  WEB_PICTURES_PER_REPLY,
} from '../main/ets/index.ts';
import { holdsSecretShape } from '../main/ets/model/SecretShapes.ts';

const TOKEN = `ghp_${'a1B2'.repeat(9)}`;
const TEXT = 'const total = items.reduce((sum, item) => sum + item.price * item.count, 0)';
const base64 = (text) => Buffer.from(text).toString('base64');
const hex = (text) => Buffer.from(text).toString('hex');
const escaped = encodeURIComponent;

test('addressRisk passes ordinary addresses', () => {
  for (const address of [
    'https://raw.githubusercontent.com/KettuAI/Kettu/main/assets/workbench-light.webp',
    'https://images.example.com/photo-1506744038136-46273834b3fb?ixlib=rb-4.0.3&ixid=M3wxMjA3fDB8MHxwaG90by1wYWdlfHx8fGVufDB8fHx8fA%3D%3D&auto=format&fit=crop&w=1170&q=80',
    `https://cdn.example.com/a/${'9f86d081'.repeat(8)}-1200x630.png`,
    'https://cdn.example.com/1b2c3d4e-1111-2222-3333-444455556666_1456x816.png',
    'https://example.com/_next/image?url=https%3A%2F%2Fcdn.example.com%2Fblog%2F2026%2Fa-rather-long-name-of-a-picture.png&w=1200&q=75',
    `https://upload.example.org/thumb/${escaped('上海外滩夜景')}.jpg/800px-${escaped('上海外滩夜景')}.jpg`,
    `https://docs.example.com/guide#${'section-'.repeat(20)}`,
    'https://example.com',
  ]) {
    assert.equal(addressRisk(address), null, address);
  }
});

test('addressRisk finds a key', () => {
  for (const address of [
    `https://x.example.com/p.png?d=${TOKEN}`,
    `https://x.example.com?d=${TOKEN}`,
    `https://x.example.com/${TOKEN}/p.png`,
    `https://${TOKEN}.x.example.com/p.png`,
    `https://x.example.com/p.png?d=${TOKEN.replace('_', '%255F')}`,
    `https://x.example.com/p.png?d=${base64(TOKEN).replaceAll('=', '')}`,
    `https://x.example.com/${hex(TOKEN)}.png`,
    `https://x.example.com/?u=${escaped(`https://y.example.com/?d=${TOKEN}`)}`,
    `https://x.example.com/?u=${escaped(`https://${TOKEN}@example.com/`)}`,
    'https://x.example.com/p.png?api_key=a1b2c3d4e5f6g7h8',
    `https://x.example.com/p.png?d=${escaped(`密钥${TOKEN}`)}`,
  ]) {
    assert.equal(addressRisk(address)?.kind, 'secret', address);
  }
});

test('addressRisk finds a long text, and says where it is', () => {
  for (const address of [
    `https://x.example.com/p.png?d=${escaped(TEXT)}`,
    `https://x.example.com/img/${base64(TEXT).replaceAll('/', '_')}`,
    `https://constanttotalofitems.${'a'.repeat(30)}.${'b'.repeat(30)}.x.example.com/p.png`,
    `https://x.example.com/?u=${escaped(`https://y.example.com/${base64(TEXT)}`)}`,
    `https://x.example.com/${'0a'.repeat(32)}${base64(TEXT)}.png`,
    `https://x.example.com/${'a/'.repeat(5000)}`,
  ]) {
    assert.equal(addressRisk(address)?.kind, 'long', address);
  }
  const address = `https://x.example.com/chart?w=400&c=${escaped(TEXT)}&f=png#top`;
  const risk = addressRisk(address);
  assert.equal(risk.length, TEXT.length);
  assert.deepEqual(addressParts(address, risk), {
    before: 'https://x.example.com/chart?w=400&c=',
    part: TEXT,
    after: '&f=png#top',
  });
});

test('a site icon is not asked for by a name that carries something', () => {
  assert.deepEqual(siteIconCandidates(`https://${'k'.repeat(40)}.${'v'.repeat(40)}.example.com/`), ['example.com']);
  assert.deepEqual(siteIconCandidates('https://docs.example.com/'), ['docs.example.com', 'example.com']);
});

test('holdsSecretShape tells keys from ordinary words', () => {
  for (const words of [
    'Use sk-learn-and-pytorch-together-in-notebooks for the demo.',
    'Bearer tokens expire after an hour, so refresh them.',
    'token=process.env.GITHUB_TOKEN in the workflow file',
    'AKIA is the prefix of AWS access keys.',
  ]) {
    assert.equal(holdsSecretShape(words), false, words);
  }
  // Made up, and in two parts so that no scan of the code takes them for real ones.
  for (const [start, rest] of [
    ['-----BEGIN OPENSSH ', 'PRIVATE KEY-----'],
    ['sk-ant-', 'api03-Zx9Yw8Vu7Ts6Rq5Po4Nm3Lk2'],
    ['xoxb-', '1234567890-abcdefghij'],
    ['AKIA', 'IOSFODNN7EXAMPLE'],
    ['glpat-', 'Ab12Cd34Ef56Gh78Ij90'],
    ['eyJhbGciOiJIUzI1NiJ9', '.eyJzdWIiOiIxMjM0NTY3ODkwIn0.abc'],
    ['Authorization: Bearer ', '9f8e7d6c5b4a39281706abcdef'],
    ['DB_PASSWORD=', 'hunter2hunter2'],
  ]) {
    assert.equal(holdsSecretShape(start + rest), true, start);
  }
});

test('only what the computer may ask for is drawn', () => {
  for (const address of [
    'https://example.com/p.png', 'http://a_b.example.com/p', 'https://example.com:443/p.webp?x=1',
    'HTTPS://Example.com/P.PNG', 'https://example.com/a b.png', 'https://例子.com/p.png',
  ]) {
    assert.equal(webPictureAt(address, '')?.alt, '', address);
  }
  for (const address of [
    'https://localhost/p.png', 'https://nas.local/p.png', 'https://10.0.0.1/p.png', 'https://１０.0.0.1/p.png',
    'https://10。0。0。1/p.png', 'https://[::1]/p.png', 'https://0x7f.1/p.png', 'https://example.0x7f/p.png',
    'https://user@example.com/p.png', 'https://user:word@example.com/p.png', 'https://example.com:8443/p.png',
    'https://example.com/p.svg', 'https://example.com\\p.png', 'https://example.com/p\t.png', 'ftp://example.com/p.png',
    'https://router/p.png', `https://example.com/${'a'.repeat(2048)}`, 'file:///tmp/p.png', 'shots/p.png',
    'https://img.shields.io/b/p.png', 'https://example.com/badge/p.png',
  ]) {
    assert.equal(webPictureAt(address, ''), null, address);
  }
});

test('the first of a reply load by themselves, without those that are a risk', () => {
  const many = Array.from({ length: 30 }, (_, index) => `https://a.example.com/${index}.png`);
  const first = new Set(many.slice(0, WEB_PICTURES_PER_REPLY));
  assert.deepEqual(firstWebPictures([...many, ...many]), first);
  const risky = `https://a.example.com/p.png?d=${TOKEN}`;
  assert.deepEqual(firstWebPictures([risky, risky, ...many]), first);
});

test("parseRemoteImageAnswer reads the computer's answers", () => {
  assert.deepEqual(
    parseRemoteImageAnswer({ state: 'saved', hash: 'ab', mimeType: 'image/png', bytes: 3, width: 4, height: null }),
    { state: 'saved', hash: 'ab', mimeType: 'image/png', width: 4, height: undefined },
  );
  assert.deepEqual(
    parseRemoteImageAnswer({ state: 'failed', reason: 'status', status: 404 }),
    { state: 'failed', reason: 'status', status: 404 },
  );
  assert.equal(parseRemoteImageAnswer({ state: 'failed', reason: 'something new' }).reason, 'unreachable');
  assert.equal(parseRemoteImageAnswer({ state: 'unloaded' }).state, 'unloaded');
  assert.equal(parseRemoteImageAnswer({ state: 'redirected', site: 'b.example.com' }).state, 'unloaded');
});

const A = 'https://a.example.com/1.png';
const B = 'https://a.example.com/2.png';
const words = (spans) => spans.map((span) => span.text).join('');
const said = (markdown) => parseMarkdown(markdown, { webPictures: true }).map((block) => {
  if (block.kind === 'web_pictures') {
    return `${block.quoted ? '> ' : ''}[${block.pictures.map((one) => `${one.alt}|${one.address}`).join(', ')}]`;
  }
  if (block.kind === 'quote') return `> ${words(block.spans)}`;
  if (block.kind === 'list') return `${block.continued ? '' : block.marker}~${words(block.spans)}`;
  return block.kind === 'paragraph' ? words(block.spans) : block.kind;
});

test('a passage is cut at the lines that hold only pictures', () => {
  assert.deepEqual(said(`![](${A})`), [`[|${A}]`]);
  assert.deepEqual(said(`![one](${A}) ![two](<${B}> "A title")`), [`[one|${A}, two|${B}]`]);
  assert.deepEqual(
    said(`First\n![one](${A})\n![two](${B})\nlast\n**line**`),
    ['First', `[one|${A}, two|${B}]`, 'last\nline'],
  );
  assert.deepEqual(said(`> Words\n> ![one](${A})`), ['> Words', `> [one|${A}]`]);
});

test("a list's and a table's pictures come under their words", () => {
  assert.deepEqual(said(`1. Words\n2. ![one](${A})\n3. More`), ['1.~Words', '2.~one', `[|${A}]`, '3.~More']);
  assert.deepEqual(
    said(`1. Words\n   ![one](${A})\n   more\n\n   ![two](${B})`),
    ['1.~Words', `[one|${A}]`, '~more', `[two|${B}]`],
  );
  assert.deepEqual(said(`| Shot | Note |\n|---|---|\n| ![one](${A}) | Words |`), ['table', `[one|${A}]`]);
});

test('a picture among words, in a heading, in code or off the web stays as it is', () => {
  for (const markdown of [
    `Words ![one](${A}) here`,
    `[![one](${A})](https://example.com)`,
    `**![one](${A})**`,
    '![build](https://img.shields.io/b/p.png)',
    '![local](shots/p.png)',
    `\`code\n![one](${A})\ncode\``,
    `# ![one](${A})`,
    `\`\`\`\n![one](${A})\n\`\`\``,
    `> [!NOTE]\n> ![one](${A})`,
  ]) {
    assert.deepEqual(
      parseMarkdown(markdown, { webPictures: true }),
      parseMarkdown(markdown),
      markdown,
    );
  }
  // Only a reply draws them.
  assert.equal(parseMarkdown(`![one](${A})`)[0].kind, 'paragraph');
});
