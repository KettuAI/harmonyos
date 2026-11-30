import type { HostSummary } from '@kettu/kit';
import type { AppStore } from '../state/AppStore';
import type { LiveAgent } from '../state/LiveSessions';
import type { ThemePalette } from '../theme/Palette';
import type { KettuStrings } from '../theme/Strings';

@Component
export struct NewSessionPage {
  @ObjectLink store: AppStore;
  @Prop palette: ThemePalette;
  @Prop strings: KettuStrings;
  onBack: () => void = () => {};
  onCreated: (id: string) => void = () => {};
  @State hostId: string = '';
  @State agents: LiveAgent[] = [];
  @State agentId: string = '';
  @State path: string = '';
  @State loading: boolean = false;
  @State creating: boolean = false;
  @State failed: boolean = false;
  private visible: boolean = false;

  aboutToAppear(): void {
    this.visible = true;
    const online = this.store.hosts.filter((h: HostSummary) => h.connection !== 'offline');
    const host = online.find((h: HostSummary) => h.id === this.store.selectedHostId) ?? online[0];
    if (host) {
      void this.selectHost(host.id);
    }
  }

  aboutToDisappear(): void {
    this.visible = false;
  }

  private async selectHost(id: string): Promise<void> {
    this.hostId = id;
    this.agents = [];
    this.agentId = '';
    this.path = '';
    this.failed = false;
    this.loading = true;
    try {
      const agents = await this.store.availableAgents(id);
      if (this.visible && this.hostId === id) {
        this.agents = agents;
        this.agentId = agents[0]?.id ?? '';
      }
    } catch {
      if (this.hostId === id) { this.failed = true; }
    } finally {
      if (this.hostId === id) { this.loading = false; }
    }
  }

  private async startSession(): Promise<void> {
    if (this.creating || !this.agentId) { return; }
    this.creating = true;
    this.failed = false;
    try {
      const id = await this.store.createSession(this.hostId, this.agentId, this.path.trim() || null);
      if (this.visible) { this.onCreated(id); }
    } catch {
      this.failed = true;
    } finally {
      this.creating = false;
    }
  }

  build() {
    Column({ space: 16 }) {
      Row({ space: 12 }) {
        Button('‹ ' + this.strings.back).onClick(() => this.onBack());
        Text(this.strings.newSession).fontSize(20).fontWeight(FontWeight.Bold).fontColor(this.palette.ink);
      }.width('100%');

      if (this.hostId) {
        Text(this.strings.navHosts).fontColor(this.palette.ink2);
        Select(this.store.hosts.filter((h: HostSummary) => h.connection !== 'offline')
          .map((h: HostSummary): SelectOption => ({ value: h.name })))
          .value(this.store.hosts.find((h: HostSummary) => h.id === this.hostId)?.name ?? '')
          .enabled(!this.creating)
          .onSelect((index: number) => {
            const host = this.store.hosts.filter((h: HostSummary) => h.connection !== 'offline')[index];
            if (host) { void this.selectHost(host.id); }
          });
        if (this.loading) {
          LoadingProgress().width(32).height(32);
        } else if (this.agents.length > 0) {
          Text(this.strings.agent).fontColor(this.palette.ink2);
          Select(this.agents.map((a: LiveAgent): SelectOption => ({ value: a.name })))
            .value(this.agents.find((a: LiveAgent) => a.id === this.agentId)?.name ?? '')
            .enabled(!this.creating)
            .onSelect((index: number) => { this.agentId = this.agents[index].id; });
          TextInput({ text: this.path, placeholder: this.strings.projectPath })
            .enabled(!this.creating)
            .onChange((value: string) => { this.path = value; });
          Button(this.strings.newSession)
            .enabled(!this.creating && this.agentId.length > 0)
            .onClick(() => { void this.startSession(); });
        } else if (!this.failed) {
          Text(this.strings.noAgents).fontColor(this.palette.ink2);
        }
        if (this.failed) {
          Text(this.strings.sessionActionFailed).fontColor(this.palette.danger);
          if (!this.agents.length) {
            Button(this.strings.retry).onClick(() => { void this.selectHost(this.hostId); });
          }
        }
      } else {
        Text(this.strings.noOnlineHost).fontColor(this.palette.ink2);
      }
    }
    .alignItems(HorizontalAlign.Start)
    .padding(20).width('100%').height('100%')
    .backgroundColor(this.palette.app);
  }
}
