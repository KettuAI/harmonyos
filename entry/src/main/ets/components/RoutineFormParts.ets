// Shared form sections for NewRoutinePage and RoutineDetailPage:
// Where (Computer, Project, Agent, Model/Effort) and Permissions (Scope level, Web, Time limit).
// 1:1 ArkUI port of Kettu for iOS Routines/RoutineForm.swift.

import {
  isRoutineAgentSupported,
  ROUTINE_AGENTS,
  ROUTINE_TIME_LIMITS,
} from '@kettu/kit';
import type {
  ConfigChoice,
  HostSummary,
  PermissionScope,
  PermissionScopeLevel,
  RoutineOption,
  SessionConfig,
} from '@kettu/kit';
import type { AppStore } from '../state/AppStore';
import type { AgentStartOptions, LiveAgent, LiveProject } from '../state/LiveSessions';
import {
  routineLevelDetail,
  routineLevelName,
  routineMinutesText,
} from '../state/RoutineFormat';
import type { ThemePalette } from '../theme/Palette';
import { routineStrings } from '../theme/RoutineStrings';
import type { AppLanguage } from '../theme/Strings';
import { scaledFont } from '../theme/Typography';
import { AgentBubble } from './AgentMark';
import { HostIcon } from './HostIcon';
import { KettuIcon } from './KettuIcon';

const PERMISSION_LEVELS: PermissionScopeLevel[] = ['read', 'edit', 'commands'];

/** Changing the agent starts it from its own model and effort (mirroring RoutineDefaults). */
export function routineDefaultOptions(store: AppStore, hostId: string | undefined, agentId: string): RoutineOption[] {
  if (hostId === undefined || hostId.length === 0) return [];
  const list = store.agentOptionsByHost[hostId] ?? [];
  const found = list.find((a: AgentStartOptions): boolean => a.agentId === agentId);
  if (found === undefined) return [];
  const out: RoutineOption[] = [];
  for (let i = 0; i < found.config.length; i++) {
    const cfg = found.config[i];
    if (cfg.category === 'model' || cfg.category === 'model_config' || cfg.category === 'thought_level') {
      out.push({ id: cfg.id, value: cfg.value });
    }
  }
  return out;
}

export function routineDefaultAgent(store: AppStore, hostId: string | undefined): string {
  if (hostId === undefined || hostId.length === 0) return ROUTINE_AGENTS[0];
  const agents = store.hostAgentsByHost[hostId] ?? [];
  for (let i = 0; i < agents.length; i++) {
    if (isRoutineAgentSupported(agents[i].id)) return agents[i].id;
  }
  return ROUTINE_AGENTS[0];
}

export function routineDefaultProject(store: AppStore, hostId: string | undefined): string | undefined {
  if (hostId === undefined || hostId.length === 0) return undefined;
  const projects = store.hostProjectsByHost[hostId] ?? [];
  return projects.length > 0 ? projects[0].path : undefined;
}

@Component
export struct RoutineWhereRows {
  @ObjectLink store: AppStore;
  @Prop hostId: string = '';
  @Prop allowHostPick: boolean = false;
  @Prop projectPath: string = '';
  @Prop agentId: string = 'claude-code';
  @Prop options: RoutineOption[] = [];
  @Prop palette: ThemePalette;
  @Prop lang: AppLanguage = 'en';
  @Prop isDark: boolean = false;
  @Prop disabledState: boolean = false;

  onPickHost: (hostId: string) => void = () => {};
  onPickProject: (projectPath: string | undefined) => void = () => {};
  onPickAgent: (agentId: string) => void = () => {};
  onPickOption: (id: string, value: string) => void = () => {};

  private currentHost(): HostSummary | undefined {
    return this.hostId.length > 0 ? this.store.hostById(this.hostId) : undefined;
  }

  private connectedHosts(): HostSummary[] {
    return this.store.hosts.filter((h: HostSummary): boolean => this.store.isHostConnected(h.id));
  }

  private hostMenu(): MenuElement[] {
    return this.connectedHosts().map((h: HostSummary): MenuElement => ({
      value: (h.id === this.hostId ? '✓ ' : '') + h.name,
      action: (): void => {
        if (!this.disabledState) this.onPickHost(h.id);
      },
    }));
  }

  private hostProjects(): LiveProject[] {
    return this.hostId.length > 0 ? (this.store.hostProjectsByHost[this.hostId] ?? []) : [];
  }

  private projectLabel(): string {
    if (this.projectPath.length === 0) return routineStrings(this.lang).noProject;
    return this.store.projectNameFor(this.hostId, this.projectPath);
  }

  private projectMenu(): MenuElement[] {
    const items: MenuElement[] = [];
    const projects = this.hostProjects();
    let hasCurrent = this.projectPath.length === 0;
    for (let i = 0; i < projects.length; i++) {
      const p = projects[i];
      if (p.path === this.projectPath) hasCurrent = true;
      items.push({
        value: (p.path === this.projectPath ? '✓ ' : '') + p.name,
        action: (): void => {
          if (!this.disabledState) this.onPickProject(p.path);
        },
      });
    }
    if (!hasCurrent && this.projectPath.length > 0) {
      const label = this.store.projectNameFor(this.hostId, this.projectPath);
      items.push({
        value: '✓ ' + label,
        action: (): void => {},
      });
    }
    items.push({
      value: (this.projectPath.length === 0 ? '✓ ' : '') + routineStrings(this.lang).noProject,
      action: (): void => {
        if (!this.disabledState) this.onPickProject(undefined);
      },
    });
    return items;
  }

  private supportedAgents(): LiveAgent[] {
    const raw = this.hostId.length > 0 ? (this.store.hostAgentsByHost[this.hostId] ?? []) : [];
    const filtered = raw.filter((a: LiveAgent): boolean => isRoutineAgentSupported(a.id));
    if (filtered.length > 0) return filtered;
    return [
      { id: 'claude-code', name: 'Claude Code' },
      { id: 'codex', name: 'Codex' },
    ];
  }

  private agentMenu(): MenuElement[] {
    const agents = this.supportedAgents();
    const items: MenuElement[] = agents.map((a: LiveAgent): MenuElement => ({
      value: (a.id === this.agentId ? '✓ ' : '') + (a.name.length > 0 ? a.name : a.id),
      action: (): void => {
        if (!this.disabledState) this.onPickAgent(a.id);
      },
    }));
    if (!agents.some((a: LiveAgent): boolean => a.id === this.agentId) && this.agentId.length > 0) {
      items.unshift({
        value: '✓ ' + this.store.agentNameFor(this.hostId, this.agentId),
        action: (): void => {},
      });
    }
    return items;
  }

  private agentStartOptions(): AgentStartOptions | undefined {
    const list = this.hostId.length > 0 ? (this.store.agentOptionsByHost[this.hostId] ?? []) : [];
    return list.find((a: AgentStartOptions): boolean => a.agentId === this.agentId);
  }

  private configOption(category: string): SessionConfig | undefined {
    const opts = this.agentStartOptions();
    if (opts === undefined) return undefined;
    return opts.config.find((c: SessionConfig): boolean =>
      c.category === category && c.type !== 'boolean' && typeof c.value !== 'boolean');
  }

  private effortOption(modelCfg: SessionConfig): SessionConfig | undefined {
    const opts = this.agentStartOptions();
    if (opts === undefined) return undefined;
    const selected = this.chosenValue(modelCfg);
    if (opts.levels !== undefined && selected.length > 0 && opts.levels[selected] !== undefined) {
      return opts.levels[selected];
    }
    return this.configOption('thought_level');
  }

  private chosenValue(cfg: SessionConfig): string {
    const found = this.options.find((o: RoutineOption): boolean => o.id === cfg.id);
    const val = found !== undefined ? found.value : cfg.value;
    return typeof val === 'string' ? val : '';
  }

  private choiceName(cfg: SessionConfig): string {
    const selected = this.chosenValue(cfg);
    const match = cfg.choices.find((c: ConfigChoice): boolean => c.value === selected);
    return match !== undefined ? match.name : selected;
  }

  private effortLabel(effortCfg: SessionConfig): string {
    if (this.lang === 'zh-CN' && effortCfg.name.toLowerCase() === 'effort') {
      return '思考深度';
    }
    return effortCfg.name;
  }

  private modelMenu(modelCfg: SessionConfig): MenuElement[] {
    const selected = this.chosenValue(modelCfg);
    return modelCfg.choices.map((c: ConfigChoice): MenuElement => ({
      value: (c.value === selected ? '✓ ' : '') + c.name,
      action: (): void => {
        if (!this.disabledState) this.onPickOption(modelCfg.id, c.value);
      },
    }));
  }

  private effortMenu(effortCfg: SessionConfig): MenuElement[] {
    const selected = this.chosenValue(effortCfg);
    return effortCfg.choices.map((c: ConfigChoice): MenuElement => ({
      value: (c.value === selected ? '✓ ' : '') + c.name,
      action: (): void => {
        if (!this.disabledState) this.onPickOption(effortCfg.id, c.value);
      },
    }));
  }

  build() {
    Column({ space: 0 }) {
      // Computer row
      Row({ space: 12 }) {
        KettuIcon({ icon: 'computer', iconSize: 19, tint: this.palette.iconInk });
        Text(routineStrings(this.lang).computerLabel)
          .fontSize(scaledFont(15.5, this.store.textSizeIndex))
          .fontColor(this.palette.ink)
          .layoutWeight(1);
        Row({ space: 5 }) {
          if (this.currentHost() !== undefined) {
            HostIcon({ platform: this.currentHost()!.platform, iconSize: 14, tint: this.palette.ink2 });
          }
          Text(this.currentHost()?.name ?? '')
            .fontSize(scaledFont(15, this.store.textSizeIndex))
            .fontColor(this.palette.ink2)
            .maxLines(1)
            .textOverflow({ overflow: TextOverflow.Ellipsis });
          if (this.allowHostPick && this.connectedHosts().length > 1) {
            KettuIcon({ icon: 'up-down', iconSize: 14, tint: this.palette.faint });
          }
        }
        .constraintSize({ maxWidth: '58%' })
        .bindMenu(this.allowHostPick && !this.disabledState ? this.hostMenu() : []);
      }
      .width('100%')
      .constraintSize({ minHeight: 48 })
      .padding({ left: 14, right: 14 });

      Divider().strokeWidth(0.5).color(this.palette.line).margin({ left: 45 });

      // Project row
      Row({ space: 12 }) {
        KettuIcon({ icon: 'folder', iconSize: 19, tint: this.palette.iconInk });
        Text(routineStrings(this.lang).projectLabel)
          .fontSize(scaledFont(15.5, this.store.textSizeIndex))
          .fontColor(this.palette.ink)
          .layoutWeight(1);
        Row({ space: 5 }) {
          Text(this.projectLabel())
            .fontSize(scaledFont(15, this.store.textSizeIndex))
            .fontColor(this.palette.ink2)
            .maxLines(1)
            .textOverflow({ overflow: TextOverflow.Ellipsis });
          KettuIcon({ icon: 'up-down', iconSize: 14, tint: this.palette.faint });
        }
        .constraintSize({ maxWidth: '58%' })
        .bindMenu(!this.disabledState ? this.projectMenu() : []);
      }
      .width('100%')
      .constraintSize({ minHeight: 48 })
      .padding({ left: 14, right: 14 });

      Divider().strokeWidth(0.5).color(this.palette.line).margin({ left: 45 });

      // Agent row
      Row({ space: 12 }) {
        KettuIcon({ icon: 'bot', iconSize: 19, tint: this.palette.iconInk });
        Text(routineStrings(this.lang).agentLabel)
          .fontSize(scaledFont(15.5, this.store.textSizeIndex))
          .fontColor(this.palette.ink)
          .layoutWeight(1);
        Row({ space: 6 }) {
          AgentBubble({
            agentId: this.agentId,
            agentName: this.store.agentNameFor(this.hostId, this.agentId),
            isDark: this.isDark,
            bubbleColor: this.palette.subtle,
            ink: this.palette.ink,
            bubbleSize: 20,
          });
          Text(this.store.agentNameFor(this.hostId, this.agentId))
            .fontSize(scaledFont(15, this.store.textSizeIndex))
            .fontColor(this.palette.ink2)
            .maxLines(1);
          KettuIcon({ icon: 'up-down', iconSize: 14, tint: this.palette.faint });
        }
        .bindMenu(!this.disabledState ? this.agentMenu() : []);
      }
      .width('100%')
      .constraintSize({ minHeight: 48 })
      .padding({ left: 14, right: 14 });

      // Model (and optional Effort) rows
      if (this.configOption('model') !== undefined) {
        Divider().strokeWidth(0.5).color(this.palette.line).margin({ left: 45 });
        Row({ space: 12 }) {
          KettuIcon({ icon: 'cpu', iconSize: 19, tint: this.palette.iconInk });
          Text(routineStrings(this.lang).modelLabel)
            .fontSize(scaledFont(15.5, this.store.textSizeIndex))
            .fontColor(this.palette.ink)
            .layoutWeight(1);
          Row({ space: 5 }) {
            Text(this.choiceName(this.configOption('model')!))
              .fontSize(scaledFont(15, this.store.textSizeIndex))
              .fontColor(this.palette.ink2)
              .maxLines(1)
              .textOverflow({ overflow: TextOverflow.Ellipsis });
            KettuIcon({ icon: 'up-down', iconSize: 14, tint: this.palette.faint });
          }
          .constraintSize({ maxWidth: '60%' })
          .bindMenu(!this.disabledState ? this.modelMenu(this.configOption('model')!) : []);
        }
        .width('100%')
        .constraintSize({ minHeight: 48 })
        .padding({ left: 14, right: 14 });

        if (this.effortOption(this.configOption('model')!) !== undefined) {
          Divider().strokeWidth(0.5).color(this.palette.line).margin({ left: 45 });
          Row({ space: 12 }) {
            KettuIcon({ icon: 'sliders', iconSize: 19, tint: this.palette.iconInk });
            Text(this.effortLabel(this.effortOption(this.configOption('model')!)!))
              .fontSize(scaledFont(15.5, this.store.textSizeIndex))
              .fontColor(this.palette.ink)
              .layoutWeight(1);
            Row({ space: 5 }) {
              Text(this.choiceName(this.effortOption(this.configOption('model')!)!))
                .fontSize(scaledFont(15, this.store.textSizeIndex))
                .fontColor(this.palette.ink2)
                .maxLines(1);
              KettuIcon({ icon: 'up-down', iconSize: 14, tint: this.palette.faint });
            }
            .bindMenu(!this.disabledState ? this.effortMenu(this.effortOption(this.configOption('model')!)!) : []);
          }
          .width('100%')
          .constraintSize({ minHeight: 48 })
          .padding({ left: 14, right: 14 });
        }
      }
    }
    .width('100%')
    .opacity(this.disabledState ? 0.6 : 1);
  }
}

@Component
export struct RoutineScopeRows {
  @Prop scope: PermissionScope;
  @Prop projectName: string = '';
  @Prop timeLimitMinutes: number = 60;
  @Prop palette: ThemePalette;
  @Prop lang: AppLanguage = 'en';
  @Prop textSizeIndex: number = 2;
  @Prop disabledState: boolean = false;

  onChangeScope: (next: PermissionScope) => void = () => {};
  onChangeTimeLimit: (minutes: number) => void = () => {};

  private levelMenu(): MenuElement[] {
    return PERMISSION_LEVELS.map((level: PermissionScopeLevel): MenuElement => {
      const name = routineLevelName(level, this.lang);
      const detail = routineLevelDetail(level, this.lang, this.projectName.length > 0 ? this.projectName : undefined);
      return {
        value: `${level === this.scope.level ? '✓ ' : ''}${name}\n${detail}`,
        action: (): void => {
          if (!this.disabledState) {
            this.onChangeScope({ level, web: this.scope.web });
          }
        },
      };
    });
  }

  private timeLimitChoices(): number[] {
    if (ROUTINE_TIME_LIMITS.includes(this.timeLimitMinutes)) return ROUTINE_TIME_LIMITS;
    return ROUTINE_TIME_LIMITS.concat([this.timeLimitMinutes]).sort((a: number, b: number): number => a - b);
  }

  private timeLimitMenu(): MenuElement[] {
    return this.timeLimitChoices().map((mins: number): MenuElement => ({
      value: (mins === this.timeLimitMinutes ? '✓ ' : '') + routineMinutesText(mins, this.lang),
      action: (): void => {
        if (!this.disabledState) this.onChangeTimeLimit(mins);
      },
    }));
  }

  build() {
    Column({ space: 0 }) {
      // Permission level row
      Row({ space: 12 }) {
        KettuIcon({ icon: 'shield', iconSize: 19, tint: this.palette.iconInk });
        Column({ space: 2 }) {
          Text(routineLevelName(this.scope.level, this.lang))
            .fontSize(scaledFont(15.5, this.textSizeIndex))
            .fontColor(this.palette.ink)
            .maxLines(1);
          Text(routineLevelDetail(this.scope.level, this.lang))
            .fontSize(scaledFont(12.5, this.textSizeIndex))
            .fontColor(this.palette.ink3)
            .maxLines(2);
        }
        .alignItems(HorizontalAlign.Start)
        .layoutWeight(1);
        KettuIcon({ icon: 'up-down', iconSize: 14, tint: this.palette.faint });
      }
      .width('100%')
      .padding({ left: 14, right: 14, top: 11, bottom: 11 })
      .bindMenu(!this.disabledState ? this.levelMenu() : []);

      Divider().strokeWidth(0.5).color(this.palette.line).margin({ left: 45 });

      // Use the web row
      Row({ space: 12 }) {
        KettuIcon({ icon: 'globe', iconSize: 19, tint: this.palette.iconInk });
        Column({ space: 2 }) {
          Text(routineStrings(this.lang).useWeb)
            .fontSize(scaledFont(15.5, this.textSizeIndex))
            .fontColor(this.palette.ink);
          Text(routineStrings(this.lang).useWebDetail)
            .fontSize(scaledFont(12.5, this.textSizeIndex))
            .fontColor(this.palette.ink3);
        }
        .alignItems(HorizontalAlign.Start)
        .layoutWeight(1);
        Toggle({ type: ToggleType.Switch, isOn: this.scope.web })
          .selectedColor(this.palette.switchOn)
          .enabled(!this.disabledState)
          .onChange((on: boolean): void => {
            if (!this.disabledState && on !== this.scope.web) {
              this.onChangeScope({ level: this.scope.level, web: on });
            }
          });
      }
      .width('100%')
      .padding({ left: 14, right: 14, top: 10, bottom: 10 });

      Divider().strokeWidth(0.5).color(this.palette.line).margin({ left: 45 });

      // Time limit row
      Row({ space: 12 }) {
        KettuIcon({ icon: 'timer', iconSize: 19, tint: this.palette.iconInk });
        Text(routineStrings(this.lang).timeLimit)
          .fontSize(scaledFont(15.5, this.textSizeIndex))
          .fontColor(this.palette.ink)
          .layoutWeight(1);
        Row({ space: 5 }) {
          Text(routineMinutesText(this.timeLimitMinutes, this.lang))
            .fontSize(scaledFont(15, this.textSizeIndex))
            .fontColor(this.palette.ink2);
          KettuIcon({ icon: 'up-down', iconSize: 14, tint: this.palette.faint });
        }
        .bindMenu(!this.disabledState ? this.timeLimitMenu() : []);
      }
      .width('100%')
      .constraintSize({ minHeight: 48 })
      .padding({ left: 14, right: 14 });
    }
    .width('100%')
    .opacity(this.disabledState ? 0.6 : 1);
  }
}
