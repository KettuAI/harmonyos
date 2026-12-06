// Pure external navigation stack planner & waiting-elsewhere count helper,
// ported 1:1 from Kettu for iOS ExternalNavigationPlan.swift.

import type { SessionOrigin } from './DomainModels';
import type { HomeProjectStyle } from './HomeDisplay';

export type ExternalNavTab = 'sessions' | 'artifacts' | 'routines' | 'usage';

export type ExternalNavRouteKind =
  | 'project'
  | 'no_project'
  | 'session'
  | 'task'
  | 'bot'
  | 'routine'
  | 'routine_run'
  | 'other';

export interface ExternalNavRoute {
  kind: ExternalNavRouteKind;
  hostId?: string;
  path?: string;
  sessionId?: string;
  taskId?: string;
  botId?: string;
  routineId?: string;
}

export interface ExternalSessionContext {
  hostId: string;
  sessionId: string;
  origin: SessionOrigin;
  projectPath?: string;
  scratch?: boolean;
  parentId?: string;
  taskId?: string;
  botId?: string;
  botHomeHostId?: string;
  routineId?: string;
  projectKnown?: boolean;
  botKnown?: boolean;
}

export interface ExternalNavigationKeepAction {
  kind: 'keep_current';
}

export interface ExternalNavigationReplaceAction {
  kind: 'replace';
  tab: ExternalNavTab;
  stack: ExternalNavRoute[];
  needsBackfill: boolean;
}

export type ExternalNavigationAction = ExternalNavigationKeepAction | ExternalNavigationReplaceAction;

export function externalRouteEquals(a: ExternalNavRoute | undefined, b: ExternalNavRoute | undefined): boolean {
  if (a === undefined && b === undefined) return true;
  if (a === undefined || b === undefined) return false;
  return a.kind === b.kind &&
    (a.hostId ?? '') === (b.hostId ?? '') &&
    (a.path ?? '') === (b.path ?? '') &&
    (a.sessionId ?? '') === (b.sessionId ?? '') &&
    (a.taskId ?? '') === (b.taskId ?? '') &&
    (a.botId ?? '') === (b.botId ?? '') &&
    (a.routineId ?? '') === (b.routineId ?? '');
}

interface DesiredTarget {
  tab: ExternalNavTab;
  parents: ExternalNavRoute[];
  leaf: ExternalNavRoute;
  needsBackfill: boolean;
}

function desiredSessionTarget(
  hostId: string,
  sessionId: string,
  context: ExternalSessionContext | undefined,
  hintRoutine: boolean,
  projectStyle: HomeProjectStyle = 'drilldown',
): DesiredTarget {
  if (context === undefined) {
    if (hintRoutine) {
      return {
        tab: 'sessions',
        parents: [],
        leaf: { kind: 'routine_run', hostId, sessionId },
        needsBackfill: true,
      };
    }
    return {
      tab: 'sessions',
      parents: [],
      leaf: { kind: 'session', hostId, sessionId },
      needsBackfill: true,
    };
  }

  const projectPath = context.projectPath ?? '';
  const scratch = context.scratch === true;
  const projectKnown = context.projectKnown === true;
  const botKnown = context.botKnown === true;

  if (context.origin === 'bot_main') {
    if (context.botId !== undefined && context.botId.length > 0 && botKnown) {
      const homeHostId = context.botHomeHostId ?? hostId;
      return {
        tab: 'sessions',
        parents: [],
        leaf: { kind: 'bot', hostId: homeHostId, botId: context.botId },
        needsBackfill: false,
      };
    }
    return {
      tab: 'sessions',
      parents: [],
      leaf: { kind: 'session', hostId, sessionId },
      needsBackfill: false,
    };
  }

  if (context.origin === 'bot_work') {
    const leaf: ExternalNavRoute = { kind: 'session', hostId, sessionId };
    if (context.botId !== undefined && context.botId.length > 0 && botKnown) {
      const homeHostId = context.botHomeHostId ?? hostId;
      return {
        tab: 'sessions',
        parents: [{ kind: 'bot', hostId: homeHostId, botId: context.botId }],
        leaf,
        needsBackfill: false,
      };
    }
    return { tab: 'sessions', parents: [], leaf, needsBackfill: false };
  }

  if (context.origin === 'routine') {
    const leaf: ExternalNavRoute = { kind: 'routine_run', hostId, sessionId };
    if (context.routineId !== undefined && context.routineId.length > 0) {
      return {
        tab: 'sessions',
        parents: [{ kind: 'routine', hostId, routineId: context.routineId }],
        leaf,
        needsBackfill: false,
      };
    }
    return { tab: 'sessions', parents: [], leaf, needsBackfill: true };
  }

  if (context.origin === 'task') {
    const leaf: ExternalNavRoute = { kind: 'session', hostId, sessionId };
    const parents: ExternalNavRoute[] = [];
    if (projectStyle !== 'tree' && !scratch && projectPath.length > 0 && projectKnown) {
      parents.push({ kind: 'project', hostId, path: projectPath });
    }
    if (context.taskId !== undefined && context.taskId.length > 0) {
      parents.push({ kind: 'task', hostId, taskId: context.taskId });
    }
    return { tab: 'sessions', parents, leaf, needsBackfill: false };
  }

  const leaf: ExternalNavRoute = { kind: 'session', hostId, sessionId };
  // 展开树模式下首页直接展示项目下的会话，外部进入普通项目或无项目会话时不再插入 ProjectPage。
  if (projectStyle === 'tree') {
    return { tab: 'sessions', parents: [], leaf, needsBackfill: false };
  }
  if (scratch) {
    return {
      tab: 'sessions',
      parents: [{ kind: 'no_project', hostId }],
      leaf,
      needsBackfill: false,
    };
  }
  if (projectPath.length > 0 && projectKnown) {
    return {
      tab: 'sessions',
      parents: [{ kind: 'project', hostId, path: projectPath }],
      leaf,
      needsBackfill: false,
    };
  }
  return { tab: 'sessions', parents: [], leaf, needsBackfill: false };
}

function isViewingSameSession(
  top: ExternalNavRoute | undefined,
  hostId: string,
  sessionId: string,
  context: ExternalSessionContext | undefined,
): boolean {
  if (top === undefined) return false;
  if (top.kind === 'session' || top.kind === 'routine_run') {
    return top.hostId === hostId && top.sessionId === sessionId;
  }
  if (top.kind === 'bot') {
    if (context === undefined || context.origin !== 'bot_main' || context.botId === undefined) return false;
    return top.hostId === (context.botHomeHostId ?? hostId) && top.botId === context.botId;
  }
  return false;
}

function findLastRouteIndex(stack: ReadonlyArray<ExternalNavRoute>, target: ExternalNavRoute): number {
  for (let i = stack.length - 1; i >= 0; i--) {
    if (externalRouteEquals(stack[i], target)) return i;
  }
  return -1;
}

/** Plans target tab and contextual back stack when opening a session from an external entry or sheet. */
export function planExternalSession(
  currentTab: ExternalNavTab,
  currentStacks: Record<string, ExternalNavRoute[]>,
  hostId: string,
  sessionId: string,
  context: ExternalSessionContext | undefined,
  hintRoutine: boolean = false,
  projectStyle: HomeProjectStyle = 'drilldown',
): ExternalNavigationAction {
  const target = desiredSessionTarget(hostId, sessionId, context, hintRoutine, projectStyle);
  const currentStack = currentStacks[currentTab] ?? [];
  const top = currentStack.length > 0 ? currentStack[currentStack.length - 1] : undefined;

  // Rule 1: keep stack untouched when already viewing the same target.
  if (isViewingSameSession(top, hostId, sessionId, context)) {
    return { kind: 'keep_current' };
  }

  // Rule 2: preserve existing parent context when already in the target tab.
  if (currentTab === target.tab) {
    if (context?.parentId !== undefined && context.parentId.length > 0 &&
      externalRouteEquals(top, { kind: 'session', hostId, sessionId: context.parentId }) &&
      target.leaf.kind === 'session') {
      return {
        kind: 'replace',
        tab: target.tab,
        stack: currentStack.concat([target.leaf]),
        needsBackfill: target.needsBackfill,
      };
    }
    if (target.parents.length > 0) {
      const directParent = target.parents[target.parents.length - 1];
      const parentIndex = findLastRouteIndex(currentStack, directParent);
      if (parentIndex >= 0) {
        const preserved = currentStack.slice(0, parentIndex + 1);
        return {
          kind: 'replace',
          tab: target.tab,
          stack: preserved.concat([target.leaf]),
          needsBackfill: target.needsBackfill,
        };
      }
    }
  }

  // Rule 3: synthesize full contextual back stack for cold start or cross-context jump.
  return {
    kind: 'replace',
    tab: target.tab,
    stack: target.parents.concat([target.leaf]),
    needsBackfill: target.needsBackfill,
  };
}

/** Plans target tab and contextual back stack when opening a workflow task. */
export function planExternalTask(
  currentTab: ExternalNavTab,
  currentStacks: Record<string, ExternalNavRoute[]>,
  hostId: string,
  taskId: string,
  projectPath: string | undefined,
  projectKnown: boolean,
  projectStyle: HomeProjectStyle = 'drilldown',
): ExternalNavigationAction {
  const leaf: ExternalNavRoute = { kind: 'task', hostId, taskId };
  const currentStack = currentStacks[currentTab] ?? [];
  const top = currentStack.length > 0 ? currentStack[currentStack.length - 1] : undefined;
  if (externalRouteEquals(top, leaf)) {
    return { kind: 'keep_current' };
  }

  const parent: ExternalNavRoute | undefined =
    projectStyle !== 'tree' && projectPath !== undefined && projectPath.length > 0 && projectKnown
      ? { kind: 'project', hostId, path: projectPath }
      : undefined;

  if (currentTab === 'sessions' && parent !== undefined) {
    const parentIndex = findLastRouteIndex(currentStack, parent);
    if (parentIndex >= 0) {
      return {
        kind: 'replace',
        tab: 'sessions',
        stack: currentStack.slice(0, parentIndex + 1).concat([leaf]),
        needsBackfill: false,
      };
    }
  }

  return {
    kind: 'replace',
    tab: 'sessions',
    stack: parent !== undefined ? [parent, leaf] : [leaf],
    needsBackfill: false,
  };
}

/** Silently backfills missing parent context once cold-start session metadata arrives. */
export function backfillExternalSession(
  tab: ExternalNavTab,
  currentStack: ReadonlyArray<ExternalNavRoute>,
  context: ExternalSessionContext,
  projectStyle: HomeProjectStyle = 'drilldown',
): ExternalNavRoute[] | undefined {
  if (currentStack.length !== 1) return undefined;
  const only = currentStack[0];
  const matchesLeaf = (only.kind === 'session' || only.kind === 'routine_run') &&
    only.hostId === context.hostId && only.sessionId === context.sessionId;
  if (!matchesLeaf) return undefined;

  const target = desiredSessionTarget(context.hostId, context.sessionId, context, false, projectStyle);
  if (target.tab !== tab || target.parents.length === 0) return undefined;
  return target.parents.concat([only]);
}

/** Returns true when switching to a host-scoped tab requires pushing a host-scoped sub-page. */
export function needsHostScopedPush(
  targetHostId: string | undefined,
  currentHostFilter: string | null | undefined,
): boolean {
  if (targetHostId === undefined || targetHostId.length === 0) return false;
  if (currentHostFilter === undefined || currentHostFilter === null || currentHostFilter.length === 0) return false;
  return currentHostFilter !== targetHostId;
}

/** Computes non-negative count of sessions awaiting approval outside the current scope. */
export function waitingPermissionCountElsewhere(totalCount: number, excludedCount: number): number {
  return Math.max(0, totalCount - Math.max(0, excludedCount));
}
