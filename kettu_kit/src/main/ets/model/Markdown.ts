import { sanitizeSessionText } from './SessionSanitizer';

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

function parseSpans(text: string): MarkdownSpan[] {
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

export function markdownSpans(text: string): MarkdownSpan[] {
  return parseSpans(sanitizeSessionText(text, true));
}

function sanitizeBlockLines(rawLines: string[], allowTrailingIncomplete: boolean): string[] {
  const cleaned: string[] = [];
  for (let index = 0; index < rawLines.length; index++) {
    const raw = rawLines[index];
    const next = sanitizeSessionText(raw, allowTrailingIncomplete && index === rawLines.length - 1);
    if (raw.includes('\uE200') && raw.trim().length > 0 && next.trim().length === 0) continue;
    cleaned.push(next);
  }
  return cleaned;
}

function tableCells(line: string, allowTrailingIncomplete: boolean): MarkdownSpan[][] {
  const cleaned = sanitizeSessionText(line, allowTrailingIncomplete);
  return cleaned.trim().replace(/^\||\|$/g, '').split(/(?<!\\)\|/).map((cell: string): MarkdownSpan[] =>
    parseSpans(cell.trim().replace(/\\\|/g, '|')));
}

const FENCE = /^\s{0,3}(`{3,}|~{3,})\s*([^\s`~]*)/;
const TABLE_RULE = /^\s*\|?\s*:?-{3,}:?\s*(?:\|\s*:?-{3,}:?\s*)+\|?\s*$/;
const LIST = /^(\s*)([-+*]|\d+[.)])\s+(?:\[([ xX])\]\s+)?(.*)$/;

export function parseMarkdown(value: string): MarkdownBlock[] {
  const lines = value.replace(/\r\n?/g, '\n').split('\n');
  const blocks: MarkdownBlock[] = [];
  const paragraph: string[] = [];
  const flush = (atEnd: boolean): void => {
    if (paragraph.length === 0) return;
    const cleaned = sanitizeBlockLines(paragraph, atEnd);
    paragraph.length = 0;
    if (cleaned.length === 0) return;
    blocks.push({ kind: 'paragraph', spans: parseSpans(cleaned.join('\n')) });
  };
  for (let index = 0; index < lines.length; index++) {
    const line = lines[index];
    const fence = FENCE.exec(line);
    const heading = /^\s{0,3}(#{1,6})\s+(.*)$/.exec(line);
    const list = LIST.exec(line);
    if (line.trim().length === 0) {
      flush(false);
    } else if (fence !== null) {
      flush(false);
      const body: string[] = [];
      const end = new RegExp(`^\\s{0,3}${fence[1][0]}{${fence[1].length},}\\s*$`);
      while (++index < lines.length && !end.test(lines[index])) body.push(lines[index]);
      blocks.push({ kind: 'code', spans: [], code: body.join('\n'), language: fence[2] });
    } else if (heading !== null) {
      flush(false);
      const rawHeading = heading[2].replace(/\s+#+$/, '');
      const cleaned = sanitizeSessionText(rawHeading, index === lines.length - 1);
      if (!(rawHeading.includes('\uE200') && rawHeading.trim().length > 0 && cleaned.trim().length === 0)) {
        blocks.push({ kind: 'heading', level: heading[1].length, spans: parseSpans(cleaned) });
      }
    } else if (/^\s{0,3}(?:(?:\*\s*){3,}|(?:-\s*){3,}|(?:_\s*){3,})$/.test(line)) {
      flush(false);
      blocks.push({ kind: 'rule', spans: [] });
    } else if (list !== null) {
      flush(false);
      const marker = list[3] !== undefined ? (list[3] === ' ' ? '☐' : '☑') : /^\d/.test(list[2]) ? list[2] : '•';
      const cleaned = sanitizeSessionText(list[4], index === lines.length - 1);
      blocks.push({ kind: 'list', marker, level: Math.min(5, Math.floor(list[1].length / 2)), spans: parseSpans(cleaned) });
    } else if (/^\s{0,3}>/.test(line)) {
      flush(false);
      const quote: string[] = [line.replace(/^\s{0,3}>\s?/, '')];
      while (index + 1 < lines.length && /^\s{0,3}>/.test(lines[index + 1])) {
        quote.push(lines[++index].replace(/^\s{0,3}>\s?/, ''));
      }
      const cleaned = sanitizeBlockLines(quote, index === lines.length - 1);
      if (cleaned.length > 0) {
        blocks.push({ kind: 'quote', spans: parseSpans(cleaned.join('\n')) });
      }
    } else if (line.includes('|') && index + 1 < lines.length && TABLE_RULE.test(lines[index + 1])) {
      flush(false);
      const rows = [tableCells(line, false)];
      index++;
      while (index + 1 < lines.length && lines[index + 1].trim().length > 0 && lines[index + 1].includes('|')) {
        index++;
        rows.push(tableCells(lines[index], index === lines.length - 1));
      }
      blocks.push({ kind: 'table', spans: [], rows });
    } else {
      paragraph.push(line);
    }
  }
  flush(true);
  return blocks;
}

export function splitReply(text: string): string[] {
  if (text.length < 2048) return [text];
  const parts: string[] = [];
  let start = 0;
  let fence = '';
  let math = false;
  for (let from = 0; from <= text.length;) {
    const newline = text.indexOf('\n', from);
    const end = newline < 0 ? text.length : newline;
    const line = text.slice(from, end);
    const marker = FENCE.exec(line)?.[1];
    if (marker !== undefined) {
      if (fence.length === 0) fence = marker;
      else if (marker[0] === fence[0] && marker.length >= fence.length && /^[ \t]*[`~]+[ \t]*$/.test(line)) fence = '';
    }
    const trimmed = line.trim();
    if (trimmed === '$$' && fence.length === 0) math = !math;
    if (from - 1 - start >= 1024 && trimmed.length === 0 && fence.length === 0 && !math) {
      parts.push(text.slice(start, from - 1));
      start = end + 1;
    } else if (start === from && line.length === 0) {
      start = end + 1;
    }
    from = end + 1;
  }
  if (start < text.length) parts.push(text.slice(start));
  return parts.length > 0 ? parts : [text];
}
