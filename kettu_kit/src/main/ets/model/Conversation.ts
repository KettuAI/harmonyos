import type { AttachmentRecord, PlanStep, ThreadEntry, ToolKind } from './DomainModels';
import { parseMarkdown, splitReply } from './Markdown';
import type { MarkdownBlock } from './Markdown';
import { stripBotContextPreamble } from './SessionSanitizer';

export interface ConversationRow {
  id: string;
  revision?: number;
  entries: ThreadEntry[];
  work: boolean;
  markdown?: MarkdownBlock[];
}

export interface WorkPart {
  kind: ToolKind;
  count: number;
}

export function workKind(entry: ThreadEntry): ToolKind {
  if (entry.kind === 'thought' || entry.kind === 'memory') return 'think';
  return entry.tool?.category ?? 'other';
}

function groupable(entry: ThreadEntry): boolean {
  if (entry.kind === 'tool') return entry.workflowSuggestionId === undefined;
  if (entry.kind === 'thought') return true;
  if (entry.kind === 'memory') return entry.memoryWrite?.layer !== 'global';
  return false;
}

interface ReplyPart {
  text: string;
  markdown: MarkdownBlock[];
}

interface ParsedReply {
  text: string;
  parts: ReplyPart[];
}

export class ConversationRows {
  private replies: Map<string, ParsedReply> = new Map();
  private previous: Map<string, ConversationRow> = new Map();
  private revision: number = 0;

  build(entries: ThreadEntry[]): ConversationRow[] {
    const rows: ConversationRow[] = [];
    const replies = new Map<string, ParsedReply>();
    let work: ConversationRow | undefined;
    for (const entry of entries) {
      if (entry.kind === 'plan') continue;
      if (groupable(entry)) {
        if (work === undefined) {
          work = { id: `work:${entry.id}`, work: true, entries: [] };
          rows.push(work);
        }
        work.entries.push(entry);
        continue;
      }
      work = undefined;
      const id = entry.renderId ?? entry.id;
      if (entry.kind === 'assistant' && entry.text) {
        const cached = this.replies.get(id);
        const reply: ParsedReply = cached?.text === entry.text ? cached : {
          text: entry.text,
          parts: splitReply(entry.text).map((text: string, index: number): ReplyPart => {
            const part = cached?.parts[index];
            return part?.text === text ? part : { text, markdown: parseMarkdown(text) };
          }),
        };
        replies.set(id, reply);
        for (let index = 0; index < reply.parts.length; index++) {
          const rowId = index === 0 ? id : `${id}#${index + 1}`;
          const old = this.previous.get(rowId);
          const markdown = reply.parts[index].markdown;
          rows.push(old?.entries[0] === entry && old.markdown === markdown ? old :
            { id: rowId, work: false, entries: [entry], markdown });
        }
      } else {
        if (entry.kind === 'compaction' && rows[rows.length - 1]?.entries[0].kind === 'compaction') rows.pop();
        let markdown: MarkdownBlock[] | undefined;
        if (entry.kind === 'user') {
          const prior = this.previous.get(id);
          markdown = prior?.entries[0] === entry ? prior.markdown : parseMarkdown(stripBotContextPreamble(entry.text ?? ''));
        }
        rows.push({ id, work: false, entries: [entry], markdown });
      }
    }
    const previous = new Map<string, ConversationRow>();
    for (const row of rows) {
      const old = this.previous.get(row.id);
      previous.set(row.id, row);
      if (row === old) continue;
      if (old === undefined) {
        row.revision = ++this.revision;
        continue;
      }
      if (row.entries.length === old.entries.length &&
        row.entries.every((entry: ThreadEntry, index: number): boolean => entry === old.entries[index])) {
        row.revision = old.revision;
        continue;
      }
      const imageSources = row.entries[0].images ?? [];
      const oldImages = old?.entries[0].images ?? [];
      const attachments = row.entries[0].attachments ?? [];
      const oldAttachments = old?.entries[0].attachments ?? [];
      const sameReply = row.markdown !== undefined && row.markdown === old.markdown &&
        row.entries[0].kind === old.entries[0].kind && row.entries[0].steered === old.entries[0].steered &&
        attachments.length === oldAttachments.length && attachments.every((attachment: AttachmentRecord, index: number): boolean =>
          attachment.id === oldAttachments[index].id && attachment.name === oldAttachments[index].name) &&
        imageSources.length === oldImages.length && imageSources.every((image: string, index: number): boolean => image === oldImages[index]);
      // ArkUI V1 needs a changed key for replaced content and stable keys for untouched rows.
      row.revision = sameReply ? old.revision : ++this.revision;
    }
    this.previous = previous;
    this.replies = replies;
    return rows;
  }
}

interface TimedTool {
  started: number;
  finished?: number;
  observed: boolean;
}

export class ToolTimes {
  private tools: Map<string, TimedTool> = new Map();
  private sessionId: string = '';

  update(sessionId: string, entries: ThreadEntry[], now: number): void {
    const first = this.sessionId !== sessionId;
    if (first) {
      this.tools.clear();
      this.sessionId = sessionId;
    }
    const seen = new Set<string>();
    for (const entry of entries) {
      const status = entry.tool?.status;
      if (status === undefined) continue;
      seen.add(entry.id);
      const prior = this.tools.get(entry.id);
      if (status === 'running') {
        if (prior === undefined) this.tools.set(entry.id, { started: now, observed: !first });
      } else if (prior !== undefined && prior.finished === undefined) {
        prior.finished = now;
      }
    }
    for (const id of this.tools.keys()) {
      if (!seen.has(id)) this.tools.delete(id);
    }
  }

  start(id: string): number | undefined {
    const tool = this.tools.get(id);
    return tool?.observed === true && tool.finished === undefined ? tool.started : undefined;
  }

  duration(id: string): number | undefined {
    const tool = this.tools.get(id);
    return tool?.observed === true && tool.finished !== undefined ? tool.finished - tool.started : undefined;
  }
}

export function workParts(entries: ThreadEntry[]): WorkPart[] {
  const parts: WorkPart[] = [];
  const counts: Map<ToolKind, number> = new Map();
  for (const entry of entries) {
    if (entry.tool?.status !== 'done') continue;
    const kind = workKind(entry);
    const target: ToolKind = kind === 'delete' || kind === 'move' ? 'edit' : kind;
    counts.set(target, (counts.get(target) ?? 0) + 1);
  }
  const order: ToolKind[] = ['edit', 'read', 'search', 'execute', 'fetch', 'other', 'think'];
  for (const kind of order) {
    const count = counts.get(kind);
    if (count !== undefined) parts.push({ kind, count });
  }
  return parts;
}

export function elapsed(ms: number, chinese: boolean): string {
  const seconds = Math.floor(Math.max(0, ms) / 1000);
  const hours = Math.floor(seconds / 3600);
  const minutes = Math.floor(seconds / 60) % 60;
  const remainder = seconds % 60;
  const sep = chinese ? '' : ' ';
  if (hours > 0) return `${hours}${chinese ? '小时' : 'h'}${minutes > 0 ? `${sep}${minutes}${chinese ? '分钟' : 'm'}` : ''}`;
  if (minutes > 0) return `${minutes}${chinese ? '分钟' : 'm'}${remainder > 0 ? `${sep}${remainder}${chinese ? '秒' : 's'}` : ''}`;
  return `${remainder}${chinese ? '秒' : 's'}`;
}

export function stepTime(ms: number, chinese: boolean): string {
  if (ms < 1000) return `${Math.max(0, Math.round(ms))}ms`;
  if (ms < 9950) return `${(ms / 1000).toFixed(1)}s`;
  return elapsed(Math.round(ms / 1000) * 1000, chinese);
}

export function currentPlanStep(steps: PlanStep[]): number {
  const active = steps.findIndex((step: PlanStep): boolean => step.status === 'in_progress');
  if (active >= 0) return active;
  const next = steps.findIndex((step: PlanStep): boolean => step.status === 'pending');
  return next >= 0 ? next : steps.length - 1;
}
