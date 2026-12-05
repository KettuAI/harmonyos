// Create a new routine page, optionally prefilled from one of the empty-state examples.
// 1:1 ArkUI port of Kettu for iOS Routines/NewRoutinePage.swift.

import {
  ROUTINE_EXAMPLE_DEFS,
  scheduleProblem,
  standardSchedule,
} from '@kettu/kit';
import type {
  HostSummary,
  PermissionScope,
  RoutineDraft,
  RoutineExampleDef,
  RoutineOption,
  Schedule,
} from '@kettu/kit';
import type { AppStore } from '../state/AppStore';
import type { ThemePalette } from '../theme/Palette';
import { routineExampleCopy, routineStrings } from '../theme/RoutineStrings';
import type { KettuStrings } from '../theme/Strings';
import { scaledFont } from '../theme/Typography';
import { PageTitleBar } from '../components/PageTitleBar';
import {
  routineDefaultAgent,
  routineDefaultOptions,
  routineDefaultProject,
  RoutineScopeRows,
  RoutineWhereRows,
} from '../components/RoutineFormParts';
import { RoutineScheduleEditor, RoutineScheduleNote } from '../components/RoutineScheduleEditor';

@Component
export struct NewRoutinePage {
  @ObjectLink store: AppStore;
  @Prop palette: ThemePalette;
  @Prop strings: KettuStrings;
  @Prop isDark: boolean = false;
  @Prop exampleId: string = '';
  @Prop initialHostId: string = '';

  @State hostId: string = '';
  @State name: string = '';
  @State prompt: string = '';
  @State projectPath: string = '';
  @State agentId: string = 'claude-code';
  @State options: RoutineOption[] = [];
  @State schedule: Schedule = standardSchedule();
  @State scope: PermissionScope = { level: 'read', web: false };
  @State timeLimitMinutes: number = 60;
  @State creating: boolean = false;
  @State failure: string = '';
  @State nowTick: number = Date.now();

  onBack: () => void = () => {};
  onCreated: (hostId: string, routineId: string) => void = () => {};

  aboutToAppear(): void {
    // Prefill from example if provided
    if (this.exampleId.length > 0) {
      const def: RoutineExampleDef | undefined = ROUTINE_EXAMPLE_DEFS.find(
        (d: RoutineExampleDef): boolean => d.id === this.exampleId,
      );
      if (def !== undefined) {
        const copy = routineExampleCopy(def.id, this.strings.language);
        this.name = copy.name;
        this.prompt = copy.prompt;
        this.schedule = def.schedule;
        this.scope = { level: def.scope.level, web: def.scope.web };
      }
    }
    const chosen = this.resolveInitialHost();
    if (chosen.length > 0) {
      this.hostId = chosen;
      this.resetPlace(chosen);
    }
  }

  private resolveInitialHost(): string {
    if (this.initialHostId.length > 0 && this.store.isHostConnected(this.initialHostId)) {
      return this.initialHostId;
    }
    if (this.store.selectedHostId !== null && this.store.isHostConnected(this.store.selectedHostId)) {
      return this.store.selectedHostId;
    }
    const first = this.store.hosts.find((h: HostSummary): boolean => this.store.isHostConnected(h.id));
    return first !== undefined ? first.id : '';
  }

  private resetPlace(targetHostId: string): void {
    const defProj = routineDefaultProject(this.store, targetHostId);
    this.projectPath = defProj ?? '';
    const defAgent = routineDefaultAgent(this.store, targetHostId);
    this.agentId = defAgent;
    this.options = routineDefaultOptions(this.store, targetHostId, defAgent);
  }

  private canCreate(): boolean {
    if (this.creating) return false;
    if (this.hostId.length === 0 || !this.store.isHostConnected(this.hostId)) return false;
    if (this.prompt.trim().length === 0) return false;
    return scheduleProblem(this.schedule, Date.now()) === undefined;
  }

  private currentHostName(): string {
    return this.hostId.length > 0 ? (this.store.hostById(this.hostId)?.name ?? '') : '';
  }

  private currentProjectName(): string {
    return this.projectPath.length > 0 ? this.store.projectNameFor(this.hostId, this.projectPath) : '';
  }

  private async submit(): Promise<void> {
    if (!this.canCreate()) return;
    this.creating = true;
    this.failure = '';
    const draft: RoutineDraft = {
      name: this.name.trim(),
      prompt: this.prompt,
      agentId: this.agentId,
      projectPath: this.projectPath.length > 0 ? this.projectPath : undefined,
      options: this.options.slice(),
      schedule: this.schedule,
      scope: { level: this.scope.level, web: this.scope.web },
      timeLimitMinutes: this.timeLimitMinutes,
    };
    try {
      const created = await this.store.createRoutine(this.hostId, draft);
      this.onCreated(this.hostId, created.id);
    } catch (error) {
      this.failure = (error as Error).message;
    } finally {
      this.creating = false;
    }
  }

  build() {
    Column({ space: 0 }) {
      PageTitleBar({
        title: routineStrings(this.strings.language).newRoutine,
        backLabel: this.strings.back,
        palette: this.palette,
        isDark: this.isDark,
        textStep: this.store.textSizeIndex,
        menu: {
          value: [{
            content: {
              icon: $r('sys.symbol.checkmark'),
              label: routineStrings(this.strings.language).createAction,
              isEnabled: this.canCreate(),
              action: (): void => {
                void this.submit();
              },
            },
          }],
        },
        onBack: (): void => this.onBack(),
      });

      Scroll() {
        Column({ space: 0 }) {
          if (this.failure.length > 0) {
            Text(this.failure)
              .fontSize(scaledFont(13.5, this.store.textSizeIndex))
              .fontColor(this.palette.danger)
              .padding(12)
              .margin({ left: 16, right: 16, top: 10 })
              .borderRadius(12)
              .backgroundColor(this.palette.dangerTint)
              .width('calc(100% - 32vp)');
          }

          // Name & Prompt inputs
          Column({ space: 10 }) {
            TextInput({
              text: this.name,
              placeholder: routineStrings(this.strings.language).nameOptional,
            })
              .fontSize(scaledFont(16, this.store.textSizeIndex))
              .fontColor(this.palette.ink)
              .placeholderColor(this.palette.faint)
              .backgroundColor(this.palette.card)
              .border({ width: 0.5, color: this.palette.line })
              .borderRadius(12)
              .height(44)
              .padding({ left: 12, right: 12 })
              .onChange((val: string): void => {
                this.name = val;
              });

            TextArea({
              text: this.prompt,
              placeholder: routineStrings(this.strings.language).promptPlaceholder,
            })
              .fontSize(scaledFont(16, this.store.textSizeIndex))
              .fontColor(this.palette.ink)
              .placeholderColor(this.palette.faint)
              .backgroundColor(this.palette.card)
              .border({ width: 0.5, color: this.palette.line })
              .borderRadius(12)
              .constraintSize({ minHeight: 116 })
              .padding({ left: 12, right: 12, top: 11, bottom: 11 })
              .onChange((val: string): void => {
                this.prompt = val;
              });
          }
          .width('100%')
          .padding({ left: 16, right: 16, top: 12 });

          Text(routineStrings(this.strings.language).promptNewFooter)
            .fontSize(scaledFont(13, this.store.textSizeIndex))
            .fontColor(this.palette.ink3)
            .lineHeight(scaledFont(18, this.store.textSizeIndex))
            .padding({ left: 20, right: 20, top: 8 });

          // Where section
          this.SectionHeader(routineStrings(this.strings.language).whereHeader);
          Column() {
            RoutineWhereRows({
              store: this.store,
              hostId: this.hostId,
              allowHostPick: true,
              projectPath: this.projectPath,
              agentId: this.agentId,
              options: this.options,
              palette: this.palette,
              lang: this.strings.language,
              isDark: this.isDark,
              disabledState: this.hostId.length === 0,
              onPickHost: (id: string): void => {
                this.hostId = id;
                this.resetPlace(id);
              },
              onPickProject: (path: string | undefined): void => {
                this.projectPath = path ?? '';
              },
              onPickAgent: (id: string): void => {
                this.agentId = id;
                this.options = routineDefaultOptions(this.store, this.hostId, id);
              },
              onPickOption: (id: string, value: string): void => {
                const next = this.options.filter((o: RoutineOption): boolean => o.id !== id);
                next.push({ id, value });
                this.options = next;
              },
            });
          }
          .width('calc(100% - 32vp)')
          .margin({ left: 16, right: 16 })
          .borderRadius(16)
          .backgroundColor(this.palette.card)
          .border({ width: 0.5, color: this.palette.line });

          // Schedule section
          this.SectionHeader(routineStrings(this.strings.language).scheduleHeader);
          Column() {
            RoutineScheduleEditor({
              schedule: this.schedule,
              palette: this.palette,
              lang: this.strings.language,
              textSizeIndex: this.store.textSizeIndex,
              nowTick: this.nowTick,
              onChange: (next: Schedule): void => {
                this.schedule = next;
                this.nowTick = Date.now();
              },
            });
          }
          .width('calc(100% - 32vp)')
          .margin({ left: 16, right: 16 })
          .borderRadius(16)
          .backgroundColor(this.palette.card)
          .border({ width: 0.5, color: this.palette.line });

          Column() {
            RoutineScheduleNote({
              schedule: this.schedule,
              hostName: this.currentHostName(),
              palette: this.palette,
              lang: this.strings.language,
              textSizeIndex: this.store.textSizeIndex,
              nowTick: this.nowTick,
            });
          }
          .width('100%')
          .padding({ left: 20, right: 20, top: 8 });

          // Permissions section
          this.SectionHeader(routineStrings(this.strings.language).permissionsHeader);
          Column() {
            RoutineScopeRows({
              scope: this.scope,
              projectName: this.currentProjectName(),
              timeLimitMinutes: this.timeLimitMinutes,
              palette: this.palette,
              lang: this.strings.language,
              textSizeIndex: this.store.textSizeIndex,
              onChangeScope: (next: PermissionScope): void => {
                this.scope = next;
              },
              onChangeTimeLimit: (minutes: number): void => {
                this.timeLimitMinutes = minutes;
              },
            });
          }
          .width('calc(100% - 32vp)')
          .margin({ left: 16, right: 16 })
          .borderRadius(16)
          .backgroundColor(this.palette.card)
          .border({ width: 0.5, color: this.palette.line });

          Text(routineStrings(this.strings.language).permissionsNewFooter)
            .fontSize(scaledFont(13, this.store.textSizeIndex))
            .fontColor(this.palette.ink3)
            .lineHeight(scaledFont(18, this.store.textSizeIndex))
            .padding({ left: 20, right: 20, top: 8 });

          // Bottom primary Create CTA for easy one-handed reach
          Button(routineStrings(this.strings.language).createAction)
            .fontSize(scaledFont(15.5, this.store.textSizeIndex))
            .fontWeight(FontWeight.Medium)
            .fontColor(this.canCreate() ? this.palette.primaryInk : this.palette.disabled)
            .backgroundColor(this.canCreate() ? this.palette.primaryBg : this.palette.subtle)
            .borderRadius(12)
            .height(44)
            .width('calc(100% - 32vp)')
            .margin({ left: 16, right: 16, top: 20, bottom: 32 })
            .enabled(this.canCreate())
            .onClick((): void => {
              void this.submit();
            });
        }
        .width('100%')
        .alignItems(HorizontalAlign.Start);
      }
      .layoutWeight(1)
      .width('100%')
      .scrollBar(BarState.Off)
      .edgeEffect(EdgeEffect.Spring);
    }
    .width('100%')
    .height('100%')
    .backgroundColor(this.palette.app);
  }

  @Builder
  private SectionHeader(title: string) {
    Text(title)
      .fontSize(scaledFont(13.5, this.store.textSizeIndex))
      .fontWeight(FontWeight.Medium)
      .fontColor(this.palette.ink3)
      .padding({ left: 20, right: 20, top: 20, bottom: 8 });
  }
}
