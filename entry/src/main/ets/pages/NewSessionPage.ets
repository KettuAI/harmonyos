// New session, rebuilt as in Kettu for iOS: the fox and the desktop's greeting of the moment,
// then the session page's composer — attach, mode, model and send in the box, and on its tray
// where it runs, the computer, the project and Local. The mode, model, computer and project
// menus open right at their buttons in the iOS cards. What the agent offers comes from the
// host's prepared session, which the first message starts.

import type { HostSummary, SessionConfig } from '@kettu/kit';
import { showingConfigOptions, startValues } from '@kettu/kit';
import { common } from '@kit.AbilityKit';
import type { AttachmentSource } from '../state/AttachmentPicker';
import { ATTACHMENT_COUNT, attachmentsReady } from '../state/AttachmentDraft';
import { NEW_SESSION_DRAFT } from '../state/AppStore';
import type { AppStore } from '../state/AppStore';
import type { AgentStartOptions, LiveAgent, LiveProject } from '../state/LiveSessions';
import type { ThemePalette } from '../theme/Palette';
import type { KettuStrings } from '../theme/Strings';
import { SERIF_FONT_FAMILY } from '../theme/Typography';
import { LengthMetrics } from '@kit.ArkUI';
import { HostFolderBrowser } from '../components/HostFolderBrowser';
import { KettuIcon } from '../components/KettuIcon';
import { PageTitleBar } from '../components/PageTitleBar';
import { showAppToast } from '../components/ToastOverlay';
import { TurnDots } from '../components/TurnDots';
import { ComposerMenuLayer, NewSessionComposer } from '../components/NewSessionComposer';
import type { ComposerCardKind, ComposerGeometry } from '../components/NewSessionComposer';

@Component
export struct NewSessionPage {
  private editor: TextAreaController = new TextAreaController();
  @ObjectLink store: AppStore;
  @Prop @Watch('hostsChanged') hosts: HostSummary[] = [];
  @Prop palette: ThemePalette;
  @Prop strings: KettuStrings;
  @Prop isDark: boolean = false;
  @Prop topInset: number = 0;
  @Prop initialHostId: string = '';
  @Prop initialProjectPath: string = '';
  @Prop initialNoProject: boolean = false;
  onBack: () => void = () => {};
  onCreated: (id: string) => void = () => {};
  @State browsingFolders: boolean = false;
  @State prompt: string = '';
  @State hostId: string = '';
  @State agents: LiveAgent[] = [];
  @State agentId: string = '';
  @State projects: LiveProject[] = [];
  @State projectPath: string | null = null;
  @State noProject: boolean = false;
  @State config: SessionConfig[] = [];
  @State loading: boolean = false;
  @State starting: boolean = false;
  @State failed: boolean = false;
  @State card: ComposerCardKind = 'none';
  @State geometry: ComposerGeometry = { controlsY: 0, trayItemY: 0, composerY: 0 };
  private picks: Record<string, string | boolean> = {};
  private preparedId: string = '';
  private visible: boolean = false;
  private hostOnline: boolean = false;
  private generation: number = 0;

  aboutToAppear(): void {
    this.visible = true;
    this.prompt = this.store.newSessionText();
    if (this.initialNoProject) {
      this.noProject = true;
      this.projectPath = null;
    } else if (this.initialProjectPath.length > 0) {
      this.noProject = false;
      this.projectPath = this.initialProjectPath;
    }
    const owner = this.store.newSessionDraftHost();
    const selected = (this.initialHostId.length > 0 ? this.initialHostId : undefined)
      ?? this.store.selectedHostId ?? owner ?? this.onlineHosts()[0]?.id;
    if (selected !== undefined) void this.chooseHost(selected);
  }

  hostsChanged(): void {
    if (!this.visible) return;
    const id = this.hostId || this.onlineHosts()[0]?.id;
    if (!id) return;
    const online = this.onlineHosts().some((host: HostSummary): boolean => host.id === id);
    if (online !== this.hostOnline) void this.chooseHost(id);
  }

  aboutToDisappear(): void {
    this.visible = false;
    this.store.flushNewDraft();
    this.generation++;
    // The prepared session no message started is let go; one already started is left.
    if (this.preparedId.length > 0) {
      void this.store.discardSession(this.hostId, this.preparedId);
      this.preparedId = '';
    }
  }

  private onlineHosts(): HostSummary[] {
    return this.hosts.filter((h: HostSummary) => h.connection !== 'offline');
  }

  private host(): HostSummary | undefined {
    return this.onlineHosts().find((h: HostSummary) => h.id === this.hostId);
  }

  private project(): LiveProject | undefined {
    if (this.noProject) return undefined;
    return this.projects.find((p: LiveProject) => p.path === this.projectPath) ?? this.projects[0];
  }

  private toggleCard(kind: ComposerCardKind): void {
    if (this.card !== kind && kind === 'model') {
      // The room above the card cuts it short: the keyboard goes away while the menu is open.
      this.getUIContext().getFocusController().clearFocus();
    }
    animateTo({ duration: this.store.reduceMotion ? 0 : 150, curve: Curve.EaseOut }, () => {
      this.card = this.card === kind ? 'none' : kind;
    });
  }

  private canAttach(): boolean {
    return !this.starting && this.host() !== undefined && this.store.newTiles.length < ATTACHMENT_COUNT && this.store.canUpload(this.hostId);
  }

  private async pickAttachment(source: AttachmentSource): Promise<void> {
    const context = this.getUIContext().getHostContext() as common.UIAbilityContext;
    try {
      await this.store.pickFiles(NEW_SESSION_DRAFT, this.hostId, source, context, this.strings.language);
    } catch (error) {
      this.getUIContext().getPromptAction().showToast({ message: (error as Error).message });
    }
  }

  private closeCard(): void {
    animateTo({ duration: this.store.reduceMotion ? 0 : 150, curve: Curve.EaseOut }, () => {
      this.card = 'none';
    });
  }

  private async chooseHost(id: string): Promise<void> {
    this.generation++;
    const generation = this.generation;
    this.browsingFolders = false;
    const previousHost = this.hostId;
    this.hostId = id;
    this.hostOnline = this.host() !== undefined;
    this.store.restoreAttachments(NEW_SESSION_DRAFT, id);
    this.agents = [];
    this.agentId = '';
    this.projects = [];
    this.config = [];
    if (this.preparedId.length > 0) {
      void this.store.discardSession(previousHost, this.preparedId);
    }
    this.preparedId = '';
    this.picks = {};
    this.failed = false;
    this.loading = this.hostOnline;
    if (!this.hostOnline) return;
    try {
      const agents = await this.store.availableAgents(id);
      let projects: LiveProject[] = [];
      try {
        projects = await this.store.listProjects(id);
      } catch {
        projects = [];
      }
      if (!this.visible || generation !== this.generation || this.hostId !== id) return;
      this.agents = agents;
      this.agentId = agents[0]?.id ?? '';
      this.projects = projects.filter((p: LiveProject): boolean => !p.missing && p.archivedAt === undefined);
      this.loading = false;
      void this.prepare();
    } catch {
      if (this.hostId === id) {
        this.failed = true;
        this.loading = false;
      }
    }
  }

  /** Opens the host's prepared session for what the page shows, so the menus read its options. */
  private async prepare(): Promise<void> {
    const host = this.host();
    const agent = this.agentId;
    if (host === undefined || agent.length === 0) return;
    const generation = ++this.generation;
    const path = this.noProject ? null : (this.project()?.path ?? null);
    const sent: Record<string, string | boolean> = {};
    Object.keys(this.picks).forEach((key: string) => {
      sent[key] = this.picks[key];
    });
    if (this.preparedId.length > 0) {
      void this.store.discardSession(host.id, this.preparedId);
      this.preparedId = '';
    }
    try {
      const prepared = await this.store.prepareSession(host.id, agent, path, sent);
      if (!this.visible || generation !== this.generation) {
        if (prepared !== null) void this.store.discardSession(host.id, prepared.id);
        return;
      }
      if (prepared === null) return;
      this.preparedId = prepared.id;
      this.config = this.resolvedConfig(prepared.config);
    } catch {
      // The menus stay empty until the next try; starting still works without a prepared session.
    }
  }

  private knownAgentOptions(): AgentStartOptions | undefined {
    const list = this.store.agentOptionsByHost[this.hostId] ?? [];
    return list.find((o: AgentStartOptions): boolean => o.agentId === this.agentId);
  }

  private resolvedConfig(base: SessionConfig[]): SessionConfig[] {
    const known = this.knownAgentOptions();
    const source = base.length > 0 ? base : (known?.config ?? []);
    const picksMap = new Map<string, string | boolean>();
    const keys = Object.keys(this.picks);
    for (let i = 0; i < keys.length; i++) {
      picksMap.set(keys[i], this.picks[keys[i]]);
    }
    return showingConfigOptions(source, picksMap, known?.levels ?? {}, known?.noLevels ?? []);
  }

  private pick(id: string, value: string | boolean): void {
    this.picks[id] = value;
    const option = this.config.find((item: SessionConfig) => item.id === id);
    // Apply pick + per-model levels/noLevels immediately before the host responds.
    this.config = this.resolvedConfig(this.config);
    if (this.preparedId.length > 0) {
      void this.store.setPreparedConfig(this.hostId, this.preparedId, id, value);
    }
    // The model's own options change with it: levels differ by model, so the session is prepared
    // again for the new value, as a page opened for it would be.
    if (option?.category === 'model') {
      void this.prepare();
    }
  }

  private async chooseAgent(agentId: string): Promise<void> {
    if (agentId === this.agentId) return;
    this.agentId = agentId;
    this.picks = {};
    this.config = [];
    void this.prepare();
  }

  private async chooseProject(path: string | null): Promise<void> {
    this.projectPath = path;
    this.noProject = path === null;
    void this.prepare();
  }

  private async start(): Promise<void> {
    if (this.starting || !attachmentsReady(this.store.newTiles) ||
      (!this.prompt.trim() && this.store.newTiles.length === 0)) return;
    const host = this.host();
    if (host === undefined || this.agentId.length === 0) return;
    this.starting = true;
    this.failed = false;
    const text = this.prompt.trim();
    const options = startValues(this.config, new Map<string, string | boolean>(Object.entries(this.picks)));
    const preparedId = this.preparedId;
    const projectPath = this.noProject ? null : (this.project()?.path ?? null);
    try {
      const id = await this.store.createSession(host.id, this.agentId, projectPath, options,
        text.length > 0 ? text : undefined, preparedId.length > 0 ? preparedId : undefined);
      // The prepared session became the session: it is not discarded.
      this.preparedId = '';
      if (this.visible) {
        this.onCreated(id);
      }
    } catch {
      this.failed = true;
    } finally {
      this.starting = false;
    }
  }

  /** The desktop's greeting for the moment, as NewSessionHero's first line. */
  private async handleStarLineTap(): Promise<void> {
    if (this.store.starBusy) return;
    const hostStarred = await this.store.starViaHost();
    if (hostStarred) {
      showAppToast(this.strings.starThanks, 'star-filled');
      return;
    }
    this.store.markStarOpened();
    try {
      const ctx = this.getUIContext().getHostContext() as common.UIAbilityContext;
      void ctx.openLink('https://github.com/KettuAI/Kettu').catch(() => {});
    } catch {
      // Ignore browser open failure.
    }
  }

  private greeting(): string {
    const hour = new Date().getHours();
    if (hour >= 5 && hour < 12) return this.strings.nsGreetMorning;
    if (hour >= 12 && hour < 18) return this.strings.nsGreetAfternoon;
    if (hour >= 18 && hour < 23) return this.strings.nsGreetEvening;
    return this.strings.nsGreetLate;
  }

  @Builder
  private FolderSheet() {
    if (this.host() !== undefined) {
      HostFolderBrowser({
        hostId: this.hostId, hostName: this.host()?.name ?? '', windows: this.host()?.platform === 'win32',
        store: this.store, palette: this.palette, strings: this.strings, textStep: this.store.textSizeIndex,
        onClose: (): void => { this.browsingFolders = false; },
        onAdded: (hostId: string, project: LiveProject): void => {
          if (!this.visible || !this.browsingFolders || hostId !== this.hostId) return;
          this.browsingFolders = false;
          if (!this.projects.some((item: LiveProject): boolean => item.path === project.path)) {
            this.projects = [...this.projects, project];
          }
          void this.chooseProject(project.path);
        },
      });
    }
  }

  build() {
    Stack({ alignContent: Alignment.Bottom }) {
      Column() {
        PageTitleBar({
          title: this.strings.newSession, backLabel: this.strings.back,
          palette: this.palette, isDark: this.isDark, textStep: this.store.textSizeIndex,
          onBack: () => this.onBack(),
        });

        // The fox and the desktop's greeting of the moment.
        Scroll() {
          Column({ space: 16 }) {
            Image($r('app.media.onboarding_fox'))
              .width(40)
              .height(40)
              .objectFit(ImageFit.Contain);
            Text(this.greeting())
              .fontSize(28)
              .fontFamily(SERIF_FONT_FAMILY)
              .fontWeight(FontWeight.Regular)
              .fontColor(this.palette.ink)
              .textAlign(TextAlign.Center)
              .lineSpacing(LengthMetrics.vp(2))
              .padding({ left: 28, right: 28 });
            if (this.failed) {
              Text(this.strings.nsStartFailed)
                .fontSize(14)
                .fontColor(this.palette.danger)
                .textAlign(TextAlign.Center);
            } else if (this.host() !== undefined && this.agents.length === 0 && !this.loading) {
              Text(this.strings.noAgents)
                .fontSize(14)
                .fontColor(this.palette.ink3)
                .textAlign(TextAlign.Center);
            } else if (this.host() === undefined) {
              Text(this.strings.noOnlineHost)
                .fontSize(14)
                .fontColor(this.palette.ink3)
                .textAlign(TextAlign.Center);
            }
          }
          .width('100%')
          .alignItems(HorizontalAlign.Center)
          .padding({ top: 40, bottom: 24 });
        }
        .layoutWeight(1)
        .width('100%')
        .align(Alignment.Top)
        .scrollBar(BarState.Off);

        if (this.store.shouldShowStarPrompt() && this.prompt.trim().length === 0) {
          Row({ space: 8 }) {
            if (this.store.starBusy) {
              TurnDots({ color: this.palette.fox, dotGridSize: 14, phase: 'fetch', reduceMotion: this.store.reduceMotion });
            } else {
              KettuIcon({ icon: 'star-filled', iconSize: 14, tint: this.palette.fox });
            }
            Text(this.store.starBusy ? this.strings.starStarring : this.strings.starQuietPrompt)
              .fontSize(13)
              .fontColor(this.palette.ink2)
              .maxLines(1)
              .textOverflow({ overflow: TextOverflow.Ellipsis })
              .layoutWeight(1)
              .onClick(() => {
                void this.handleStarLineTap();
              });
            Stack() {
              KettuIcon({ icon: 'close', iconSize: 12, tint: this.palette.ink3 });
            }
            .width(24)
            .height(24)
            .onClick(() => {
              this.store.dismissStarPrompt();
            });
          }
          .width('100%')
          .padding({ left: 16, right: 12, top: 6, bottom: 6 });
        }

        NewSessionComposer({
          editor: this.editor,
          text: this.prompt,
          enabledState: this.host() !== undefined && this.agentId.length > 0 &&
            (this.prompt.trim().length > 0 || this.store.newTiles.length > 0),
          items: this.store.newTiles,
          canAttach: this.canAttach(),
          onRemoveAttachment: (key: string): void => this.store.removeAttachment(NEW_SESSION_DRAFT, key),
          palette: this.palette,
          strings: this.strings,
          textSizeIndex: this.store.textSizeIndex,
          isDark: this.isDark,
          host: this.host(),
          project: this.project(),
          noProject: this.noProject,
          hostsCount: this.onlineHosts().length,
          agents: this.agents,
          agentId: this.agentId,
          config: this.config,
          starting: this.starting,
          openCard: this.card,
          onText: (text: string): void => {
            this.prompt = text;
            this.store.setDraft(NEW_SESSION_DRAFT, text);
          },
          onSend: (): void => {
            void this.start();
          },
          onCardToggle: (kind: ComposerCardKind): void => this.toggleCard(kind),
          onGeometry: (geometry: ComposerGeometry): void => {
            this.geometry = geometry;
          },
        });
      }
      .width('100%')
      .height('100%')
      .backgroundColor(this.palette.app)
      .onTouch((event: TouchEvent): void => {
        if (event.type === TouchType.Up) this.editor.stopEditing();
      });

      // The floating menu cards, over the page right at their buttons.
      ComposerMenuLayer({
        canAttach: this.canAttach(),
        onPickAttachment: (source: AttachmentSource): void => { void this.pickAttachment(source); },
        card: this.card,
        geometry: this.geometry,
        palette: this.palette,
        strings: this.strings,
        textSizeIndex: this.store.textSizeIndex,
        isDark: this.isDark,
        topBarHeight: this.topInset + 52,
        host: this.host(),
        onlineHosts: this.onlineHosts(),
        project: this.project(),
        noProject: this.noProject,
        projectsList: this.projects,
        agents: this.agents,
        agentId: this.agentId,
        config: this.config,
        onPick: (id: string, value: string | boolean): void => this.pick(id, value),
        onChooseHost: (hostId: string): void => {
          void this.chooseHost(hostId);
        },
        canBrowse: !this.loading && !this.starting && this.host() !== undefined,
        onBrowseFolder: (): void => {
          this.getUIContext().getFocusController().clearFocus();
          this.browsingFolders = true;
        },
        onChooseProject: (path: string | null): void => {
          void this.chooseProject(path);
        },
        onChooseAgent: (agentId: string): void => {
          void this.chooseAgent(agentId);
        },
        onClose: (): void => this.closeCard(),
      });
    }
    .width('100%')
    .height('100%')
    .backgroundColor(this.palette.app)
    .bindSheet($$this.browsingFolders, this.FolderSheet, { height: SheetSize.LARGE, dragBar: false,
      showClose: false, backgroundColor: this.palette.app });
  }
}
