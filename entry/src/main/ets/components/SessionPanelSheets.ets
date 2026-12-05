// Interactive sheets opened from the session bar's panel menu (`...`) and title menu:
// - SessionPanelSheet: Files, Changes, Artifacts, Terminals & Devices, Board, Sub-sessions, Requests.
// - NewSubSessionSheet: Creates a sub-session under the current session.
// - PullRequestPreviewSheet: Displays GitHub PR status, checks, diff size, and link actions.

import { common } from '@kit.AbilityKit';
import { pasteboard } from '@kit.BasicServicesKit';
import type {
  ArtifactSummary,
  BackgroundTask,
  DiffFile,
  DiffLine,
  MobileDeviceInfo,
  SessionBrowserTab,
  SessionSummary,
  TerminalInfoFull,
} from '@kettu/kit';
import {
  browserTabDisplayName,
  browserTabSubtitle,
  directSubagentsOf,
  isSessionRunning,
  pullRequestIcon,
  pullRequestStateLabel,
  rawSessionIdOf,
  sessionFolderOf,
  sessionNeedsAnswer,
  subSessionListOf,
} from '@kettu/kit';
import type { AppStore } from '../state/AppStore';
import type {
  GitChangedFile,
  GitFileDiffResult,
  GitPullRequestDetail,
  HostFileContent,
  HostMobileDevice,
  HostTerminalInfo,
  LiveAgent,
  ModelRequestsOverviewData,
  ModelRequestsPageData,
  ModelRequestSummaryItem,
  ModelRequestTurnGroup,
} from '../state/LiveSessions';
import type { ThemePalette } from '../theme/Palette';
import { TurnDots } from './TurnDots';
import type { KettuStrings } from '../theme/Strings';
import { sessionStrings } from '../theme/SessionStrings';
import { MONO_FONT_FAMILY, scaledFont } from '../theme/Typography';
import { agentMarkMedia } from './AgentMark';
import { ArtifactPreview } from './ArtifactPreview';
import { ChangesPage } from './ChangesPage';
import { DiffBlock } from './DiffBlock';
import { FilesPage } from './FilesPage';
import { KettuIcon } from './KettuIcon';
import { prStateColor } from './SessionBarMenus';
import type { SessionPanelKind } from './SessionBarMenus';
import { SiteIconBadge } from './SiteIconBadge';
import { UsageFormat } from './UsageFormat';
import { ArtifactViewerPage } from '../pages/ArtifactViewerPage';
import { DeviceViewerPage } from '../pages/DeviceViewerPage';
import { TerminalPage } from '../pages/TerminalPage';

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
  @Prop panel: SessionPanelKind = 'files';
  @Prop sessionId: string = '';
  @Prop palette: ThemePalette;
  @Prop strings: KettuStrings;
  @Prop isDark: boolean = false;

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
  onNewSubSession: () => void = () => {};
  onHandoffToComposer?: (prompt: string) => void;

  aboutToAppear(): void {
    void this.loadPanel();
  }

  private hostId(): string {
    const h = this.store.activeSummary?.hostId;
    if (h !== undefined && h.length > 0) return h;
    const slash = this.sessionId.indexOf('/');
    return slash > 0 ? this.sessionId.substring(0, slash) : '';
  }

  private folder(): string {
    return sessionFolderOf(this.store.activeSummary, this.store.activeThread);
  }

  private projectPath(): string {
    return this.store.activeSummary?.projectPath || this.store.activeThread.projectPath || '';
  }

  private zh(): boolean {
    return this.strings.language === 'zh-CN';
  }

  private panelTitle(): string {
    const copy = sessionStrings(this.strings.language);
    switch (this.panel) {
      case 'files': return copy.panelFiles;
      case 'changes': return copy.panelChanges;
      case 'artifacts': return copy.panelArtifacts;
      case 'surfaces': return copy.panelSurfaces;
      case 'board': return copy.panelBoard;
      case 'subSessions': return copy.panelSubSessions;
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
      // Top bar
      Row({ space: 10 }) {
        if (this.hasSubView()) {
          Row() {
            KettuIcon({ icon: 'back', iconSize: 18, tint: this.palette.ink });
          }
          .width(34)
          .height(34)
          .justifyContent(FlexAlign.Center)
          .borderRadius(17)
          .backgroundColor(this.palette.subtle)
          .onClick((): void => this.closeSubView());
        }
        Text(this.hasSubView()
          ? (this.selectedFile?.path || this.selectedDiff?.path || this.detailArtifact?.title || this.taskOutputTitle)
          : this.panelTitle())
          .fontSize(scaledFont(17, this.store.textSizeIndex))
          .fontWeight(FontWeight.Medium)
          .fontColor(this.palette.ink)
          .maxLines(1)
          .textOverflow({ overflow: TextOverflow.Ellipsis })
          .layoutWeight(1);

        if (this.panel === 'subSessions' && !this.hasSubView()) {
          Row() {
            KettuIcon({ icon: 'plus', iconSize: 18, tint: this.palette.control });
          }
          .width(34)
          .height(34)
          .justifyContent(FlexAlign.Center)
          .borderRadius(17)
          .backgroundColor(this.palette.subtle)
          .onClick((): void => {
            this.onClose();
            this.onNewSubSession();
          });
        }

        if (!this.hasSubView() && this.panel !== 'subSessions' && this.panel !== 'board') {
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
      } else if (this.panel === 'subSessions') {
        this.SubSessionsBody();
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
          onClose: (): void => { this.detailArtifact = undefined; },
        });
      }
      .width('100%')
      .layoutWeight(1);
    } else if (this.projectArtifacts().length === 0) {
      Column() {
        Text(this.zh() ? '暂无产物' : 'No artifacts yet')
          .fontSize(scaledFont(14.5, this.store.textSizeIndex))
          .fontColor(this.palette.ink3);
      }
      .width('100%')
      .layoutWeight(1)
      .justifyContent(FlexAlign.Center);
    } else {
      List({ space: 8 }) {
        ForEach(this.projectArtifacts(), (art: ArtifactSummary) => {
          ListItem() {
            Row({ space: 12 }) {
              Stack({ alignContent: Alignment.Center }) {
                KettuIcon({ icon: 'artifacts', iconSize: 18, tint: this.palette.control });
              }
              .width(36)
              .height(36)
              .borderRadius(10)
              .backgroundColor(this.palette.subtle);

              Column({ space: 2 }) {
                Text(art.title || art.id)
                  .fontSize(scaledFont(15, this.store.textSizeIndex))
                  .fontWeight(FontWeight.Medium)
                  .fontColor(this.palette.ink)
                  .maxLines(1)
                  .textOverflow({ overflow: TextOverflow.Ellipsis });
                Text(`v${art.version} · ${art.kind}`)
                  .fontSize(scaledFont(12, this.store.textSizeIndex))
                  .fontColor(this.palette.ink3);
              }
              .alignItems(HorizontalAlign.Start)
              .layoutWeight(1);

              KettuIcon({ icon: 'chevron-right', iconSize: 15, tint: this.palette.faint });
            }
            .width('100%')
            .padding({ left: 16, right: 16, top: 10, bottom: 10 })
            .borderRadius(14)
            .backgroundColor(this.palette.subtle)
            .onClick((): void => { this.detailArtifact = art; });
          }
          .padding({ left: 16, right: 16 });
        }, (art: ArtifactSummary): string => `${art.id}:${art.version}`);
      }
      .padding({ top: 12, bottom: 16 })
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
    if (this.activeTerminalId.length > 0) {
      TerminalPage({
        store: this.store,
        hostId: this.hostId(),
        terminalId: this.activeTerminalId,
        initialInfo: this.activeTerminalInfo,
        palette: this.palette,
        language: this.strings.language,
        isDark: this.isDark,
        onClose: (): void => {
          this.activeTerminalId = '';
          this.activeTerminalInfo = null;
          void this.loadPanel();
        },
      }).layoutWeight(1).width('100%');
    } else if (this.activeDevice !== null) {
      DeviceViewerPage({
        store: this.store,
        hostId: this.hostId(),
        sessionId: rawSessionIdOf(this.sessionId),
        initialDevice: this.activeDevice,
        palette: this.palette,
        language: this.strings.language,
        isDark: this.isDark,
        onClose: (): void => {
          this.activeDevice = null;
          void this.loadPanel();
        },
      }).layoutWeight(1).width('100%');
    } else {
      Scroll() {
        Column({ space: 14 }) {
          if (this.folder().length > 0) {
            Button(this.zh() ? '+ 新建终端' : '+ New terminal')
              .height(38).width('100%').fontSize(14).fontWeight(600)
              .fontColor(this.palette.onFill).backgroundColor(this.palette.control).borderRadius(12)
              .enabled(!this.surfaceBusy)
              .onClick((): void => { void this.createAndOpenTerminal(); });
          }
          if (this.sessionBrowserTabs().length === 0 && this.sessionTerminals().length === 0 &&
            this.fullTerminals.length === 0 && this.sessionDevices().length === 0 && this.fullDevices.length === 0) {
            Text(this.zh() ? '当前没有打开的浏览器标签、终端或设备' : 'No open browser tabs, terminals, or devices')
              .fontSize(scaledFont(14.5, this.store.textSizeIndex))
              .fontColor(this.palette.ink3)
              .width('100%')
              .textAlign(TextAlign.Center)
              .padding({ top: 36 });
          } else {
            if (this.sessionBrowserTabs().length > 0) {
              Text(sessionStrings(this.strings.language).browserTabsSection)
                .fontSize(scaledFont(13, this.store.textSizeIndex))
                .fontWeight(FontWeight.Medium)
                .fontColor(this.palette.ink3);
              ForEach(this.sessionBrowserTabs(), (tab: SessionBrowserTab) => {
                Row({ space: 10 }) {
                  SiteIconBadge({ url: tab.url ?? '', iconSize: 18, tint: tab.active ? this.palette.control : this.palette.ink2 });
                  Column({ space: 2 }) {
                    Row({ space: 6 }) {
                      Text(browserTabDisplayName(tab))
                        .fontSize(scaledFont(14.5, this.store.textSizeIndex))
                        .fontWeight(FontWeight.Medium)
                        .fontColor(this.palette.ink)
                        .maxLines(1)
                        .textOverflow({ overflow: TextOverflow.Ellipsis })
                        .layoutWeight(1);
                      if (tab.active) {
                        Text(sessionStrings(this.strings.language).browserTabActive)
                          .fontSize(scaledFont(11, this.store.textSizeIndex))
                          .fontColor(this.palette.control)
                          .padding({ left: 6, right: 6, top: 1, bottom: 1 })
                          .borderRadius(5)
                          .backgroundColor(this.palette.controlTint);
                      }
                    }
                    .width('100%');
                    if ((browserTabSubtitle(tab) ?? '').length > 0 || tab.by === 'agent') {
                      Text(tab.by === 'agent'
                        ? ((browserTabSubtitle(tab) ?? '').length > 0
                          ? `${browserTabSubtitle(tab) ?? ''} · ${sessionStrings(this.strings.language).browserTabAgent}`
                          : sessionStrings(this.strings.language).browserTabAgent)
                        : (browserTabSubtitle(tab) ?? ''))
                        .fontSize(scaledFont(12, this.store.textSizeIndex))
                        .fontColor(this.palette.ink3)
                        .maxLines(1)
                        .textOverflow({ overflow: TextOverflow.Ellipsis });
                    }
                  }
                  .alignItems(HorizontalAlign.Start)
                  .layoutWeight(1);
                }
                .width('100%')
                .padding(12)
                .borderRadius(12)
                .backgroundColor(this.palette.subtle);
              }, (tab: SessionBrowserTab): string => `${tab.id}:${tab.active}:${tab.title ?? ''}`);
            }

            if (this.fullTerminals.length > 0 || this.sessionTerminals().length > 0) {
              Text(this.zh() ? '终端' : 'Terminals')
                .fontSize(scaledFont(13, this.store.textSizeIndex))
                .fontWeight(FontWeight.Medium)
                .fontColor(this.palette.ink3);
              ForEach(this.fullTerminals.length > 0 ? this.fullTerminals : this.sessionTerminals().map((t: HostTerminalInfo): TerminalInfoFull => ({
                id: t.id,
                projectPath: t.projectPath,
                shell: t.shell,
                title: t.title,
                busy: t.busy,
                exitCode: t.exitCode,
                createdAt: 0,
                sessionId: t.sessionId,
                givenName: t.givenName,
              })), (term: TerminalInfoFull) => {
                Row({ space: 10 }) {
                  KettuIcon({ icon: 'terminal', iconSize: 18, tint: term.busy ? this.palette.fox : this.palette.ink2 });
                  Column({ space: 2 }) {
                    Text(term.givenName || term.title || term.shell)
                      .fontSize(scaledFont(14.5, this.store.textSizeIndex))
                      .fontWeight(FontWeight.Medium)
                      .fontColor(this.palette.ink)
                      .maxLines(1)
                      .textOverflow({ overflow: TextOverflow.Ellipsis });
                    Text(term.exitCode !== undefined
                      ? (this.zh() ? `已退出 (${term.exitCode})` : `Exited (${term.exitCode})`)
                      : (term.busy ? (this.zh() ? '运行中' : 'Running') : (this.zh() ? '空闲' : 'Idle')))
                      .fontSize(scaledFont(12, this.store.textSizeIndex))
                      .fontColor(this.palette.ink3);
                  }
                  .alignItems(HorizontalAlign.Start)
                  .layoutWeight(1);
                  KettuIcon({ icon: 'chevron-right', iconSize: 14, tint: this.palette.faint });
                }
                .width('100%')
                .padding(12)
                .borderRadius(12)
                .backgroundColor(this.palette.subtle)
                .onClick((): void => {
                  this.activeTerminalInfo = term;
                  this.activeTerminalId = term.id;
                });
              }, (term: TerminalInfoFull): string => term.id);
            }

            if (this.fullDevices.length > 0 || this.sessionDevices().length > 0) {
              Text(this.zh() ? '设备' : 'Devices')
                .fontSize(scaledFont(13, this.store.textSizeIndex))
                .fontWeight(FontWeight.Medium)
                .fontColor(this.palette.ink3);
              ForEach(this.fullDevices.length > 0 ? this.fullDevices : this.sessionDevices().map((d: HostMobileDevice): MobileDeviceInfo => ({
                id: d.id,
                platform: d.platform === 'android' ? 'android' : 'ios',
                kind: d.kind === 'emulator' || d.kind === 'physical' ? d.kind : 'simulator',
                name: d.name,
                state: d.state === 'booted' || d.state === 'booting' || d.state === 'shutdown' || d.state === 'connected' ? d.state : 'unavailable',
                sessionId: d.sessionId,
                problems: [],
                input: true,
                bootedByHost: false,
              })), (dev: MobileDeviceInfo) => {
                Row({ space: 10 }) {
                  KettuIcon({ icon: 'phone', iconSize: 18, tint: this.palette.control });
                  Column({ space: 2 }) {
                    Text(dev.name)
                      .fontSize(scaledFont(14.5, this.store.textSizeIndex))
                      .fontWeight(FontWeight.Medium)
                      .fontColor(this.palette.ink);
                    Text(`${dev.platform.toUpperCase()} · ${dev.state}`)
                      .fontSize(scaledFont(12, this.store.textSizeIndex))
                      .fontColor(this.palette.ink3);
                  }
                  .alignItems(HorizontalAlign.Start)
                  .layoutWeight(1);
                  KettuIcon({ icon: 'chevron-right', iconSize: 14, tint: this.palette.faint });
                }
                .width('100%')
                .padding(12)
                .borderRadius(12)
                .backgroundColor(this.palette.subtle)
                .onClick((): void => {
                  this.activeDevice = dev;
                });
              }, (dev: MobileDeviceInfo): string => dev.id);
            }
          }
        }
        .width('100%')
        .alignItems(HorizontalAlign.Start)
        .padding(16);
      }
      .layoutWeight(1)
      .width('100%');
    }
  }

  // MARK: Board (Sub-agents + Background tasks)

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
      .layoutWeight(1)
      .width('100%');
    } else {
      Scroll() {
        Column({ space: 14 }) {
          if (directSubagentsOf(this.hostSessions(), this.sessionId).length === 0 &&
            (this.store.activeThread.background ?? []).length === 0) {
            Text(this.zh() ? '当前没有子智能体或后台命令' : 'No sub-agents or background commands')
              .fontSize(scaledFont(14.5, this.store.textSizeIndex))
              .fontColor(this.palette.ink3)
              .width('100%')
              .textAlign(TextAlign.Center)
              .padding({ top: 48 });
          }

          if (directSubagentsOf(this.hostSessions(), this.sessionId).length > 0) {
            Text(this.zh() ? '子智能体' : 'Sub-agents')
              .fontSize(scaledFont(13, this.store.textSizeIndex))
              .fontWeight(FontWeight.Medium)
              .fontColor(this.palette.ink3);
            ForEach(directSubagentsOf(this.hostSessions(), this.sessionId), (sub: SessionSummary) => {
              Row({ space: 10 }) {
                Circle()
                  .width(8)
                  .height(8)
                  .fill(sessionNeedsAnswer(sub) ? this.palette.attDot :
                    isSessionRunning(sub) ? this.palette.fox : this.palette.ok);
                Column({ space: 2 }) {
                  Text(sub.title)
                    .fontSize(scaledFont(14.5, this.store.textSizeIndex))
                    .fontWeight(FontWeight.Medium)
                    .fontColor(this.palette.ink)
                    .maxLines(1)
                    .textOverflow({ overflow: TextOverflow.Ellipsis });
                  Text(sub.agentName)
                    .fontSize(scaledFont(12, this.store.textSizeIndex))
                    .fontColor(this.palette.ink3);
                }
                .alignItems(HorizontalAlign.Start)
                .layoutWeight(1);
                KettuIcon({ icon: 'chevron-right', iconSize: 14, tint: this.palette.faint });
              }
              .width('100%')
              .padding(12)
              .borderRadius(12)
              .backgroundColor(this.palette.subtle)
              .onClick((): void => {
                this.onClose();
                this.onOpenSession(sub.id);
              });
            }, (sub: SessionSummary): string => `${sub.id}:${sub.status}`);
          }

          if ((this.store.activeThread.background ?? []).length > 0) {
            Text(this.zh() ? '后台任务' : 'Background tasks')
              .fontSize(scaledFont(13, this.store.textSizeIndex))
              .fontWeight(FontWeight.Medium)
              .fontColor(this.palette.ink3);
            ForEach(this.store.activeThread.background ?? [], (task: BackgroundTask) => {
              Row({ space: 10 }) {
                KettuIcon({
                  icon: 'terminal',
                  iconSize: 17,
                  tint: task.status === 'running' ? this.palette.fox :
                    task.status === 'failed' ? this.palette.dangerStrong : this.palette.ink3,
                });
                Column({ space: 2 }) {
                  Text(task.title || task.command || task.id)
                    .fontSize(scaledFont(14, this.store.textSizeIndex))
                    .fontWeight(FontWeight.Medium)
                    .fontColor(this.palette.ink)
                    .maxLines(1)
                    .textOverflow({ overflow: TextOverflow.Ellipsis });
                  Text(task.summary || task.status)
                    .fontSize(scaledFont(12, this.store.textSizeIndex))
                    .fontColor(this.palette.ink3)
                    .maxLines(1)
                    .textOverflow({ overflow: TextOverflow.Ellipsis });
                }
                .alignItems(HorizontalAlign.Start)
                .layoutWeight(1);
                if (task.status === 'running') {
                  Button(sessionStrings(this.strings.language).stopAction)
                    .height(28)
                    .fontSize(scaledFont(12.5, this.store.textSizeIndex))
                    .fontColor(this.palette.dangerStrong)
                    .backgroundColor(this.palette.dangerTint)
                    .borderRadius(10)
                    .padding({ left: 10, right: 10 })
                    .onClick((): void => { void this.store.stopBackgroundTask(this.sessionId, task.id); });
                }
              }
              .width('100%')
              .padding(12)
              .borderRadius(12)
              .backgroundColor(this.palette.subtle)
              .onClick((): void => { void this.openTaskOutput(task); });
            }, (task: BackgroundTask): string => `${task.id}:${task.status}`);
          }
        }
        .width('100%')
        .alignItems(HorizontalAlign.Start)
        .padding(16);
      }
      .layoutWeight(1)
      .width('100%');
    }
  }

  // MARK: Sub-sessions

  @Builder
  private SubSessionsBody() {
    Scroll() {
      Column({ space: 10 }) {
        if (subSessionListOf(this.hostSessions(), this.sessionId).length === 0) {
          Column({ space: 12 }) {
            Text(this.zh() ? '还没有子会话' : 'No sub-sessions yet')
              .fontSize(scaledFont(14.5, this.store.textSizeIndex))
              .fontColor(this.palette.ink3);
            Button(sessionStrings(this.strings.language).newSubSession)
              .height(40)
              .fontSize(scaledFont(14.5, this.store.textSizeIndex))
              .fontWeight(FontWeight.Medium)
              .fontColor(this.palette.onFill)
              .backgroundColor(this.palette.inkFill)
              .borderRadius(12)
              .padding({ left: 18, right: 18 })
              .onClick((): void => {
                this.onClose();
                this.onNewSubSession();
              });
          }
          .width('100%')
          .padding({ top: 48 })
          .alignItems(HorizontalAlign.Center);
        } else {
          ForEach(subSessionListOf(this.hostSessions(), this.sessionId), (sub: SessionSummary) => {
            Row({ space: 10 }) {
              Circle()
                .width(8)
                .height(8)
                .fill(sessionNeedsAnswer(sub) ? this.palette.attDot :
                  isSessionRunning(sub) ? this.palette.fox : this.palette.faint);
              Column({ space: 2 }) {
                Text(sub.title)
                  .fontSize(scaledFont(15, this.store.textSizeIndex))
                  .fontWeight(FontWeight.Medium)
                  .fontColor(this.palette.ink)
                  .maxLines(1)
                  .textOverflow({ overflow: TextOverflow.Ellipsis });
                Text([sub.agentName, sub.model].filter((p: string): boolean => p.length > 0).join(' · '))
                  .fontSize(scaledFont(12, this.store.textSizeIndex))
                  .fontColor(this.palette.ink3)
                  .maxLines(1);
              }
              .alignItems(HorizontalAlign.Start)
              .layoutWeight(1);
              KettuIcon({ icon: 'chevron-right', iconSize: 15, tint: this.palette.faint });
            }
            .width('100%')
            .padding(12)
            .borderRadius(12)
            .backgroundColor(this.palette.subtle)
            .onClick((): void => {
              this.onClose();
              this.onOpenSession(sub.id);
            });
          }, (sub: SessionSummary): string => `${sub.id}:${sub.updatedAt}:${sub.status}`);
        }
      }
      .width('100%')
      .alignItems(HorizontalAlign.Start)
      .padding(16);
    }
    .layoutWeight(1)
    .width('100%');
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
                    Text(req.model || this.reqPage?.source || 'Model')
                      .fontSize(scaledFont(13.5, this.store.textSizeIndex))
                      .fontWeight(FontWeight.Medium)
                      .fontColor(this.palette.ink)
                      .maxLines(1)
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
    .layoutWeight(1)
    .width('100%');
  }
}

@Component
export struct NewSubSessionSheet {
  @ObjectLink store: AppStore;
  @Prop parentSessionId: string = '';
  @Prop palette: ThemePalette;
  @Prop strings: KettuStrings;
  @Prop isDark: boolean = false;
  @State private agents: LiveAgent[] = [];
  @State private pickedAgentId: string = '';
  @State private promptText: string = '';
  @State private busy: boolean = false;
  @State private errorText: string = '';
  onClose: () => void = () => {};
  onCreated: (fullSessionId: string) => void = () => {};

  aboutToAppear(): void {
    void this.loadAgents();
  }

  private hostId(): string {
    const slash = this.parentSessionId.indexOf('/');
    return slash > 0 ? this.parentSessionId.substring(0, slash) : (this.store.activeSummary?.hostId ?? '');
  }

  private async loadAgents(): Promise<void> {
    const hId = this.hostId();
    const cached = this.store.hostAgentsByHost[hId] ?? [];
    if (cached.length > 0) {
      this.agents = cached;
    } else {
      try {
        this.agents = await this.store.availableAgents(hId);
      } catch {
        this.agents = [];
      }
    }
    const defaultId = this.store.activeSummary?.agentId ?? '';
    if (this.agents.some((a: LiveAgent): boolean => a.id === defaultId)) {
      this.pickedAgentId = defaultId;
    } else if (this.agents.length > 0) {
      this.pickedAgentId = this.agents[0].id;
    } else {
      this.pickedAgentId = defaultId;
    }
  }

  private async submit(): Promise<void> {
    if (this.busy || this.pickedAgentId.length === 0) return;
    this.busy = true;
    this.errorText = '';
    try {
      const created = await this.store.createSubSession(
        this.parentSessionId, this.pickedAgentId, {}, this.promptText.trim());
      this.onClose();
      this.onCreated(created);
    } catch (error) {
      this.errorText = error instanceof Error ? error.message : String(error);
    } finally {
      this.busy = false;
    }
  }

  build() {
    Column({ space: 14 }) {
      Row({ space: 10 }) {
        Text(sessionStrings(this.strings.language).newSubSession)
          .fontSize(scaledFont(18, this.store.textSizeIndex))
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

      if (this.agents.length > 0) {
        Scroll() {
          Row({ space: 8 }) {
            ForEach(this.agents, (agent: LiveAgent) => {
              Row({ space: 6 }) {
                if (agentMarkMedia(agent.id, this.isDark) !== null) {
                  Image(agentMarkMedia(agent.id, this.isDark) as Resource)
                    .width(16)
                    .height(16)
                    .objectFit(ImageFit.Contain);
                }
                Text(agent.name)
                  .fontSize(scaledFont(13.5, this.store.textSizeIndex))
                  .fontWeight(this.pickedAgentId === agent.id ? FontWeight.Medium : FontWeight.Regular)
                  .fontColor(this.pickedAgentId === agent.id ? this.palette.ink : this.palette.ink2);
              }
              .padding({ left: 12, right: 12, top: 8, bottom: 8 })
              .borderRadius(12)
              .backgroundColor(this.pickedAgentId === agent.id ? this.palette.selected : this.palette.subtle)
              .border({
                width: 0.5,
                color: this.pickedAgentId === agent.id ? this.palette.control : this.palette.lineSubtle,
              })
              .onClick((): void => { this.pickedAgentId = agent.id; });
            }, (agent: LiveAgent): string => agent.id);
          }
        }
        .scrollable(ScrollDirection.Horizontal)
        .scrollBar(BarState.Off)
        .width('100%');
      }

      TextArea({
        text: this.promptText,
        placeholder: this.strings.language === 'zh-CN' ? '输入第一条消息（可选）…' : 'First message (optional)…',
      })
        .fontSize(scaledFont(15, this.store.textSizeIndex))
        .fontColor(this.palette.ink)
        .placeholderColor(this.palette.faint)
        .backgroundColor(this.palette.subtle)
        .borderRadius(14)
        .padding(12)
        .width('100%')
        .height(120)
        .onChange((val: string): void => { this.promptText = val; });

      if (this.errorText.length > 0) {
        Text(this.errorText)
          .fontSize(scaledFont(13, this.store.textSizeIndex))
          .fontColor(this.palette.dangerStrong)
          .width('100%');
      }

      Button() {
        Row({ space: 8 }) {
          if (this.busy) { TurnDots({ phase: 'chase', color: this.palette.onFill, dotGridSize: 15 }); }
          Text(sessionStrings(this.strings.language).newSubSession)
            .fontSize(scaledFont(15.5, this.store.textSizeIndex))
            .fontWeight(FontWeight.Medium)
            .fontColor(this.palette.onFill);
        }
      }
      .width('100%')
      .height(46)
      .backgroundColor(this.palette.inkFill)
      .borderRadius(14)
      .enabled(!this.busy && this.pickedAgentId.length > 0)
      .opacity(!this.busy && this.pickedAgentId.length > 0 ? 1 : 0.45)
      .onClick((): void => { void this.submit(); });
    }
    .width('100%')
    .padding({ left: 20, right: 20, bottom: 20 })
    .backgroundColor(this.palette.card);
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
