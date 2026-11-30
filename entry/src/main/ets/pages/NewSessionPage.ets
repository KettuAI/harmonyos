// New session, rebuilt as in Kettu for iOS: the fox and the desktop's greeting of the moment,
// then the session page's composer — attach, mode, model and send in the box, and on its tray
// where it runs, the computer, the project and Local. The mode, model, computer and project
// menus open right at their buttons in the iOS cards. What the agent offers comes from the
// host's prepared session, which the first message starts.

import type { HostSummary, SessionConfig } from '@kettu/kit';
import { startValues } from '@kettu/kit';
import type { AppStore } from '../state/AppStore';
import type { LiveAgent, LiveProject } from '../state/LiveSessions';
import type { ThemePalette } from '../theme/Palette';
import type { KettuStrings } from '../theme/Strings';
import { SERIF_FONT_FAMILY } from '../theme/Typography';
import { LengthMetrics } from '@kit.ArkUI';
import { KettuIcon } from '../components/KettuIcon';
import { ComposerMenuLayer, NewSessionComposer } from '../components/NewSessionComposer';
import type { ComposerCardKind, ComposerGeometry } from '../components/NewSessionComposer';

@Component
export struct NewSessionPage {
  private editor: TextAreaController = new TextAreaController();
  @ObjectLink store: AppStore;
  @Prop palette: ThemePalette;
  @Prop strings: KettuStrings;
  @Prop isDark: boolean = false;
  @Prop topInset: number = 0;
  onBack: () => void = () => {};
  onCreated: (id: string) => void = () => {};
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
  private generation: number = 0;

  aboutToAppear(): void {
    this.visible = true;
    const online = this.onlineHosts();
    const host = online.find((h: HostSummary) => h.id === this.store.selectedHostId) ?? online[0];
    if (host) {
      void this.chooseHost(host.id);
    }
  }

  aboutToDisappear(): void {
    this.visible = false;
    this.generation++;
    // The prepared session no message started is let go; one already started is left.
    if (this.preparedId.length > 0) {
      void this.store.discardSession(this.hostId, this.preparedId);
      this.preparedId = '';
    }
  }

  private onlineHosts(): HostSummary[] {
    return this.store.hosts.filter((h: HostSummary) => h.connection !== 'offline');
  }

  private host(): HostSummary | undefined {
    return this.onlineHosts().find((h: HostSummary) => h.id === this.hostId) ?? this.onlineHosts()[0];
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
    animateTo({ duration: 150, curve: Curve.EaseOut }, () => {
      this.card = this.card === kind ? 'none' : kind;
    });
  }

  private closeCard(): void {
    animateTo({ duration: 150, curve: Curve.EaseOut }, () => {
      this.card = 'none';
    });
  }

  private async chooseHost(id: string): Promise<void> {
    this.generation++;
    const generation = this.generation;
    this.hostId = id;
    this.agents = [];
    this.agentId = '';
    this.projects = [];
    this.config = [];
    if (this.preparedId.length > 0) {
      void this.store.discardSession(this.hostId, this.preparedId);
    }
    this.preparedId = '';
    this.picks = {};
    this.failed = false;
    this.loading = true;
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
      this.projects = projects;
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
      this.config = prepared.config;
    } catch {
      // The menus stay empty until the next try; starting still works without a prepared session.
    }
  }

  private pick(id: string, value: string | boolean): void {
    this.picks[id] = value;
    const option = this.config.find((item: SessionConfig) => item.id === id);
    // The value shows at once, before the host answers.
    this.config = this.config.map((item: SessionConfig): SessionConfig => {
      if (item.id !== id) return item;
      return { id: item.id, category: item.category, name: item.name, description: item.description,
        type: item.type, value, choices: item.choices, idleOnly: item.idleOnly };
    });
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
    if (this.starting) return;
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
  private greeting(): string {
    const hour = new Date().getHours();
    if (hour >= 5 && hour < 12) return this.strings.nsGreetMorning;
    if (hour >= 12 && hour < 18) return this.strings.nsGreetAfternoon;
    if (hour >= 18 && hour < 23) return this.strings.nsGreetEvening;
    return this.strings.nsGreetLate;
  }

  build() {
    Stack({ alignContent: Alignment.Bottom }) {
      Column() {
        // The page's bar: back, New session.
        Row({ space: 12 }) {
          Row() {
            KettuIcon({ icon: 'back', iconSize: 20, tint: this.palette.ink });
          }
          .width(38)
          .height(38)
          .justifyContent(FlexAlign.Center)
          .accessibilityText(this.strings.back)
          .onClick(() => this.onBack());
          Text(this.strings.newSession)
            .fontSize(17)
            .fontWeight(FontWeight.Bold)
            .fontColor(this.palette.ink);
        }
        .width('100%')
        .height(52)
        .padding({ left: 8, right: 16 })
        .alignItems(VerticalAlign.Center);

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

        NewSessionComposer({
          editor: this.editor,
          text: this.prompt,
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
    .backgroundColor(this.palette.app);
  }
}
