// Interactive sheets opened from the session bar's panel menu (`...`) and title menu:
// - SessionPanelSheet: Files, Changes, Artifacts, Terminals & Devices, Board, Requests.
// - PullRequestPreviewSheet: Displays GitHub PR status, checks, diff size, and link actions.

import { common } from '@kit.AbilityKit';
import { pasteboard } from '@kit.BasicServicesKit';
import type {
  ArtifactSummary,
  BackgroundTask,
  DiffFile,
  DiffLine,
  MobileDeviceInfo,
  RanModel,
  SessionBrowserTab,
  SessionSummary,
  TerminalInfoFull,
} from '@kettu/kit';
import {
  browserTabDisplayName,
  browserTabSubtitle,
  elapsed,
  isSubSessionFailed,
  isSubSessionRunning,
  isSubSessionWaiting,
  modelLine,
  modelNameOnly,
  pullRequestIcon,
  pullRequestStateLabel,
  rawSessionIdOf,
  sessionFolderOf,
  subagentDisplayTitle,
} from '@kettu/kit';
import type { AppStore } from '../state/AppStore';
import type { SwarmSidebarMember } from '../state/SwarmProtocol';
import type {
  GitChangedFile,
  GitFileDiffResult,
  GitPullRequestDetail,
  HostFileContent,
  HostMobileDevice,
  HostTerminalInfo,
  ModelRequestsOverviewData,
  ModelRequestsPageData,
  ModelRequestSummaryItem,
  ModelRequestTurnGroup,
} from '../state/LiveSessions';
import type { ThemePalette } from '../theme/Palette';
import { formatCount } from '../state/CountWords';
import { TurnDots } from './TurnDots';
import type { KettuStrings } from '../theme/Strings';
import { sessionStrings } from '../theme/SessionStrings';
import { MONO_FONT_FAMILY, scaledFont } from '../theme/Typography';
import { workbenchSwarmCopy } from '../theme/WorkbenchSwarmStrings';
import type { WorkbenchSwarmCopy } from '../theme/WorkbenchSwarmStrings';
import { ArtifactPreview } from './ArtifactPreview';
import { ChangesPage } from './ChangesPage';
import { ModelNameLine } from './ComposerParts';
import { DiffBlock } from './DiffBlock';
import { FilesPage } from './FilesPage';
import { KettuIcon } from './KettuIcon';
import { prStateColor } from './SessionBarMenus';
import type { SessionSheetPanelKind } from './SessionBarMenus';
import { SiteIconBadge } from './SiteIconBadge';
import {
  SubagentLeadingMark,
  SubagentLineView,
  SubagentRowView,
  SubagentStateMark,
  formatSubagentTook,
  formatSubagentTools,
  isLargeTextScale,
  subagentStateWord,
} from './SubagentRows';
import { SYSTEM_FONT_SCALE_KEY } from '../entryability/EntryAbility';
import { UsageFormat } from './UsageFormat';
import { ArtifactViewerPage } from '../pages/ArtifactViewerPage';
import { DeviceViewerPage } from '../pages/DeviceViewerPage';
import { SurfacesPage } from '../pages/SurfacesPage';
import { TerminalPage } from '../pages/TerminalPage';
import { BackArrow } from './BackStep';

function buildUnifiedDiff(result: GitFileDiffResult): DiffFile {
  const oldLines = result.oldText !== undefined ? result.oldText.split('\n') : [];
  const newLines = result.newText !== undefined ? result.newText.split('\n') : [];
  let prefix = 0;
  let suffix = 0;
  while (prefix < oldLines.length && prefix < newLines.length && oldLines[prefix] === newLines[prefix]) prefix++;
  while (suffix < oldLines.length - prefix && suffix < newLines.length - prefix &&
    oldLines[oldLines.length - 1 - suffix] === newLines[newLines.length - 1 - suffix]) suffix++;
  const removed = oldLines.length - prefix - suffix;
  const added = newLines.length - prefix - suffix;
  const lines: DiffLine[] = [];
  for (let i = Math.max(0, prefix - 3); i < prefix; i++) {
    lines.push({ kind: 'context', oldLine: i + 1, newLine: i + 1, text: oldLines[i] });
  }
  for (let i = prefix; i < prefix + removed; i++) {
    lines.push({ kind: 'remove', oldLine: i + 1, text: oldLines[i] });
  }
  for (let i = prefix; i < prefix + added; i++) {
    lines.push({ kind: 'add', newLine: i + 1, text: newLines[i] });
  }
  for (let i = 0; i < Math.min(suffix, 3); i++) {
    lines.push({
      kind: 'context',
      oldLine: prefix + removed + 1 + i,
      newLine: prefix + added + 1 + i,
      text: newLines[prefix + added + i],
    });
  }
  return { path: result.path, added, removed, lines };
}

@Component
export struct SessionPanelSheet {
  @ObjectLink store: AppStore;
  @Prop panel: SessionSheetPanelKind = 'files';
  @Prop sessionId: string = '';
  @Prop palette: ThemePalette;
  @Prop strings: KettuStrings;
  @Prop isDark: boolean = false;
  @Prop hostIdOverride: string = '';
  @Prop projectPathOverride: string = '';
  @Prop embedded: boolean = false;

  // Files state
  @State private loading: boolean = false;
  @State private errorText: string = '';
  @State private filePaths: string[] = [];
  @State private filesTruncated: boolean = false;
  @State private fileFilter: string = '';
  @State private selectedFile: HostFileContent | undefined = undefined;
  @State private fileBusy: boolean = false;

  // Changes state
  @State private changedFiles: GitChangedFile[] = [];
  @State private selectedDiff: GitFileDiffResult | undefined = undefined;
  @State private diffBusy: boolean = false;

  // Artifacts state
  @State private detailArtifact: ArtifactSummary | undefined = undefined;
  @State private artifactScope: 'project' | 'session' = 'project';
  // Interactive Surfaces state (Terminals & Mobile Devices)
  @State private activeTerminalId: string = '';
  @State private activeTerminalInfo: TerminalInfoFull | null = null;
  @State private activeDevice: MobileDeviceInfo | null = null;
  @State private surfaceBusy: boolean = false;
  @State private fullTerminals: TerminalInfoFull[] = [];
  @State private fullDevices: MobileDeviceInfo[] = [];

  // Board task output state
  @State private taskOutputTitle: string = '';
  @State private taskOutputText: string = '';
  @State private taskOutputBusy: boolean = false;

  // Requests state
  @State private reqOverview: ModelRequestsOverviewData | null = null;
  @State private reqPage: ModelRequestsPageData | null = null;
  @State private rawExpandedId: string = '';
  @State private rawJsonText: string = '';
  @State private rawBusy: boolean = false;

  onClose: () => void = () => {};
  onOpenSession: (fullSessionId: string) => void = () => {};
  onHandoffToComposer?: (prompt: string) => void;

  aboutToAppear(): void {
    void this.loadPanel();
  }

  private hostId(): string {
    if (this.hostIdOverride.length > 0) return this.hostIdOverride;
    const h = this.store.activeSummary?.hostId;
    if (h !== undefined && h.length > 0) return h;
    const slash = this.sessionId.indexOf('/');
    return slash > 0 ? this.sessionId.substring(0, slash) : '';
  }

  private folder(): string {
    if (this.projectPathOverride.length > 0) return this.projectPathOverride;
    return sessionFolderOf(this.store.activeSummary, this.store.activeThread);
  }

  private projectPath(): string {
    if (this.projectPathOverride.length > 0) return this.projectPathOverride;
    return this.store.activeSummary?.projectPath || this.store.activeThread.projectPath || '';
  }

  private wbCopy(): WorkbenchSwarmCopy {
    return workbenchSwarmCopy(this.strings.language);
  }

  private sessionArtifacts(): ArtifactSummary[] {
    const hId = this.hostId();
    const rawId = rawSessionIdOf(this.sessionId);
    if (rawId.length === 0) return [];
    return this.store.artifacts.filter((a: ArtifactSummary): boolean =>
      a.hostId === hId && a.sessionId === rawId);
  }

  private filteredArtifacts(): ArtifactSummary[] {
    if (this.artifactScope === 'session' && this.sessionId.length > 0) {
      return this.sessionArtifacts();
    }
    return this.projectArtifacts();
  }

  private zh(): boolean {
    return this.strings.language === 'zh-CN';
  }

  private panelSubtitle(): string {
    if (this.panel !== 'board' || this.hasSubView()) return '';
    const copy = sessionStrings(this.strings.language);
    const agents = this.boardSubagents();
    const waiting = agents.filter((s: SessionSummary): boolean => isSubSessionWaiting(s)).length;
    const runningAgents = agents.filter((s: SessionSummary): boolean => !isSubSessionWaiting(s) && isSubSessionRunning(s)).length;
    const runningTasks = (this.store.activeThread.background ?? []).filter((t: BackgroundTask): boolean => t.status === 'running').length;
    const running = runningAgents + runningTasks;
    const parts: string[] = [];
    if (running > 0) parts.push(copy.runningCount.replace('{count}', String(running)));
    if (waiting > 0) parts.push(formatCount(waiting, copy.needsYouCount, copy.needYouCount));
    return parts.join(' · ');
  }

  private boardSubagents(): SessionSummary[] {
    return this.store.directSubagentsOf(this.sessionId);
  }

  private boardWaitingSubagents(): SessionSummary[] {
    return this.boardSubagents().filter((s: SessionSummary): boolean => isSubSessionWaiting(s));
  }

  private boardRunningSubagents(): SessionSummary[] {
    return this.boardSubagents().filter((s: SessionSummary): boolean => !isSubSessionWaiting(s) && isSubSessionRunning(s));
  }

  private boardEndedSubagents(): SessionSummary[] {
    return this.boardSubagents()
      .filter((s: SessionSummary): boolean => !isSubSessionWaiting(s) && !isSubSessionRunning(s))
      .sort((a: SessionSummary, b: SessionSummary): number => b.updatedAt - a.updatedAt);
  }

  private boardLiveTasks(): BackgroundTask[] {
    return (this.store.activeThread.background ?? [])
      .filter((t: BackgroundTask): boolean => t.status === 'running')
      .sort((a: BackgroundTask, b: BackgroundTask): number => (b.startedAt ?? 0) - (a.startedAt ?? 0));
  }

  private boardDoneTasks(): BackgroundTask[] {
    return (this.store.activeThread.background ?? [])
      .filter((t: BackgroundTask): boolean => t.status !== 'running')
      .sort((a: BackgroundTask, b: BackgroundTask): number => (b.endedAt ?? 0) - (a.endedAt ?? 0));
  }

  private taskTook(task: BackgroundTask): string {
    const start = task.startedAt ?? 0;
    if (start <= 0) return '';
    const end = task.endedAt ?? (Date.now() - this.store.onPhoneClock(this.hostId(), 0));
    return elapsed(Math.max(0, end - start), this.zh());
  }

  private taskEndedMeta(task: BackgroundTask): string {
    const copy = sessionStrings(this.strings.language);
    const took = this.taskTook(task);
    let note = '';
    if (task.status === 'stopped') {
      note = copy.stopped;
    } else {
      const m = (task.summary ?? '').match(/\(exit code (-?\d+)\)/);
      if (m !== null) {
        note = copy.boardExitCode.replace('{code}', (): string => m[1]);
      } else if (task.status === 'failed') {
        note = task.summary || copy.failed;
      }
    }
    if (note.length > 0 && took.length > 0) return `${note} · ${took}`;
    return note || took;
  }

  private panelTitle(): string {
    const copy = sessionStrings(this.strings.language);
    switch (this.panel) {
      case 'files': return copy.panelFiles;
      case 'changes': return copy.panelChanges;
      case 'artifacts': return copy.panelArtifacts;
      case 'surfaces': return copy.panelSurfaces;
      case 'board': return copy.panelBoard;
      case 'requests': return copy.panelRequests;
    }
  }

  private async loadPanel(): Promise<void> {
    this.loading = true;
    this.errorText = '';
    const hId = this.hostId();
    const dir = this.folder();
    try {
      if (this.panel === 'files') {
        if (dir.length > 0) {
          const res = await this.store.listProjectFiles(hId, dir);
          this.filePaths = res.paths;
          this.filesTruncated = res.truncated;
        }
      } else if (this.panel === 'changes') {
        if (dir.length > 0) {
          this.changedFiles = await this.store.gitChanges(hId, dir);
        }
      } else if (this.panel === 'artifacts') {
        await this.store.refreshArtifacts(hId);
      } else if (this.panel === 'surfaces') {
        const res = await Promise.all([
          this.store.refreshSurfaces(hId),
          this.store.refreshBrowserTabs(this.sessionId),
          this.store.listTerminalsFull(hId, dir.length > 0 ? dir : undefined).catch((): TerminalInfoFull[] => []),
          this.store.listMobileDevicesFull(hId).catch((): MobileDeviceInfo[] => []),
        ]);
        this.fullTerminals = res[2];
        this.fullDevices = res[3];
      } else if (this.panel === 'requests') {
        const pair = await Promise.all([
          this.store.fetchModelRequestsOverview(this.sessionId),
          this.store.fetchModelRequests(this.sessionId),
        ]);
        this.reqOverview = pair[0];
        this.reqPage = pair[1];
      }
    } catch (error) {
      this.errorText = error instanceof Error ? error.message : String(error);
    } finally {
      this.loading = false;
    }
  }

  private async openFile(path: string): Promise<void> {
    this.fileBusy = true;
    this.errorText = '';
    try {
      this.selectedFile = await this.store.readProjectFile(this.hostId(), this.folder(), path);
    } catch (error) {
      this.errorText = error instanceof Error ? error.message : String(error);
    } finally {
      this.fileBusy = false;
    }
  }

  private async openFileDiff(file: GitChangedFile): Promise<void> {
    this.diffBusy = true;
    this.errorText = '';
    try {
      this.selectedDiff = await this.store.gitFileDiff(this.hostId(), this.folder(), file.path, file.oldPath ?? null);
    } catch (error) {
      this.errorText = error instanceof Error ? error.message : String(error);
    } finally {
      this.diffBusy = false;
    }
  }

  private async openTaskOutput(task: BackgroundTask): Promise<void> {
    this.taskOutputTitle = task.title || task.command || task.id;
    this.taskOutputBusy = true;
    this.taskOutputText = '';
    try {
      const res = await this.store.readTaskOutput(this.sessionId, task.id);
      this.taskOutputText = res.output;
    } catch (error) {
      this.taskOutputText = error instanceof Error ? error.message : String(error);
    } finally {
      this.taskOutputBusy = false;
    }
  }

  private requestModel(req: ModelRequestSummaryItem): RanModel {
    if (req.model !== undefined && req.model.length > 0) return this.store.ranModelOf(this.sessionId, req.model);
    return { words: modelNameOnly(this.reqPage?.source || 'Model'), effort: '' };
  }

  private async toggleRequestRaw(req: ModelRequestSummaryItem): Promise<void> {
    if (this.rawExpandedId === req.id) {
      this.rawExpandedId = '';
      this.rawJsonText = '';
      return;
    }
    this.rawExpandedId = req.id;
    this.rawBusy = true;
    this.rawJsonText = '';
    try {
      this.rawJsonText = await this.store.fetchModelRequestRaw(this.sessionId, req.raw, false);
    } catch (error) {
      this.rawJsonText = error instanceof Error ? error.message : String(error);
    } finally {
      this.rawBusy = false;
    }
  }

  private filteredFiles(): string[] {
    const q = this.fileFilter.trim().toLowerCase();
    const list = q.length === 0 ? this.filePaths :
      this.filePaths.filter((p: string): boolean => p.toLowerCase().includes(q));
    return list.slice(0, 200);
  }

  private projectArtifacts(): ArtifactSummary[] {
    const hId = this.hostId();
    const proj = this.projectPath();
    const rawId = rawSessionIdOf(this.sessionId);
    return this.store.artifacts.filter((a: ArtifactSummary): boolean =>
      a.hostId === hId && ((proj.length > 0 && a.project === proj) || a.sessionId === rawId));
  }

  private sessionTerminals(): HostTerminalInfo[] {
    const rawId = rawSessionIdOf(this.sessionId);
    const list = this.store.sessionTerminalsByHost[this.hostId()] ?? [];
    const mine = list.filter((t: HostTerminalInfo): boolean => t.sessionId === rawId);
    return mine.length > 0 ? mine : list;
  }

  private sessionDevices(): HostMobileDevice[] {
    const rawId = rawSessionIdOf(this.sessionId);
    const list = this.store.sessionDevicesByHost[this.hostId()] ?? [];
    const mine = list.filter((d: HostMobileDevice): boolean => d.sessionId === rawId);
    return mine.length > 0 ? mine : list;
  }

  private hostSessions(): SessionSummary[] {
    return this.store.allHostSessions(this.hostId());
  }

  private async createAndOpenTerminal(folderRel: string = ''): Promise<void> {
    if (this.surfaceBusy) return;
    const hId = this.hostId();
    const dir = this.folder();
    if (hId.length === 0 || dir.length === 0) return;
    this.surfaceBusy = true;
    try {
      const rawSid = rawSessionIdOf(this.sessionId);
      const created = await this.store.terminalCreate(hId, dir, 80, 24, rawSid, folderRel.length > 0 ? folderRel : undefined);
      if (created !== null) {
        this.activeTerminalInfo = created;
        this.activeTerminalId = created.id;
        this.fullTerminals = this.fullTerminals.concat([created]);
      }
    } catch (err) {
      this.store.showToast(err instanceof Error ? err.message : String(err));
    } finally {
      this.surfaceBusy = false;
    }
  }

  private hasSubView(): boolean {
    return this.selectedFile !== undefined || this.selectedDiff !== undefined ||
      this.detailArtifact !== undefined || this.taskOutputTitle.length > 0 ||
      this.activeTerminalId.length > 0 || this.activeDevice !== null;
  }

  private closeSubView(): void {
    this.selectedFile = undefined;
    this.selectedDiff = undefined;
    this.detailArtifact = undefined;
    this.taskOutputTitle = '';
    this.taskOutputText = '';
    this.activeTerminalId = '';
    this.activeTerminalInfo = null;
    this.activeDevice = null;
  }

  build() {
    Column({ space: 0 }) {
      // Top bar (hidden when embedded in Workbench Sheet / Tablet Pane)
      if (!this.embedded) {
        Row({ space: 10 }) {
          if (this.hasSubView()) {
            Row() {
              BackArrow({ iconSize: 18, tint: this.palette.ink, onBack: (): void => this.closeSubView() });
            }
            .width(34)
            .height(34)
            .justifyContent(FlexAlign.Center)
            .borderRadius(17)
            .backgroundColor(this.palette.subtle)
            .onClick((): void => this.closeSubView());
          }
          Column({ space: 1 }) {
            Text(this.hasSubView()
              ? (this.selectedFile?.path || this.selectedDiff?.path || this.detailArtifact?.title || this.taskOutputTitle)
              : this.panelTitle())
              .fontSize(scaledFont(17, this.store.textSizeIndex))
              .fontWeight(FontWeight.Medium)
              .fontColor(this.palette.ink)
              .maxLines(1)
              .textOverflow({ overflow: TextOverflow.Ellipsis });
            if (this.panelSubtitle().length > 0) {
              Text(this.panelSubtitle())
                .fontSize(scaledFont(12.5, this.store.textSizeIndex))
                .fontColor(this.palette.ink3)
                .maxLines(1);
            }
          }
          .alignItems(HorizontalAlign.Start)
          .layoutWeight(1);

          if (!this.hasSubView() && this.panel !== 'board') {
            Row() {
              KettuIcon({ icon: 'refresh', iconSize: 16, tint: this.palette.ink2 });
            }
            .width(34)
            .height(34)
            .justifyContent(FlexAlign.Center)
            .borderRadius(17)
            .backgroundColor(this.palette.subtle)
            .onClick((): void => { void this.loadPanel(); });
          }

          Row() {
            KettuIcon({ icon: 'close', iconSize: 16, tint: this.palette.ink3 });
          }
          .width(34)
          .height(34)
          .justifyContent(FlexAlign.Center)
          .borderRadius(17)
          .backgroundColor(this.palette.subtle)
          .onClick((): void => this.onClose());
        }
        .width('100%')
        .padding({ left: 18, right: 14, top: 18, bottom: 12 })
        .alignItems(VerticalAlign.Center);

        Divider().color(this.palette.lineSubtle);
      }

      if (this.loading) {
        Column() {
          TurnDots({ phase: 'read', color: this.palette.ink3, dotGridSize: 22 });
        }
        .width('100%')
        .layoutWeight(1)
        .justifyContent(FlexAlign.Center);
      } else if (this.errorText.length > 0) {
        Column({ space: 10 }) {
          Text(this.errorText)
            .fontSize(scaledFont(14, this.store.textSizeIndex))
            .fontColor(this.palette.danger)
            .textAlign(TextAlign.Center);
          Button(this.strings.retry)
            .height(34)
            .fontColor(this.palette.control)
            .backgroundColor(this.palette.subtle)
            .borderRadius(12)
            .onClick((): void => { void this.loadPanel(); });
        }
        .width('100%')
        .layoutWeight(1)
        .padding(24)
        .justifyContent(FlexAlign.Center);
      } else if (this.panel === 'files') {
        FilesPage({
          store: this.store,
          hostId: this.hostId(),
          projectPath: this.folder(),
          palette: this.palette,
          language: this.strings.language,
          isDark: this.isDark,
          onMentionPath: (rel: string): void => {
            if (this.onHandoffToComposer !== undefined) {
              this.onHandoffToComposer(`@${rel} `);
              this.onClose();
            }
          },
          onOpenInTerminal: (folderRel: string): void => {
            void this.createAndOpenTerminal(folderRel);
          },
        }).layoutWeight(1).width('100%');
      } else if (this.panel === 'changes') {
        ChangesPage({
          store: this.store,
          hostId: this.hostId(),
          projectPath: this.folder(),
          palette: this.palette,
          language: this.strings.language,
          onHandoffToComposer: (prompt: string): void => {
            if (this.onHandoffToComposer !== undefined) {
              this.onHandoffToComposer(prompt);
              this.onClose();
            }
          },
        }).layoutWeight(1).width('100%');
      } else if (this.panel === 'artifacts') {
        this.ArtifactsBody();
      } else if (this.panel === 'surfaces') {
        this.SurfacesBody();
      } else if (this.panel === 'board') {
        this.BoardBody();
      } else if (this.panel === 'requests') {
        this.RequestsBody();
      }
    }
    .width('100%')
    .height('100%')
    .backgroundColor(this.palette.card);
  }

  // MARK: Files

  @Builder
  private FilesBody() {
    if (this.fileBusy) {
      Column() { TurnDots({ phase: 'read', color: this.palette.ink3, dotGridSize: 20 }); }
        .width('100%').layoutWeight(1).justifyContent(FlexAlign.Center);
    } else if (this.selectedFile !== undefined) {
      Scroll() {
        Column({ space: 8 }) {
          if (this.selectedFile.kind === 'text' && this.selectedFile.text !== undefined) {
            Text(this.selectedFile.text)
              .fontSize(scaledFont(12.5, this.store.textSizeIndex))
              .fontFamily(MONO_FONT_FAMILY)
              .fontColor(this.palette.ink)
              .copyOption(CopyOptions.LocalDevice)
              .width('100%');
          } else if (this.selectedFile.kind === 'too-large') {
            Text(this.zh() ? '文件过大，无法直接预览。' : 'This file is too large to preview.')
              .fontSize(scaledFont(14, this.store.textSizeIndex))
              .fontColor(this.palette.ink3);
          } else {
            Text(this.zh() ? '二进制或媒体文件，无法以文本预览。' : 'Binary or media file cannot be shown as text.')
              .fontSize(scaledFont(14, this.store.textSizeIndex))
              .fontColor(this.palette.ink3);
          }
        }
        .width('100%')
        .alignItems(HorizontalAlign.Start)
        .padding(16);
      }
      .align(Alignment.Top)
      .layoutWeight(1)
      .width('100%');
    } else {
      Column({ space: 8 }) {
        Row({ space: 8 }) {
          KettuIcon({ icon: 'search', iconSize: 16, tint: this.palette.ink3 });
          TextInput({ text: this.fileFilter, placeholder: this.zh() ? '筛选文件…' : 'Filter files…' })
            .fontSize(scaledFont(14.5, this.store.textSizeIndex))
            .fontColor(this.palette.ink)
            .placeholderColor(this.palette.faint)
            .backgroundColor(Color.Transparent)
            .layoutWeight(1)
            .height(34)
            .onChange((val: string): void => { this.fileFilter = val; });
        }
        .padding({ left: 12, right: 12 })
        .margin({ left: 16, right: 16, top: 10 })
        .height(38)
        .borderRadius(12)
        .backgroundColor(this.palette.subtle);

        if (this.filteredFiles().length === 0) {
          Column() {
            Text(this.zh() ? '没有找到文件' : 'No files')
              .fontSize(scaledFont(14, this.store.textSizeIndex))
              .fontColor(this.palette.ink3);
          }
          .width('100%')
          .layoutWeight(1)
          .justifyContent(FlexAlign.Center);
        } else {
          List({ space: 2 }) {
            ForEach(this.filteredFiles(), (filePath: string) => {
              ListItem() {
                Row({ space: 10 }) {
                  KettuIcon({ icon: 'file', iconSize: 16, tint: this.palette.ink3 });
                  Text(filePath)
                    .fontSize(scaledFont(13.5, this.store.textSizeIndex))
                    .fontFamily(MONO_FONT_FAMILY)
                    .fontColor(this.palette.ink)
                    .maxLines(1)
                    .textOverflow({ overflow: TextOverflow.Ellipsis })
                    .layoutWeight(1);
                  KettuIcon({ icon: 'chevron-right', iconSize: 14, tint: this.palette.faint });
                }
                .width('100%')
                .constraintSize({ minHeight: 42 })
                .padding({ left: 16, right: 16, top: 8, bottom: 8 })
                .onClick((): void => { void this.openFile(filePath); });
              }
            }, (filePath: string): string => filePath);
          }
          .width('100%')
          .layoutWeight(1);
        }
      }
      .width('100%')
      .layoutWeight(1);
    }
  }

  // MARK: Changes

  @Builder
  private ChangesBody() {
    if (this.diffBusy) {
      Column() { TurnDots({ phase: 'read', color: this.palette.ink3, dotGridSize: 20 }); }
        .width('100%').layoutWeight(1).justifyContent(FlexAlign.Center);
    } else if (this.selectedDiff !== undefined) {
      Scroll() {
        Column({ space: 10 }) {
          if (this.selectedDiff.binary) {
            Text(this.zh() ? '二进制文件差异' : 'Binary file diff')
              .fontSize(scaledFont(14, this.store.textSizeIndex))
              .fontColor(this.palette.ink3);
          } else if (this.selectedDiff.tooLarge) {
            Text(this.zh() ? '差异过大，无法完整显示。' : 'Diff is too large to display.')
              .fontSize(scaledFont(14, this.store.textSizeIndex))
              .fontColor(this.palette.ink3);
          } else {
            DiffBlock({
              diff: buildUnifiedDiff(this.selectedDiff),
              palette: this.palette,
              textSizeIndex: this.store.textSizeIndex,
            });
          }
        }
        .width('100%')
        .padding(16);
      }
      .align(Alignment.Top)
      .layoutWeight(1)
      .width('100%');
    } else if (this.changedFiles.length === 0) {
      Column() {
        Text(sessionStrings(this.strings.language).noChanges)
          .fontSize(scaledFont(14.5, this.store.textSizeIndex))
          .fontColor(this.palette.ink3);
      }
      .width('100%')
      .layoutWeight(1)
      .justifyContent(FlexAlign.Center);
    } else {
      List({ space: 2 }) {
        ForEach(this.changedFiles, (file: GitChangedFile) => {
          ListItem() {
            Row({ space: 10 }) {
              Text(file.status.substring(0, 1).toUpperCase())
                .fontSize(scaledFont(11, this.store.textSizeIndex))
                .fontWeight(FontWeight.Bold)
                .fontColor(file.status === 'deleted' ? this.palette.dangerStrong :
                  (file.status === 'added' || file.status === 'untracked') ? this.palette.ok : this.palette.control)
                .width(18)
                .textAlign(TextAlign.Center);
              Text(file.path)
                .fontSize(scaledFont(13.5, this.store.textSizeIndex))
                .fontFamily(MONO_FONT_FAMILY)
                .fontColor(this.palette.ink)
                .maxLines(1)
                .textOverflow({ overflow: TextOverflow.Ellipsis })
                .layoutWeight(1);
              if ((file.insertions ?? 0) > 0 || (file.deletions ?? 0) > 0) {
                Row({ space: 5 }) {
                  if ((file.insertions ?? 0) > 0) {
                    Text(`+${file.insertions}`)
                      .fontSize(scaledFont(12, this.store.textSizeIndex))
                      .fontColor(this.palette.ok);
                  }
                  if ((file.deletions ?? 0) > 0) {
                    Text(`\u2212${file.deletions}`)
                      .fontSize(scaledFont(12, this.store.textSizeIndex))
                      .fontColor(this.palette.dangerStrong);
                  }
                }
              }
              KettuIcon({ icon: 'chevron-right', iconSize: 14, tint: this.palette.faint });
            }
            .width('100%')
            .constraintSize({ minHeight: 44 })
            .padding({ left: 16, right: 16, top: 8, bottom: 8 })
            .onClick((): void => { void this.openFileDiff(file); });
          }
        }, (file: GitChangedFile): string => file.path);
      }
      .width('100%')
      .layoutWeight(1);
    }
  }

  // MARK: Artifacts

  @Builder
  private ArtifactsBody() {
    if (this.detailArtifact !== undefined) {
      Column() {
        ArtifactViewerPage({
          store: this.store,
          art: this.detailArtifact,
          palette: this.palette,
          language: this.strings.language,
          isDark: this.isDark,
          ownToasts: !this.embedded,
          onClose: (): void => { this.detailArtifact = undefined; },
        });
      }
      .width('100%')
      .layoutWeight(1);
    } else {
      Column({ space: 0 }) {
        // Scope filter pills: `This session (N)` / `In this project (M)` (default: In this project)
        if (this.sessionId.length > 0) {
          Row({ space: 8 }) {
            Text(`${this.wbCopy().artifactsThisSession} (${this.sessionArtifacts().length})`)
              .fontSize(12.5)
              .fontWeight(FontWeight.Medium)
              .fontColor(this.artifactScope === 'session' ? this.palette.onFill : this.palette.ink2)
              .padding({ left: 11, right: 11, top: 6, bottom: 6 })
              .borderRadius(999)
              .backgroundColor(this.artifactScope === 'session' ? this.palette.inkFill : this.palette.subtle)
              .onClick((): void => { this.artifactScope = 'session'; });

            Text(`${this.wbCopy().artifactsInProject} (${this.projectArtifacts().length})`)
              .fontSize(12.5)
              .fontWeight(FontWeight.Medium)
              .fontColor(this.artifactScope === 'project' ? this.palette.onFill : this.palette.ink2)
              .padding({ left: 11, right: 11, top: 6, bottom: 6 })
              .borderRadius(999)
              .backgroundColor(this.artifactScope === 'project' ? this.palette.inkFill : this.palette.subtle)
              .onClick((): void => { this.artifactScope = 'project'; });
          }
          .width('100%')
          .padding({ left: 16, right: 16, top: 10, bottom: 10 });
        }

        if (this.filteredArtifacts().length === 0) {
          Column({ space: 6 }) {
            KettuIcon({ icon: 'artifacts', iconSize: 28, tint: this.palette.faint });
            Text(this.artifactScope === 'session' && this.sessionId.length > 0
              ? this.wbCopy().artifactsEmptySession
              : this.wbCopy().artifactsEmptyProject)
              .fontSize(scaledFont(15, this.store.textSizeIndex))
              .fontWeight(600)
              .fontColor(this.palette.ink);
            Text(this.wbCopy().artifactsEmptyDetail)
              .fontSize(scaledFont(13, this.store.textSizeIndex))
              .fontColor(this.palette.ink3)
              .textAlign(TextAlign.Center);
          }
          .width('100%')
          .layoutWeight(1)
          .padding(28)
          .justifyContent(FlexAlign.Center);
        } else {
          List({ space: 8 }) {
            ForEach(this.filteredArtifacts(), (art: ArtifactSummary) => {
              ListItem() {
                Row({ space: 12 }) {
                  Stack({ alignContent: Alignment.Center }) {
                    KettuIcon({ icon: 'artifacts', iconSize: 18, tint: this.palette.control });
                  }
                  .width(36)
                  .height(36)
                  .borderRadius(10)
                  .backgroundColor(this.palette.card)
                  .border({ width: 0.5, color: this.palette.lineSubtle });

                  Column({ space: 3 }) {
                    Row({ space: 6 }) {
                      Text(art.title || art.id)
                        .fontSize(scaledFont(14.5, this.store.textSizeIndex))
                        .fontWeight(FontWeight.Medium)
                        .fontColor(this.palette.ink)
                        .maxLines(1)
                        .textOverflow({ overflow: TextOverflow.Ellipsis })
                        .layoutWeight(1);
                      if (this.artifactScope === 'project' && this.sessionId.length > 0 && art.sessionId === rawSessionIdOf(this.sessionId)) {
                        Text(this.wbCopy().artifactsThisSession)
                          .fontSize(10.5)
                          .fontWeight(FontWeight.Medium)
                          .fontColor(this.palette.control)
                          .padding({ left: 7, right: 7, top: 2, bottom: 2 })
                          .borderRadius(999)
                          .backgroundColor(this.palette.controlTint);
                      }
                    }.width('100%').alignItems(VerticalAlign.Center);

                    Text(`v${art.version} · ${art.kind}`)
                      .fontSize(scaledFont(12, this.store.textSizeIndex))
                      .fontColor(this.palette.ink3);
                  }
                  .alignItems(HorizontalAlign.Start)
                  .layoutWeight(1);

                  KettuIcon({ icon: 'chevron-right', iconSize: 15, tint: this.palette.faint });
                }
                .width('100%')
                .padding({ left: 14, right: 14, top: 10, bottom: 10 })
                .borderRadius(14)
                .backgroundColor(this.palette.subtle)
                .onClick((): void => { this.detailArtifact = art; });
              }
              .padding({ left: 16, right: 16 });
            }, (art: ArtifactSummary): string => `${art.id}:${art.version}:${this.artifactScope}`);
          }
          .padding({ top: 4, bottom: 16 })
          .width('100%')
          .layoutWeight(1);
        }
      }
      .width('100%')
      .layoutWeight(1);
    }
  }

  private sessionBrowserTabs(): SessionBrowserTab[] {
    return this.store.browserTabsForSession(this.sessionId);
  }

  // MARK: Surfaces (Browser tabs, Terminals & Devices)

  @Builder
  private SurfacesBody() {
    SurfacesPage({
      store: this.store,
      hostId: this.hostId(),
      sessionId: this.sessionId,
      projectPath: this.folder(),
      initialFocus: 'auto',
      palette: this.palette,
      language: this.strings.language,
      isDark: this.isDark,
      embedded: true,
      onReferenceInConversation: (snippet: string): void => {
        if (this.onHandoffToComposer !== undefined) {
          this.onHandoffToComposer(snippet);
          this.onClose();
        }
      },
    }).layoutWeight(1).width('100%');
  }

  // MARK: Board (Sub-agents + Background tasks)

  private swarmMemberForSubagent(sub: SessionSummary): SwarmSidebarMember | undefined {
    const members = this.store.swarmSidebarMembersFor(this.sessionId);
    for (let i = 0; i < members.length; i++) {
      if (members[i].sessionId === sub.id || members[i].summary?.id === sub.id) {
        return members[i];
      }
    }
    return undefined;
  }

  @Builder
  private BoardBody() {
    if (this.taskOutputTitle.length > 0) {
      Scroll() {
        Column() {
          if (this.taskOutputBusy) {
            TurnDots({ phase: 'read', color: this.palette.ink3, dotGridSize: 20 });
          } else {
            Text(this.taskOutputText || (this.zh() ? '没有输出' : 'No output'))
              .fontSize(scaledFont(12.5, this.store.textSizeIndex))
              .fontFamily(MONO_FONT_FAMILY)
              .fontColor(this.palette.ink)
              .copyOption(CopyOptions.LocalDevice)
              .width('100%');
          }
        }
        .width('100%')
        .padding(16);
      }
      .align(Alignment.Top)
      .layoutWeight(1)
      .width('100%');
    } else {
      Scroll() {
        Column({ space: 0 }) {
          if (this.boardSubagents().length === 0 && (this.store.activeThread.background ?? []).length === 0 &&
            this.sessionArtifacts().length === 0) {
            Text(this.zh() ? '当前没有子智能体或后台命令' : 'No sub-agents or background commands')
              .fontSize(scaledFont(14.5, this.store.textSizeIndex))
              .fontColor(this.palette.ink3)
              .width('100%')
              .textAlign(TextAlign.Center)
              .padding({ top: 48 });
          }

          if (this.boardWaitingSubagents().length > 0 || this.boardRunningSubagents().length > 0 ||
            this.boardLiveTasks().length > 0) {
            Text(sessionStrings(this.strings.language).boardNow)
              .fontSize(scaledFont(13, this.store.textSizeIndex))
              .fontWeight(FontWeight.Medium)
              .fontColor(this.palette.ink3)
              .padding({ left: 20, right: 20, top: 12, bottom: 8 });

            Column() {
              Column({ space: 0 }) {
                ForEach(this.boardWaitingSubagents(), (sub: SessionSummary, idx: number) => {
                if (idx > 0) {
                  Row().width('100%').height(0.5).backgroundColor(this.palette.line).margin({ left: 52 });
                }
                BoardWaitingSubagentRow({
                  store: this.store,
                  summary: sub,
                  palette: this.palette,
                  strings: this.strings,
                  isDark: this.isDark,
                  swarmMember: this.swarmMemberForSubagent(sub),
                  onOpen: (): void => {
                    this.onClose();
                    this.onOpenSession(sub.id);
                  },
                });
              }, (sub: SessionSummary): string => `bw:${sub.id}:${sub.status ?? ''}:${sub.phase}:${sub.pendingRequestCount}:${sub.updatedAt}`);

              ForEach(this.boardRunningSubagents(), (sub: SessionSummary, idx: number) => {
                if (this.boardWaitingSubagents().length > 0 || idx > 0) {
                  Row().width('100%').height(0.5).backgroundColor(this.palette.line).margin({ left: 52 });
                }
                Row() {
                  SubagentRowView({
                    store: this.store,
                    summary: sub,
                    palette: this.palette,
                    strings: this.strings,
                    isDark: this.isDark,
                    markSize: 23,
                    markWidth: 28,
                    titleSize: 15.5,
                    surfaceColor: this.palette.card,
                    swarmMember: this.swarmMemberForSubagent(sub),
                  });
                }
                .width('100%')
                .constraintSize({ minHeight: 60 })
                .padding({ left: 13, right: 14, top: 9, bottom: 9 })
                .stateStyles({ pressed: { .backgroundColor(this.palette.hover) } })
                .onClick((): void => {
                  this.onClose();
                  this.onOpenSession(sub.id);
                });
              }, (sub: SessionSummary): string => `br:${sub.id}:${sub.status ?? ''}:${sub.phase}:${sub.updatedAt}:${this.store.swarmRevision}`);

              ForEach(this.boardLiveTasks(), (task: BackgroundTask, idx: number) => {
                if (this.boardWaitingSubagents().length > 0 || this.boardRunningSubagents().length > 0 || idx > 0) {
                  Row().width('100%').height(0.5).backgroundColor(this.palette.line).margin({ left: 52 });
                }
                Row({ space: 11 }) {
                  Stack({ alignContent: Alignment.Center }) {
                    KettuIcon({ icon: 'terminal', iconSize: 15, tint: this.palette.iconInk });
                  }
                  .width(28)
                  .height(28)
                  .borderRadius(8)
                  .backgroundColor(this.palette.subtle);

                  Column({ space: 2 }) {
                    Text(task.command || task.title || task.id)
                      .fontSize(scaledFont(14.5, this.store.textSizeIndex))
                      .fontFamily(MONO_FONT_FAMILY)
                      .fontColor(this.palette.ink)
                      .maxLines(1)
                      .textOverflow({ overflow: TextOverflow.Ellipsis });
                    Text(this.taskTook(task).length > 0
                      ? sessionStrings(this.strings.language).boardRunningPrefix.replace('{time}', (): string => this.taskTook(task))
                      : sessionStrings(this.strings.language).subagentRunning)
                      .fontSize(scaledFont(13, this.store.textSizeIndex))
                      .fontColor(this.palette.ink3)
                      .maxLines(1);
                  }
                  .alignItems(HorizontalAlign.Start)
                  .layoutWeight(1);

                  Button({ type: ButtonType.Capsule }) {
                    Row({ space: 5 }) {
                      KettuIcon({ icon: 'stop', iconSize: 11, tint: this.palette.dangerStrong });
                      Text(sessionStrings(this.strings.language).stopAction)
                        .fontSize(scaledFont(13, this.store.textSizeIndex))
                        .fontWeight(FontWeight.Medium)
                        .fontColor(this.palette.dangerStrong);
                    }
                    .padding({ left: 10, right: 11 });
                  }
                  .height(32)
                  .backgroundColor(this.palette.dangerTint)
                  .border({ width: 0.75, color: this.palette.dangerBorder, radius: 16 })
                  .onClick((): void => { void this.store.stopBackgroundTask(this.sessionId, task.id); });
                }
                .width('100%')
                .constraintSize({ minHeight: 60 })
                .padding({ left: 13, right: 12, top: 9, bottom: 9 })
                .alignItems(VerticalAlign.Center)
                .stateStyles({ pressed: { .backgroundColor(this.palette.hover) } })
                .onClick((): void => { void this.openTaskOutput(task); });
              }, (task: BackgroundTask): string => `bt:${task.id}:${task.status}`);
            }
              .width('100%')
              .backgroundColor(this.palette.card)
              .borderRadius(22)
              .border({ width: 0.5, color: this.palette.line })
              .shadow({ radius: 12, color: this.isDark ? '#33000000' : '#10000000', offsetY: 4 })
              .clip(true);
            }
            .width('100%')
            .padding({ left: 16, right: 16 });
          }

          if (this.boardEndedSubagents().length > 0 || this.boardDoneTasks().length > 0) {
            Text(sessionStrings(this.strings.language).boardEarlier)
              .fontSize(scaledFont(13, this.store.textSizeIndex))
              .fontWeight(FontWeight.Medium)
              .fontColor(this.palette.ink3)
              .padding({
                left: 20,
                right: 20,
                top: (this.boardWaitingSubagents().length > 0 || this.boardRunningSubagents().length > 0 ||
                  this.boardLiveTasks().length > 0) ? 22 : 12,
                bottom: 6,
              });

            if (this.boardEndedSubagents().length > 0) {
              Row({ space: 8 }) {
                KettuIcon({ icon: 'cells', iconSize: 16, tint: this.palette.iconInk });
                Text(sessionStrings(this.strings.language).boardSubagents)
                  .fontSize(scaledFont(14.5, this.store.textSizeIndex))
                  .fontWeight(FontWeight.Medium)
                  .fontColor(this.palette.ink);
                Text(`${this.boardEndedSubagents().length}`)
                  .fontSize(scaledFont(14, this.store.textSizeIndex))
                  .fontColor(this.palette.faint);
                Blank();
                if (this.boardEndedSubagents().filter((s: SessionSummary): boolean => isSubSessionFailed(s)).length > 0) {
                  Text(sessionStrings(this.strings.language).boardFailedCount.replace(
                    '{count}',
                    String(this.boardEndedSubagents().filter((s: SessionSummary): boolean => isSubSessionFailed(s)).length),
                  ))
                    .fontSize(scaledFont(13, this.store.textSizeIndex))
                    .fontColor(this.palette.dangerStrong);
                }
              }
              .width('100%')
              .height(34)
              .padding({ left: 20, right: 20 })
              .alignItems(VerticalAlign.Center);

              ForEach(this.boardEndedSubagents(), (sub: SessionSummary) => {
                Row() {
                  SubagentRowView({
                    store: this.store,
                    summary: sub,
                    palette: this.palette,
                    strings: this.strings,
                    isDark: this.isDark,
                    markSize: 20,
                    markWidth: 20,
                    titleSize: 15,
                    surfaceColor: this.palette.desk,
                    swarmMember: this.swarmMemberForSubagent(sub),
                  });
                }
                .width('100%')
                .padding({ left: 20, right: 20, top: 6, bottom: 6 })
                .stateStyles({ pressed: { .backgroundColor(this.palette.hover) } })
                .onClick((): void => {
                  this.onClose();
                  this.onOpenSession(sub.id);
                });
              }, (sub: SessionSummary): string => `be:${sub.id}:${sub.status ?? ''}:${sub.phase}:${sub.updatedAt}`);
            }

            if (this.boardDoneTasks().length > 0) {
              Row({ space: 8 }) {
                KettuIcon({ icon: 'terminal', iconSize: 16, tint: this.palette.iconInk });
                Text(sessionStrings(this.strings.language).boardCommands)
                  .fontSize(scaledFont(14.5, this.store.textSizeIndex))
                  .fontWeight(FontWeight.Medium)
                  .fontColor(this.palette.ink);
                Text(`${this.boardDoneTasks().length}`)
                  .fontSize(scaledFont(14, this.store.textSizeIndex))
                  .fontColor(this.palette.faint);
                Blank();
                if (this.boardDoneTasks().filter((t: BackgroundTask): boolean => t.status === 'failed').length > 0) {
                  Text(sessionStrings(this.strings.language).boardFailedCount.replace(
                    '{count}',
                    String(this.boardDoneTasks().filter((t: BackgroundTask): boolean => t.status === 'failed').length),
                  ))
                    .fontSize(scaledFont(13, this.store.textSizeIndex))
                    .fontColor(this.palette.dangerStrong);
                }
              }
              .width('100%')
              .height(34)
              .padding({ left: 20, right: 20 })
              .margin({ top: this.boardEndedSubagents().length > 0 ? 10 : 0 })
              .alignItems(VerticalAlign.Center);

              ForEach(this.boardDoneTasks(), (task: BackgroundTask) => {
                Row({ space: 10 }) {
                  Text(task.command || task.title || task.id)
                    .fontSize(scaledFont(14.5, this.store.textSizeIndex))
                    .fontFamily(MONO_FONT_FAMILY)
                    .fontColor(this.palette.ink)
                    .maxLines(1)
                    .textOverflow({ overflow: TextOverflow.Ellipsis })
                    .layoutWeight(1);
                  if (this.taskEndedMeta(task).length > 0) {
                    Text(this.taskEndedMeta(task))
                      .fontSize(scaledFont(13, this.store.textSizeIndex))
                      .fontColor(task.status === 'failed' ? this.palette.dangerStrong : this.palette.ink3)
                      .maxLines(1)
                      .flexShrink(0);
                  }
                  SubagentStateMark({
                    state: task.status === 'failed' ? 'failed' : (task.status === 'stopped' ? 'stopped' : 'finished'),
                    palette: this.palette,
                    markSize: 13,
                  });
                }
                .width('100%')
                .constraintSize({ minHeight: 36 })
                .padding({ left: 51, right: 20, top: 4, bottom: 4 })
                .alignItems(VerticalAlign.Center)
                .stateStyles({ pressed: { .backgroundColor(this.palette.hover) } })
                .onClick((): void => { void this.openTaskOutput(task); });
              }, (task: BackgroundTask): string => `bd:${task.id}:${task.status}:${task.endedAt ?? 0}`);
            }
          }

          if (this.sessionArtifacts().length > 0) {
            Text(sessionStrings(this.strings.language).boardArtifacts)
              .fontSize(scaledFont(13, this.store.textSizeIndex))
              .fontWeight(FontWeight.Medium)
              .fontColor(this.palette.ink3)
              .padding({ left: 20, right: 20, top: 22, bottom: 6 });

            ForEach(this.sessionArtifacts(), (art: ArtifactSummary) => {
              Row({ space: 10 }) {
                KettuIcon({ icon: 'artifacts', iconSize: 16, tint: this.palette.control });
                Text(art.title || art.id)
                  .fontSize(scaledFont(15, this.store.textSizeIndex))
                  .fontColor(this.palette.ink)
                  .maxLines(1)
                  .textOverflow({ overflow: TextOverflow.Ellipsis })
                  .layoutWeight(1);
                Text(`v${art.version}`)
                  .fontSize(scaledFont(13, this.store.textSizeIndex))
                  .fontColor(this.palette.ink3)
                  .flexShrink(0);
              }
              .width('100%')
              .constraintSize({ minHeight: 36 })
              .padding({ left: 20, right: 20, top: 4, bottom: 4 })
              .alignItems(VerticalAlign.Center)
              .stateStyles({ pressed: { .backgroundColor(this.palette.hover) } })
              .onClick((): void => { this.detailArtifact = art; });
            }, (art: ArtifactSummary): string => `ba:${art.id}:${art.version}`);
          }
        }
        .width('100%')
        .alignItems(HorizontalAlign.Start)
        .padding({ bottom: 24 });
      }
      .align(Alignment.Top)
      .layoutWeight(1)
      .width('100%')
      .scrollBar(BarState.Off);
    }
  }

  // MARK: Model Requests

  @Builder
  private RequestsBody() {
    Scroll() {
      Column({ space: 12 }) {
        if (this.reqOverview !== null) {
          Row({ space: 16 }) {
            if (this.reqOverview.requests !== undefined) {
              Column({ space: 2 }) {
                Text(`${this.reqOverview.requests}`)
                  .fontSize(scaledFont(16, this.store.textSizeIndex))
                  .fontWeight(FontWeight.Bold)
                  .fontColor(this.palette.ink);
                Text(this.zh() ? '请求数' : 'Requests')
                  .fontSize(scaledFont(11.5, this.store.textSizeIndex))
                  .fontColor(this.palette.ink3);
              }
              .alignItems(HorizontalAlign.Start);
            }
            if (this.reqOverview.costUsd !== undefined) {
              Column({ space: 2 }) {
                Text(UsageFormat.usd(this.reqOverview.costUsd))
                  .fontSize(scaledFont(16, this.store.textSizeIndex))
                  .fontWeight(FontWeight.Bold)
                  .fontColor(this.palette.ink);
                Text(this.zh() ? '估算费用' : 'Est. cost')
                  .fontSize(scaledFont(11.5, this.store.textSizeIndex))
                  .fontColor(this.palette.ink3);
              }
              .alignItems(HorizontalAlign.Start);
            }
            if ((this.reqOverview.input ?? 0) + (this.reqOverview.cacheRead ?? 0) + (this.reqOverview.output ?? 0) > 0) {
              Column({ space: 2 }) {
                Text(UsageFormat.count(
                  (this.reqOverview.input ?? 0) + (this.reqOverview.cacheRead ?? 0) +
                  (this.reqOverview.cacheWrite ?? 0) + (this.reqOverview.output ?? 0), this.strings.language))
                  .fontSize(scaledFont(16, this.store.textSizeIndex))
                  .fontWeight(FontWeight.Bold)
                  .fontColor(this.palette.ink);
                Text('Tokens')
                  .fontSize(scaledFont(11.5, this.store.textSizeIndex))
                  .fontColor(this.palette.ink3);
              }
              .alignItems(HorizontalAlign.Start);
            }
          }
          .width('100%')
          .padding(14)
          .borderRadius(14)
          .backgroundColor(this.palette.subtle);
        }

        if (this.reqPage === null || this.reqPage.turns.length === 0) {
          Text(this.zh() ? '暂无模型请求记录' : 'No model requests recorded')
            .fontSize(scaledFont(14.5, this.store.textSizeIndex))
            .fontColor(this.palette.ink3)
            .width('100%')
            .textAlign(TextAlign.Center)
            .padding({ top: 36 });
        } else {
          ForEach(this.reqPage.turns, (turn: ModelRequestTurnGroup) => {
            Column({ space: 8 }) {
              if (turn.prompt.length > 0) {
                Text(turn.prompt)
                  .fontSize(scaledFont(13, this.store.textSizeIndex))
                  .fontWeight(FontWeight.Medium)
                  .fontColor(this.palette.ink2)
                  .maxLines(2)
                  .textOverflow({ overflow: TextOverflow.Ellipsis })
                  .width('100%');
              }
              ForEach(turn.requests, (req: ModelRequestSummaryItem) => {
                Column({ space: 6 }) {
                  Row({ space: 8 }) {
                    Row() {
                      ModelNameLine({
                        words: this.requestModel(req).words,
                        note: this.requestModel(req).effort,
                        textSize: scaledFont(13.5, this.store.textSizeIndex),
                        nameWeight: FontWeight.Medium,
                        nameColor: this.palette.ink,
                        originColor: this.palette.ink3,
                      });
                    }
                    .layoutWeight(1);
                    Text(req.status)
                      .fontSize(scaledFont(11.5, this.store.textSizeIndex))
                      .fontColor(req.status === 'failed' ? this.palette.dangerStrong : this.palette.ink3);
                  }
                  .width('100%');

                  Row({ space: 12 }) {
                    if ((req.input ?? 0) + (req.cacheRead ?? 0) > 0) {
                      Text(`in ${UsageFormat.count((req.input ?? 0) + (req.cacheRead ?? 0) + (req.cacheWrite ?? 0), this.strings.language)}`)
                        .fontSize(scaledFont(12, this.store.textSizeIndex))
                        .fontColor(this.palette.ink3);
                    }
                    if ((req.output ?? 0) > 0) {
                      Text(`out ${UsageFormat.count(req.output ?? 0, this.strings.language)}`)
                        .fontSize(scaledFont(12, this.store.textSizeIndex))
                        .fontColor(this.palette.ink3);
                    }
                    if (req.sentAt !== undefined && req.endedAt !== undefined && req.endedAt > req.sentAt) {
                      Text(`${((req.endedAt - req.sentAt) / 1000).toFixed(1)}s`)
                        .fontSize(scaledFont(12, this.store.textSizeIndex))
                        .fontColor(this.palette.ink3);
                    }
                  }
                  .width('100%');

                  if (this.rawExpandedId === req.id) {
                    if (this.rawBusy) {
                      TurnDots({ phase: 'read', color: this.palette.ink3, dotGridSize: 16 });
                    } else if (this.rawJsonText.length > 0) {
                      Text(this.rawJsonText.slice(0, 4000))
                        .fontSize(scaledFont(11.5, this.store.textSizeIndex))
                        .fontFamily(MONO_FONT_FAMILY)
                        .fontColor(this.palette.ink2)
                        .copyOption(CopyOptions.LocalDevice)
                        .width('100%')
                        .padding(8)
                        .borderRadius(8)
                        .backgroundColor(this.palette.codeBlock);
                    }
                  }
                }
                .width('100%')
                .padding(12)
                .borderRadius(12)
                .backgroundColor(this.palette.subtle)
                .onClick((): void => {
                  if (req.raw.length > 0) void this.toggleRequestRaw(req);
                });
              }, (req: ModelRequestSummaryItem): string => req.id);
            }
            .width('100%')
            .alignItems(HorizontalAlign.Start);
          }, (turn: ModelRequestTurnGroup): string => turn.id);
        }
      }
      .width('100%')
      .alignItems(HorizontalAlign.Start)
      .padding(16);
    }
    .align(Alignment.Top)
    .layoutWeight(1)
    .width('100%');
  }
}

@Component
struct BoardWaitingSubagentRow {
  @StorageProp(SYSTEM_FONT_SCALE_KEY) systemFontScale: number = 1;
  @ObjectLink store: AppStore;
  @Prop @Watch('onSummaryChanged') summary: SessionSummary;
  @Prop palette: ThemePalette;
  @Prop strings: KettuStrings;
  @Prop isDark: boolean = false;
  @Prop swarmMember: SwarmSidebarMember | undefined = undefined;
  onOpen: () => void = () => {};
  private watchedId: string = '';

  aboutToAppear(): void {
    this.watchedId = this.summary.id;
    this.store.followSubagentDetail(this.summary);
  }

  aboutToDisappear(): void {
    if (this.watchedId.length > 0) {
      this.store.cancelPendingSubagentRead(this.watchedId);
      this.watchedId = '';
    }
  }

  onSummaryChanged(): void {
    if (this.watchedId !== this.summary.id) {
      if (this.watchedId.length > 0) {
        this.store.cancelPendingSubagentRead(this.watchedId);
      }
      this.watchedId = this.summary.id;
      this.store.followSubagentDetail(this.summary);
    } else {
      this.store.refreshSubagentDetail(this.summary);
    }
  }

  private ran(): RanModel | null {
    return this.store.subSessionModelOf(this.summary, this.store.subagentDetailOf(this.summary.id));
  }

  private title(): string {
    if (this.swarmMember !== undefined && this.swarmMember.name.length > 0) return this.swarmMember.name;
    const copy = sessionStrings(this.strings.language);
    return subagentDisplayTitle(this.summary, copy.subagent, copy.newSessionFallback);
  }

  private wantsText(): string {
    const copy = sessionStrings(this.strings.language);
    const ask = this.store.subagentDetailOf(this.summary.id)?.pendingAsk;
    if (ask === undefined) return copy.boardWaitingForYou;
    if (ask.kind === 'execute' && ask.preview.length > 0) {
      return copy.boardWantsToRun.replace('{cmd}', (): string => ask.preview);
    }
    return ask.preview.length > 0 ? ask.preview : (ask.title.length > 0 ? ask.title : copy.boardWaitingForYou);
  }

  private spokenInfo(): string {
    const lang = this.strings.language;
    const sep = lang === 'zh-CN' ? '，' : ', ';
    const detail = this.store.subagentDetailOf(this.summary.id);
    const ran = this.ran();
    const modelSpoken = ran !== null
      ? [modelLine(ran.words), ran.effort].filter((p: string): boolean => p.length > 0).join(' ')
      : '';
    const agentName = this.store.agentNameForHost(this.summary.hostId, this.summary.agentId) || this.summary.agentName;
    const took = formatSubagentTook(this.store, this.summary, detail, 'waiting', Date.now(), lang);
    const parts: string[] = [
      this.title(),
      agentName,
      modelSpoken,
      subagentStateWord('waiting', lang),
      this.wantsText(),
      formatSubagentTools(detail?.tools, lang),
      took,
    ].filter((p: string): boolean => p.length > 0);
    return parts.join(sep);
  }

  private isLarge(): boolean {
    return isLargeTextScale(this.store.textSizeIndex, this.systemFontScale);
  }

  build() {
    if (this.isLarge()) {
      Column({ space: 8 }) {
        Row({ space: 11 }) {
          SubagentLeadingMark({
            agentId: this.summary.agentId,
            agentName: this.summary.agentName,
            accountColor: this.store.agentDotColor(this.summary.hostId, this.summary.agentId),
            isDark: this.isDark,
            ink: this.palette.ink,
            markSize: 23,
            markWidth: 28,
            inBubble: false,
            dotRingColor: this.palette.attTint,
            swarmMember: this.swarmMember,
          });
          Column({ space: 2 }) {
            Text(this.title())
              .fontSize(scaledFont(15.5, this.store.textSizeIndex))
              .fontWeight(FontWeight.Medium)
              .fontColor(this.palette.ink)
              .maxLines(3);
            if (this.ran() !== null) {
              SubagentLineView({
                modelWords: this.ran()!.words,
                effort: this.ran()!.effort,
                textSize: scaledFont(13, this.store.textSizeIndex),
                inkColor: this.palette.ink2,
                quietColor: this.palette.ink3,
                wraps: true,
                reserveHeight: false,
              });
            }
            Text(this.wantsText())
              .fontSize(scaledFont(13, this.store.textSizeIndex))
              .fontColor(this.palette.att);
          }
          .alignItems(HorizontalAlign.Start)
          .layoutWeight(1);
        }
        .width('100%')
        .alignItems(VerticalAlign.Top)
        .accessibilityGroup(true)
        .accessibilityText(this.spokenInfo());

        Button(sessionStrings(this.strings.language).boardReview, { type: ButtonType.Normal })
          .height(32)
          .padding({ left: 14, right: 14 })
          .borderRadius(10)
          .fontSize(scaledFont(13.5, this.store.textSizeIndex))
          .fontWeight(FontWeight.Medium)
          .fontColor(this.palette.primaryInk)
          .backgroundColor(this.palette.primaryBg)
          .onClick((): void => this.onOpen());
      }
      .width('100%')
      .alignItems(HorizontalAlign.Start)
      .padding({ left: 13, right: 12, top: 10, bottom: 10 })
      .backgroundColor(this.palette.attTint)
      .onClick((): void => this.onOpen());
    } else {
      Row({ space: 11 }) {
        Row({ space: 11 }) {
          SubagentLeadingMark({
            agentId: this.summary.agentId,
            agentName: this.summary.agentName,
            accountColor: this.store.agentDotColor(this.summary.hostId, this.summary.agentId),
            isDark: this.isDark,
            ink: this.palette.ink,
            markSize: 23,
            markWidth: 28,
            inBubble: false,
            dotRingColor: this.palette.attTint,
            swarmMember: this.swarmMember,
          });

          Column({ space: 2 }) {
            Text(this.title())
              .fontSize(scaledFont(15.5, this.store.textSizeIndex))
              .fontWeight(FontWeight.Medium)
              .fontColor(this.palette.ink)
              .maxLines(1)
              .textOverflow({ overflow: TextOverflow.Ellipsis });
            if (this.ran() !== null) {
              SubagentLineView({
                modelWords: this.ran()!.words,
                effort: this.ran()!.effort,
                textSize: scaledFont(13, this.store.textSizeIndex),
                inkColor: this.palette.ink2,
                quietColor: this.palette.ink3,
                wraps: false,
                reserveHeight: false,
              });
            }
            Text(this.wantsText())
              .fontSize(scaledFont(13, this.store.textSizeIndex))
              .fontColor(this.palette.att)
              .maxLines(1)
              .textOverflow({ overflow: TextOverflow.Ellipsis });
          }
          .alignItems(HorizontalAlign.Start)
          .layoutWeight(1);
        }
        .layoutWeight(1)
        .alignItems(VerticalAlign.Center)
        .accessibilityGroup(true)
        .accessibilityText(this.spokenInfo());

        Button(sessionStrings(this.strings.language).boardReview, { type: ButtonType.Normal })
          .height(32)
          .padding({ left: 13, right: 13 })
          .borderRadius(10)
          .fontSize(scaledFont(13.5, this.store.textSizeIndex))
          .fontWeight(FontWeight.Medium)
          .fontColor(this.palette.primaryInk)
          .backgroundColor(this.palette.primaryBg)
          .flexShrink(0)
          .onClick((): void => this.onOpen());
      }
      .width('100%')
      .constraintSize({ minHeight: 68 })
      .padding({ left: 13, right: 12, top: 10, bottom: 10 })
      .alignItems(VerticalAlign.Center)
      .backgroundColor(this.palette.attTint)
      .onClick((): void => this.onOpen());
    }
  }
}

@Component
export struct PullRequestPreviewSheet {
  @ObjectLink store: AppStore;
  @Prop hostId: string = '';
  @Prop prUrl: string = '';
  @Prop palette: ThemePalette;
  @Prop strings: KettuStrings;
  @Prop isDark: boolean = false;
  @State private detail: GitPullRequestDetail | undefined = undefined;
  @State private loading: boolean = true;
  @State private errorText: string = '';
  onClose: () => void = () => {};
  onCopied: () => void = () => {};

  aboutToAppear(): void {
    void this.load();
  }

  private async load(): Promise<void> {
    this.loading = true;
    this.errorText = '';
    try {
      this.detail = await this.store.fetchPullRequest(this.hostId, this.prUrl);
    } catch (error) {
      this.errorText = error instanceof Error ? error.message : String(error);
    } finally {
      this.loading = false;
    }
  }

  private openExternal(): void {
    const context = this.getUIContext().getHostContext() as common.UIAbilityContext | undefined;
    if (context !== undefined && this.prUrl.length > 0) {
      void context.openLink(this.prUrl).catch((): void => {});
    }
  }

  private copyUrl(): void {
    try {
      const data = pasteboard.createData(pasteboard.MIMETYPE_TEXT_PLAIN, this.prUrl);
      void pasteboard.getSystemPasteboard().setData(data);
      this.onCopied();
    } catch { /* ignore */ }
  }

  build() {
    Column({ space: 14 }) {
      Row({ space: 10 }) {
        Text(this.detail !== undefined ? `#${this.detail.number}` : sessionStrings(this.strings.language).pullRequests)
          .fontSize(scaledFont(17, this.store.textSizeIndex))
          .fontWeight(FontWeight.Bold)
          .fontColor(this.palette.ink)
          .layoutWeight(1);
        Row() {
          KettuIcon({ icon: 'close', iconSize: 16, tint: this.palette.ink3 });
        }
        .width(32)
        .height(32)
        .justifyContent(FlexAlign.Center)
        .borderRadius(16)
        .backgroundColor(this.palette.subtle)
        .onClick((): void => this.onClose());
      }
      .width('100%')
      .padding({ top: 18 });

      if (this.loading) {
        Column() { TurnDots({ phase: 'read', color: this.palette.ink3, dotGridSize: 20 }); }
          .width('100%').height(140).justifyContent(FlexAlign.Center);
      } else if (this.detail !== undefined) {
        Column({ space: 10 }) {
          Text(this.detail.title)
            .fontSize(scaledFont(16, this.store.textSizeIndex))
            .fontWeight(FontWeight.Medium)
            .fontColor(this.palette.ink)
            .width('100%');

          Row({ space: 8 }) {
            Row({ space: 5 }) {
              KettuIcon({
                icon: pullRequestIcon(this.detail.state),
                iconSize: 14,
                tint: prStateColor(this.detail.state, this.isDark),
              });
              Text(pullRequestStateLabel(this.detail.state, this.strings.language))
                .fontSize(scaledFont(13, this.store.textSizeIndex))
                .fontWeight(FontWeight.Medium)
                .fontColor(prStateColor(this.detail.state, this.isDark));
            }
            .padding({ left: 10, right: 10, top: 4, bottom: 4 })
            .borderRadius(10)
            .backgroundColor(this.palette.subtle);

            Text(`${this.detail.owner}/${this.detail.repo}`)
              .fontSize(scaledFont(13, this.store.textSizeIndex))
              .fontColor(this.palette.ink3)
              .maxLines(1)
              .textOverflow({ overflow: TextOverflow.Ellipsis })
              .layoutWeight(1);
          }
          .width('100%');

          Text(`${this.detail.head} → ${this.detail.base}`)
            .fontSize(scaledFont(12.5, this.store.textSizeIndex))
            .fontFamily(MONO_FONT_FAMILY)
            .fontColor(this.palette.ink2)
            .width('100%');

          if (this.detail.additions !== undefined || this.detail.deletions !== undefined) {
            Row({ space: 10 }) {
              Text(`+${this.detail.additions ?? 0}`)
                .fontSize(scaledFont(13, this.store.textSizeIndex))
                .fontColor(this.palette.ok);
              Text(`\u2212${this.detail.deletions ?? 0}`)
                .fontSize(scaledFont(13, this.store.textSizeIndex))
                .fontColor(this.palette.dangerStrong);
              if (this.detail.changedFiles !== undefined) {
                Text(`${this.detail.changedFiles} ${this.strings.language === 'zh-CN' ? '个文件' : 'files'}`)
                  .fontSize(scaledFont(13, this.store.textSizeIndex))
                  .fontColor(this.palette.ink3);
              }
            }
            .width('100%');
          }

          if (this.detail.checksState !== 'none') {
            Text(`Checks: ${this.detail.checksPassed} passed · ${this.detail.checksFailed} failed · ${this.detail.checksPending} pending`)
              .fontSize(scaledFont(13, this.store.textSizeIndex))
              .fontColor(this.detail.checksFailed > 0 ? this.palette.dangerStrong : this.palette.ink2)
              .width('100%');
          }
        }
        .width('100%')
        .alignItems(HorizontalAlign.Start);
      } else if (this.errorText.length > 0) {
        Text(this.errorText)
          .fontSize(scaledFont(14, this.store.textSizeIndex))
          .fontColor(this.palette.danger)
          .width('100%');
      }

      Row({ space: 10 }) {
        Button(this.strings.language === 'zh-CN' ? '复制链接' : 'Copy link')
          .layoutWeight(1)
          .height(44)
          .fontSize(scaledFont(15, this.store.textSizeIndex))
          .fontColor(this.palette.ink)
          .backgroundColor(this.palette.subtle)
          .borderRadius(14)
          .onClick((): void => this.copyUrl());
        Button(this.strings.language === 'zh-CN' ? '在浏览器中打开' : 'Open in browser')
          .layoutWeight(1)
          .height(44)
          .fontSize(scaledFont(15, this.store.textSizeIndex))
          .fontColor(this.palette.onFill)
          .backgroundColor(this.palette.inkFill)
          .borderRadius(14)
          .onClick((): void => this.openExternal());
      }
      .width('100%')
      .padding({ bottom: 16 });
    }
    .width('100%')
    .padding({ left: 20, right: 20 })
    .backgroundColor(this.palette.card);
  }
}
