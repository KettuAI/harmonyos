import test from 'node:test';
import assert from 'node:assert/strict';

import {
  siteIconCandidates,
  siteIconCandidatesForHost,
  siteIconServiceUrlForSite,
  siteIconRetryDelayMs,
  wrapLocalFileLink,
  unwrapLocalFileLink,
  splitLocalFileLineSuffix,
  classifyLocalFileLink,
  resolveRelativeMediaPath,
  parseKettuDeepLink,
  prepareMathMarkup,
  extractMediaReferencesFromMarkdown,
  mediaReadCandidates,
  canonicalMediaFileKey,
  computeBlockSnapshotMetrics,
  computeBlockViewportSize,
  mermaidThemeVariables,
  svgNeedsLightPaperInDarkMode,
  buildMediaViewerList,
  mediaProbeOrder,
  visibleMediaViewerItems,
  mediaFileSourceKey,
  parseMarkdown,
  parseGitHubAlertMarker,
  prepareInlineSvgMarkup,
  splitReply,
  splitMathErrorSource,
  computeInlineMathCenteredPadding,
} from '../main/ets/index.ts';

import {
  HostDownloads,
  findStreamPlaceholders,
} from '../main/ets/protocol/HostDownloads.ts';

import {
  buildMediaReadParams,
  parseMediaReadResult,
  readMediaWithFallback,
  MediaRangeReader,
  MediaAvailabilityCache,
  parseArtifactThreadEntry,
  parseGitThreadEntry,
  isDrawableGitEvent,
  parseFromSessionEnded,
  parseCarriedContentRefs,
} from '../../../entry/src/main/ets/state/MediaProtocol.ts';

test('SiteIcon validates public domains, handles multi-part suffixes, and blocks private/IP/.arpa hosts', () => {
  assert.deepEqual(siteIconCandidates('https://docs.github.com/en/actions'), ['docs.github.com', 'github.com']);
  assert.deepEqual(siteIconCandidates('https://news.bbc.co.uk/world'), ['news.bbc.co.uk', 'bbc.co.uk']);
  assert.deepEqual(siteIconCandidates('https://sub.example.com.cn/path'), ['sub.example.com.cn', 'example.com.cn']);
  assert.deepEqual(siteIconCandidates('https://localhost:3000/test'), []);
  assert.deepEqual(siteIconCandidates('https://127.0.0.1/test'), []);
  assert.deepEqual(siteIconCandidates('https://192.168.1.5/admin'), []);
  assert.deepEqual(siteIconCandidates('https://1.0.0.127.in-addr.arpa/'), []);
  assert.deepEqual(siteIconCandidates('https://intranet.local/'), []);
  assert.deepEqual(siteIconCandidates('ftp://example.com/file'), []);
  assert.deepEqual(siteIconCandidatesForHost('api.kettu.sh'), ['api.kettu.sh', 'kettu.sh']);

  const url = siteIconServiceUrlForSite('github.com');
  assert.ok(url.includes('domain=github.com'));
  assert.ok(url.includes('sz=64'));

  assert.equal(siteIconRetryDelayMs(1), 30_000);
  assert.equal(siteIconRetryDelayMs(2), 60_000);
  assert.equal(siteIconRetryDelayMs(10), 600_000);
});

test('LocalFileLink wraps/unwraps kettu-file URIs, parses line suffixes, and classifies paths safely', () => {
  const wrapped = wrapLocalFileLink('src/app.ts:42');
  assert.ok(wrapped.startsWith('kettu-file:'));
  assert.equal(unwrapLocalFileLink(wrapped), 'src/app.ts:42');
  assert.equal(unwrapLocalFileLink('https://example.com'), null);

  assert.deepEqual(splitLocalFileLineSuffix('src/main.ts:128'), { path: 'src/main.ts', line: 128 });
  assert.deepEqual(splitLocalFileLineSuffix('src/main.ts:128:9'), { path: 'src/main.ts', line: 128 });
  assert.deepEqual(splitLocalFileLineSuffix('src/main.ts#L55-L70'), { path: 'src/main.ts', line: 55 });

  assert.deepEqual(classifyLocalFileLink('docs/shot.png', '/repo'), {
    kind: 'media',
    path: 'docs/shot.png',
    mediaKind: 'image',
  });
  assert.deepEqual(classifyLocalFileLink('clip.mp4', '/repo'), {
    kind: 'media',
    path: 'clip.mp4',
    mediaKind: 'video',
  });
  assert.deepEqual(classifyLocalFileLink('voice.mp3', '/repo'), {
    kind: 'audio',
    path: 'voice.mp3',
    mediaKind: 'audio',
  });
  assert.deepEqual(classifyLocalFileLink('/repo/src/index.ts:12', '/repo'), {
    kind: 'projectFile',
    path: 'src/index.ts',
    line: 12,
  });
  assert.equal(classifyLocalFileLink('../secret.txt', '/repo')?.kind, 'unreadable');
  assert.equal(classifyLocalFileLink('/etc/passwd', '/repo')?.kind, 'unreadable');
  assert.equal(classifyLocalFileLink('src/*.ts', '/repo')?.kind, 'unreadable');
  assert.equal(classifyLocalFileLink('https://kettu.sh', '/repo'), null);

  assert.equal(resolveRelativeMediaPath('../img/a.png', 'docs/guide.md', '/repo'), 'img/a.png');
  assert.equal(resolveRelativeMediaPath('../../outside.png', 'docs/guide.md', '/repo'), null);

  const deep = parseKettuDeepLink('kettu://session?host=host-1&id=sess-9');
  assert.equal(deep?.kind, 'session');
  assert.equal(deep?.hostId, 'host-1');
  assert.equal(deep?.sessionId, 'sess-9');
});

test('MediaReferences math preprocessing, markdown extraction, PR #83 viewport sizing & PR #85 gallery rules', () => {
  const md = [
    'Inline math $$E = mc^2$$ and code `$$ignored$$`.',
    '',
    '$$',
    '\\int_0^1 x^2 dx = \\frac{1}{3}',
    '$$',
    '',
    '```js',
    'const x = "$$still_ignored$$";',
    '```',
  ].join('\n');

  const prepared = prepareMathMarkup(md, false);
  assert.ok(prepared.includes('```math\n\\int_0^1 x^2 dx = \\frac{1}{3}\n```'));
  assert.ok(prepared.includes('`$$ignored$$`'));
  assert.ok(prepared.includes('const x = "$$still_ignored$$";'));

  const blocks = parseMarkdown(md);
  assert.ok(blocks.some((b) => b.kind === 'code' && b.language === 'math'));

  // Markdown media extraction upgrades text mention to explicit image
  const refs = extractMediaReferencesFromMarkdown('Look at `a.png`\n![preview](a.png)\n```md\n![skip](b.png)\n```', '/repo');
  assert.equal(refs.length, 1);
  assert.equal(refs[0].path, 'a.png');
  assert.equal(refs[0].origin, 'image');

  const candidates = mediaReadCandidates('file:///repo/my%20pic.png');
  assert.ok(candidates.includes('file:///repo/my%20pic.png'));
  assert.ok(candidates.includes('/repo/my pic.png'));

  // PR #83 4096px wide diagram viewport & snapshot clamping
  const vpGrow = computeBlockViewportSize(800, 800, 2400, 500);
  assert.equal(vpGrow.width, 2400);
  assert.equal(vpGrow.height, 800);
  const vpCap = computeBlockViewportSize(800, 800, 9999, 9999);
  assert.equal(vpCap.width, 4096);
  assert.equal(vpCap.height, 4096);
  const vpShrink = computeBlockViewportSize(2400, 800, 800, 500);
  assert.equal(vpShrink.width, 800);

  const metrics = computeBlockSnapshotMetrics(2000, 1000, 2, false);
  assert.equal(metrics.clampedWidth, 2000);
  assert.ok(metrics.pixelScale >= 1);

  assert.equal(mermaidThemeVariables(true).background, '#141416');
  assert.equal(mermaidThemeVariables(false).background, '#FFFFFF');
  assert.equal(svgNeedsLightPaperInDarkMode('<svg><path stroke="#000" d="M0 0"/></svg>'), true);
  assert.equal(svgNeedsLightPaperInDarkMode('<svg><rect width="100%" height="100%" fill="#111"/></svg>'), false);

  // PR #85 stable slot keying, nearest-first probe order, and visibility preservation
  assert.deepEqual(mediaProbeOrder(5, 2), [3, 1, 4, 0]);
  const items = [0, 1, 2].map((i) => ({
    sourceKey: mediaFileSourceKey('/repo', `img${i}.png`, 's1'),
    canonicalKey: canonicalMediaFileKey(`img${i}.png`, '/repo'),
    sourceKind: 'file',
    mediaKind: 'image',
    name: `img${i}.png`,
    projectPath: '/repo',
    path: `img${i}.png`,
    sessionId: 's1',
  }));
  const built = buildMediaViewerList(items, items[1], new Set([items[2].canonicalKey]));
  assert.equal(built.length, 2);
  assert.equal(built[1].sourceKey, items[1].sourceKey);

  const vis = visibleMediaViewerItems(items, new Set([items[0].sourceKey, items[1].sourceKey]), items[0].sourceKey, items[1].sourceKey);
  assert.equal(vis.length, 3); // both initial and current are strictly preserved!
});

test('HostDownloads supports nested multi-stream $stream payloads (artifacts.export)', async () => {
  const result = {
    title: 'Deck',
    files: [
      { path: 'deck.pptx', bytes: { $stream: 2, size: 4 } },
      { path: 'notes.txt', bytes: { $stream: 4, size: 3 } },
    ],
  };
  const placeholders = findStreamPlaceholders(result);
  assert.equal(placeholders.length, 2);

  const delivered = [];
  const downloads = new HostDownloads((raw) => delivered.push(JSON.parse(raw)), () => {});
  downloads.beginPlaceholders(99, result, placeholders);
  assert.equal(delivered.length, 0);

  downloads.append(2, new Uint8Array([65, 66, 67, 68]));
  await downloads.end(2, true);
  assert.equal(delivered.length, 0); // still waiting on stream 4

  downloads.append(4, new Uint8Array([88, 89, 90]));
  await downloads.end(4, true);
  assert.equal(delivered.length, 1);
  assert.equal(delivered[0].id, 99);
  assert.equal(delivered[0].result.files[0].bytes, 'QUJDRA');
  assert.equal(delivered[0].result.files[1].bytes, 'WFla');
});

test('MediaProtocol media.read fallback, range reader, cache & rich thread entry decoders', async () => {
  const calls = [];
  const invoker = async (params) => {
    calls.push(params.path);
    if (params.path.startsWith('file://')) {
      return parseMediaReadResult({ kind: 'not_found' });
    }
    return parseMediaReadResult({
      kind: 'granted',
      bytes: 'AQID',
      offset: params.offset ?? 0,
      length: 3,
      media: { name: 'a.png', kind: 'image', mimeType: 'image/png', size: 3, width: 100, height: 80 },
    });
  };
  const res = await readMediaWithFallback(invoker, '/repo', 'file:///repo/img/a.png', 's1');
  assert.equal(res.kind, 'granted');
  assert.equal(res.resolvedPath, '/repo/img/a.png');
  assert.deepEqual(calls, ['file:///repo/img/a.png', '/repo/img/a.png']);

  const reader = new MediaRangeReader(invoker, '/repo', 'file:///repo/img/a.png', 's1');
  const first = await reader.readRange(0, 1024);
  assert.equal(first.kind, 'granted');
  const second = await reader.readRange(1024, 1024);
  assert.equal(second.kind, 'granted');
  assert.equal(calls[calls.length - 1], '/repo/img/a.png'); // cached winning candidate

  const cache = new MediaAvailabilityCache();
  cache.set('h1', 'k1', 'gone', 1000);
  assert.equal(cache.get('h1', 'k1', 5000), 'gone');
  assert.equal(cache.get('h1', 'k1', 70_000), undefined); // 60s TTL expired

  const art = parseArtifactThreadEntry({ artifactId: 'a1', title: 'Report', version: 3, note: 'Added charts' });
  assert.equal(art?.artifactId, 'a1');
  assert.equal(art?.version, 3);

  const git = parseGitThreadEntry({ event: 'commit', summary: 'Fix bug', hash: 'abc1234', branch: 'dev' });
  assert.equal(git?.event, 'commit');
  assert.equal(isDrawableGitEvent('commit'), true);
  assert.equal(isDrawableGitEvent('noop_internal'), false);

  const ended = parseFromSessionEnded({ ended: { agent: 'claude', stopReason: 'end_turn' } });
  assert.equal(ended?.agent, 'claude');
  assert.equal(ended?.stopReason, 'end_turn');

  const refs = parseCarriedContentRefs([
    { type: 'ref', ref: { kind: 'audio', mimeType: 'audio/mp3', data: 'AA==', name: 'note.mp3' } },
    { type: 'ref', ref: { kind: 'link', uri: 'https://kettu.sh', name: 'Kettu' } },
  ], 's1', 'e1');
  assert.equal(refs.length, 2);
  assert.equal(refs[0].kind, 'audio');
  assert.equal(refs[1].kind, 'link');
});

test('Math syntax parity aligns with desktop (single $, \\(...\\), \\[...\\], tables, bold & inlineMath flag)', () => {
  // 还原用户截图中的粗体列表项、中文段落与 Markdown 表格里的 \(...\) 公式
  const screenshotMd = [
    '- **二阶行列式因子 \\(D_2\\)** 取整个矩阵的行列式，因为二阶子式只有这一个。',
    '',
    '结果统一写成**首一多项式**，也就是把最高次项的系数化为 \\(1\\)。公因式只有非零常数时，\\(D_1\\) 就写成 \\(1\\)。',
    '',
    '| 矩阵 | \\(D_1\\) | \\(D_2\\) |',
    '| --- | --- | --- |',
    '| \\(\\lambda I-M\\) | \\(1\\) | \\((\\lambda - 2)^2\\) |',
    '| \\(\\lambda I-D\\) | \\(\\lambda - 2\\) | \\((\\lambda - 2)^2\\) |',
    '',
    '这就看出了一阶因子的作用：这两个矩阵的行列式相同，\\(D_1\\) 却能把它们区分开。',
  ].join('\n');

  const blocks = parseMarkdown(screenshotMd);
  const inlineFormulas = [];
  for (const b of blocks) {
    for (const s of b.spans) {
      if (s.style === 'code' && s.inlineMath === true) inlineFormulas.push(s.text);
    }
    if (b.kind === 'table' && b.rows) {
      for (const row of b.rows) {
        for (const cell of row) {
          for (const s of cell) {
            if (s.style === 'code' && s.inlineMath === true) inlineFormulas.push(s.text);
          }
        }
      }
    }
  }
  assert.deepEqual(inlineFormulas, [
    'D_2',
    '1',
    'D_1',
    '1',
    'D_1',
    'D_2',
    '\\lambda I-M',
    '1',
    '(\\lambda - 2)^2',
    '\\lambda I-D',
    '\\lambda - 2',
    '(\\lambda - 2)^2',
    'D_1',
  ]);
  // 验证粗体中的公式仍保留 bold 与 inlineMath 标记
  const listMath = blocks[0].spans.find((s) => s.inlineMath === true);
  assert.equal(listMath?.text, 'D_2');
  assert.equal(listMath?.bold, true);

  // Pandoc 货币安全规则单 $：数学公式正常解析，价格与代码段保持原文
  const singleDollarMd = [
    '欧拉公式 $e^{i\\pi}+1=0$，设 $x_0$ 为根。',
    '价格 $5 to $10、$10-$20、$5/$10、转义 \\$x\\$、变量 $5. Use `$HOME` 保持普通文本。',
    '公式内含转义美元 $\\text{\\$5}+x$ 以及反斜杠后接公式 \\\\$a+b$。',
  ].join('\n');
  const singleBlocks = parseMarkdown(singleDollarMd);
  const singleMath = singleBlocks.flatMap((b) =>
    b.spans.filter((s) => s.inlineMath === true).map((s) => s.text),
  );
  assert.deepEqual(singleMath, ['e^{i\\pi}+1=0', 'x_0', '\\text{\\$5}+x', 'a+b']);
  const joinedText = singleBlocks.flatMap((b) => b.spans.map((s) => s.text)).join('');
  assert.ok(joinedText.includes('$5 to $10'));
  assert.ok(joinedText.includes('$10-$20'));
  assert.ok(joinedText.includes('$5/$10'));

  // 块级与行内 \[...\]，以及代码块 / 缩进代码 / 转义保护
  const bracketMd = [
    '行内 \\[a+b\\] 与 \\[c+d\\] 留在段落中。',
    '',
    '\\[ \\det(\\lambda I - M) = (\\lambda - 2)^2 \\]',
    '',
    '\\[',
    'A = \\begin{pmatrix} 2 & 1 \\\\ 0 & 2 \\end{pmatrix}',
    '\\]',
    '',
    '转义 \\\\(not math\\) 与 \\\\[not block\\\\] 以及代码 `\\(skip\\)` 不应解析。',
    '',
    '```tex',
    '\\[',
    'in code fence',
    '\\]',
    '```',
  ].join('\n');
  const bracketBlocks = parseMarkdown(bracketMd);
  const bracketInline = bracketBlocks.flatMap((b) =>
    b.spans.filter((s) => s.inlineMath === true).map((s) => s.text),
  );
  const bracketDisplay = bracketBlocks
    .filter((b) => b.kind === 'code' && b.language === 'math')
    .map((b) => (b.code ?? '').trim());
  assert.deepEqual(bracketInline, ['a+b', 'c+d']);
  assert.deepEqual(bracketDisplay, [
    '\\det(\\lambda I - M) = (\\lambda - 2)^2',
    'A = \\begin{pmatrix} 2 & 1 \\\\ 0 & 2 \\end{pmatrix}',
  ]);

  // 流式未闭合多行 \[ 保持原文，且 splitReply 不会在含空行的多行 \[...\] 中间切分
  const unclosed = '推导：\n\\[\nx = 1';
  assert.equal(prepareMathMarkup(unclosed, true), unclosed);

  const longPrefix = `${'正文段。'.repeat(300)}\n\n`;
  const longWithBracket = `${longPrefix}\\[\na = 1\n\nb = 2\n\\]\n\n${'结尾段。'.repeat(300)}`;
  const chunks = splitReply(longWithBracket);
  assert.ok(chunks.length >= 2);
  const bracketChunk = chunks.find((c) => c.includes('a = 1'));
  assert.ok(bracketChunk !== undefined && bracketChunk.includes('b = 2') && bracketChunk.includes('\\]'));

  // 错误拆分与行内基线居中内边距计算
  assert.deepEqual(splitMathErrorSource('\\frac{1}\\bad', 8), { fine: '\\frac{1}', wrong: '\\bad' });
  const supPad = computeInlineMathCenteredPadding(20, 18, 15);
  assert.equal(supPad.top, 0);
  assert.ok(supPad.bottom > 0);
  const subPad = computeInlineMathCenteredPadding(20, 8, 15);
  assert.ok(subPad.top > 0);
  assert.equal(subPad.bottom, 0);
});

test('GitHub Alerts parsing covers all five kinds, case insensitivity, inline formatting, and ignores inline text', () => {
  assert.equal(parseGitHubAlertMarker('[!NOTE]'), 'note');
  assert.equal(parseGitHubAlertMarker('  [!tip]  '), 'tip');
  assert.equal(parseGitHubAlertMarker('[!Important]'), 'important');
  assert.equal(parseGitHubAlertMarker('[!WARNING]'), 'warning');
  assert.equal(parseGitHubAlertMarker('[!CAUTION]'), 'caution');
  assert.equal(parseGitHubAlertMarker('[!NOTE] trailing text'), undefined);
  assert.equal(parseGitHubAlertMarker('[!UNKNOWN]'), undefined);

  const md = [
    '> [!NOTE]',
    '> 包含 **加粗** 与行内公式 $x^2$。',
    '',
    '> [!tip]',
    '>',
    '> 空行后的提示内容。',
    '',
    '> [!IMPORTANT]',
    '> 关键要求。',
    '',
    '> [!WARNING]',
    '> 潜在风险。',
    '',
    '> [!CAUTION]',
    '> 危险操作。',
    '',
    '> [!NOTE] 同行带文字应按普通引用处理',
  ].join('\n');

  const blocks = parseMarkdown(md);
  assert.equal(blocks.length, 6);
  assert.equal(blocks[0].kind, 'quote');
  assert.equal(blocks[0].alertKind, 'note');
  assert.equal(blocks[0].spans.some((s) => (s.style === 'strong' || s.bold === true) && s.text === '加粗'), true);
  assert.equal(blocks[0].spans.some((s) => s.inlineMath === true && s.text === 'x^2'), true);

  assert.equal(blocks[1].alertKind, 'tip');
  assert.equal(blocks[1].spans.map((s) => s.text).join(''), '空行后的提示内容。');

  assert.equal(blocks[2].alertKind, 'important');
  assert.equal(blocks[3].alertKind, 'warning');
  assert.equal(blocks[4].alertKind, 'caution');

  assert.equal(blocks[5].kind, 'quote');
  assert.equal(blocks[5].alertKind, undefined);
  assert.equal(blocks[5].spans.map((s) => s.text).join(''), '[!NOTE] 同行带文字应按普通引用处理');
});

test('Bare <svg> auto-fencing handles single/multi-line, nested, self-closing, backtick escape, streaming, and splitReply', () => {
  const md = [
    '说明：',
    '<svg viewBox="0 0 24 24"><svg x="2"><circle r="4"/></svg></svg> 后置文字',
    '',
    '<svg viewBox="0 0 10 10" />',
    '',
    '```html',
    '<svg><rect width="8" height="8"/></svg>',
    '```',
  ].join('\n');

  const blocks = parseMarkdown(md);
  const svgBlocks = blocks.filter((b) => b.kind === 'code' && b.language === 'svg');
  assert.equal(svgBlocks.length, 2);
  assert.equal(svgBlocks[0].code, '<svg viewBox="0 0 24 24"><svg x="2"><circle r="4"/></svg></svg>');
  assert.equal(svgBlocks[0].unclosed, undefined);
  assert.equal(svgBlocks[1].code, '<svg viewBox="0 0 10 10" />');
  assert.equal(blocks.some((b) => b.kind === 'paragraph' && b.spans.map((s) => s.text).join('') === '后置文字'), true);
  assert.equal(blocks.some((b) => b.kind === 'code' && b.language === 'html'), true);

  // SVG 内部含三反引号时动态升级围栏反引号数量
  const backtickSvg = '<svg><text>```code```</text></svg>';
  const fenced = prepareInlineSvgMarkup(backtickSvg, false);
  assert.ok(fenced.startsWith('````svg\n'));
  const backtickBlocks = parseMarkdown(backtickSvg);
  assert.equal(backtickBlocks.length, 1);
  assert.equal(backtickBlocks[0].kind, 'code');
  assert.equal(backtickBlocks[0].language, 'svg');
  assert.equal(backtickBlocks[0].code, backtickSvg);

  // 4 空格缩进不触发裸 SVG
  const indented = '    <svg><rect/></svg>';
  assert.equal(prepareInlineSvgMarkup(indented, false), indented);

  // 未闭合 `<svg`：streaming=true 转开放围栏（unclosed=true），streaming=false 保持原文
  const partial = '前文\n<svg viewBox="0 0 80 80">\n  <circle cx="40" cy="40" r="20"';
  assert.equal(prepareInlineSvgMarkup(partial, false), partial);
  const streamBlocks = parseMarkdown(partial, { streaming: true });
  assert.equal(streamBlocks.length, 2);
  assert.equal(streamBlocks[1].kind, 'code');
  assert.equal(streamBlocks[1].language, 'svg');
  assert.equal(streamBlocks[1].unclosed, true);

  // 长回复中的多行裸 `<svg>`（含内部空行）不会被 splitReply 截断
  const longPrefix = `${'前文内容。'.repeat(300)}\n\n`;
  const longWithSvg = `${longPrefix}<svg viewBox="0 0 60 60">\n  <rect width="60" height="60" />\n\n  <circle cx="30" cy="30" r="10" />\n</svg>\n\n${'后续内容。'.repeat(300)}`;
  const chunks = splitReply(longWithSvg);
  assert.ok(chunks.length >= 2);
  const svgChunk = chunks.find((c) => c.includes('<rect width="60"'));
  assert.ok(svgChunk !== undefined && svgChunk.includes('<circle cx="30"') && svgChunk.includes('</svg>'));
});
