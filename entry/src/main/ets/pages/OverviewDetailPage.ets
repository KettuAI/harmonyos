// Overview drill-down detail screen for a Session or Workflow Task,
// ported 1:1 from Kettu for iOS OverviewDetail.swift.
// Displays status pill, title/subtitle, live status line, To take (PRs & Artifacts),
// Steps (with marks/agent/duration), Sub-sessions, and liquid-glass bottom
// Open task / Open session CTA.

import {
  buildHomeGroups,
  buildOverviewFacts,
  buildOverviewRows,
  overviewFactsSubtitle,
} from '@kettu/kit';
import type {
  HomeChild,
  HomeNode,
  OverviewFacts,
  OverviewOutput,
  OverviewRowModel,
  OverviewState,
  OverviewStep,
  OverviewStepLook,
} from '@kettu/kit';
import type { AppStore } from '../state/AppStore';
import type { ThemePalette } from '../theme/Palette';
import type { AppLanguage } from '../theme/Strings';
import {
  formatCompactDuration,
  workflowCopy,
} from '../theme/WorkflowStrings';
import { KettuIcon } from '../components/KettuIcon';
import { TurnDots } from '../components/TurnDots';

@Component
export struct OverviewDetailPage {
  @ObjectLink store: AppStore;
  @Prop rowId: string = '';
  @Prop hostId: string = '';
  @Prop topInset: number = 0;
  @Prop bottomInset: number = 0;
  @Prop palette: ThemePalette;
  @Prop lang: AppLanguage = 'en';
  @Prop isDark: boolean = false;
  onBack: () => void = () => {};
  onOpenSession: (sessionId: string) => void = () => {};
  onOpenTask: (hostId: string, taskId: string) => void = () => {};
  onOpenDocument?: (hostId: string, artifactId: string, title: string) => void;
  onOpenLink?: (url: string) => void;

  aboutToAppear(): void {
    const row = this.currentRow();
    if (row !== undefined) {
      if (row.node.kind === 'task' && row.node.task !== undefined) {
        void this.store.loadTaskView(row.hostId, row.node.task.id);
      } else if (row.node.kind === 'session' && row.node.session !== undefined) {
        void this.store.refreshSessionOutputs(row.hostId, row.node.session.id, row.node.session.updatedAt);
      }
    }
  }

  private currentRow(): OverviewRowModel | undefined {
    const combined = this.store.sessions.concat(this.store.subSessions);
    const groups = buildHomeGroups(combined, this.store.tasks, this.store.taskSessions, null);
    const allNodes: HomeNode[] = groups.needsYou
      .concat(groups.working)
      .concat(groups.recent);
    const rows = buildOverviewRows(allNodes);
    return rows.find((r: OverviewRowModel): boolean => r.id === this.rowId);
  }

  private factsFor(row: OverviewRowModel): OverviewFacts {
    const isTask = row.node.kind === 'task' && row.node.task !== undefined;
    const sid = row.node.session?.id ?? '';
    return buildOverviewFacts({
      row,
      hostCount: this.store.hosts.length,
      zh: this.lang === 'zh-CN',
      taskView: isTask ? this.store.taskViewFor(row.hostId, row.node.task!.id) : undefined,
      sessionOutputs: !isTask && sid.length > 0 ? this.store.sessionOutputsFor(row.hostId, sid) : undefined,
    });
  }

  private stateBadgeLabel(state: OverviewState): string {
    const c = workflowCopy(this.lang);
    if (state === 'you') return c.overviewSectionNeeds;
    if (state === 'running') return c.overviewSectionRunning;
    if (state === 'ready') return c.overviewSectionDone;
    return c.statusCancelled;
  }

  private stateTint(state: OverviewState): string {
    if (state === 'you' || state === 'running') return this.palette.fox;
    if (state === 'ready') return this.palette.ok;
    return this.palette.danger;
  }

  private stateBg(state: OverviewState): string {
    if (state === 'you' || state === 'running') return this.palette.attTint;
    if (state === 'ready') return this.palette.successTint;
    return this.palette.dangerTint;
  }

  private stepIcon(look: OverviewStepLook): string {
    if (look === 'done') return 'check-circle';
    if (look === 'error') return 'x-circle';
    if (look === 'you' || look === 'waiting') return 'clock';
    return 'circle';
  }

  private stepTint(look: OverviewStepLook): string {
    if (look === 'done') return this.palette.ok;
    if (look === 'running' || look === 'you' || look === 'waiting') return this.palette.fox;
    if (look === 'error') return this.palette.danger;
    return this.palette.faint;
  }

  build() {
    Stack({ alignContent: Alignment.Bottom }) {
      Column() {
        // Header bar
        Row({ space: 10 }) {
          Stack({ alignContent: Alignment.Center }) {
            KettuIcon({ icon: 'back', iconSize: 18, tint: this.palette.ink });
          }
          .width(36)
          .height(36)
          .borderRadius(18)
          .backgroundColor(this.palette.subtle)
          .onClick((): void => this.onBack());

          Text(workflowCopy(this.lang).overviewTitle)
            .fontSize(17)
            .fontWeight(FontWeight.SemiBold)
            .fontColor(this.palette.ink)
            .layoutWeight(1);
        }
        .width('100%')
        .padding({ left: 16, right: 16, top: this.topInset + 8, bottom: 10 })
        .backgroundColor(this.palette.app)
        .border({ width: { bottom: 0.5 }, color: this.palette.lineSubtle })
        .alignItems(VerticalAlign.Center);

        if (this.currentRow() === undefined) {
          Column() {
            Text(workflowCopy(this.lang).overviewEmpty)
              .fontSize(14)
              .fontColor(this.palette.ink3);
          }
          .width('100%')
          .layoutWeight(1)
          .justifyContent(FlexAlign.Center)
          .alignItems(HorizontalAlign.Center);
        } else {
          this.DetailBody(this.currentRow()!, this.factsFor(this.currentRow()!));
        }
      }
      .width('100%')
      .height('100%')
      .backgroundColor(this.palette.desk);

      if (this.currentRow() !== undefined) {
        this.BottomOpenBar(this.currentRow()!);
      }
    }
    .width('100%')
    .height('100%');
  }

  @Builder
  private DetailBody(row: OverviewRowModel, facts: OverviewFacts) {
    Scroll() {
      Column({ space: 14 }) {
        // Status + title + subtitle + now line card
        Column({ space: 8 }) {
          Row({ space: 6 }) {
            if (row.state === 'running') {
              TurnDots({
                phase: 'chase',
                color: this.palette.fox,
                dotGridSize: 12,
                reduceMotion: this.store.reduceMotion,
              });
            }
            Text(this.stateBadgeLabel(row.state))
              .fontSize(12)
              .fontWeight(FontWeight.SemiBold)
              .fontColor(this.stateTint(row.state));
          }
          .padding({ left: 9, right: 9, top: 4, bottom: 4 })
          .borderRadius(10)
          .backgroundColor(this.stateBg(row.state))
          .alignItems(VerticalAlign.Center);

          Text(facts.title)
            .fontSize(18)
            .fontWeight(FontWeight.Bold)
            .fontColor(this.palette.ink);

          if (overviewFactsSubtitle(facts).length > 0) {
            Text(overviewFactsSubtitle(facts))
              .fontSize(13)
              .fontColor(this.palette.ink3);
          }

          if (facts.now.length > 0) {
            Text(facts.now)
              .fontSize(13.5)
              .lineHeight(19.5)
              .fontColor(this.palette.prose)
              .padding({ top: 4 });
          }
        }
        .width('100%')
        .padding(16)
        .borderRadius(16)
        .backgroundColor(this.palette.card)
        .border({ width: 0.75, color: this.palette.lineSubtle })
        .alignItems(HorizontalAlign.Start);

        // To take (PRs & Artifacts)
        if (facts.outputs.length > 0) {
          Column({ space: 8 }) {
            Text(workflowCopy(this.lang).overviewToTake)
              .fontSize(12.5)
              .fontWeight(FontWeight.SemiBold)
              .fontColor(this.palette.ink3)
              .padding({ left: 4 });

            Column({ space: 0 }) {
              ForEach(
                facts.outputs,
                (out: OverviewOutput, idx: number) => {
                  Column() {
                    if (idx > 0) Divider().color(this.palette.lineSubtle).margin({ left: 40 });
                    Row({ space: 10 }) {
                      KettuIcon({
                        icon: out.kind === 'pull_request' ? 'pr' : 'doc',
                        iconSize: 16,
                        tint: out.kind === 'pull_request' ? this.palette.ok : this.palette.control,
                      });
                      Column({ space: 1 }) {
                        Text(out.title)
                          .fontSize(14)
                          .fontWeight(FontWeight.Medium)
                          .fontColor(this.palette.ink)
                          .maxLines(1)
                          .textOverflow({ overflow: TextOverflow.Ellipsis });
                        Text(out.kind === 'pull_request'
                          ? (out.number !== undefined ? `PR #${out.number}` : workflowCopy(this.lang).deliverablePullRequest)
                          : workflowCopy(this.lang).overviewArtifacts)
                          .fontSize(12)
                          .fontColor(this.palette.ink3);
                      }
                      .alignItems(HorizontalAlign.Start)
                      .layoutWeight(1);

                      KettuIcon({ icon: 'chevron-right', iconSize: 14, tint: this.palette.faint });
                    }
                    .width('100%')
                    .padding({ left: 12, right: 12, top: 11, bottom: 11 })
                    .onClick((): void => {
                      if (out.kind === 'pull_request' && out.url !== undefined && this.onOpenLink !== undefined) {
                        this.onOpenLink(out.url);
                      } else if (out.kind === 'artifact' && out.artifactId !== undefined && this.onOpenDocument !== undefined) {
                        this.onOpenDocument(row.hostId, out.artifactId, out.title);
                      }
                    });
                  }
                  .width('100%');
                },
                (out: OverviewOutput): string => out.id,
              );
            }
            .width('100%')
            .borderRadius(14)
            .backgroundColor(this.palette.card)
            .border({ width: 0.75, color: this.palette.lineSubtle })
            .clip(true);
          }
          .width('100%')
          .alignItems(HorizontalAlign.Start);
        }

        // Steps / Plan section
        if (facts.steps !== undefined && facts.steps.length > 0) {
          Column({ space: 8 }) {
            Text(row.node.kind === 'task'
              ? workflowCopy(this.lang).overviewSteps
              : workflowCopy(this.lang).overviewPlan)
              .fontSize(12.5)
              .fontWeight(FontWeight.SemiBold)
              .fontColor(this.palette.ink3)
              .padding({ left: 4 });

            Column({ space: 0 }) {
              ForEach(
                facts.steps,
                (st: OverviewStep, idx: number) => {
                  Column() {
                    if (idx > 0) Divider().color(this.palette.lineSubtle).margin({ left: 38 });
                    Row({ space: 10 }) {
                      if (st.look === 'running') {
                        TurnDots({ phase: 'chase', color: this.palette.fox, dotGridSize: 13 });
                      } else {
                        KettuIcon({ icon: this.stepIcon(st.look), iconSize: 15, tint: this.stepTint(st.look) });
                      }
                      Column({ space: 1 }) {
                        Text(st.name.length > 0 ? st.name : `${workflowCopy(this.lang).overviewSteps} ${idx + 1}`)
                          .fontSize(13.5)
                          .fontWeight(st.look === 'running' || st.look === 'you' ? FontWeight.SemiBold : FontWeight.Normal)
                          .fontColor(this.palette.ink)
                          .maxLines(2)
                          .textOverflow({ overflow: TextOverflow.Ellipsis });
                        if (this.stepMetaLine(row.hostId, st).length > 0) {
                          Text(this.stepMetaLine(row.hostId, st))
                            .fontSize(11.5)
                            .fontColor(this.palette.ink3);
                        }
                      }
                      .alignItems(HorizontalAlign.Start)
                      .layoutWeight(1);
                    }
                    .width('100%')
                    .padding({ left: 12, right: 12, top: 10, bottom: 10 })
                    .alignItems(VerticalAlign.Center);
                  }
                  .width('100%');
                },
                (st: OverviewStep): string => `${st.id}:${st.look}`,
              );
            }
            .width('100%')
            .borderRadius(14)
            .backgroundColor(this.palette.card)
            .border({ width: 0.75, color: this.palette.lineSubtle })
            .clip(true);
          }
          .width('100%')
          .alignItems(HorizontalAlign.Start);
        }

        // Sub-sessions section
        if (facts.subSessions.length > 0) {
          Column({ space: 8 }) {
            Text(workflowCopy(this.lang).overviewSubsessions)
              .fontSize(12.5)
              .fontWeight(FontWeight.SemiBold)
              .fontColor(this.palette.ink3)
              .padding({ left: 4 });

            Column({ space: 0 }) {
              ForEach(
                facts.subSessions,
                (ch: HomeChild, idx: number) => {
                  Column() {
                    if (idx > 0) Divider().color(this.palette.lineSubtle).margin({ left: 38 });
                    Row({ space: 10 }) {
                      KettuIcon({ icon: 'subsession', iconSize: 15, tint: this.palette.ink3 });
                      Text(ch.session?.title && ch.session.title.length > 0 ? ch.session.title : ch.id)
                        .fontSize(13.5)
                        .fontWeight(FontWeight.Medium)
                        .fontColor(this.palette.ink)
                        .maxLines(1)
                        .textOverflow({ overflow: TextOverflow.Ellipsis })
                        .layoutWeight(1);
                      KettuIcon({ icon: 'chevron-right', iconSize: 14, tint: this.palette.faint });
                    }
                    .width('100%')
                    .padding({ left: 12, right: 12, top: 10, bottom: 10 })
                    .onClick((): void => {
                      if (ch.session !== undefined) this.onOpenSession(ch.session.id);
                    });
                  }
                  .width('100%');
                },
                (ch: HomeChild): string => ch.id,
              );
            }
            .width('100%')
            .borderRadius(14)
            .backgroundColor(this.palette.card)
            .border({ width: 0.75, color: this.palette.lineSubtle })
            .clip(true);
          }
          .width('100%')
          .alignItems(HorizontalAlign.Start);
        }
      }
      .width('100%')
      .padding({ left: 16, right: 16, top: 14, bottom: this.bottomInset + 90 })
      .alignItems(HorizontalAlign.Start);
    }
    .width('100%')
    .layoutWeight(1)
    .scrollBar(BarState.Off)
    .edgeEffect(EdgeEffect.Spring);
  }

  private stepMetaLine(hostId: string, st: OverviewStep): string {
    const parts: string[] = [];
    if (st.agentId !== undefined && st.agentId.length > 0) {
      parts.push(this.store.agentDisplayName(hostId, st.agentId));
    }
    if (st.startedAt !== undefined && st.endedAt !== undefined && st.endedAt > st.startedAt) {
      parts.push(formatCompactDuration(st.endedAt - st.startedAt, this.lang));
    }
    return parts.join(' · ');
  }

  @Builder
  private BottomOpenBar(row: OverviewRowModel) {
    Column() {
      Stack({ alignContent: Alignment.Center }) {
        Column()
          .width('100%')
          .height('100%')
          .borderRadius(18)
          .backgroundBlurStyle(BlurStyle.COMPONENT_ULTRA_THICK, {
            policy: BlurStyleActivePolicy.ALWAYS_ACTIVE,
            colorMode: this.isDark ? ThemeColorMode.DARK : ThemeColorMode.LIGHT,
            inactiveColor: this.palette.card,
          });

        Row() {
          Button({ type: ButtonType.Normal }) {
            Row({ space: 6 }) {
              KettuIcon({
                icon: row.node.kind === 'task' ? 'flowchart' : 'sessions',
                iconSize: 15,
                tint: this.palette.primaryInk,
              });
              Text(row.node.kind === 'task'
                ? workflowCopy(this.lang).overviewOpenTask
                : workflowCopy(this.lang).overviewOpenSession)
                .fontSize(14.5)
                .fontWeight(FontWeight.SemiBold)
                .fontColor(this.palette.primaryInk);
            }
          }
          .height(42)
          .width('100%')
          .borderRadius(13)
          .backgroundColor(this.palette.control)
          .onClick((): void => {
            if (row.node.kind === 'task' && row.node.task !== undefined) {
              this.onOpenTask(row.hostId, row.node.task.id);
            } else if (row.node.session !== undefined) {
              this.onOpenSession(row.node.session.id);
            }
          });
        }
        .width('100%')
        .padding(10);
      }
      .width('100%')
      .borderRadius(18)
      .border({ width: 0.5, color: this.isDark ? '#30FFFFFF' : this.palette.line })
      .shadow({ radius: 12, color: this.isDark ? '#40000000' : '#16000000', offsetY: 3 })
      .clip(true);
    }
    .width('100%')
    .padding({ left: 14, right: 14, bottom: this.bottomInset + 10 });
  }
}
