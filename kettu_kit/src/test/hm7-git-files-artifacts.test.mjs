import test from 'node:test';
import assert from 'node:assert/strict';

import {
  computeGitJourney,
  computeGitNextStep,
  suggestPullRequestDraft,
  formatCommitMessage,
  splitCommitMessage,
  buildFileTreeRows,
  outermostPaths,
  foldersAbove,
  isValidProjectRelativePath,
  parseSlidesDeck,
  parseCanvasDocument,
  resolveCanvasNoteEndpoints,
  markArtifactHtmlSources,
  prepareArtifactHtml,
  buildArtifactCsp,
  buildArtifactCommentsPrompt,
  rankArtifactCommentSendTargets,
} from '../main/ets/index.ts';

import {
  parseGitRepoStatus,
  parseGitOperationResult,
  parseGitToolsInfo,
  parseGitChangedFiles,
  parseGitCommitDetails,
  parseGitPullRequestFull,
  parseGitPullRequestDraft,
  parseGitCommitMessage,
  parseGitPrEvent,
  buildGitCommitChangesParams,
  buildGitCreatePullRequestParams,
  buildFilesCreateParams,
  buildFilesRenameParams,
  buildFilesCopyParams,
  buildFilesDeleteParams,
} from '../../../entry/src/main/ets/state/GitFilesProtocol.ts';

import {
  parseArtifactVersions,
  parseArtifactCommentThreadsFull,
  buildArtifactCommentParams,
  buildArtifactRestoreVersionParams,
  parseArtifactExportResult,
  parseArtifactConsents,
  parseArtifactConsentAsk,
  parseArtifactVersionEvent,
  parseArtifactActivityEvent,
  parseArtifactRuntimeEvent,
  parseArtifactConsentSettledEvent,
  buildSharingPublishParams,
} from '../../../entry/src/main/ets/state/ArtifactsProtocol.ts';

test('GitFilesModels computes 5-step Git journey, next step, commit message & file tree rows', () => {
  const dirtyStatus = parseGitRepoStatus({
    repo: true,
    root: '/repo',
    head: { branch: 'feat/hm7', oid: '1111111', detached: false, unborn: false },
    changes: { total: 3, staged: 1, unstaged: 2, untracked: 0, conflicted: 0 },
    ahead: 0,
    behind: 0,
    push: { remote: 'origin', branch: 'feat/hm7', upstream: true },
    defaultBranch: 'dev',
    recentCommits: [{ oid: '1111111', shortOid: '1111111', summary: 'Initial', author: 'dev', at: 1000 }],
  });
  assert.ok(dirtyStatus !== null);
  const tools = parseGitToolsInfo({ gh: { installed: true, authenticated: true } });

  const steps = computeGitJourney(dirtyStatus, null, tools);
  assert.equal(steps.length, 5);
  assert.equal(computeGitNextStep(dirtyStatus, null, tools, 3)?.kind, 'commit');

  assert.equal(formatCommitMessage('Fix parser', 'Handle empty body'), 'Fix parser\n\nHandle empty body');
  assert.deepEqual(splitCommitMessage('Fix parser\n\nLine 1\nLine 2'), {
    summary: 'Fix parser',
    description: 'Line 1\nLine 2',
  });

  const draft = suggestPullRequestDraft('feat/hm7-parity', ['Add VT100 terminal', 'Add MCP inspector']);
  assert.equal(draft.title, 'Hm7 parity');
  assert.ok(draft.body.includes('Add VT100 terminal'));

  // File tree rows & path utilities
  const rows = buildFileTreeRows(
    ['src/a.ts', 'src/b.ts', '.env', 'README.md'],
    new Set(['src']),
    false,
    new Map([['src/a.ts', 'modified']]),
    false,
    '',
  );
  assert.ok(rows.some((r) => r.path === 'src' && r.folder));
  assert.ok(rows.some((r) => r.path === 'src/a.ts' && r.changed));
  assert.equal(rows.some((r) => r.path === '.env'), false);

  assert.deepEqual(outermostPaths(['src', 'src/a.ts', 'docs/x.md']), ['src', 'docs/x.md']);
  assert.deepEqual(foldersAbove('a/b/c.ts'), ['a', 'a/b']);
  assert.equal(isValidProjectRelativePath('src/file.ts'), true);
  assert.equal(isValidProjectRelativePath('../escape.ts'), false);
  assert.equal(isValidProjectRelativePath('/abs/path.ts'), false);
});

test('GitFilesProtocol builds & parses all git write & files write RPC contracts', () => {
  const commitParams = buildGitCommitChangesParams('/repo', 'feat: ship', ['a.ts']);
  assert.deepEqual(commitParams, { projectPath: '/repo', message: 'feat: ship', paths: ['a.ts'] });

  const prParams = buildGitCreatePullRequestParams('/repo', 'Title', 'Body', 'dev', true);
  assert.deepEqual(prParams, { projectPath: '/repo', title: 'Title', body: 'Body', base: 'dev', draft: true });

  const opRes = parseGitOperationResult({
    status: { repo: true, root: '/repo', head: { branch: 'dev', detached: false, unborn: false }, changes: { total: 0 } },
    log: 'Committed 1 file',
  });
  assert.equal(opRes?.log, 'Committed 1 file');
  assert.equal(opRes?.status.head.branch, 'dev');

  assert.equal(parseGitCommitMessage('fix: handle empty diff'), 'fix: handle empty diff');
  assert.equal(parseGitCommitMessage({ message: 'feat: add pr' }), 'feat: add pr');

  const prDraft = parseGitPullRequestDraft({ title: 'PR Title', body: 'Details' });
  assert.equal(prDraft?.title, 'PR Title');

  const prFull = parseGitPullRequestFull({ number: 88, title: 'HM-7', state: 'open', url: 'https://github.com/KettuAI/harmonyos/pull/88' });
  assert.equal(prFull?.number, 88);

  const prEv = parseGitPrEvent({ projectPath: '/repo', pr: { number: 88, title: 'HM-7', state: 'open', url: 'https://github.com/KettuAI/harmonyos/pull/88' } });
  assert.equal(prEv?.pr?.number, 88);

  const commitDetail = parseGitCommitDetails({
    oid: 'abcdef1234',
    summary: 'Add feature',
    files: [{ path: 'a.ts', status: 'modified', added: 5, removed: 2 }],
  });
  assert.equal(commitDetail?.files.length, 1);

  const changed = parseGitChangedFiles([{ path: 'a.ts', status: 'modified', added: 3, removed: 1 }]);
  assert.equal(changed.length, 1);

  assert.deepEqual(buildFilesCreateParams('/repo', 'src/new.ts', 'file'), { projectPath: '/repo', path: 'src/new.ts', kind: 'file' });
  assert.deepEqual(buildFilesRenameParams('/repo', 'a.ts', 'b.ts'), { projectPath: '/repo', from: 'a.ts', to: 'b.ts' });
  assert.deepEqual(buildFilesCopyParams('/repo', ['a.ts'], 'dst'), { projectPath: '/repo', paths: ['a.ts'], folder: 'dst' });
  assert.deepEqual(buildFilesDeleteParams('/repo', ['a.ts'], false), { projectPath: '/repo', paths: ['a.ts'] });
  assert.deepEqual(buildFilesDeleteParams('/repo', ['a.ts'], true), { projectPath: '/repo', paths: ['a.ts'], permanently: true });
});

test('ArtifactModels parses Slides, Canvas, HTML runtime injection, CSP lockdown & comment prompts', () => {
  const deck = parseSlidesDeck(JSON.stringify({
    palette: 'snow',
    slides: [
      { layout: 'title', title: 'Kettu HM-7', subtitle: 'HarmonyOS Parity', notes: 'Welcome everyone' },
      { layout: 'bullets', title: 'Highlights', bullets: ['KaTeX', 'Terminal', 'MCP'] },
      { layout: 'metric', title: 'Tests', value: '650+', label: 'Green tests' },
    ],
  }));
  assert.ok(deck !== null);
  assert.equal(deck.slides.length, 3);
  assert.equal(deck.slides[0].layout, 'title');
  assert.equal(deck.slides[1].bullets.length, 3);

  const canvas = parseCanvasDocument(JSON.stringify({
    canvases: [{ id: 'c1', name: 'Main' }],
    pages: [
      { id: 'f1', name: 'Home', file: 'home.html', x: 100, y: 100, width: 400, height: 300 },
      { id: 'f2', name: 'Detail', file: 'detail.html', x: 600, y: 100, width: 400, height: 300 },
    ],
    notes: [
      { id: 'n1', kind: 'arrow', color: 'fox', x: 100, y: 100, x2: 600, y2: 100, fromPage: 'f1', toPage: 'f2' },
    ],
  }), ['home.html', 'detail.html']);
  assert.ok(canvas !== null);
  assert.equal(canvas.pages.length, 2);
  const ray = resolveCanvasNoteEndpoints(canvas.notes[0], canvas.pages);
  assert.ok(ray.x1 >= 100 && ray.x1 <= 500);
  assert.ok(ray.x2 >= 600 && ray.x2 <= 1000);

  const marked = markArtifactHtmlSources('<img src="a.png"><script src="app.js"></script>', 'm1234567');
  assert.ok(marked.includes('data-kettu-src'));

  const preparedDesktop = prepareArtifactHtml('<html><head></head><body><h1>Hi</h1></body></html>', '/*runtime*/', 'index.html', 'm1234567', true, true);
  assert.ok(preparedDesktop.includes('/*runtime*/'));
  assert.ok(preparedDesktop.includes('viewport'));

  const cspOpen = buildArtifactCsp(true);
  const cspLocked = buildArtifactCsp(false);
  assert.ok(cspOpen.includes('https://esm.sh'));
  assert.equal(cspLocked.includes('https://esm.sh'), false);

  const prompt = buildArtifactCommentsPrompt('art-1', 'Landing Page', 2, [
    {
      id: 't1',
      anchor: { version: 1, path: 'index.html', page: null, offset: null, tag: null, text: 'Hero', missing: false },
      resolvedAt: null,
      sentAt: null,
      sentTo: null,
      comments: [{ id: 'c1', authorSession: null, createdAt: 1000, body: 'Tighten hero spacing' }],
    },
  ], 'deadbeef');
  assert.ok(prompt.includes('Landing Page'));
  assert.ok(prompt.includes('Tighten hero spacing'));
  assert.ok(prompt.includes('kettu-data-deadbeef'));

  const ranked = rankArtifactCommentSendTargets(
    [
      { id: 'h1/s1', hostId: 'h1', title: 'Origin', projectPath: '/repo', updatedAt: 100, status: 'idle' },
      { id: 'h1/s2', hostId: 'h1', title: 'Other', projectPath: '/other', updatedAt: 500, status: 'idle' },
    ],
    'h1',
    '/repo',
    's1',
  );
  assert.equal(ranked[0].id, 'h1/s1');
});

test('ArtifactsProtocol encodes & parses versions, comments, export, consents & live events', () => {
  const versions = parseArtifactVersions([{ version: 2, at: 2000, note: 'Polished layout' }, { version: 1, at: 1000 }]);
  assert.equal(versions.length, 2);
  assert.deepEqual(buildArtifactRestoreVersionParams('a1', 1, 2), { id: 'a1', version: 1, baseVersion: 2 });

  const commentParams = buildArtifactCommentParams(
    'a1',
    { version: 1, path: 'index.html', page: { number: 1, name: 'Cover' }, offset: 12, tag: 'h1', text: 'Title', missing: false },
    'Nice',
  );
  assert.equal(commentParams.id, 'a1');
  assert.equal(commentParams.anchor.page.name, 'Cover');

  const threads = parseArtifactCommentThreadsFull([
    {
      id: 'th1',
      anchor: { version: 1, path: 'document.md', page: null, offset: 5, tag: null, text: 'Intro', missing: false },
      resolvedAt: null,
      sentAt: null,
      sentTo: null,
      comments: [{ id: 'm1', body: 'Clarify this', createdAt: 1000, authorSession: null }],
    },
  ]);
  assert.equal(threads.length, 1);
  assert.equal(threads[0].anchor.path, 'document.md');

  const exp = parseArtifactExportResult({
    title: 'Deck',
    files: [{ path: 'deck.pptx', bytes: 'QUJD' }],
  });
  assert.equal(exp?.files.length, 1);
  assert.equal(exp?.files[0].bytesBase64, 'QUJD');

  const consents = parseArtifactConsents([{ artifactId: 'a1', title: 'Dashboard', capability: 'files', grantedAt: 1234 }]);
  assert.equal(consents.length, 1);

  const ask = parseArtifactConsentAsk({ requestId: 'r1', artifactId: 'a1', title: 'Dashboard', capability: 'sample', detail: 'Needs model' });
  assert.equal(ask?.capability, 'sample');

  assert.equal(parseArtifactVersionEvent({ id: 'a1', version: 4 })?.version, 4);
  assert.equal(parseArtifactActivityEvent({ id: 'a1', viewers: 2, sessions: [{ sessionId: 's1', editing: true }] })?.sessions[0].editing, true);
  assert.equal(parseArtifactRuntimeEvent({ stream: 's1', answer: { ok: true } })?.stream, 's1');
  assert.equal(parseArtifactConsentSettledEvent({ requestId: 'r1', artifactId: 'a1', reload: true })?.reload, true);

  const pubParams = buildSharingPublishParams('a1', 3, 'kettu', 'code');
  assert.deepEqual(pubParams, { id: 'a1', version: 3, target: 'kettu', access: 'code' });
});
