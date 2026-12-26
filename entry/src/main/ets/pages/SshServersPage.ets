// Managed SSH Vault management page (`g11-computers`) — 1:1 parity with mobile hi-fi & iOS PR #222.
// Covers servers, SHA256 host-key fingerprint verification & mismatch replacement guard,
// credentials (key/password/agent), active leases, active SSH port forwards, and searchable audit log.

import { pasteboard } from '@kit.BasicServicesKit';
import type {
  HostSummary,
  SshAccessLease,
  SshAgentProvider,
  SshAuditAction,
  SshAuditRecord,
  SshAuthType,
  SshCredentialMeta,
  SshPortForward,
  SshProbeResult,
  SshProbeStatus,
  SshServerTier,
  SshTrustHostKeyEntry,
  SshVaultFullSnapshot,
  SshVaultServer,
} from '@kettu/kit';
import {
  activeSshVaultCredentials,
  activeSshVaultServers,
  canTrustSshProbes,
  sshPortFrom,
  sshServerEndpoint,
  sshVaultServerName,
} from '@kettu/kit';
import type { AppStore } from '../state/AppStore';
import { friendlyErrorWords, friendlyServiceErrorWords } from '../state/ErrorWords';
import { formatCount } from '../state/CountWords';
import {
  deleteSshCredential,
  deleteSshServers,
  exportSshAuditJsonl,
  fetchSshVault,
  listSshForwards,
  listSshLeases,
  probeSshServers,
  querySshAudit,
  revokeAllSshLeases,
  revokeSshLease,
  setSshVaultEnabled,
  SshVaultRpcCaller,
  stopSshForward,
  trustSshHostKeys,
  upsertSshCredential,
  upsertSshServer,
} from '../state/SshVaultProtocol';
import type { ThemePalette } from '../theme/Palette';
import { providersThemesStrings } from '../theme/ProvidersThemesStrings';
import type { AppLanguage } from '../theme/Strings';
import { MONO_FONT_FAMILY, scaledFont } from '../theme/Typography';
import { HostIcon } from '../components/HostIcon';
import { KettuIcon } from '../components/KettuIcon';
import { SettingSwitch } from '../components/SettingSwitch';
import { TurnDots } from '../components/TurnDots';
import { BOTTOM_INSET_KEY, TOP_INSET_KEY } from '../entryability/EntryAbility';
import { BackArrow } from '../components/BackStep';
import { Scrim } from '../components/Scrim';

type SshTierFilter = 'all' | 'standard' | 'production';
const SSH_TIER_FILTERS: SshTierFilter[] = ['all', 'standard', 'production'];
const SSH_AUTH_TYPES: SshAuthType[] = ['managed_key', 'managed_password', 'key_file', 'ssh_agent'];
const SSH_AGENT_PROVIDERS: SshAgentProvider[] = ['system', '1password', 'custom'];
type SshAuditFilter = 'all' | SshAuditAction;
const SSH_AUDIT_FILTERS: SshAuditFilter[] =
  ['all', 'exec', 'read_file', 'grant', 'revoke', 'list_ports', 'port_forward', 'blocked'];

@Component
export struct SshServersPage {
  @StorageProp(TOP_INSET_KEY) topInset: number = 0;
  @StorageProp(BOTTOM_INSET_KEY) bottomInset: number = 0;

  @ObjectLink store: AppStore;
  @Prop hostId: string;
  @Prop palette: ThemePalette;
  @Prop lang: AppLanguage = 'en';
  @Prop isDark: boolean = false;
  @Prop textScaleIndex: number = 2;
  onBack: () => void = () => {};

  @State viewMode: 'main' | 'server' | 'credentials' | 'audit' = 'main';
  @State loading: boolean = false;
  @State loadError: string = '';
  @State loaded: boolean = false;
  @State vault: SshVaultFullSnapshot = { enabled: false, servers: [], credentials: [], mismatchServerIds: [] };
  @State leases: SshAccessLease[] = [];
  @State forwards: SshPortForward[] = [];
  @State tierFilter: SshTierFilter = 'all';

  // Server editor state
  @State editingServerId: string = '';
  @State srvName: string = '';
  @State srvHost: string = '';
  @State srvPort: string = '22';
  @State srvUsername: string = 'root';
  @State srvTier: SshServerTier = 'standard';
  @State srvCredentialId: string = '';
  @State srvBySshConfig: boolean = false;
  @State savingServer: boolean = false;
  @State deleteServerConfirmOpen: boolean = false;

  // Probe & SHA256 fingerprint verification sheet
  @State probing: boolean = false;
  @State probeResults: SshProbeResult[] = [];
  @State confirmedMismatchIds: string[] = [];
  @State verifySheetOpen: boolean = false;
  @State trustingKeys: boolean = false;

  // Credentials editor sheet
  @State credSheetOpen: boolean = false;
  @State editingCredId: string = '';
  @State credLabel: string = '';
  @State credAuthType: SshAuthType = 'managed_key';
  @State credSecret: string = '';
  @State credPassphrase: string = '';
  @State credKeyFilePath: string = '';
  @State credAgentProvider: SshAgentProvider = 'system';
  @State credAgentSocket: string = '';
  @State savingCred: boolean = false;

  // Audit log state
  @State auditLoading: boolean = false;
  @State auditRecords: SshAuditRecord[] = [];
  @State auditSearch: string = '';
  @State auditActionFilter: SshAuditFilter = 'all';

  aboutToAppear(): void {
    void this.reloadAll();
  }

  private host(): HostSummary | undefined {
    for (let i = 0; i < this.store.hosts.length; i++) {
      if (this.store.hosts[i].id === this.hostId) return this.store.hosts[i];
    }
    return undefined;
  }

  private isOnline(): boolean {
    return this.store.isHostConnected(this.hostId);
  }

  private rpc(): SshVaultRpcCaller {
    return (method: string, params: Object | null): Promise<Object | null> =>
      this.store.requestHost(this.hostId, method, params);
  }

  private activeServers(): SshVaultServer[] {
    const all = activeSshVaultServers(this.vault.servers);
    if (this.tierFilter === 'all') return all;
    const out: SshVaultServer[] = [];
    for (let i = 0; i < all.length; i++) {
      if (all[i].tier === this.tierFilter) out.push(all[i]);
    }
    return out;
  }

  private activeCredentials(): SshCredentialMeta[] {
    return activeSshVaultCredentials(this.vault.credentials);
  }

  private editingServer(): SshVaultServer | undefined {
    if (this.editingServerId.length === 0) return undefined;
    for (let i = 0; i < this.vault.servers.length; i++) {
      if (this.vault.servers[i].id === this.editingServerId) return this.vault.servers[i];
    }
    return undefined;
  }

  private editingCredential(): SshCredentialMeta | undefined {
    return this.vault.credentials.find((c: SshCredentialMeta): boolean => c.id === this.editingCredId);
  }

  private serverHasLease(serverId: string): boolean {
    for (let i = 0; i < this.leases.length; i++) {
      if (this.leases[i].serverIds.includes(serverId)) return true;
    }
    return false;
  }

  private serverHasMismatch(serverId: string): boolean {
    return this.vault.mismatchServerIds.includes(serverId);
  }

  private failed(err: Error): void {
    this.store.showToast(err.message, '', undefined, 'alert');
  }

  private serverName(serverId: string, fallback: string): string {
    for (let i = 0; i < this.vault.servers.length; i++) {
      if (this.vault.servers[i].id === serverId) return sshVaultServerName(this.vault.servers[i]);
    }
    return fallback;
  }

  private checkLabel(status: SshProbeStatus): string {
    const strings = providersThemesStrings(this.lang);
    switch (status) {
      case 'matched': return strings.sshVerifiedBadge;
      case 'unverified': return strings.sshUnverifiedBadge;
      case 'mismatch': return strings.sshMismatchBadge;
      case 'auth_failed': return strings.sshCheckSignInFailed;
      case 'git_only': return strings.sshCheckGitOnly;
      case 'unreachable': return strings.sshCheckUnreachable;
      default: return strings.sshCheckFailed;
    }
  }

  private authLabel(type: SshAuthType): string {
    const strings = providersThemesStrings(this.lang);
    switch (type) {
      case 'managed_password': return strings.sshCredPassword;
      case 'key_file': return strings.sshCredKeyFile;
      case 'ssh_agent': return strings.sshCredAgent;
      default: return strings.sshCredKey;
    }
  }

  private agentLabel(provider: SshAgentProvider): string {
    if (provider === '1password') return '1Password';
    const strings = providersThemesStrings(this.lang);
    return provider === 'custom' ? strings.sshAgentCustom : strings.sshAgentSystem;
  }

  private credentialLine(c: SshCredentialMeta): string {
    const more = c.agentProvider !== undefined ? this.agentLabel(c.agentProvider) : c.keyFilePath ?? c.keyAlgorithm;
    return more === undefined ? this.authLabel(c.authType) : `${this.authLabel(c.authType)} · ${more}`;
  }

  private auditLabel(action: string): string {
    const strings = providersThemesStrings(this.lang);
    switch (action) {
      case 'all': return strings.sshAuditFilterAll;
      case 'grant': return strings.sshAuditGrant;
      case 'revoke': return strings.sshAuditRevoke;
      case 'read_file': return strings.sshAuditReadFile;
      case 'exec': return strings.sshAuditExec;
      case 'list_ports': return strings.sshAuditListPorts;
      case 'port_forward': return strings.sshAuditPortForward;
      case 'blocked': return strings.sshAuditBlocked;
      default: return action;
    }
  }

  private async setEnabled(on: boolean): Promise<void> {
    this.vault = await setSshVaultEnabled(this.rpc(), on);
  }

  private async reloadAll(): Promise<void> {
    if (!this.isOnline()) return;
    this.loading = true;
    this.loadError = '';
    try {
      const r = this.rpc();
      const snap = await fetchSshVault(r);
      const ls = await listSshLeases(r).catch((): SshAccessLease[] => []);
      const fwds = await listSshForwards(r).catch((): SshPortForward[] => []);
      this.vault = snap;
      this.leases = ls;
      this.forwards = fwds;
      this.loaded = true;
    } catch (err) {
      this.loadError = friendlyErrorWords(err, this.lang);
    } finally {
      this.loading = false;
    }
  }

  private openAddServer(): void {
    this.editingServerId = '';
    this.srvName = '';
    this.srvHost = '';
    this.srvPort = '22';
    this.srvUsername = 'root';
    this.srvTier = 'standard';
    this.srvCredentialId = '';
    this.srvBySshConfig = false;
    this.viewMode = 'server';
  }

  private openServerDetail(s: SshVaultServer): void {
    this.editingServerId = s.id;
    this.srvName = sshVaultServerName(s);
    this.srvHost = s.host;
    this.srvPort = `${s.port}`;
    this.srvUsername = s.username;
    this.srvTier = s.tier;
    this.srvCredentialId = s.credentialId ?? '';
    this.srvBySshConfig = s.signsInBySshConfig;
    this.viewMode = 'server';
  }

  private async saveServer(): Promise<void> {
    if (this.savingServer || this.srvHost.trim().length === 0) return;
    const port = sshPortFrom(this.srvPort);
    if (port === undefined) {
      this.store.showToast(providersThemesStrings(this.lang).sshPortInvalid, '', undefined, 'alert');
      return;
    }
    const before = this.editingServer();
    this.savingServer = true;
    try {
      await upsertSshServer(this.rpc(), {
        id: before?.id,
        name: this.srvName,
        host: this.srvHost,
        port,
        username: this.srvUsername,
        tier: this.srvTier,
        credentialId: this.srvCredentialId,
        signsInBySshConfig: this.srvBySshConfig,
        groups: before?.groups ?? [],
        note: before?.note ?? '',
      });
      void this.reloadAll();
      this.viewMode = 'main';
    } catch (err) {
      this.store.showToast((err as Error).message, '', undefined, 'alert');
    } finally {
      this.savingServer = false;
    }
  }

  private async confirmDeleteServer(): Promise<void> {
    if (this.editingServerId.length === 0) return;
    this.deleteServerConfirmOpen = false;
    try {
      this.vault = await deleteSshServers(this.rpc(), [this.editingServerId]);
      this.editingServerId = '';
      this.viewMode = 'main';
    } catch (err) {
      this.store.showToast((err as Error).message, '', undefined, 'alert');
    }
  }

  private async probeIds(ids: string[]): Promise<void> {
    if (this.probing || ids.length === 0) return;
    this.probing = true;
    this.confirmedMismatchIds = [];
    try {
      this.probeResults = await probeSshServers(this.rpc(), ids);
      if (this.probeResults.length > 0) {
        this.verifySheetOpen = true;
      } else {
        this.store.showToast(providersThemesStrings(this.lang).sshCheckEmpty, '', undefined, 'alert');
      }
      void this.reloadAll();
    } catch (err) {
      this.store.showToast((err as Error).message, '', undefined, 'alert');
    } finally {
      this.probing = false;
    }
  }

  private toggleMismatchConfirm(serverId: string, on: boolean): void {
    const next = this.confirmedMismatchIds.filter((id: string) => id !== serverId);
    if (on) next.push(serverId);
    this.confirmedMismatchIds = next;
  }

  private async commitTrustKeys(): Promise<void> {
    if (this.trustingKeys || !canTrustSshProbes(this.probeResults, this.confirmedMismatchIds)) return;
    const entries: SshTrustHostKeyEntry[] = [];
    for (let i = 0; i < this.probeResults.length; i++) {
      const p = this.probeResults[i];
      if ((p.status === 'unverified' || p.status === 'mismatch')
        && p.receivedFingerprint !== undefined && p.receivedFingerprint.length > 0) {
        entries.push({
          serverId: p.serverId,
          algorithm: p.receivedAlgorithm ?? '',
          fingerprint: p.receivedFingerprint,
          publicKeyBase64: p.publicKeyBase64,
          hostPattern: p.hostPattern,
          replace: p.status === 'mismatch',
        });
      }
    }
    if (entries.length === 0) return;
    this.trustingKeys = true;
    try {
      this.vault = await trustSshHostKeys(this.rpc(), entries);
      this.verifySheetOpen = false;
      this.probeResults = [];
      this.confirmedMismatchIds = [];
    } catch (err) {
      this.store.showToast((err as Error).message, '', undefined, 'alert');
    } finally {
      this.trustingKeys = false;
    }
  }

  private openAddCredential(): void {
    this.editingCredId = '';
    this.credLabel = '';
    this.credAuthType = 'managed_key';
    this.credSecret = '';
    this.credPassphrase = '';
    this.credKeyFilePath = '';
    this.credAgentProvider = 'system';
    this.credAgentSocket = '';
    this.credSheetOpen = true;
  }

  private openEditCredential(c: SshCredentialMeta): void {
    this.editingCredId = c.id;
    this.credLabel = c.name;
    this.credAuthType = c.authType;
    this.credSecret = '';
    this.credPassphrase = '';
    this.credKeyFilePath = c.keyFilePath ?? '';
    this.credAgentProvider = c.agentProvider ?? 'system';
    this.credAgentSocket = c.agentSocketPath ?? '';
    this.credSheetOpen = true;
  }

  private async saveCredential(): Promise<void> {
    if (this.savingCred || this.credLabel.trim().length === 0) return;
    this.savingCred = true;
    try {
      await upsertSshCredential(this.rpc(), {
        id: this.editingCredId.length > 0 ? this.editingCredId : undefined,
        name: this.credLabel,
        authType: this.credAuthType,
        privateKey: this.credSecret,
        password: this.credSecret,
        passphrase: this.credPassphrase,
        keyFilePath: this.credKeyFilePath,
        agentProvider: this.credAgentProvider,
        agentSocketPath: this.credAgentProvider === 'system' ? '' : this.credAgentSocket,
        agentPublicKey: this.editingCredential()?.agentPublicKey,
      });
      void this.reloadAll();
      this.credSheetOpen = false;
    } catch (err) {
      this.store.showToast((err as Error).message, '', undefined, 'alert');
    } finally {
      this.savingCred = false;
    }
  }

  private async revokeAllLeases(): Promise<void> {
    await revokeAllSshLeases(this.rpc()).catch((err: Error): void => this.failed(err));
    await this.reloadAll();
  }

  private async revokeLease(id: string): Promise<void> {
    await revokeSshLease(this.rpc(), id).catch((err: Error): void => this.failed(err));
    await this.reloadAll();
  }

  private async stopForward(id: string): Promise<void> {
    await stopSshForward(this.rpc(), id).catch((err: Error): void => this.failed(err));
    await this.reloadAll();
  }

  private async removeCredential(id: string): Promise<void> {
    try {
      this.vault = await deleteSshCredential(this.rpc(), id);
    } catch (err) {
      this.store.showToast((err as Error).message, '', undefined, 'alert');
    }
  }

  private async loadAudit(): Promise<void> {
    if (!this.isOnline()) return;
    this.auditLoading = true;
    try {
      this.auditRecords = await querySshAudit(this.rpc(), {
        query: this.auditSearch,
        action: this.auditActionFilter === 'all' ? undefined : this.auditActionFilter,
        limit: 100,
      });
    } catch (err) {
      this.store.showToast((err as Error).message, '', undefined, 'alert');
    } finally {
      this.auditLoading = false;
    }
  }

  private async exportAudit(): Promise<void> {
    try {
      const jsonl = await exportSshAuditJsonl(this.rpc());
      const data = pasteboard.createData(pasteboard.MIMETYPE_TEXT_PLAIN, jsonl);
      await pasteboard.getSystemPasteboard().setData(data);
      this.store.showToast(providersThemesStrings(this.lang).sshAuditExported, '', undefined, 'copy');
    } catch (err) {
      this.store.showToast((err as Error).message, '', undefined, 'alert');
    }
  }

  private copyText(text: string): void {
    try {
      const data = pasteboard.createData(pasteboard.MIMETYPE_TEXT_PLAIN, text);
      void pasteboard.getSystemPasteboard().setData(data);
      this.store.showToast(providersThemesStrings(this.lang).copied, '', undefined, 'copy');
    } catch {
      // Ignore clipboard failures.
    }
  }

  private formatTimestamp(ms: number): string {
    if (ms <= 0) return '';
    const d = new Date(ms);
    const pad = (n: number): string => (n < 10 ? `0${n}` : `${n}`);
    return `${d.getFullYear()}-${pad(d.getMonth() + 1)}-${pad(d.getDate())} ${pad(d.getHours())}:${pad(d.getMinutes())}`;
  }

  @Builder
  private VerifyHostKeysSheet() {
    Column({ space: 14 }) {
      Text(providersThemesStrings(this.lang).sshVerifySheetTitle)
        .fontSize(scaledFont(17, this.textScaleIndex))
        .fontWeight(600)
        .fontColor(this.palette.ink)
        .width('100%')

      Scroll() {
        Column({ space: 12 }) {
          ForEach(this.probeResults, (pr: SshProbeResult) => {
            Column({ space: 8 }) {
              Row({ space: 8 }) {
                Text(this.serverName(pr.serverId, pr.alias))
                  .fontSize(scaledFont(15, this.textScaleIndex))
                  .fontWeight(600)
                  .fontColor(this.palette.ink)
                  .layoutWeight(1)
                Text(this.checkLabel(pr.status))
                  .fontSize(scaledFont(11.5, this.textScaleIndex))
                  .fontWeight(FontWeight.Medium)
                  .fontColor(pr.status === 'matched'
                    ? this.palette.success
                    : pr.status === 'mismatch'
                      ? this.palette.danger
                      : this.palette.warning)
                  .padding({ left: 8, right: 8, top: 3, bottom: 3 })
                  .borderRadius(999)
                  .backgroundColor(pr.status === 'matched'
                    ? this.palette.successTint
                    : pr.status === 'mismatch'
                      ? this.palette.dangerTint
                      : this.palette.warningTint)
              }
              .width('100%')

              if (pr.status === 'matched') {
                Text(providersThemesStrings(this.lang).sshVerifyMatched)
                  .fontSize(scaledFont(13, this.textScaleIndex))
                  .fontColor(this.palette.success)
                  .width('100%')
              }

              if (pr.expectedFingerprint !== undefined) {
                Column({ space: 3 }) {
                  Text(providersThemesStrings(this.lang).sshVerifyExpected)
                    .fontSize(scaledFont(11.5, this.textScaleIndex))
                    .fontColor(this.palette.ink3)
                  Text(`${pr.expectedAlgorithm ?? ''} ${pr.expectedFingerprint}`.trim())
                    .fontSize(scaledFont(12, this.textScaleIndex))
                    .fontFamily(MONO_FONT_FAMILY)
                    .fontColor(this.palette.ink)
                    .width('100%')
                    .padding(8)
                    .borderRadius(8)
                    .backgroundColor(this.palette.subtle)
                }
                .width('100%')
                .alignItems(HorizontalAlign.Start)
              }

              if (pr.receivedFingerprint !== undefined) {
                Column({ space: 3 }) {
                  Text(providersThemesStrings(this.lang).sshVerifyReceived)
                    .fontSize(scaledFont(11.5, this.textScaleIndex))
                    .fontColor(this.palette.ink3)
                  Text(`${pr.receivedAlgorithm ?? ''} ${pr.receivedFingerprint}`.trim())
                    .fontSize(scaledFont(12, this.textScaleIndex))
                    .fontFamily(MONO_FONT_FAMILY)
                    .fontColor(pr.status === 'mismatch' ? this.palette.danger : this.palette.ink)
                    .width('100%')
                    .padding(8)
                    .borderRadius(8)
                    .backgroundColor(pr.status === 'mismatch' ? this.palette.dangerTint : this.palette.subtle)
                }
                .width('100%')
                .alignItems(HorizontalAlign.Start)
              }

              if (pr.status === 'mismatch') {
                Column({ space: 8 }) {
                  Text(providersThemesStrings(this.lang).sshVerifyMismatchWarn)
                    .fontSize(scaledFont(12.5, this.textScaleIndex))
                    .fontColor(this.palette.danger)
                    .width('100%')
                  Row({ space: 10 }) {
                    Text(providersThemesStrings(this.lang).sshVerifyReplaceToggle)
                      .fontSize(scaledFont(13, this.textScaleIndex))
                      .fontWeight(FontWeight.Medium)
                      .fontColor(this.palette.ink)
                      .layoutWeight(1)
                    Toggle({
                      type: ToggleType.Switch,
                      isOn: this.confirmedMismatchIds.includes(pr.serverId),
                    })
                      .selectedColor(this.palette.switchOn)
                      .onChange((isOn: boolean) => this.toggleMismatchConfirm(pr.serverId, isOn))
                  }
                  .width('100%')
                }
                .width('100%')
                .padding(10)
                .borderRadius(10)
                .backgroundColor(this.palette.dangerTint)
                .border({ width: 0.5, color: this.palette.dangerBorder })
              }

              if (pr.error !== undefined) {
                Text(friendlyServiceErrorWords(pr.error, this.lang, 'ssh'))
                  .fontSize(scaledFont(12.5, this.textScaleIndex))
                  .fontColor(this.palette.danger)
                  .width('100%')
              }
            }
            .width('100%')
            .padding(12)
            .borderRadius(12)
            .backgroundColor(this.palette.desk)
          }, (pr: SshProbeResult) => pr.serverId)
        }
        .width('100%')
      }
      .layoutWeight(1)
      .width('100%')
      .align(Alignment.TopStart)

      Row({ space: 10 }) {
        Button(providersThemesStrings(this.lang).close)
          .layoutWeight(1)
          .height(42)
          .borderRadius(12)
          .fontColor(this.palette.ink)
          .backgroundColor(this.palette.subtle)
          .onClick(() => { this.verifySheetOpen = false; })

        Button() {
          if (this.trustingKeys) {
            TurnDots({ phase: 'fetch', color: '#FFFFFF', dotGridSize: 14 })
          } else {
            Text(providersThemesStrings(this.lang).sshVerifyTrustBtn)
              .fontSize(scaledFont(14.5, this.textScaleIndex))
              .fontWeight(FontWeight.Medium)
              .fontColor('#FFFFFF')
          }
        }
        .layoutWeight(1)
        .height(42)
        .borderRadius(12)
        .backgroundColor(this.palette.control)
        .enabled(canTrustSshProbes(this.probeResults, this.confirmedMismatchIds) && !this.trustingKeys)
        .onClick(() => { void this.commitTrustKeys(); })
      }
      .width('100%')
    }
    .width('100%')
    .height('100%')
    .padding({ left: 20, right: 20, top: 20, bottom: Math.max(24, this.bottomInset + 16) })
    .backgroundColor(this.palette.card)
  }

  @Builder
  private PassphraseField() {
    TextInput({
      text: this.credPassphrase,
      placeholder: providersThemesStrings(this.lang).sshCredPassphrasePlaceholder,
    })
      .type(InputType.Password)
      .height(40)
      .fontSize(scaledFont(14, this.textScaleIndex))
      .fontColor(this.palette.ink)
      .placeholderColor(this.palette.faint)
      .backgroundColor(this.palette.subtle)
      .borderRadius(10)
      .onChange((v: string) => { this.credPassphrase = v; })
  }

  @Builder
  private CredentialEditorSheet() {
    Column({ space: 12 }) {
      Text(this.editingCredId.length > 0
        ? providersThemesStrings(this.lang).sshEditCredential
        : providersThemesStrings(this.lang).sshAddCredential)
        .fontSize(scaledFont(17, this.textScaleIndex))
        .fontWeight(600)
        .fontColor(this.palette.ink)
        .width('100%')

      TextInput({
        text: this.credLabel,
        placeholder: providersThemesStrings(this.lang).sshCredLabel,
      })
        .height(42)
        .fontSize(scaledFont(14.5, this.textScaleIndex))
        .fontColor(this.palette.ink)
        .placeholderColor(this.palette.faint)
        .backgroundColor(this.palette.subtle)
        .borderRadius(10)
        .onChange((v: string) => { this.credLabel = v; })

      Flex({ wrap: FlexWrap.Wrap }) {
        ForEach(SSH_AUTH_TYPES, (t: SshAuthType) => {
          Button(this.authLabel(t))
            .height(34)
            .padding({ left: 12, right: 12 })
            .borderRadius(10)
            .margin({ right: 8, bottom: 6 })
            .fontSize(scaledFont(13, this.textScaleIndex))
            .fontColor(this.credAuthType === t ? '#FFFFFF' : this.palette.ink)
            .backgroundColor(this.credAuthType === t ? this.palette.control : this.palette.subtle)
            .onClick(() => {
              if (this.credAuthType === t) return;
              this.credAuthType = t;
              this.credSecret = '';
              this.credPassphrase = '';
            })
        }, (t: SshAuthType) => `${t}:${this.lang}`)
      }
      .width('100%')

      if (this.credAuthType === 'ssh_agent') {
        Flex({ wrap: FlexWrap.Wrap }) {
          ForEach(SSH_AGENT_PROVIDERS, (p: SshAgentProvider) => {
            Button(this.agentLabel(p))
              .height(32)
              .padding({ left: 12, right: 12 })
              .borderRadius(999)
              .margin({ right: 8, bottom: 6 })
              .fontSize(scaledFont(12.5, this.textScaleIndex))
              .fontColor(this.credAgentProvider === p ? '#FFFFFF' : this.palette.ink)
              .backgroundColor(this.credAgentProvider === p ? this.palette.control : this.palette.subtle)
              .onClick(() => { this.credAgentProvider = p; })
          }, (p: SshAgentProvider) => `${p}:${this.lang}`)
        }
        .width('100%')

        if (this.credAgentProvider !== 'system') {
          TextInput({
            text: this.credAgentSocket,
            placeholder: providersThemesStrings(this.lang).sshCredSocketPath,
          })
            .height(42)
            .fontSize(scaledFont(14, this.textScaleIndex))
            .fontFamily(MONO_FONT_FAMILY)
            .fontColor(this.palette.ink)
            .placeholderColor(this.palette.faint)
            .backgroundColor(this.palette.subtle)
            .borderRadius(10)
            .onChange((v: string) => { this.credAgentSocket = v; })
        }
      } else {
        if (this.credAuthType === 'managed_key') {
          TextArea({
            text: this.credSecret,
            placeholder: providersThemesStrings(this.lang).sshCredSecretPlaceholder,
          })
            .height(100)
            .fontSize(scaledFont(12.5, this.textScaleIndex))
            .fontFamily(MONO_FONT_FAMILY)
            .fontColor(this.palette.ink)
            .placeholderColor(this.palette.faint)
            .backgroundColor(this.palette.subtle)
            .borderRadius(10)
            .onChange((v: string) => { this.credSecret = v; })

          // A passphrase alone would not be kept: it is saved with its key.
          if (this.credSecret.trim().length > 0) {
            this.PassphraseField()
          }
        } else if (this.credAuthType === 'key_file') {
          TextInput({
            text: this.credKeyFilePath,
            placeholder: providersThemesStrings(this.lang).sshCredKeyFilePath,
          })
            .height(42)
            .fontSize(scaledFont(14, this.textScaleIndex))
            .fontFamily(MONO_FONT_FAMILY)
            .fontColor(this.palette.ink)
            .placeholderColor(this.palette.faint)
            .backgroundColor(this.palette.subtle)
            .borderRadius(10)
            .onChange((v: string) => { this.credKeyFilePath = v; })

          this.PassphraseField()
        } else {
          TextInput({
            text: this.credSecret,
            placeholder: providersThemesStrings(this.lang).sshCredPasswordPlaceholder,
          })
            .type(InputType.Password)
            .height(42)
            .fontSize(scaledFont(14, this.textScaleIndex))
            .fontColor(this.palette.ink)
            .placeholderColor(this.palette.faint)
            .backgroundColor(this.palette.subtle)
            .borderRadius(10)
            .onChange((v: string) => { this.credSecret = v; })
        }

        if (this.editingCredential()?.authType === this.credAuthType) {
          Text(providersThemesStrings(this.lang).sshCredRotateHint)
            .fontSize(scaledFont(12, this.textScaleIndex))
            .fontColor(this.palette.ink3)
            .width('100%')
        }
      }

      Button() {
        if (this.savingCred) {
          TurnDots({ phase: 'fetch', color: '#FFFFFF', dotGridSize: 14 })
        } else {
          Text(providersThemesStrings(this.lang).save)
            .fontSize(scaledFont(15, this.textScaleIndex))
            .fontWeight(FontWeight.Medium)
            .fontColor('#FFFFFF')
        }
      }
      .width('100%')
      .height(44)
      .borderRadius(12)
      .backgroundColor(this.palette.control)
      .enabled(this.credLabel.trim().length > 0 && !this.savingCred)
      .onClick(() => { void this.saveCredential(); })
    }
    .width('100%')
    .padding({ left: 20, right: 20, top: 20, bottom: Math.max(24, this.bottomInset + 16) })
    .backgroundColor(this.palette.card)
  }

  @Builder
  private MainBody() {
    Scroll() {
      Column({ space: 14 }) {
        if (!this.isOnline()) {
          Text(providersThemesStrings(this.lang).offlineHint)
            .fontSize(scaledFont(14, this.textScaleIndex))
            .fontColor(this.palette.ink2)
            .width('100%')
            .padding(16)
            .borderRadius(14)
            .backgroundColor(this.palette.card)
        } else {
          // Master toggle
          Row({ space: 12 }) {
            Column({ space: 3 }) {
              Text(providersThemesStrings(this.lang).sshEnableTitle)
                .fontSize(scaledFont(15.5, this.textScaleIndex))
                .fontWeight(FontWeight.Medium)
                .fontColor(this.palette.ink)
              Text(providersThemesStrings(this.lang).sshEnableSub)
                .fontSize(scaledFont(12.5, this.textScaleIndex))
                .fontColor(this.palette.ink3)
            }
            .alignItems(HorizontalAlign.Start)
            .layoutWeight(1)

            SettingSwitch({
              on: this.vault.enabled,
              usable: this.loaded,
              onColor: this.palette.switchOn,
              onSet: (isOn: boolean): Promise<void> => this.setEnabled(isOn),
            })
          }
          .width('100%')
          .padding(16)
          .borderRadius(16)
          .backgroundColor(this.palette.card)
          .border({ width: 0.5, color: this.palette.line })

          // Red host-key mismatch alert banner
          if (this.vault.mismatchServerIds.length > 0) {
            Row({ space: 10 }) {
              KettuIcon({ icon: 'alert', iconSize: 18, tint: this.palette.danger })
              Column({ space: 2 }) {
                Text(providersThemesStrings(this.lang).sshMismatchBannerTitle)
                  .fontSize(scaledFont(14, this.textScaleIndex))
                  .fontWeight(600)
                  .fontColor(this.palette.danger)
                Text(formatCount(
                  this.vault.mismatchServerIds.length,
                  providersThemesStrings(this.lang).sshMismatchBannerBodyOne,
                  providersThemesStrings(this.lang).sshMismatchBannerBody,
                ))
                  .fontSize(scaledFont(12.5, this.textScaleIndex))
                  .fontColor(this.palette.ink2)
              }
              .alignItems(HorizontalAlign.Start)
              .layoutWeight(1)

              Button(providersThemesStrings(this.lang).sshProbeVerify)
                .fontSize(scaledFont(12, this.textScaleIndex))
                .fontColor('#FFFFFF')
                .backgroundColor(this.palette.danger)
                .borderRadius(999)
                .height(30)
                .padding({ left: 10, right: 10 })
                .onClick(() => { void this.probeIds(this.vault.mismatchServerIds); })
            }
            .width('100%')
            .padding(14)
            .borderRadius(14)
            .backgroundColor(this.palette.dangerTint)
            .border({ width: 0.5, color: this.palette.dangerBorder })
          }

          // Tier filter pills
          Row({ space: 8 }) {
            ForEach(SSH_TIER_FILTERS,
              (f: SshTierFilter) => {
                Button(f === 'all'
                  ? providersThemesStrings(this.lang).sshTierAll
                  : f === 'standard'
                    ? providersThemesStrings(this.lang).sshTierStandard
                    : providersThemesStrings(this.lang).sshTierProduction)
                  .layoutWeight(1)
                  .height(32)
                  .borderRadius(999)
                  .fontSize(scaledFont(13, this.textScaleIndex))
                  .fontColor(this.tierFilter === f ? '#FFFFFF' : this.palette.ink2)
                  .backgroundColor(this.tierFilter === f ? this.palette.control : this.palette.card)
                  .border({ width: 0.5, color: this.tierFilter === f ? this.palette.control : this.palette.line })
                  .onClick(() => { this.tierFilter = f; })
              }, (f: string) => f)
          }
          .width('100%')

          // Servers list
          Column({ space: 6 }) {
            Text(providersThemesStrings(this.lang).sshServersSection)
              .fontSize(scaledFont(12.5, this.textScaleIndex))
              .fontWeight(FontWeight.Medium)
              .fontColor(this.palette.ink3)
              .padding({ left: 4 })

            if (this.loading && this.activeServers().length === 0) {
              Row({ space: 10 }) {
                TurnDots({ phase: 'fetch', color: this.palette.fox, dotGridSize: 14 })
                Text(providersThemesStrings(this.lang).loading)
                  .fontSize(scaledFont(14, this.textScaleIndex))
                  .fontColor(this.palette.ink2)
              }
              .width('100%')
              .justifyContent(FlexAlign.Center)
              .padding(24)
            } else if (this.loadError.length > 0 && !this.loaded) {
              Column({ space: 4 }) {
                Text(providersThemesStrings(this.lang).sshLoadFailed)
                  .fontSize(scaledFont(14, this.textScaleIndex))
                  .fontColor(this.palette.ink)
                Text(this.loadError)
                  .fontSize(scaledFont(12.5, this.textScaleIndex))
                  .fontColor(this.palette.ink3)
              }
              .width('100%')
              .padding(20)
              .borderRadius(16)
              .backgroundColor(this.palette.card)
              .border({ width: 0.5, color: this.palette.line })
            } else if (this.activeServers().length === 0) {
              Column({ space: 10 }) {
                Text(providersThemesStrings(this.lang).sshEmptyServers)
                  .fontSize(scaledFont(14, this.textScaleIndex))
                  .fontColor(this.palette.ink3)
                Button(providersThemesStrings(this.lang).sshAddServer)
                  .fontSize(scaledFont(14, this.textScaleIndex))
                  .fontColor('#FFFFFF')
                  .backgroundColor(this.palette.control)
                  .borderRadius(10)
                  .height(38)
                  .padding({ left: 16, right: 16 })
                  .onClick(() => this.openAddServer())
              }
              .width('100%')
              .padding(20)
              .borderRadius(16)
              .backgroundColor(this.palette.card)
              .border({ width: 0.5, color: this.palette.line })
            } else {
              Column() {
                ForEach(this.activeServers(), (srv: SshVaultServer, idx: number) => {
                  if (idx > 0) {
                    Divider().color(this.palette.lineSubtle).margin({ left: 16 })
                  }
                  Row({ space: 10 }) {
                    Column({ space: 4 }) {
                      Row({ space: 6 }) {
                        Text(sshVaultServerName(srv))
                          .fontSize(scaledFont(15.5, this.textScaleIndex))
                          .fontWeight(FontWeight.Medium)
                          .fontColor(this.palette.ink)
                        if (srv.tier === 'production') {
                          Text(providersThemesStrings(this.lang).sshTierProduction)
                            .fontSize(scaledFont(11, this.textScaleIndex))
                            .fontWeight(FontWeight.Medium)
                            .fontColor(this.palette.danger)
                            .padding({ left: 6, right: 6, top: 2, bottom: 2 })
                            .borderRadius(999)
                            .backgroundColor(this.palette.dangerTint)
                        }
                        if (this.serverHasLease(srv.id)) {
                          Text(providersThemesStrings(this.lang).sshLeasedBadge)
                            .fontSize(scaledFont(11, this.textScaleIndex))
                            .fontWeight(FontWeight.Medium)
                            .fontColor(this.palette.control)
                            .padding({ left: 6, right: 6, top: 2, bottom: 2 })
                            .borderRadius(999)
                            .backgroundColor(this.palette.primaryBg)
                        }
                      }

                      Row({ space: 6 }) {
                        Text(sshServerEndpoint(srv))
                          .fontSize(scaledFont(12.5, this.textScaleIndex))
                          .fontFamily(MONO_FONT_FAMILY)
                          .fontColor(this.palette.ink3)
                          .maxLines(1)
                          .textOverflow({ overflow: TextOverflow.Ellipsis })
                          .constraintSize({ maxWidth: 200 })

                        Text(this.serverHasMismatch(srv.id)
                          ? providersThemesStrings(this.lang).sshMismatchBadge
                          : srv.hostKey !== undefined
                            ? providersThemesStrings(this.lang).sshVerifiedBadge
                            : providersThemesStrings(this.lang).sshUnverifiedBadge)
                          .fontSize(scaledFont(11, this.textScaleIndex))
                          .fontColor(this.serverHasMismatch(srv.id)
                            ? this.palette.danger
                            : srv.hostKey !== undefined
                              ? this.palette.success
                              : this.palette.warning)
                      }
                    }
                    .alignItems(HorizontalAlign.Start)
                    .layoutWeight(1)

                    KettuIcon({ icon: 'chevron-right', iconSize: 15, tint: this.palette.ink3 })
                  }
                  .width('100%')
                  .padding({ left: 16, right: 14, top: 13, bottom: 13 })
                  .onClick(() => this.openServerDetail(srv))
                }, (srv: SshVaultServer) => `${srv.id}:${srv.updatedAt}:${this.serverHasMismatch(srv.id)}`)
              }
              .width('100%')
              .borderRadius(16)
              .backgroundColor(this.palette.card)
              .border({ width: 0.5, color: this.palette.line })
            }
          }
          .width('100%')
          .alignItems(HorizontalAlign.Start)

          // Active Leases
          if (this.leases.length > 0) {
            Column({ space: 6 }) {
              Row() {
                Text(providersThemesStrings(this.lang).sshActiveLeasesSection)
                  .fontSize(scaledFont(12.5, this.textScaleIndex))
                  .fontWeight(FontWeight.Medium)
                  .fontColor(this.palette.ink3)
                  .layoutWeight(1)
                Button(providersThemesStrings(this.lang).sshRevokeAll)
                  .fontSize(scaledFont(12, this.textScaleIndex))
                  .fontColor(this.palette.danger)
                  .backgroundColor(Color.Transparent)
                  .onClick(() => {
                    void this.revokeAllLeases();
                  })
              }
              .width('100%')
              .padding({ left: 4 })

              Column() {
                ForEach(this.leases, (l: SshAccessLease, idx: number) => {
                  if (idx > 0) {
                    Divider().color(this.palette.lineSubtle).margin({ left: 16 })
                  }
                  Row({ space: 10 }) {
                    Column({ space: 2 }) {
                      Text(`${l.agentName} · ${l.serverAliases.join(', ')}`)
                        .fontSize(scaledFont(14, this.textScaleIndex))
                        .fontWeight(FontWeight.Medium)
                        .fontColor(this.palette.ink)
                        .maxLines(1)
                        .textOverflow({ overflow: TextOverflow.Ellipsis })
                      Text(`${l.level.toUpperCase()} · ${l.approvedByDevice}`)
                        .fontSize(scaledFont(12, this.textScaleIndex))
                        .fontColor(this.palette.ink3)
                    }
                    .alignItems(HorizontalAlign.Start)
                    .layoutWeight(1)

                    Button(providersThemesStrings(this.lang).sshRevoke)
                      .fontSize(scaledFont(12.5, this.textScaleIndex))
                      .fontColor(this.palette.danger)
                      .backgroundColor(this.palette.dangerTint)
                      .borderRadius(999)
                      .height(30)
                      .padding({ left: 12, right: 12 })
                      .onClick(() => {
                        void this.revokeLease(l.id);
                      })
                  }
                  .width('100%')
                  .padding({ left: 16, right: 14, top: 12, bottom: 12 })
                }, (l: SshAccessLease) => l.id)
              }
              .width('100%')
              .borderRadius(16)
              .backgroundColor(this.palette.card)
              .border({ width: 0.5, color: this.palette.line })
            }
            .width('100%')
          }

          // Active SSH Port Forwards
          if (this.forwards.length > 0) {
            Column({ space: 6 }) {
              Text(providersThemesStrings(this.lang).sshActiveForwardsSection)
                .fontSize(scaledFont(12.5, this.textScaleIndex))
                .fontWeight(FontWeight.Medium)
                .fontColor(this.palette.ink3)
                .padding({ left: 4 })

              Column() {
                ForEach(this.forwards, (f: SshPortForward, idx: number) => {
                  if (idx > 0) {
                    Divider().color(this.palette.lineSubtle).margin({ left: 16 })
                  }
                  Row({ space: 10 }) {
                    Column({ space: 2 }) {
                      Text(f.serverAlias)
                        .fontSize(scaledFont(14.5, this.textScaleIndex))
                        .fontWeight(FontWeight.Medium)
                        .fontColor(this.palette.ink)
                      Text(`${f.localHost}:${f.localPort} → ${f.remoteHost}:${f.remotePort}`)
                        .fontSize(scaledFont(12, this.textScaleIndex))
                        .fontFamily(MONO_FONT_FAMILY)
                        .fontColor(this.palette.ink3)
                    }
                    .alignItems(HorizontalAlign.Start)
                    .layoutWeight(1)

                    Button(providersThemesStrings(this.lang).sshDisconnectForward)
                      .fontSize(scaledFont(12.5, this.textScaleIndex))
                      .fontColor(this.palette.danger)
                      .backgroundColor(this.palette.dangerTint)
                      .borderRadius(999)
                      .height(30)
                      .padding({ left: 12, right: 12 })
                      .onClick(() => {
                        void this.stopForward(f.id);
                      })
                  }
                  .width('100%')
                  .padding({ left: 16, right: 14, top: 12, bottom: 12 })
                }, (f: SshPortForward) => f.id)
              }
              .width('100%')
              .borderRadius(16)
              .backgroundColor(this.palette.card)
              .border({ width: 0.5, color: this.palette.line })
            }
            .width('100%')
            .alignItems(HorizontalAlign.Start)
          }

          // Credentials & Audit navigation card
          Column() {
            Row({ space: 12 }) {
              KettuIcon({ icon: 'key', iconSize: 18, tint: this.palette.ink2 })
              Text(providersThemesStrings(this.lang).sshCredentialsRow)
                .fontSize(scaledFont(15, this.textScaleIndex))
                .fontColor(this.palette.ink)
                .layoutWeight(1)
              Text(`${this.activeCredentials().length}`)
                .fontSize(scaledFont(14, this.textScaleIndex))
                .fontColor(this.palette.ink3)
              KettuIcon({ icon: 'chevron-right', iconSize: 15, tint: this.palette.ink3 })
            }
            .width('100%')
            .padding({ left: 16, right: 14, top: 14, bottom: 14 })
            .onClick(() => { this.viewMode = 'credentials'; })

            Divider().color(this.palette.lineSubtle).margin({ left: 46 })

            Row({ space: 12 }) {
              KettuIcon({ icon: 'history', iconSize: 18, tint: this.palette.ink2 })
              Text(providersThemesStrings(this.lang).sshAuditRow)
                .fontSize(scaledFont(15, this.textScaleIndex))
                .fontColor(this.palette.ink)
                .layoutWeight(1)
              KettuIcon({ icon: 'chevron-right', iconSize: 15, tint: this.palette.ink3 })
            }
            .width('100%')
            .padding({ left: 16, right: 14, top: 14, bottom: 14 })
            .onClick(() => {
              this.viewMode = 'audit';
              void this.loadAudit();
            })
          }
          .width('100%')
          .borderRadius(16)
          .backgroundColor(this.palette.card)
          .border({ width: 0.5, color: this.palette.line })
        }
      }
      .padding({ left: 16, right: 16, top: 6, bottom: Math.max(28, this.bottomInset + 20) })
    }
    .layoutWeight(1)
    .align(Alignment.TopStart)
    .scrollBar(BarState.Off)
  }

  @Builder
  private ServerDetailBody() {
    Scroll() {
      Column({ space: 14 }) {
        Column({ space: 10 }) {
          Text(providersThemesStrings(this.lang).sshNameLabel)
            .fontSize(scaledFont(12, this.textScaleIndex))
            .fontColor(this.palette.ink3)
            .width('100%')
          TextInput({ text: this.srvName, placeholder: this.srvHost })
            .height(40)
            .fontSize(scaledFont(14, this.textScaleIndex))
            .fontColor(this.palette.ink)
            .backgroundColor(this.palette.subtle)
            .borderRadius(10)
            .onChange((v: string) => { this.srvName = v; })

          Row({ space: 8 }) {
            Column({ space: 4 }) {
              Text(providersThemesStrings(this.lang).sshHostLabel)
                .fontSize(scaledFont(12, this.textScaleIndex))
                .fontColor(this.palette.ink3)
              TextInput({ text: this.srvHost, placeholder: '10.0.1.20' })
                .height(40)
                .fontSize(scaledFont(14, this.textScaleIndex))
                .fontFamily(MONO_FONT_FAMILY)
                .fontColor(this.palette.ink)
                .backgroundColor(this.palette.subtle)
                .borderRadius(10)
                .onChange((v: string) => { this.srvHost = v; })
            }
            .alignItems(HorizontalAlign.Start)
            .layoutWeight(3)

            Column({ space: 4 }) {
              Text(providersThemesStrings(this.lang).sshPortLabel)
                .fontSize(scaledFont(12, this.textScaleIndex))
                .fontColor(this.palette.ink3)
              TextInput({ text: this.srvPort, placeholder: '22' })
                .type(InputType.Number)
                .height(40)
                .fontSize(scaledFont(14, this.textScaleIndex))
                .fontFamily(MONO_FONT_FAMILY)
                .fontColor(this.palette.ink)
                .backgroundColor(this.palette.subtle)
                .borderRadius(10)
                .onChange((v: string) => { this.srvPort = v; })
            }
            .alignItems(HorizontalAlign.Start)
            .layoutWeight(1)
          }
          .width('100%')

          Text(providersThemesStrings(this.lang).sshUsernameLabel)
            .fontSize(scaledFont(12, this.textScaleIndex))
            .fontColor(this.palette.ink3)
            .width('100%')
          TextInput({ text: this.srvUsername, placeholder: 'ubuntu' })
            .height(40)
            .fontSize(scaledFont(14, this.textScaleIndex))
            .fontFamily(MONO_FONT_FAMILY)
            .fontColor(this.palette.ink)
            .backgroundColor(this.palette.subtle)
            .borderRadius(10)
            .onChange((v: string) => { this.srvUsername = v; })

          Text(providersThemesStrings(this.lang).sshTierLabel)
            .fontSize(scaledFont(12, this.textScaleIndex))
            .fontColor(this.palette.ink3)
            .width('100%')
          Row({ space: 8 }) {
            Button(providersThemesStrings(this.lang).sshTierStandard)
              .layoutWeight(1)
              .height(36)
              .borderRadius(10)
              .fontSize(scaledFont(13.5, this.textScaleIndex))
              .fontColor(this.srvTier === 'standard' ? '#FFFFFF' : this.palette.ink)
              .backgroundColor(this.srvTier === 'standard' ? this.palette.control : this.palette.subtle)
              .onClick(() => { this.srvTier = 'standard'; })
            Button(providersThemesStrings(this.lang).sshTierProduction)
              .layoutWeight(1)
              .height(36)
              .borderRadius(10)
              .fontSize(scaledFont(13.5, this.textScaleIndex))
              .fontColor(this.srvTier === 'production' ? '#FFFFFF' : this.palette.danger)
              .backgroundColor(this.srvTier === 'production' ? this.palette.danger : this.palette.dangerTint)
              .onClick(() => { this.srvTier = 'production'; })
          }
          .width('100%')

          Text(providersThemesStrings(this.lang).sshCredentialLabel)
            .fontSize(scaledFont(12, this.textScaleIndex))
            .fontColor(this.palette.ink3)
            .width('100%')
          Flex({ wrap: FlexWrap.Wrap }) {
            if (this.editingServer()?.fromSshConfig === true) {
              Button(providersThemesStrings(this.lang).sshConfigSignIn)
                .height(32)
                .padding({ left: 12, right: 12 })
                .borderRadius(999)
                .margin({ right: 8, bottom: 6 })
                .fontSize(scaledFont(12.5, this.textScaleIndex))
                .fontColor(this.srvBySshConfig ? '#FFFFFF' : this.palette.ink)
                .backgroundColor(this.srvBySshConfig ? this.palette.control : this.palette.subtle)
                .onClick(() => {
                  this.srvCredentialId = '';
                  this.srvBySshConfig = true;
                })
            }

            Button(providersThemesStrings(this.lang).sshNoCredential)
              .height(32)
              .padding({ left: 12, right: 12 })
              .borderRadius(999)
              .margin({ right: 8, bottom: 6 })
              .fontSize(scaledFont(12.5, this.textScaleIndex))
              .fontColor(this.srvCredentialId.length === 0 && !this.srvBySshConfig ? '#FFFFFF' : this.palette.ink)
              .backgroundColor(this.srvCredentialId.length === 0 && !this.srvBySshConfig ? this.palette.control : this.palette.subtle)
              .onClick(() => {
                this.srvCredentialId = '';
                this.srvBySshConfig = false;
              })

            ForEach(this.activeCredentials(), (c: SshCredentialMeta) => {
              Button(c.name)
                .height(32)
                .padding({ left: 12, right: 12 })
                .borderRadius(999)
                .margin({ right: 8, bottom: 6 })
                .fontSize(scaledFont(12.5, this.textScaleIndex))
                .fontColor(this.srvCredentialId === c.id ? '#FFFFFF' : this.palette.ink)
                .backgroundColor(this.srvCredentialId === c.id ? this.palette.control : this.palette.subtle)
                .onClick(() => {
                  this.srvCredentialId = c.id;
                  this.srvBySshConfig = false;
                })
            }, (c: SshCredentialMeta) => c.id)
          }
          .width('100%')

          Button() {
            if (this.savingServer) {
              TurnDots({ phase: 'fetch', color: '#FFFFFF', dotGridSize: 14 })
            } else {
              Text(providersThemesStrings(this.lang).save)
                .fontSize(scaledFont(15, this.textScaleIndex))
                .fontWeight(FontWeight.Medium)
                .fontColor('#FFFFFF')
            }
          }
          .width('100%')
          .height(44)
          .borderRadius(12)
          .backgroundColor(this.palette.control)
          .enabled(this.srvHost.trim().length > 0 && !this.savingServer)
          .onClick(() => { void this.saveServer(); })
        }
        .width('100%')
        .padding(16)
        .borderRadius(16)
        .backgroundColor(this.palette.card)
        .border({ width: 0.5, color: this.palette.line })

        // Pinned host key section (existing servers)
        if (this.editingServer() !== undefined) {
          Column({ space: 10 }) {
            Text(providersThemesStrings(this.lang).sshHostKeySection)
              .fontSize(scaledFont(13.5, this.textScaleIndex))
              .fontWeight(600)
              .fontColor(this.palette.ink)
              .width('100%')

            if ((this.editingServer() as SshVaultServer).hostKey !== undefined) {
              Column({ space: 4 }) {
                Text(providersThemesStrings(this.lang).sshHostKeyPinned)
                  .fontSize(scaledFont(12.5, this.textScaleIndex))
                  .fontColor(this.palette.success)
                Row({ space: 8 }) {
                  Text(`${(this.editingServer() as SshVaultServer).hostKey?.algorithm ?? ''} ${(this.editingServer() as SshVaultServer).hostKey?.fingerprint ?? ''}`.trim())
                    .fontSize(scaledFont(12, this.textScaleIndex))
                    .fontFamily(MONO_FONT_FAMILY)
                    .fontColor(this.palette.ink)
                    .layoutWeight(1)
                  Button({ type: ButtonType.Circle }) {
                    KettuIcon({ icon: 'copy', iconSize: 14, tint: this.palette.ink2 })
                  }
                  .width(30)
                  .height(30)
                  .backgroundColor(this.palette.card)
                  .onClick(() => {
                    const fp = (this.editingServer() as SshVaultServer).hostKey?.fingerprint ?? '';
                    if (fp.length > 0) this.copyText(fp);
                  })
                }
                .width('100%')
                .padding(10)
                .borderRadius(10)
                .backgroundColor(this.palette.subtle)
              }
              .width('100%')
              .alignItems(HorizontalAlign.Start)
            } else {
              Text(providersThemesStrings(this.lang).sshHostKeyUnpinned)
                .fontSize(scaledFont(13, this.textScaleIndex))
                .fontColor(this.palette.ink3)
                .width('100%')
            }

            Button() {
              if (this.probing) {
                TurnDots({ phase: 'fetch', color: this.palette.control, dotGridSize: 14 })
              } else {
                Text(providersThemesStrings(this.lang).sshProbeVerify)
                  .fontSize(scaledFont(14, this.textScaleIndex))
                  .fontWeight(FontWeight.Medium)
                  .fontColor(this.palette.control)
              }
            }
            .width('100%')
            .height(40)
            .borderRadius(10)
            .backgroundColor(this.palette.primaryBg)
            .onClick(() => { void this.probeIds([this.editingServerId]); })
          }
          .width('100%')
          .padding(16)
          .borderRadius(16)
          .backgroundColor(this.palette.card)
          .border({ width: 0.5, color: this.palette.line })

          Button(providersThemesStrings(this.lang).deleteLabel)
            .width('100%')
            .height(44)
            .borderRadius(14)
            .fontSize(scaledFont(15, this.textScaleIndex))
            .fontColor(this.palette.danger)
            .backgroundColor(this.palette.dangerTint)
            .onClick(() => { this.deleteServerConfirmOpen = true; })
        }
      }
      .padding({ left: 16, right: 16, top: 6, bottom: Math.max(28, this.bottomInset + 20) })
    }
    .layoutWeight(1)
    .align(Alignment.TopStart)
    .scrollBar(BarState.Off)
  }

  @Builder
  private CredentialsBody() {
    Scroll() {
      Column({ space: 12 }) {
        Column() {
          ForEach(this.activeCredentials(), (c: SshCredentialMeta, idx: number) => {
            if (idx > 0) {
              Divider().color(this.palette.lineSubtle).margin({ left: 16 })
            }
            Row({ space: 10 }) {
              Column({ space: 2 }) {
                Text(c.name)
                  .fontSize(scaledFont(15, this.textScaleIndex))
                  .fontWeight(FontWeight.Medium)
                  .fontColor(this.palette.ink)
                Text(this.credentialLine(c))
                  .fontSize(scaledFont(12.5, this.textScaleIndex))
                  .fontColor(this.palette.ink3)
              }
              .alignItems(HorizontalAlign.Start)
              .layoutWeight(1)

              Button(providersThemesStrings(this.lang).deleteLabel)
                .fontSize(scaledFont(12.5, this.textScaleIndex))
                .fontColor(this.palette.danger)
                .backgroundColor(this.palette.dangerTint)
                .borderRadius(999)
                .height(30)
                .padding({ left: 10, right: 10 })
                .onClick(() => { void this.removeCredential(c.id); })
            }
            .width('100%')
            .padding({ left: 16, right: 14, top: 13, bottom: 13 })
            .onClick(() => this.openEditCredential(c))
          }, (c: SshCredentialMeta) => `${c.id}:${c.updatedAt}`)
        }
        .width('100%')
        .borderRadius(16)
        .backgroundColor(this.palette.card)
        .border({ width: 0.5, color: this.palette.line })
      }
      .padding({ left: 16, right: 16, top: 6, bottom: Math.max(28, this.bottomInset + 20) })
    }
    .layoutWeight(1)
    .align(Alignment.TopStart)
    .scrollBar(BarState.Off)
  }

  @Builder
  private AuditBody() {
    Column({ space: 10 }) {
      // Search + action filters
      Column() {
        Row({ space: 8 }) {
          KettuIcon({ icon: 'search', iconSize: 15, tint: this.palette.ink3 })
          TextInput({
            text: this.auditSearch,
            placeholder: providersThemesStrings(this.lang).sshAuditSearchPlaceholder,
          })
            .layoutWeight(1)
            .backgroundColor(Color.Transparent)
            .fontSize(scaledFont(14, this.textScaleIndex))
            .fontColor(this.palette.ink)
            .placeholderColor(this.palette.faint)
            .padding(0)
            .onChange((v: string) => { this.auditSearch = v; })
            .onSubmit(() => { void this.loadAudit(); })
        }
        .width('100%')
        .height(40)
        .padding({ left: 12, right: 12 })
        .borderRadius(12)
        .backgroundColor(this.palette.card)
        .border({ width: 0.5, color: this.palette.line })
      }
      .width('100%')
      .padding({ left: 16, right: 16 })

      Scroll() {
        Row({ space: 6 }) {
          ForEach(SSH_AUDIT_FILTERS,
            (act: SshAuditFilter) => {
              Button(this.auditLabel(act))
                .height(30)
                .padding({ left: 12, right: 12 })
                .borderRadius(999)
                .fontSize(scaledFont(12, this.textScaleIndex))
                .fontColor(this.auditActionFilter === act ? '#FFFFFF' : this.palette.ink2)
                .backgroundColor(this.auditActionFilter === act ? this.palette.control : this.palette.card)
                .border({ width: 0.5, color: this.palette.line })
                .onClick(() => {
                  this.auditActionFilter = act;
                  void this.loadAudit();
                })
            }, (act: SshAuditFilter) => `${act}:${this.lang}`)
        }
        .padding({ left: 16, right: 16 })
      }
      .scrollable(ScrollDirection.Horizontal)
      .scrollBar(BarState.Off)
      .width('100%')

      Scroll() {
        Column({ space: 8 }) {
          if (this.auditLoading) {
            Row({ space: 10 }) {
              TurnDots({ phase: 'fetch', color: this.palette.fox, dotGridSize: 14 })
              Text(providersThemesStrings(this.lang).loading)
                .fontSize(scaledFont(14, this.textScaleIndex))
                .fontColor(this.palette.ink2)
            }
            .width('100%')
            .justifyContent(FlexAlign.Center)
            .padding(24)
          } else if (this.auditRecords.length === 0) {
            Text(providersThemesStrings(this.lang).sshAuditEmpty)
              .fontSize(scaledFont(13.5, this.textScaleIndex))
              .fontColor(this.palette.ink3)
              .width('100%')
              .textAlign(TextAlign.Center)
              .padding(28)
          } else {
            ForEach(this.auditRecords, (rec: SshAuditRecord) => {
              Column({ space: 4 }) {
                Row() {
                  Text(this.auditLabel(rec.action))
                    .fontSize(scaledFont(12, this.textScaleIndex))
                    .fontWeight(600)
                    .fontColor(rec.action === 'blocked' || !rec.ok ? this.palette.danger : this.palette.control)
                  if (rec.servers.length > 0) {
                    Text(` · ${rec.servers.join(', ')}`)
                      .fontSize(scaledFont(13, this.textScaleIndex))
                      .fontWeight(FontWeight.Medium)
                      .fontColor(this.palette.ink)
                      .layoutWeight(1)
                      .maxLines(1)
                      .textOverflow({ overflow: TextOverflow.Ellipsis })
                  } else {
                    Blank()
                  }
                  Text(this.formatTimestamp(rec.timestamp))
                    .fontSize(scaledFont(11, this.textScaleIndex))
                    .fontColor(this.palette.ink3)
                }
                .width('100%')

                if (rec.command !== undefined && rec.command.length > 0) {
                  Text(rec.command)
                    .fontSize(scaledFont(12, this.textScaleIndex))
                    .fontFamily(MONO_FONT_FAMILY)
                    .fontColor(this.palette.ink)
                    .width('100%')
                    .padding(6)
                    .borderRadius(6)
                    .backgroundColor(this.palette.subtle)
                } else if (rec.path !== undefined && rec.path.length > 0) {
                  Text(rec.path)
                    .fontSize(scaledFont(12, this.textScaleIndex))
                    .fontFamily(MONO_FONT_FAMILY)
                    .fontColor(this.palette.ink2)
                    .width('100%')
                } else if (rec.summary.length > 0) {
                  Text(rec.summary)
                    .fontSize(scaledFont(12.5, this.textScaleIndex))
                    .fontColor(this.palette.ink2)
                    .width('100%')
                }
              }
              .width('100%')
              .padding(12)
              .borderRadius(12)
              .backgroundColor(this.palette.card)
              .border({ width: 0.5, color: this.palette.line })
            }, (rec: SshAuditRecord) => rec.id)
          }
        }
        .padding({ left: 16, right: 16, top: 4, bottom: Math.max(28, this.bottomInset + 20) })
      }
      .align(Alignment.Top)
      .layoutWeight(1)
      .scrollBar(BarState.Off)
    }
    .layoutWeight(1)
  }

  private goBack(): void {
    if (this.viewMode === 'main') this.onBack();
    else this.viewMode = 'main';
  }

  build() {
    Stack({ alignContent: Alignment.Center }) {
      Column() {
        Row({ space: 10 }) {
          Button({ type: ButtonType.Circle }) {
            BackArrow({ icon: 'chevron-left', iconSize: 18, tint: this.palette.ink, onBack: (): void => this.goBack() })
          }
          .width(36)
          .height(36)
          .backgroundColor(this.palette.card)
          .border({ width: 0.5, color: this.palette.line })
          .onClick((): void => this.goBack())

          Column({ space: 2 }) {
            Text(this.viewMode === 'credentials'
              ? providersThemesStrings(this.lang).sshCredentialsTitle
              : this.viewMode === 'audit'
                ? providersThemesStrings(this.lang).sshAuditTitle
                : this.viewMode === 'server'
                  ? providersThemesStrings(this.lang).sshServerDetailTitle
                  : providersThemesStrings(this.lang).sshTitle)
              .fontSize(scaledFont(17, this.textScaleIndex))
              .fontWeight(600)
              .fontColor(this.palette.ink)
            if (this.host() !== undefined) {
              Row({ space: 5 }) {
                HostIcon({ platform: (this.host() as HostSummary).platform, iconSize: 12, tint: this.palette.ink3 })
                Text((this.host() as HostSummary).name)
                  .fontSize(scaledFont(12, this.textScaleIndex))
                  .fontColor(this.palette.ink3)
              }
            }
          }
          .alignItems(HorizontalAlign.Start)
          .layoutWeight(1)

          if (this.viewMode === 'main' && this.isOnline()) {
            Button({ type: ButtonType.Circle }) {
              if (this.loading) {
                TurnDots({ phase: 'fetch', color: this.palette.control, dotGridSize: 13 })
              } else {
                KettuIcon({ icon: 'refresh', iconSize: 16, tint: this.palette.ink2 })
              }
            }
            .width(34)
            .height(34)
            .backgroundColor(this.palette.card)
            .border({ width: 0.5, color: this.palette.line })
            .onClick(() => { void this.reloadAll(); })

            Button() {
              Row({ space: 4 }) {
                KettuIcon({ icon: 'plus', iconSize: 14, tint: '#FFFFFF' })
                Text(providersThemesStrings(this.lang).add)
                  .fontSize(scaledFont(13, this.textScaleIndex))
                  .fontWeight(FontWeight.Medium)
                  .fontColor('#FFFFFF')
              }
            }
            .height(34)
            .padding({ left: 12, right: 12 })
            .borderRadius(17)
            .backgroundColor(this.palette.control)
            .onClick(() => this.openAddServer())
          } else if (this.viewMode === 'credentials') {
            Button(providersThemesStrings(this.lang).add)
              .height(34)
              .padding({ left: 14, right: 14 })
              .borderRadius(17)
              .fontSize(scaledFont(13, this.textScaleIndex))
              .fontColor('#FFFFFF')
              .backgroundColor(this.palette.control)
              .onClick(() => this.openAddCredential())
          } else if (this.viewMode === 'audit') {
            Button(providersThemesStrings(this.lang).sshAuditExport)
              .height(34)
              .padding({ left: 12, right: 12 })
              .borderRadius(17)
              .fontSize(scaledFont(12.5, this.textScaleIndex))
              .fontColor(this.palette.control)
              .backgroundColor(this.palette.primaryBg)
              .onClick(() => { void this.exportAudit(); })
          }
        }
        .width('100%')
        .padding({ left: 16, right: 16, top: 8, bottom: 10 })

        if (this.viewMode === 'main') {
          this.MainBody()
        } else if (this.viewMode === 'server') {
          this.ServerDetailBody()
        } else if (this.viewMode === 'credentials') {
          this.CredentialsBody()
        } else {
          this.AuditBody()
        }
      }
      .width('100%')
      .height('100%')
      .backgroundColor(this.palette.desk)

      Column().width(0).height(0).bindSheet($$this.verifySheetOpen, this.VerifyHostKeysSheet, {
        height: SheetSize.LARGE,
        dragBar: true,
        backgroundColor: this.palette.card,
        showClose: false,
      })
      Column().width(0).height(0).bindSheet($$this.credSheetOpen, this.CredentialEditorSheet, {
        height: SheetSize.MEDIUM,
        dragBar: true,
        backgroundColor: this.palette.card,
        showClose: false,
      })

      if (this.deleteServerConfirmOpen) {
        Scrim({ tint: this.palette.scrim, onBack: () => { this.deleteServerConfirmOpen = false; } });

        Column({ space: 14 }) {
          Text(providersThemesStrings(this.lang).sshDeleteServerConfirm.replace('{name}', this.srvName || this.srvHost))
            .fontSize(scaledFont(15.5, this.textScaleIndex))
            .fontWeight(600)
            .fontColor(this.palette.ink)
          Row({ space: 10 }) {
            Button(providersThemesStrings(this.lang).cancel)
              .layoutWeight(1)
              .height(40)
              .borderRadius(10)
              .fontColor(this.palette.ink)
              .backgroundColor(this.palette.subtle)
              .onClick(() => { this.deleteServerConfirmOpen = false; })
            Button(providersThemesStrings(this.lang).deleteLabel)
              .layoutWeight(1)
              .height(40)
              .borderRadius(10)
              .fontColor('#FFFFFF')
              .backgroundColor(this.palette.danger)
              .onClick(() => { void this.confirmDeleteServer(); })
          }
          .width('100%')
        }
        .width('86%')
        .padding(20)
        .borderRadius(18)
        .backgroundColor(this.palette.card)
        .border({ width: 0.5, color: this.palette.line })
      }
    }
    .width('100%')
    .height('100%')
  }
}
