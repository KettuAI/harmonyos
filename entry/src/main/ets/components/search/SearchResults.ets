// What a search finds, worked out once for each change of the words or of what the computers
// answered: Bots, sessions, projects, library items and settings, each newest first.

import { isProjectListed } from '@kettu/kit';
import type { ArtifactSummary, BotChat, BotView, HostSummary, SessionSummary } from '@kettu/kit';
import type { AppStore } from '../../state/AppStore';
import type { LiveProject, SearchHit, SearchRoutine } from '../../state/LiveSessions';
import { holdsWords } from '../../state/SearchCatalog';
import { fillIn } from '../../theme/HomeWords';
import { formatRoutineDateTime } from '../../theme/RoutineStrings';
import { searchWordsFor } from '../../theme/SearchWords';
import type { SearchWords } from '../../theme/SearchWords';
import type { AppLanguage } from '../../theme/Strings';
import { settingEntries } from './SearchSettings';
import type { SettingEntry } from './SearchSettings';

export type SearchScope = 'all' | 'sessions' | 'bots' | 'projects' | 'library' | 'settings';
export const searchScopes: SearchScope[] = ['all', 'sessions', 'bots', 'projects', 'library', 'settings'];

export type FoundKind = 'bot' | 'session' | 'project' | 'artifact' | 'routine' | 'setting';

/** One row, whatever it is: its title, the line under it and what a tap opens. */
export class Found {
  readonly kind: FoundKind;
  readonly id: string;
  readonly hostId: string;
  title: string = '';
  /** The gray line under the title. */
  note: string = '';
  /** What a conversation says around the words, in quotes instead of the note. */
  said: string = '';
  /** The computer named after the note. */
  host: HostSummary | undefined = undefined;
  at: number = 0;
  /** When it comes next, instead of when it last changed. */
  when: string = '';
  icon: string = '';
  agentId: string = '';
  /** The words may be in the note as well as in the title. */
  markNote: boolean = false;
  /** The message a tap opens the conversation at. */
  entryId: string = '';
  chatId: string = '';
  path: string = '';
  bot: BotView | undefined = undefined;
  artifact: ArtifactSummary | undefined = undefined;
  setting: SettingEntry | undefined = undefined;

  constructor(kind: FoundKind, hostId: string, id: string) {
    this.kind = kind;
    this.hostId = hostId;
    this.id = id;
  }

  key(): string {
    return [this.kind, this.hostId, this.id, this.title, this.note, this.said, this.host?.name ?? '', this.at, this.when,
      this.agentId].join('\n');
  }
}

export class SearchSources {
  routines: SearchRoutine[] = [];
  /** What each computer found in its conversations, by session. */
  said: Map<string, SearchHit> = new Map();
}

function fullId(hostId: string, id: string): string {
  return id.startsWith(hostId + '/') ? id : `${hostId}/${id}`;
}

function newestFirst(list: Found[]): Found[] {
  // A name that matches says more than a line in a conversation.
  return list.sort((a: Found, b: Found): number => {
    const named = (a.said.length > 0 ? 1 : 0) - (b.said.length > 0 ? 1 : 0);
    return named !== 0 ? named : b.at - a.at;
  });
}

export class SearchResults {
  bots: Found[] = [];
  sessions: Found[] = [];
  projects: Found[] = [];
  library: Found[] = [];
  settings: Found[] = [];

  of(scope: SearchScope): Found[] {
    switch (scope) {
      case 'bots': return this.bots;
      case 'sessions': return this.sessions;
      case 'projects': return this.projects;
      case 'library': return this.library;
      case 'settings': return this.settings;
      default: return this.bots.concat(this.sessions, this.projects, this.library, this.settings);
    }
  }

  count(scope: SearchScope): number {
    return this.of(scope).length;
  }
}

/** Reads the store for Search, which looks through every computer whichever one Home shows. */
export class SearchReader {
  private readonly store: AppStore;
  private readonly lang: AppLanguage;
  private readonly words: SearchWords;

  constructor(store: AppStore, lang: AppLanguage) {
    this.store = store;
    this.lang = lang;
    this.words = searchWordsFor(lang);
  }

  /** The user's sessions, and each work session of a Bot that its project lists. */
  private listed(): SessionSummary[] {
    const shown = this.store.shownProjectBotIds();
    const work = this.store.botSessions.filter((s: SessionSummary): boolean =>
      s.origin === 'bot_work' && s.archivedAt === undefined && isProjectListed(s, shown));
    return this.store.sessions.filter((s: SessionSummary): boolean => s.archivedAt === undefined).concat(work);
  }

  session(s: SessionSummary): Found {
    const row = new Found('session', s.hostId, fullId(s.hostId, s.id));
    row.title = s.title;
    row.note = s.scratch === true || s.projectPath.length === 0 ? this.words.noProject
      : this.store.projectNameFor(s.hostId, s.projectPath);
    if (this.store.hosts.length > 1) row.host = this.store.hostById(s.hostId);
    row.at = s.updatedAt;
    row.agentId = s.agentId;
    return row;
  }

  private kindName(artifact: ArtifactSummary): string {
    switch (artifact.kind) {
      case 'document': return this.words.document;
      case 'slides': return this.words.slides;
      case 'sheet': return this.words.sheet;
      case 'canvas': return this.words.canvas;
      default: return this.words.page;
    }
  }

  artifact(artifact: ArtifactSummary): Found {
    const row = new Found('artifact', artifact.hostId, artifact.id);
    row.title = artifact.title;
    row.note = artifact.scratch === true || artifact.project.length === 0 ? this.kindName(artifact)
      : `${this.kindName(artifact)} · ${artifact.project.split('/').pop() ?? artifact.project}`;
    row.at = artifact.updatedAt;
    row.icon = artifact.kind === 'page' ? 'globe' : artifact.kind === 'canvas' ? 'artifacts' : 'doc';
    row.artifact = artifact;
    return row;
  }

  routine(routine: SearchRoutine): Found {
    const row = new Found('routine', routine.hostId, routine.id);
    row.title = routine.name;
    row.note = fillIn(this.words.routine, this.store.hostById(routine.hostId)?.name ?? '');
    row.icon = 'routines';
    if (routine.nextRunAt !== undefined) row.when = formatRoutineDateTime(routine.nextRunAt, this.lang);
    return row;
  }

  /** The latest sessions, for before anything was opened from Search. */
  latest(count: number): Found[] {
    return this.listed().sort((a: SessionSummary, b: SessionSummary): number => b.updatedAt - a.updatedAt)
      .slice(0, count).map((s: SessionSummary): Found => this.session(s));
  }

  private bot(bot: BotView): Found {
    const row = new Found('bot', bot.hostId, bot.id);
    row.title = bot.name;
    row.host = this.store.hostById(bot.hostId);
    row.at = bot.lastWorkAt ?? bot.updatedAt;
    row.bot = bot;
    return row;
  }

  private foundBots(query: string, sources: SearchSources): Found[] {
    const out: Found[] = [];
    for (const bot of this.store.bots) {
      if (holdsWords(bot.name, query) || holdsWords(bot.handle, query)) {
        out.push(this.bot(bot));
        continue;
      }
      for (const chat of this.chats(bot)) {
        const hit = chat.sessionId === undefined ? undefined : sources.said.get(fullId(bot.hostId, chat.sessionId));
        if (hit === undefined) continue;
        const row = this.bot(bot);
        row.chatId = chat.id;
        row.said = hit.snippet;
        row.entryId = hit.entryId;
        out.push(row);
        break;
      }
    }
    return newestFirst(out);
  }

  private chats(bot: BotView): ChatPlace[] {
    const out: ChatPlace[] = (bot.chats ?? []).map((c: BotChat): ChatPlace => {
      const place: ChatPlace = { id: c.id, sessionId: c.sessionId };
      return place;
    });
    out.push({ id: 'main', sessionId: bot.mainSessionId });
    return out;
  }

  private foundProjects(query: string): Found[] {
    const out: Found[] = [];
    for (const host of this.store.hosts) {
      const known: LiveProject[] = this.store.hostProjectsByHost[host.id] ?? [];
      for (const project of known) {
        if (!holdsWords(project.name, query)) continue;
        const row = new Found('project', host.id, project.path);
        row.title = project.name;
        row.note = host.name;
        row.path = project.path;
        row.icon = 'folder';
        out.push(row);
      }
    }
    return out;
  }

  find(query: string, sources: SearchSources): SearchResults {
    const out = new SearchResults();
    if (query.length === 0) return out;
    out.bots = this.foundBots(query, sources);
    const sessions: Found[] = [];
    for (const s of this.listed()) {
      const row = this.session(s);
      if (!holdsWords(s.title, query)) {
        const hit = sources.said.get(row.id);
        if (hit === undefined) continue;
        row.said = hit.snippet;
        row.entryId = hit.entryId;
      }
      sessions.push(row);
    }
    out.sessions = newestFirst(sessions);
    out.projects = this.foundProjects(query);
    const artifacts = this.store.artifacts.filter((a: ArtifactSummary): boolean =>
      a.deletedAt === undefined && holdsWords(a.title, query))
      .map((a: ArtifactSummary): Found => this.artifact(a));
    out.library = newestFirst(artifacts).concat(sources.routines
      .filter((r: SearchRoutine): boolean => holdsWords(r.name, query))
      .map((r: SearchRoutine): Found => this.routine(r)));
    out.settings = settingEntries(this.lang, this.store.hosts)
      .filter((e: SettingEntry): boolean => holdsWords(e.title, query) || holdsWords(e.detail, query))
      .map((e: SettingEntry): Found => {
        const row = new Found('setting', e.host?.id ?? '', e.id);
        row.title = e.title;
        row.icon = e.icon;
        row.host = e.host;
        if (e.host === undefined) {
          // What it is about says why it was found, when its name does not.
          row.markNote = !holdsWords(e.title, query);
          row.note = row.markNote ? e.detail : this.words.thisPhone;
        }
        row.setting = e;
        return row;
      });
    return out;
  }
}

interface ChatPlace {
  id: string;
  sessionId: string | undefined;
}
