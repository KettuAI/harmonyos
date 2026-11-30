export type MarkdownStyle = 'plain' | 'code' | 'strong' | 'emphasis' | 'strike' | 'link';

export interface MarkdownSpan {
  text: string;
  style: MarkdownStyle;
  url?: string;
}

export interface MarkdownBlock {
  kind: 'paragraph' | 'heading' | 'list' | 'quote' | 'code' | 'table' | 'rule';
  spans: MarkdownSpan[];
  marker?: string;
  level?: number;
  code?: string;
  language?: string;
  rows?: MarkdownSpan[][][];
}

export function markdownSpans(text: string): MarkdownSpan[] {
  const spans: MarkdownSpan[] = [];
  const tokens = /(`+)([^`\n]+)\1|\[([^\]\n]+)\]\(((?:https?:\/\/|mailto:)[^\s)]+)\)|(\*\*|__|~~|\*|_)([^\n]+?)\5|\\([\\`*_[\]~])/g;
  let cursor = 0;
  let match = tokens.exec(text);
  while (match !== null) {
    if (match.index > cursor) spans.push({ text: text.slice(cursor, match.index), style: 'plain' });
    if (match[1] !== undefined) spans.push({ text: match[2], style: 'code' });
    else if (match[3] !== undefined) spans.push({ text: match[3], style: 'link', url: match[4] });
    else if (match[7] !== undefined) spans.push({ text: match[7], style: 'plain' });
    else spans.push({ text: match[6], style: match[5] === '~~' ? 'strike' :
      match[5].length === 2 ? 'strong' : 'emphasis' });
    cursor = match.index + match[0].length;
    match = tokens.exec(text);
  }
  if (cursor < text.length) spans.push({ text: text.slice(cursor), style: 'plain' });
  return spans;
}

function tableCells(line: string): MarkdownSpan[][] {
  return line.trim().replace(/^\||\|$/g, '').split(/(?<!\\)\|/).map((cell: string): MarkdownSpan[] =>
    markdownSpans(cell.trim().replace(/\\\|/g, '|')));
}

const FENCE = /^\s{0,3}(`{3,}|~{3,})\s*([^\s`~]*)/;
const TABLE_RULE = /^\s*\|?\s*:?-{3,}:?\s*(?:\|\s*:?-{3,}:?\s*)+\|?\s*$/;
const LIST = /^(\s*)([-+*]|\d+[.)])\s+(?:\[([ xX])\]\s+)?(.*)$/;

export function parseMarkdown(value: string): MarkdownBlock[] {
  const lines = value.replace(/\r\n?/g, '\n').split('\n');
  const blocks: MarkdownBlock[] = [];
  const paragraph: string[] = [];
  const flush = (): void => {
    if (paragraph.length === 0) return;
    blocks.push({ kind: 'paragraph', spans: markdownSpans(paragraph.join('\n')) });
    paragraph.length = 0;
  };
  for (let index = 0; index < lines.length; index++) {
    const line = lines[index];
    const fence = FENCE.exec(line);
    const heading = /^\s{0,3}(#{1,6})\s+(.*)$/.exec(line);
    const list = LIST.exec(line);
    if (line.trim().length === 0) {
      flush();
    } else if (fence !== null) {
      flush();
      const body: string[] = [];
      const end = new RegExp(`^\\s{0,3}${fence[1][0]}{${fence[1].length},}\\s*$`);
      while (++index < lines.length && !end.test(lines[index])) body.push(lines[index]);
      blocks.push({ kind: 'code', spans: [], code: body.join('\n'), language: fence[2] });
    } else if (heading !== null) {
      flush();
      blocks.push({ kind: 'heading', level: heading[1].length, spans: markdownSpans(heading[2].replace(/\s+#+$/, '')) });
    } else if (/^\s{0,3}(?:(?:\*\s*){3,}|(?:-\s*){3,}|(?:_\s*){3,})$/.test(line)) {
      flush();
      blocks.push({ kind: 'rule', spans: [] });
    } else if (list !== null) {
      flush();
      const marker = list[3] !== undefined ? (list[3] === ' ' ? '☐' : '☑') : /^\d/.test(list[2]) ? list[2] : '•';
      blocks.push({ kind: 'list', marker, level: Math.min(5, Math.floor(list[1].length / 2)), spans: markdownSpans(list[4]) });
    } else if (/^\s{0,3}>/.test(line)) {
      flush();
      const quote: string[] = [line.replace(/^\s{0,3}>\s?/, '')];
      while (index + 1 < lines.length && /^\s{0,3}>/.test(lines[index + 1])) {
        quote.push(lines[++index].replace(/^\s{0,3}>\s?/, ''));
      }
      blocks.push({ kind: 'quote', spans: markdownSpans(quote.join('\n')) });
    } else if (line.includes('|') && index + 1 < lines.length && TABLE_RULE.test(lines[index + 1])) {
      flush();
      const rows = [tableCells(line)];
      index++;
      while (index + 1 < lines.length && lines[index + 1].trim().length > 0 && lines[index + 1].includes('|')) {
        rows.push(tableCells(lines[++index]));
      }
      blocks.push({ kind: 'table', spans: [], rows });
    } else {
      paragraph.push(line);
    }
  }
  flush();
  return blocks;
}

export function splitReply(text: string): string[] {
  if (text.length < 2048) return [text];
  const parts: string[] = [];
  let segment = '';
  let fence = '';
  let math = false;
  for (const line of text.split('\n')) {
    const marker = FENCE.exec(line)?.[1];
    if (marker !== undefined) {
      if (fence.length === 0) fence = marker;
      else if (marker[0] === fence[0] && marker.length >= fence.length && /^[ \t]*[`~]+[ \t]*$/.test(line)) fence = '';
    }
    if (line.trim() === '$$' && fence.length === 0) math = !math;
    if (segment.length >= 1024 && line.trim().length === 0 && fence.length === 0 && !math) {
      parts.push(segment);
      segment = '';
    } else {
      segment += (segment.length > 0 ? '\n' : '') + line;
    }
  }
  if (segment.length > 0) parts.push(segment);
  return parts.length > 0 ? parts : [text];
}
