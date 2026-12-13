// Wire protocol builders for Marketplace discovery, installation, management, and publishing RPCs.
// Matches Kettu origin/dev src/shared/agent-host.ts and src/shared/remote/host-admin.ts.

import type {
  MarketplaceItemKind,
  MarketplaceVisibility,
} from '../../../../../kettu_kit/src/main/ets/model/MarketplaceModels';
import type { KeptMarketSkill } from '../../../../../kettu_kit/src/main/ets/model/MarketplaceRedesign';

type WireObject = Record<string, unknown>;

export interface CommunityQueryOptions {
  q?: string;
  kind?: MarketplaceItemKind;
  publisher?: string;
  cursor?: string;
  refresh?: boolean;
}

export interface ListingChangePayload {
  name?: string;
  description?: string;
  about?: string;
  visibility?: MarketplaceVisibility;
}

/** Maps internal MarketplaceItemKind to wire PublishKind for `market.community`. */
export function toWirePublishKind(kind: MarketplaceItemKind): string {
  if (kind === 'plugin') return 'agent-plugin';
  if (kind === 'mcp') return 'mcp-server';
  return kind;
}

export function buildCommunityQueryParams(opts: CommunityQueryOptions): Object {
  const out: WireObject = {};
  if (opts.q !== undefined && opts.q.trim().length > 0) {
    out.q = opts.q.trim().substring(0, 100);
  }
  if (opts.kind !== undefined) {
    out.kind = toWirePublishKind(opts.kind);
  }
  if (opts.publisher !== undefined && opts.publisher.trim().length > 0) {
    out.publisher = opts.publisher.trim().replace(/^@/, '');
  }
  if (opts.cursor !== undefined && opts.cursor.length > 0) {
    out.cursor = opts.cursor;
  }
  if (opts.refresh === true) {
    out.refresh = true;
  }
  return out as Object;
}

export function buildListingIdParams(id: string): Object {
  const out: WireObject = { id };
  return out as Object;
}

export function buildAddCommunityWorkflowParams(id: string, approve: boolean = true): Object {
  const out: WireObject = { id, approve };
  return out as Object;
}

export function buildReportCommunityParams(id: string, message: string): Object {
  const out: WireObject = { id, message };
  return out as Object;
}

export function buildAddCatalogSkillParams(id: string): Object {
  const out: WireObject = { source: { kind: 'catalog', id } };
  return out as Object;
}

export function buildAddCommunitySkillParams(id: string): Object {
  const out: WireObject = { source: { kind: 'kettu', id } };
  return out as Object;
}

export function buildAddGitHubSkillParams(url: string): Object {
  const out: WireObject = { source: { kind: 'github', url } };
  return out as Object;
}

export function buildAddLocalSkillParams(path: string): Object {
  const out: WireObject = { source: { kind: 'local', path } };
  return out as Object;
}

export function buildSkillFilesParams(
  id: string,
  kind: 'installed' | 'builtin' | 'local' = 'installed',
  path?: string,
): Object {
  const out: WireObject = { id, kind };
  if (path !== undefined && path.length > 0) out.path = path;
  return out as Object;
}

export function buildImportExternalSkillParams(
  path: string,
  agents: 'all' | string[] = 'all',
  conflict: 'check' | 'replace' | 'rename' = 'replace',
  newName?: string,
): Object {
  const out: WireObject = { path, agents, conflict };
  if (newName !== undefined && newName.length > 0) out.newName = newName;
  return out as Object;
}

export function buildSetSkillTerminalParams(agentId: string, on: boolean): Object {
  const out: WireObject = { agentId, on };
  return out as Object;
}

export function encodeKeptSkillForPut(skill: KeptMarketSkill): Object {
  const base: WireObject = {};
  if (skill.raw !== undefined && typeof skill.raw === 'object' && skill.raw !== null) {
    const rawObj = skill.raw as WireObject;
    const keys = Object.keys(rawObj);
    for (let i = 0; i < keys.length; i++) {
      base[keys[i]] = rawObj[keys[i]];
    }
  }
  base.id = skill.id;
  base.name = skill.name;
  base.description = skill.description;
  base.source = skill.source;
  base.origin = skill.origin;
  base.version = skill.version;
  base.agents = skill.agents;
  base.on = skill.on;
  return base as Object;
}

export function buildSkillEditPutParams(skills: KeptMarketSkill[]): Object {
  const encoded: Object[] = [];
  for (let i = 0; i < skills.length; i++) {
    encoded.push(encodeKeptSkillForPut(skills[i]));
  }
  return {
    patch: {
      marketplace: {
        skillsEdit: {
          put: encoded,
        },
      },
    },
  };
}

export function buildSkillEditRemoveParams(skillIds: string[]): Object {
  return {
    patch: {
      marketplace: {
        skillsEdit: {
          remove: skillIds,
        },
      },
    },
  };
}

export function buildLegacySkillsFullPatchParams(skills: KeptMarketSkill[]): Object {
  const encoded: Object[] = [];
  for (let i = 0; i < skills.length; i++) {
    encoded.push(encodeKeptSkillForPut(skills[i]));
  }
  return {
    patch: {
      marketplace: {
        skills: encoded,
      },
    },
  };
}

export function buildDisabledBuiltinSkillsPatchParams(disabledNames: string[]): Object {
  return {
    patch: {
      marketplace: {
        disabledBuiltinSkills: disabledNames,
      },
    },
  };
}

export function buildPluginInspectCommunityParams(id: string): Object {
  return { source: { kind: 'kettu', id } };
}

export function buildPluginInspectGitHubParams(url: string): Object {
  return { source: { kind: 'github', url } };
}

export function buildPluginInspectLocalParams(path: string): Object {
  return { source: { kind: 'local', path } };
}

export function buildPluginTokenParams(token: string): Object {
  return { token };
}

export function buildPluginToolAgentsParams(pluginId: string, agents: 'all' | string[]): Object {
  return { pluginId, agents };
}

export function buildPluginIdOnlyParams(pluginId: string): Object {
  return { pluginId };
}

export function buildBundleCommitParams(token: string, values: Record<string, string>): Object {
  return { token, values };
}

export function buildWorkflowEnabledParams(workflowId: string, enabled: boolean): Object {
  return { workflowId, enabled };
}

export function buildPathParams(path: string): Object {
  return { path };
}

export function buildCheckFolderParams(path: string, draftId?: string): Object {
  const out: WireObject = { path };
  if (draftId !== undefined && draftId.length > 0) out.draftId = draftId;
  return out as Object;
}

export function buildPublishFolderParams(
  path: string,
  visibility: 'public' | 'private',
  notes?: string,
  handle?: string,
  draftId?: string,
): Object {
  const out: WireObject = { path, visibility };
  if (notes !== undefined && notes.trim().length > 0) out.notes = notes.trim();
  if (handle !== undefined && handle.trim().length > 0) out.handle = handle.trim().replace(/^@/, '');
  if (draftId !== undefined && draftId.length > 0) out.draftId = draftId;
  return out as Object;
}

export function buildSetPublisherParams(handle: string): Object {
  return { handle: handle.trim().replace(/^@/, '') };
}

export function buildUpdateListingParams(id: string, change: ListingChangePayload): Object {
  const patch: WireObject = {};
  if (change.name !== undefined) patch.name = change.name;
  if (change.description !== undefined) patch.description = change.description;
  if (change.about !== undefined) patch.about = change.about;
  if (change.visibility !== undefined) patch.visibility = change.visibility;
  return { id, change: patch };
}

export function buildWithdrawVersionParams(id: string, version: string): Object {
  return { id, version };
}

export function buildVersionFilesParams(id: string, version: string): Object {
  return { id, version };
}

/** Encodes a newly installed MCP server into a lossless wire payload for `settings.update` (`mcpEdit.put`). */
export function buildNewMcpServerEntry(
  id: string,
  name: string,
  title: string,
  source: 'registry' | 'kettu' | 'manual',
  version: string | null,
  specRaw: Object,
  agents: 'all' | string[],
  terminal?: boolean,
): Object {
  const out: WireObject = {
    id,
    name,
    title,
    source,
    version,
    spec: specRaw,
    agents,
    on: true,
  };
  if (typeof terminal === 'boolean') {
    out.terminal = terminal;
  }
  return out as Object;
}

export function buildRawMcpEditPutParams(entries: Object[]): Object {
  return {
    patch: {
      marketplace: {
        mcpEdit: {
          put: entries,
        },
      },
    },
  };
}

export function buildRawLegacyMcpFullPatchParams(entries: Object[]): Object {
  return {
    patch: {
      marketplace: {
        mcp: entries,
      },
    },
  };
}
