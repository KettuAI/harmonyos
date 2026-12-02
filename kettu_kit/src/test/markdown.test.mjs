import test from 'node:test';
import assert from 'node:assert/strict';
import {
  basenameOfPath,
  classifyMarkdownLink,
  ConversationRows,
  displayPathForLocalLink,
  markdownSpans,
  parseCodeFence,
  parseMarkdown,
  prepareSpacedMarkdownLinks,
  splitFileLineSuffix,
  splitReply,
} from '../main/ets/index.ts';

function spansText(spans) {
  return spans.map(span => span.text).join('');
}

test('exact screenshot reproduction: file:/// link with underscores and adjacent inline code parse cleanly in order', () => {
  const md = [
    '### 验证结果',
    '- **单元测试**：新增 [session-menu.test.mjs](file:///E:/code/harmonyos-worktrees/kettu-ios-6-ab890c78/kettu_kit/src/test/session-menu.test.mjs)，运行 `npm test --prefix kettu_kit` 全部 **482/482 通过**（含 `global-search-scroll.test.mjs` 与协议测试）。',
    '- **ArkTS 编译与打包**：`hvigorw assembleHap` 零错误通过，已重新安装到本机模拟器（`127.0.0.1:5555`）。',
    '- **模拟器真机视觉核对**：在相同会话 `Hide Sub-Agent Sessions in List` 上对照两张 iOS 参考图进行了三轮截图走查，修复了顶部圆按钮裁剪、标题居中无截断、菜单宽度与底部避让输入框、分割线左右对称和暗色液态玻璃通透度。',
  ].join('\n');

  const blocks = parseMarkdown(md);
  assert.deepEqual(blocks.map(b => b.kind), ['heading', 'list', 'list', 'list']);
  assert.equal(blocks[0].level, 3);
  assert.equal(spansText(blocks[0].spans), '验证结果');

  const bullet1 = blocks[1].spans;
  // No bogus emphasis spans, no swallowed underscores, no broken backticks.
  assert.equal(bullet1.some(s => s.style === 'emphasis' || s.italic === true), false);
  assert.equal(spansText(bullet1).includes('file:///'), false);
  assert.equal(spansText(bullet1).includes('kettukit'), false);

  assert.deepEqual(bullet1, [
    { text: '单元测试', style: 'strong' },
    { text: '：新增 ', style: 'plain' },
    {
      text: 'session-menu.test.mjs',
      style: 'link',
      url: 'file:///E:/code/harmonyos-worktrees/kettu-ios-6-ab890c78/kettu_kit/src/test/session-menu.test.mjs',
      linkKind: 'file',
      displayPath: 'E:/code/harmonyos-worktrees/kettu-ios-6-ab890c78/kettu_kit/src/test/session-menu.test.mjs',
    },
    { text: '，运行 ', style: 'plain' },
    { text: 'npm test --prefix kettu_kit', style: 'code' },
    { text: ' 全部 ', style: 'plain' },
    { text: '482/482 通过', style: 'strong' },
    { text: '（含 ', style: 'plain' },
    { text: 'global-search-scroll.test.mjs', style: 'code' },
    { text: ' 与协议测试）。', style: 'plain' },
  ]);

  // Every block gets a deterministic renderKey that remains identical across re-parses.
  const reparsed = parseMarkdown(md);
  assert.deepEqual(
    blocks.map(b => b.renderKey),
    reparsed.map(b => b.renderKey),
  );
  assert.equal(new Set(blocks.map(b => b.renderKey)).size, blocks.length);
});

test('intraword underscores never trigger emphasis while valid emphasis, bold, CJK, and nested inline styles work', () => {
  assert.deepEqual(markdownSpans('Keep kettu_kit and foo_bar_baz intact'), [
    { text: 'Keep kettu_kit and foo_bar_baz intact', style: 'plain' },
  ]);

  assert.deepEqual(markdownSpans('Use _italic_ and (_parens_) and __strong__'), [
    { text: 'Use ', style: 'plain' },
    { text: 'italic', style: 'emphasis' },
    { text: ' and (', style: 'plain' },
    { text: 'parens', style: 'emphasis' },
    { text: ') and ', style: 'plain' },
    { text: 'strong', style: 'strong' },
  ]);

  assert.deepEqual(markdownSpans('***bold italic*** and **bold _nested_ `code`**'), [
    { text: 'bold italic', style: 'strong', italic: true },
    { text: ' and ', style: 'plain' },
    { text: 'bold ', style: 'strong' },
    { text: 'nested', style: 'strong', italic: true },
    { text: ' ', style: 'strong' },
    { text: 'code', style: 'code', bold: true },
  ]);

  // CJK flanking and single-tilde safety (matching iOS & desktop singleTilde: false).
  assert.deepEqual(markdownSpans('中文**加粗（含括号）**结尾与 ~/a 和 ~/b 以及 ~~删除~~'), [
    { text: '中文', style: 'plain' },
    { text: '加粗（含括号）', style: 'strong' },
    { text: '结尾与 ~/a 和 ~/b 以及 ', style: 'plain' },
    { text: '删除', style: 'strike' },
  ]);

  // Multi-backtick inline code spans preserve inner single backticks and follow CommonMark space trimming.
  assert.deepEqual(markdownSpans('Run `` echo `date` `` and `` ` `` ok'), [
    { text: 'Run ', style: 'plain' },
    { text: 'echo `date`', style: 'code' },
    { text: ' and ', style: 'plain' },
    { text: '`', style: 'code' },
    { text: ' ok', style: 'plain' },
  ]);
  assert.deepEqual(markdownSpans('Keep ``echo `date` `` trailing'), [
    { text: 'Keep ', style: 'plain' },
    { text: 'echo `date` ', style: 'code' },
    { text: ' trailing', style: 'plain' },
  ]);
});

test('links replicate iOS LocalFileLink, MediaReferences.prepareMarkdown, bare URLs, references, and safety rules', () => {
  // Spaced local path destinations are wrapped outside code blocks/spans.
  const spaced = prepareSpacedMarkdownLinks(
    'See [qa-1.jpg](file:///Users/alice/My Shots/qa-1.jpg) and `[raw](file:///My Dir/a.png)`',
  );
  assert.equal(
    spaced,
    'See [qa-1.jpg](<file:///Users/alice/My Shots/qa-1.jpg>) and `[raw](file:///My Dir/a.png)`',
  );

  const fileSpans = markdownSpans('Open [qa-1.jpg](file:///Users/alice/My Shots/qa-1.jpg) and [plan.md:42](docs/plan.md#L42)');
  const imgLink = fileSpans.find(s => s.text === 'qa-1.jpg');
  assert.equal(imgLink.style, 'link');
  assert.equal(imgLink.linkKind, 'image');
  assert.equal(imgLink.displayPath, '/Users/alice/My Shots/qa-1.jpg');

  const docLink = fileSpans.find(s => s.text === 'plan.md:42');
  assert.equal(docLink.style, 'link');
  assert.equal(docLink.linkKind, 'file');
  assert.equal(docLink.displayPath, 'docs/plan.md#L42');

  // FileReference.split & path helpers.
  assert.deepEqual(splitFileLineSuffix('report.js:42'), { name: 'report.js', line: ':42' });
  assert.deepEqual(splitFileLineSuffix('report.js:10-20'), { name: 'report.js', line: ':10-20' });
  assert.deepEqual(splitFileLineSuffix('session-menu.test.mjs'), { name: 'session-menu.test.mjs', line: '' });
  assert.equal(displayPathForLocalLink('file:///E:/code/My%20App/a.ts#L7'), 'E:/code/My App/a.ts#L7');
  assert.equal(basenameOfPath('E:/code/kettu/test.mjs:12'), 'test.mjs');

  // Balanced parentheses in web URLs & glued Chinese bare URLs.
  const webSpans = markdownSpans(
    '参考 https://en.wikipedia.org/wiki/Foo_(bar)，以及https://a.com/x和https://b.com/y。',
  );
  const urls = webSpans.filter(s => s.style === 'link').map(s => s.url);
  assert.deepEqual(urls, [
    'https://en.wikipedia.org/wiki/Foo_(bar)',
    'https://a.com/x',
    'https://b.com/y',
  ]);

  // Reference links & nested formatting inside links.
  const refBlocks = parseMarkdown('Read [**Kettu**][home].\n\n[home]: https://kettu.sh');
  assert.equal(refBlocks.length, 1);
  assert.deepEqual(refBlocks[0].spans, [
    { text: 'Read ', style: 'plain' },
    { text: 'Kettu', style: 'link', url: 'https://kettu.sh', bold: true },
    { text: '.', style: 'plain' },
  ]);

  // Codex file citation in parseMarkdown becomes a local file link while keeping clean text.
  const cited = parseMarkdown('See :codex-file-citation{path="db/schema.sql" line_range_start=12 line_range_end=20}.');
  assert.equal(spansText(cited[0].spans), 'See schema.sql:12-20.');
  const citedLink = cited[0].spans.find(s => s.style === 'link');
  assert.equal(citedLink.linkKind, 'file');
  assert.equal(citedLink.displayPath, 'db/schema.sql:12-20');

  // Unsafe schemes never link.
  for (const unsafe of ['javascript:alert(1)', 'vbscript:msgbox(1)', 'data:text/html,hi', 'vscode://file/a']) {
    assert.equal(classifyMarkdownLink(unsafe).kind, 'unopened');
    assert.equal(markdownSpans(`[click](${unsafe})`).some(s => s.style === 'link'), false);
  }
});

test('code fences, list continuations, task items, and tables with inline-code pipes match iOS', () => {
  assert.deepEqual(parseCodeFence('ts title="src/clock.ts"'), {
    language: 'ts',
    title: 'src/clock.ts',
    header: 'src/clock.ts',
  });
  assert.deepEqual(parseCodeFence('ts:src/clock.ts'), {
    language: 'ts',
    title: 'src/clock.ts',
    header: 'src/clock.ts',
  });
  assert.deepEqual(parseCodeFence('python src/app.py {1,3}'), {
    language: 'python',
    title: 'src/app.py',
    header: 'src/app.py',
  });
  assert.deepEqual(parseCodeFence('title="only.sh"'), {
    title: 'only.sh',
    header: 'only.sh',
  });

  const md = [
    '- [x] Completed task',
    '  continuation line',
    '',
    '  second paragraph in task',
    '',
    '  ```ts title="src/demo.ts"',
    '  const x = 1;',
    '  ```',
    '',
    '| Expr | Result |',
    '| :--- | ---: |',
    '| `a | b` | 42 |',
  ].join('\n');

  const blocks = parseMarkdown(md);
  assert.deepEqual(blocks.map(b => b.kind), ['list', 'list', 'code', 'table']);
  assert.equal(blocks[0].task, true);
  assert.equal(blocks[0].marker, '☑');
  assert.equal(spansText(blocks[0].spans), 'Completed task\ncontinuation line');
  assert.equal(blocks[1].continued, true);
  assert.equal(blocks[1].task, true);
  assert.equal(spansText(blocks[1].spans), 'second paragraph in task');
  assert.equal(blocks[2].language, 'ts');
  assert.equal(blocks[2].title, 'src/demo.ts');
  assert.equal(blocks[2].code, 'const x = 1;');
  assert.equal(blocks[2].listDepth, 1);
  assert.deepEqual(blocks[3].alignments, ['left', 'right']);
  assert.equal(blocks[3].rows[1].length, 2);
  assert.deepEqual(blocks[3].rows[1][0], [{ text: 'a | b', style: 'code' }]);
  assert.equal(spansText(blocks[3].rows[1][1]), '42');
});

test('splitReply matches iOS cut guards and streaming updates preserve earlier block renderKeys', () => {
  const longFirst = '1. ' + 'item one '.repeat(140);
  const orderedSecond = '2. ' + 'item two '.repeat(140);
  const afterList = 'Final paragraph.';
  const orderedReply = `${longFirst}\n\n${orderedSecond}\n\n${afterList}`;
  // Must NOT cut before ordered item `2. `, but CAN cut before `Final paragraph.`.
  const orderedParts = splitReply(orderedReply);
  assert.equal(orderedParts.length, 2);
  assert.equal(orderedParts[0], `${longFirst}\n\n${orderedSecond}`);
  assert.equal(orderedParts[1], afterList);

  // Indented continuation after a blank line must NOT start a new chunk.
  const indentedReply = `${'a'.repeat(1100)}\n\n  indented continuation\n\n${'b'.repeat(1100)}`;
  const indentedParts = splitReply(indentedReply);
  assert.equal(indentedParts.length, 2);
  assert.equal(indentedParts[0].includes('  indented continuation'), true);

  // Link reference definitions keep the reply whole so definitions resolve across all blocks.
  const withRefDef = `${'a'.repeat(1100)}\n\nSee [docs].\n\n${'b'.repeat(1100)}\n\n[docs]: https://kettu.sh`;
  assert.deepEqual(splitReply(withRefDef), [withRefDef]);

  // Streaming growth into the last block keeps earlier blocks' renderKeys rock-solid.
  const rows = new ConversationRows();
  const step1 = rows.build([{ id: 'r1', kind: 'assistant', text: '### 验证结果\n- 第一条\n- 第二条', createdAt: 1 }]);
  const step2 = rows.build([{ id: 'r1', kind: 'assistant', text: '### 验证结果\n- 第一条\n- 第二条补充', createdAt: 1 }]);
  assert.equal(step1[0].markdown[0].renderKey, step2[0].markdown[0].renderKey);
  assert.equal(step1[0].markdown[1].renderKey, step2[0].markdown[1].renderKey);
  assert.notEqual(step1[0].markdown[2].renderKey, step2[0].markdown[2].renderKey);
});
