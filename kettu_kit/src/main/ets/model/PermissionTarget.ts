// What a permission request is about, for every place that shows one: the command, the file, the
// address or the tool with its input, exactly as the computer sent it. What the agent says about the
// call (its description) and the paths in `locations` are never shown as the command, and a request
// whose command, file or address did not arrive says so.

import type { McpToolRef, PermissionRequest, ToolInputDigest, ToolKind } from './DomainModels';

export type PermissionTargetKind = 'command' | 'path' | 'url' | 'tool';

export interface PermissionTarget {
  kind: PermissionTargetKind;
  /** The whole command, the files a line each, the address, or the tool's name. Empty when `missing`. */
  text: string;
  /** The rest of what the computer sent with the call, such as a tool's input. */
  detail: string;
  /** The computer sent no command, file or address. */
  missing: boolean;
  /** The computer sent nothing with the call of a tool, not even an empty input. */
  inputMissing: boolean;
  /** How long the input is that the computer left out. */
  digest?: ToolInputDigest;
}

/** A text cut for a preview; `cut` when anything of it is not in `text`. */
export interface TextPreview {
  text: string;
  cut: boolean;
  lines: number;
  characters: number;
}

/** What a request says beside its target: why the computer asks, and the agent's own words. */
export interface PermissionNotes {
  /** The title of a call whose target is missing, which is all there is to tell it by. */
  title: string;
  reason: string;
  agentWords: string;
}

export const TARGET_PREVIEW_LINES: number = 6;
export const TARGET_PREVIEW_CHARS: number = 280;
/** A one-line text longer than this is cut before the screen cuts it. */
export const TARGET_LINE_CHARS: number = 400;
/** What an input may hold beside a command without saying more about what runs. */
const COMMAND_FIELDS: string[] = ['command', 'cmd', 'description', 'command_description'];
const LINE_MARK: string = ' ⏎ ';

function parseInputObject(input: string): Record<string, unknown> | null {
  const trimmed = input.trim();
  if (!trimmed.startsWith('{') || !trimmed.endsWith('}')) return null;
  try {
    const parsed: unknown = JSON.parse(trimmed);
    if (typeof parsed === 'object' && parsed !== null && !Array.isArray(parsed)) {
      return parsed as Record<string, unknown>;
    }
  } catch {
    // A shell command may start with a brace as well.
  }
  return null;
}

function hasText(value: string | undefined): value is string {
  return value !== undefined && value.trim().length > 0;
}

/**
 * The command in a call's input, unchanged. A computer sends it as plain text; an object holds it in
 * `command` or `cmd`. Empty when there is none, such as for a tool's own JSON input.
 */
export function commandOfInput(input: string): string {
  const parsed = parseInputObject(input);
  if (parsed === null) return input.trim().length > 0 ? input : '';
  const keys = ['command', 'cmd'];
  for (let i = 0; i < keys.length; i++) {
    const value = parsed[keys[i]];
    if (typeof value === 'string' && value.trim().length > 0) return value;
    if (Array.isArray(value) && value.length > 0 && value.every((part: unknown): boolean => typeof part === 'string')) {
      return value.join(' ');
    }
  }
  return '';
}

/** The MCP tool a call's title names, or undefined for any other title. */
export function mcpToolOfTitle(title: string): McpToolRef | undefined {
  const name = title.trim().replace(/^run\s+/i, '');
  const claude = /^mcp__(\S+?)__(\S+)$/.exec(name);
  if (claude !== null) return { server: claude[1], tool: claude[2] };
  const kettu = /^kettu(?:\s*[:：]\s*|[_./])([a-z0-9_]+)$/.exec(name);
  if (kettu !== null) return { server: 'kettu', tool: kettu[1] };
  const flat = /^mcp_([^_\s]+)_(\S+)$/.exec(name);
  if (flat !== null) return { server: flat[1], tool: flat[2] };
  return undefined;
}

/** The command of a permission request; undefined when it runs none or the computer sent none. */
export function permissionCommandOf(
  toolKind: ToolKind | undefined,
  title: string,
  input: string,
  mcpTool?: McpToolRef,
): string | undefined {
  if (toolKind !== 'execute' || mcpTool !== undefined || mcpToolOfTitle(title) !== undefined) return undefined;
  const command = commandOfInput(input);
  return command.length > 0 ? command : undefined;
}

function relativePath(path: string, folder?: string): string {
  const trimmed = path.trim();
  if (folder === undefined) return trimmed;
  const root = folder.replace(/[\\/]+$/, '');
  if (root.length > 0 && (trimmed.startsWith(`${root}/`) || trimmed.startsWith(`${root}\\`))) {
    return trimmed.substring(root.length + 1);
  }
  return trimmed;
}

function stringField(input: Record<string, unknown> | null, keys: string[]): string {
  if (input === null) return '';
  for (let i = 0; i < keys.length; i++) {
    const value = input[keys[i]];
    if (typeof value === 'string' && value.trim().length > 0) return value;
  }
  return '';
}

function pathsOf(permission: PermissionRequest, input: Record<string, unknown> | null, folder?: string): string[] {
  const all: string[] = (permission.locationPaths ?? []).slice();
  if (permission.filePath !== undefined) all.push(permission.filePath);
  const diffs = permission.diffs ?? (permission.diff !== undefined ? [permission.diff] : []);
  for (let i = 0; i < diffs.length; i++) all.push(diffs[i].path);
  const out: string[] = [];
  for (let i = 0; i < all.length; i++) {
    const path = relativePath(all[i], folder);
    if (path.length > 0 && !out.includes(path)) out.push(path);
  }
  if (out.length === 0) {
    const named = stringField(input, ['file_path', 'path', 'notebook_path']);
    if (named.length > 0) out.push(relativePath(named, folder));
  }
  return out;
}

function targetOf(
  permission: PermissionRequest,
  kind: PermissionTargetKind,
  text: string,
  detail: string,
): PermissionTarget {
  const missing = text.trim().length === 0;
  return { kind, text: missing ? '' : text, detail, missing, inputMissing: false, digest: permission.rawInputDigest };
}

export function permissionTarget(permission: PermissionRequest, folder?: string): PermissionTarget {
  const raw = permission.rawInput ?? '';
  const mcp = permission.mcpTool ?? mcpToolOfTitle(permission.title);
  if (mcp !== undefined) {
    const target = targetOf(permission, 'tool', `${mcp.server}: ${mcp.tool}`, raw);
    target.inputMissing = raw.trim().length === 0;
    return target;
  }
  const input = parseInputObject(raw);
  switch (permission.toolKind) {
    case 'execute': {
      const command = hasText(permission.command) ? permission.command : commandOfInput(raw);
      // A tool of another sort that the agent files under commands: its name and its input.
      if (command.length === 0 && input !== null && permission.title.trim().length > 0) {
        return targetOf(permission, 'tool', permission.title, raw);
      }
      const more = input !== null && Object.keys(input).some((key: string): boolean => !COMMAND_FIELDS.includes(key));
      return targetOf(permission, 'command', command, more ? raw : '');
    }
    case 'edit':
    case 'delete':
    case 'move':
    case 'read': {
      const paths = pathsOf(permission, input, folder);
      return targetOf(permission, 'path', paths.join('\n'), paths.length === 0 ? raw : '');
    }
    case 'fetch': {
      const url = input !== null ? stringField(input, ['url', 'uri']) : raw;
      // An object can hold more than the address, such as what is sent there.
      const more = input !== null && (url.length === 0 || Object.keys(input).length > 1);
      return targetOf(permission, 'url', url, more ? raw : '');
    }
    default: {
      const title = permission.title.trim();
      const paths = pathsOf(permission, input, folder).join('\n');
      const detail = raw.trim().length > 0 ? raw : paths;
      if (title.length === 0) return targetOf(permission, 'tool', detail, '');
      return targetOf(permission, 'tool', title, detail === title ? '' : detail);
    }
  }
}

export function permissionNotes(permission: PermissionRequest, target: PermissionTarget): PermissionNotes {
  const reason = (permission.reason ?? '').trim();
  const words = (permission.description ?? '').trim() || (permission.questionText ?? '').trim();
  const shown = target.text.trim();
  const title = target.missing ? permission.title.trim() : '';
  return {
    title: title === words ? '' : title,
    reason: reason === shown ? '' : reason,
    agentWords: words === shown || words === reason ? '' : words,
  };
}

/** Cuts a text by lines and characters, so a preview always knows whether something is left out. */
export function previewText(
  text: string,
  maxLines: number = TARGET_PREVIEW_LINES,
  maxChars: number = TARGET_PREVIEW_CHARS,
): TextPreview {
  const lines = text.split('\n');
  let shown = lines.slice(0, maxLines).join('\n');
  let cut = lines.length > maxLines;
  if (shown.length > maxChars) {
    shown = shown.substring(0, maxChars);
    // Half of a surrogate pair draws as a broken character.
    const last = shown.charCodeAt(shown.length - 1);
    if (last >= 0xd800 && last <= 0xdbff) shown = shown.substring(0, shown.length - 1);
    cut = true;
  }
  return { text: cut ? `${shown}…` : shown, cut, lines: lines.length, characters: text.length };
}

/**
 * A text on one line. More than one line starts with their number and shows the line breaks, and
 * comments before the first step of a command are left to the whole text.
 */
export function previewLine(text: string, zh: boolean, command: boolean = false): string {
  const lines = text.split('\n').map((line: string): string => line.replace(/\s+/g, ' ').trim())
    .filter((line: string): boolean => line.length > 0);
  if (lines.length === 0) return '';
  if (lines.length === 1) return previewText(lines[0], 1, TARGET_LINE_CHARS).text;
  let from = 0;
  if (command) {
    while (from < lines.length && lines[from].startsWith('#')) from++;
    if (from === lines.length) from = 0;
  }
  const count = zh ? `${lines.length} 行 · ` : `${lines.length} lines · `;
  return count + previewText(lines.slice(from).join(LINE_MARK), 1, TARGET_LINE_CHARS).text;
}

/** Says that the command, file or address did not arrive, and how long it is when that is known. */
export function missingTargetText(target: PermissionTarget, zh: boolean): string {
  const digest = target.digest;
  if (digest !== undefined) {
    const kb = Math.max(1, Math.round(digest.size / 1024));
    return zh
      ? `内容太长，电脑没有发来（${kb} KB，${digest.lines} 行）。请在电脑上查看。`
      : `Too long, so the computer did not send it (${kb} KB, ${digest.lines} ${digest.lines === 1 ? 'line' : 'lines'}). Read it on the computer.`;
  }
  switch (target.kind) {
    case 'command': return zh ? '电脑没有发来命令原文。' : 'The computer did not send the command.';
    case 'path': return zh ? '电脑没有发来文件路径。' : 'The computer did not send the file.';
    case 'url': return zh ? '电脑没有发来地址。' : 'The computer did not send the address.';
    default:
      if (target.inputMissing) return zh ? '电脑没有发来输入内容。' : 'The computer did not send the input.';
      return zh ? '电脑没有发来工具名称。' : 'The computer did not name the tool.';
  }
}

/** A target on one line, with a tool's input behind its name. */
export function permissionTargetLine(target: PermissionTarget, zh: boolean): string {
  if (target.missing) return missingTargetText(target, zh);
  if (target.kind === 'path') {
    const files = target.text.split('\n');
    if (files.length === 1) return previewText(files[0], 1, TARGET_LINE_CHARS).text;
    const count = zh ? `${files.length} 个文件 · ` : `${files.length} files · `;
    return count + previewText(files.join(zh ? '、' : ', '), 1, TARGET_LINE_CHARS).text;
  }
  const line = previewLine(target.text, zh, target.kind === 'command');
  if (target.inputMissing) return `${line} · ${missingTargetText(target, zh)}`;
  if (target.kind !== 'tool' || target.detail.trim().length === 0) return line;
  return `${line} · ${previewText(target.detail.replace(/\s+/g, ' ').trim(), 1, TARGET_LINE_CHARS).text}`;
}

/** Everything of a target as text, or that it is missing. */
export function permissionTargetText(target: PermissionTarget, zh: boolean): string {
  const main = target.missing ? missingTargetText(target, zh) : target.text;
  if (target.inputMissing) return `${main}\n${missingTargetText(target, zh)}`;
  return target.detail.trim().length > 0 ? `${main}\n${target.detail}` : main;
}

/** The line that names a request: what the call does and to what. */
export function permissionHeadline(permission: PermissionRequest, folder: string, zh: boolean): string {
  const target = permissionTarget(permission, folder);
  const line = permissionTargetLine(target, zh);
  if (target.kind === 'tool') return line;
  const gap = target.missing ? (zh ? '：' : ': ') : ' ';
  switch (permission.toolKind) {
    case 'execute': return `${zh ? '运行' : 'Run'}${gap}${line}`;
    case 'edit': return `${zh ? '编辑' : 'Edit'}${gap}${line}`;
    case 'delete': return `${zh ? '删除' : 'Delete'}${gap}${line}`;
    case 'move': return `${zh ? '移动' : 'Move'}${gap}${line}`;
    case 'read': return `${zh ? '读取' : 'Read'}${gap}${line}`;
    default: return `${zh ? '访问' : 'Fetch'}${gap}${line}`;
  }
}

/** A notification's texts, and whether it shows everything an answer from it would allow. */
export interface PermissionNotice {
  body: string;
  expanded: string;
  whole: boolean;
}

const NOTICE_LINES: number = 8;
const NOTICE_CHARS: number = 400;

export function permissionNotice(permission: PermissionRequest, folder: string, zh: boolean): PermissionNotice {
  const target = permissionTarget(permission, folder);
  const all = previewText(permissionTargetText(target, zh), NOTICE_LINES, NOTICE_CHARS);
  const notes = permissionNotes(permission, target);
  const parts: string[] = [all.text];
  if (all.cut) {
    parts.push(zh ? `还有内容没有显示（共 ${all.lines} 行），打开可看全文。` : `More is not shown (${all.lines} lines in all). Open to read it.`);
  }
  if (notes.title.length > 0) parts.push(requestTitleText(notes.title, zh));
  if (notes.agentWords.length > 0) parts.push(agentWordsText(notes.agentWords, zh));
  return {
    body: permissionHeadline(permission, folder, zh),
    expanded: parts.join('\n'),
    whole: !target.missing && !target.inputMissing && !all.cut,
  };
}

/** The title of a call that came without its command, file or address. */
export function requestTitleText(title: string, zh: boolean): string {
  return zh ? `请求的标题：${title}` : `Title of the request: ${title}`;
}

/** The agent's description, marked as its own words. */
export function agentWordsText(words: string, zh: boolean): string {
  return zh ? `智能体的说明：${words}` : `The agent says: ${words}`;
}
