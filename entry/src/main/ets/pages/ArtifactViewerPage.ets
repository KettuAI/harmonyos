// Full-screen Artifact Viewer matching Kettu for iOS ArtifactViewer.swift:
// - Unified viewer for Page (ArkWeb + page-runtime.js bridge via WebMessagePort),
//   Document (ArtifactDocumentViewer), Slides (ArtifactSlidesViewer), and Canvas (ArtifactCanvasViewer)
// - Live artifacts.watch / artifacts.unwatch + artifacts.version / activity / comments / runtime / consent events
// - Comments & Replies sheet, Version History & Restore sheet, Export (DOCX/MD/PPTX/PDF), Share sheet
// - Consent alert dialog for `files` / `sample` capabilities + `readBeyond` CDN lockdown
// - Recently Deleted restore banner & Desktop view toggle.

import { common } from '@kit.AbilityKit';
import { fileIo } from '@kit.CoreFileKit';
import { webview } from '@kit.ArkWeb';
import { util } from '@kit.ArkTS';
import {
  artifactDaysLeftInTrash,
  buildArtifactCsp,
  buildArtifactFrameUrl,
  isCanvasArtifactContent,
  isTextArtifactMime,
  normalizeArtifactMimeType,
  prepareArtifactHtml,
  resolveArtifactServedPath,
  toExactArrayBuffer,
  utf8Decode,
} from '@kettu/kit';
import type {
  ArtifactCommentThreadFull,
  ArtifactConsentAsk,
  ArtifactExportFile,
  ArtifactExportFormat,
  ArtifactSummary,
} from '@kettu/kit';
import type { AppStore, HostEventUnsubscribe } from '../state/AppStore';
import { linkIconCacheRoot } from '../state/DeviceCacheStore';
import {
  parseArtifactConsentAsk,
  parseArtifactConsentSettledEvent,
  parseArtifactRuntimeEvent,
  parseArtifactVersionEvent,
} from '../state/ArtifactsProtocol';
import { decodeFlexibleBase64 } from '../state/MediaProtocol';
import type { ArtifactContent, ArtifactFile, HostWireEvent } from '../state/LiveSessions';
import type { ThemePalette } from '../theme/Palette';
import type { AppLanguage } from '../theme/Strings';
import { artifactCopy } from '../theme/ArtifactStrings';
import { scaledFont } from '../theme/Typography';
import {
  ArtifactCanvasViewer,
  ArtifactDocumentViewer,
  ArtifactSlidesViewer,
} from '../components/ArtifactNativeViewers';
import {
  ArtifactCommentsSheet,
  ArtifactShareSheet,
  ArtifactVersionsSheet,
} from '../components/ArtifactSheets';
import { KettuIcon } from '../components/KettuIcon';
import { askLinkConfirmation } from '../components/LinkConfirmationSheet';
import { TurnDots } from '../components/TurnDots';

const NO_PEERS_SCRIPT: string =
  "for(const k of ['RTCPeerConnection','webkitRTCPeerConnection','RTCDataChannel','RTCIceCandidate'," +
  "'RTCSessionDescription','RTCRtpSender','RTCRtpReceiver','RTCRtpTransceiver'])" +
  "{Object.defineProperty(window,k,{value:undefined,writable:false,configurable:false});}" +
  "window.addEventListener('message',function(e){if(e.data==='__kettu_port__'&&e.ports&&e.ports[0]){" +
  "window.postMessage({v:1,kind:'transport'},'*',[e.ports[0]]);}});";

interface RuntimeMessageHeader {
  v?: number;
  id?: string;
  kind?: string;
  cap?: string;
}

interface RuntimeErrorDetail {
  code: string;
  message: string;
}

interface RuntimeErrorPayload {
  v: number;
  id: string;
  ok: boolean;
  error: RuntimeErrorDetail;
}

@Component
export struct ArtifactViewerPage {
  @ObjectLink store: AppStore;
  @Prop art: ArtifactSummary;
  @Prop inTrash: boolean = false;
  @Prop palette: ThemePalette;
  @Prop language: AppLanguage = 'en';
  @Prop isDark: boolean = false;
  @State private loading: boolean = true;
  @State private errorText: string = '';
  @State private headVersion: number = 1;
  @State private shownVersion: number = 1;
  @State private content: ArtifactContent | null = null;
  @State private preparedHtml: string = '';
  @State private desktopView: boolean = false;
  @State private allowCdns: boolean = true;
  @State private blockedUrl: string = '';
  @State private openCommentsCount: number = 0;
  @State private commentsOpen: boolean = false;
  @State private versionsOpen: boolean = false;
  @State private shareOpen: boolean = false;
  @State private consentQueue: ArtifactConsentAsk[] = [];
  @State private consentBusy: boolean = false;
  @State private exporting: boolean = false;
  private controller: webview.WebviewController = new webview.WebviewController();
  private originPrefix: string = util.generateRandomUUID().replace(/-/g, '').slice(0, 8);
  private rootUrl: string = 'https://' + util.generateRandomUUID() + '.artifact.invalid/';
  private homeUrl: string = '';
  private framePath: string = '';
  private hostPort: webview.WebMessagePort | null = null;
  private unsubEvents: HostEventUnsubscribe | null = null;
  private runtimeSource: string = '';
  private loadGen: number = 0;
  onClose: () => void = () => {};

  aboutToAppear(): void {
    this.headVersion = this.art.version;
    this.shownVersion = this.art.version;
    this.homeUrl = `${this.rootUrl}_kettu/v/${this.shownVersion}/index.html`;
    this.loadRuntimeSource();
    void this.store.watchArtifact(this.art.hostId, this.art.id);
    this.unsubEvents = this.store.onHostEvent((hId: string, ev: HostWireEvent): void => {
      if (hId !== this.art.hostId) return;
      this.handleHostEvent(ev);
    });
    void this.loadContent();
    void this.refreshCommentCount();
  }

  aboutToDisappear(): void {
    this.loadGen++;
    if (this.unsubEvents !== null) {
      this.unsubEvents();
      this.unsubEvents = null;
    }
    void this.store.unwatchArtifact(this.art.hostId, this.art.id);
    if (this.framePath.length > 0) {
      const p = this.framePath;
      this.framePath = '';
      void this.store.closeArtifactFrame(this.art.hostId, p);
    }
  }

  private copy() {
    return artifactCopy(this.language);
  }

  private zh(): boolean {
    return this.language === 'zh-CN';
  }

  private loadRuntimeSource(): void {
    try {
      const ctx = this.getUIContext().getHostContext() as common.UIAbilityContext | undefined;
      if (ctx !== undefined) {
        const bytes = ctx.resourceManager.getRawFileContentSync('page-runtime.js');
        this.runtimeSource = utf8Decode(bytes);
      }
    } catch {
      this.runtimeSource = '';
    }
  }

  private handleHostEvent(ev: HostWireEvent): void {
    if (ev.type === 'artifacts.version') {
      const v = parseArtifactVersionEvent(ev.raw);
      if (v !== null && v.id === this.art.id) {
        const wasOnHead = this.shownVersion === this.headVersion;
        if (v.version > this.headVersion) this.headVersion = v.version;
        if (wasOnHead) {
          this.shownVersion = this.headVersion;
          void this.loadContent();
        }
        void this.refreshCommentCount();
      }
    } else if (ev.type === 'artifacts.comments') {
      void this.refreshCommentCount();
    } else if (ev.type === 'artifacts.runtime') {
      const rt = parseArtifactRuntimeEvent(ev.raw);
      if (rt !== null && this.hostPort !== null && rt.stream.startsWith(this.originPrefix + ':')) {
        try { this.hostPort.postMessageEvent(JSON.stringify(rt.answer)); } catch { /* ignore */ }
      }
    } else if (ev.type === 'artifacts.consentAsked') {
      const rawObj = ev.raw as Record<string, Object>;
      const ask = parseArtifactConsentAsk(rawObj['ask'] ?? ev.raw);
      if (ask !== null && ask.artifactId === this.art.id &&
        !this.consentQueue.some((c: ArtifactConsentAsk): boolean => c.requestId === ask.requestId)) {
        this.consentQueue = this.consentQueue.concat([ask]);
      }
    } else if (ev.type === 'artifacts.consentSettled') {
      const settled = parseArtifactConsentSettledEvent(ev.raw);
      if (settled !== null) {
        this.consentQueue = this.consentQueue.filter((c: ArtifactConsentAsk): boolean => c.requestId !== settled.requestId);
        if (settled.artifactId === this.art.id && settled.reload) {
          void this.loadContent();
        }
      }
    }
  }

  private async refreshCommentCount(): Promise<void> {
    if (this.inTrash) return;
    try {
      const list = await this.store.readArtifactCommentsFull(this.art.hostId, this.art.id);
      this.openCommentsCount = list.filter((t: ArtifactCommentThreadFull): boolean => t.resolvedAt === null).length;
    } catch { /* ignore */ }
  }

  private isCanvasArtifact(): boolean {
    return isCanvasArtifactContent(this.art.kind, this.content?.files ?? []);
  }

  private async loadContent(): Promise<void> {
    const gen = ++this.loadGen;
    this.loading = true;
    this.errorText = '';
    try {
      const targetArt: ArtifactSummary = {
        id: this.art.id,
        title: this.art.title,
        hostId: this.art.hostId,
        hostName: this.art.hostName,
        kind: this.art.kind,
        version: this.shownVersion,
        project: this.art.project,
        sessionId: this.art.sessionId,
        writing: this.art.writing,
        updatedAt: this.art.updatedAt,
      };
      const loaded = await this.store.readArtifact(targetArt);
      if (gen !== this.loadGen) return;
      this.content = loaded;
      if (loaded.version !== undefined && loaded.version > this.headVersion) {
        this.headVersion = loaded.version;
      }
      this.homeUrl = buildArtifactFrameUrl(this.rootUrl, this.shownVersion, 'index.html');
      if (this.art.kind === 'page' && !isCanvasArtifactContent(this.art.kind, loaded.files)) {
        const mark = util.generateRandomUUID().replace(/-/g, '').slice(0, 8);
        this.preparedHtml = prepareArtifactHtml(
          loaded.html,
          this.runtimeSource,
          'index.html',
          mark,
          this.allowCdns,
          this.desktopView,
        );
      }
    } catch (err) {
      if (gen === this.loadGen) {
        this.errorText = err instanceof Error ? err.message : String(err);
      }
    } finally {
      if (gen === this.loadGen) this.loading = false;
    }
  }

  private attachRuntimePort(): void {
    try {
      const ports = this.controller.createWebMessagePorts();
      this.hostPort = ports[0];
      ports[0].onMessageEvent((msg: webview.WebMessage): void => {
        if (typeof msg === 'string') {
          void this.handlePageRuntimeMessage(msg);
        }
      });
      this.controller.postMessage('__kettu_port__', [ports[1]], '*');
    } catch {
      // Non-fatal if ArkWeb message port unavailable.
    }
  }

  private async ensureOpenFrame(): Promise<string> {
    if (this.framePath.length > 0) return this.framePath;
    const opened = await this.store.openArtifactFrame(this.art.hostId, this.art.id);
    if (opened !== null) this.framePath = opened;
    return this.framePath;
  }

  private async handlePageRuntimeMessage(rawJson: string): Promise<void> {
    let header: RuntimeMessageHeader = {};
    let parsedObj: Object | null = null;
    try {
      parsedObj = JSON.parse(rawJson) as Object;
      header = parsedObj as RuntimeMessageHeader;
    } catch {
      return;
    }
    if (parsedObj === null) return;
    const id = header.id ?? '';
    const v = header.v ?? 1;
    // Security downgrade (`readBeyond`): once a page touches `files` or `sample`, strip CDN allowlist.
    if (header.cap === 'files' || header.cap === 'sample') {
      this.allowCdns = false;
    }
    try {
      const path = await this.ensureOpenFrame();
      if (path.length === 0) throw new Error('Frame unavailable');
      const stream = header.kind === 'stream' || header.kind === 'cancel'
        ? `${this.originPrefix}:${id}`
        : undefined;
      const answer = await this.store.callArtifactFrameRuntime(this.art.hostId, path, parsedObj, stream);
      if (this.hostPort !== null && answer !== null) {
        this.hostPort.postMessageEvent(JSON.stringify(answer));
      }
    } catch (err) {
      if (this.hostPort !== null) {
        const msg = err instanceof Error ? err.message : String(err);
        const errPayload: RuntimeErrorPayload = {
          v,
          id,
          ok: false,
          error: { code: 'failed', message: msg },
        };
        this.hostPort.postMessageEvent(JSON.stringify(errPayload));
      }
    }
  }

  private fileForUrl(url: string): ArtifactFile | undefined {
    if (this.content === null) return undefined;
    const rel = resolveArtifactServedPath(url, this.rootUrl, this.shownVersion);
    if (rel === null) return undefined;
    return this.content.files.find((f: ArtifactFile): boolean => f.path === rel);
  }

  private interceptPageRequest(url: string): WebResourceResponse | null {
    // 非沙箱虚拟域名的外链资源（如 CDN 字体/样式）在允许 CDN 时交由网络层与 CSP 策略处理
    if (!url.startsWith(this.rootUrl)) {
      if (this.allowCdns) return null;
      const blocked = new WebResourceResponse();
      blocked.setResponseCode(403);
      blocked.setReasonMessage('Forbidden');
      blocked.setResponseMimeType('text/plain');
      blocked.setResponseEncoding('utf-8');
      blocked.setResponseData('');
      return blocked;
    }
    const response = new WebResourceResponse();
    response.setResponseHeader([
      { headerKey: 'Content-Security-Policy', headerValue: buildArtifactCsp(this.allowCdns) },
      { headerKey: 'Referrer-Policy', headerValue: 'no-referrer' },
      { headerKey: 'Cache-Control', headerValue: 'no-store' },
      { headerKey: 'X-Content-Type-Options', headerValue: 'nosniff' },
    ]);
    if (url === `${this.rootUrl}favicon.ico`) {
      response.setResponseCode(204);
      response.setReasonMessage('No Content');
      response.setResponseMimeType('text/plain');
      response.setResponseEncoding('utf-8');
      response.setResponseData('');
      return response;
    }
    if (url === this.homeUrl) {
      response.setResponseCode(200);
      response.setReasonMessage('OK');
      response.setResponseMimeType('text/html');
      response.setResponseEncoding('utf-8');
      response.setResponseData(this.preparedHtml);
      return response;
    }
    const file = this.fileForUrl(url);
    if (file === undefined) {
      response.setResponseCode(404);
      response.setReasonMessage('Not found');
      response.setResponseMimeType('text/plain');
      response.setResponseEncoding('utf-8');
      response.setResponseData('');
      return response;
    }
    const mime = normalizeArtifactMimeType(file.type, file.path);
    response.setResponseCode(200);
    response.setReasonMessage('OK');
    response.setResponseMimeType(mime);
    if (isTextArtifactMime(mime)) {
      response.setResponseEncoding('utf-8');
    }
    response.setResponseIsReady(false);
    const targetArt: ArtifactSummary = {
      id: this.art.id,
      title: this.art.title,
      hostId: this.art.hostId,
      hostName: this.art.hostName,
      kind: this.art.kind,
      version: this.shownVersion,
      project: this.art.project,
      sessionId: this.art.sessionId,
      writing: this.art.writing,
      updatedAt: this.art.updatedAt,
    };
    void this.store.readArtifactFile(targetArt, file.path).then((data: Uint8Array): void => {
      response.setResponseData(toExactArrayBuffer(data));
    }).catch((): void => {
      response.setResponseCode(404);
      response.setReasonMessage('Unavailable');
      response.setResponseMimeType('text/plain');
      response.setResponseEncoding('utf-8');
      response.setResponseData('');
    }).finally((): void => response.setResponseIsReady(true));
    return response;
  }

  private async handleExport(format: ArtifactExportFormat | 'pdf'): Promise<void> {
    if (this.exporting) return;
    this.exporting = true;
    try {
      const root = linkIconCacheRoot();
      const exportDir = root.replace(/\/link-icons\/?$/, '') + '/exports';
      try {
        if (!fileIo.accessSync(exportDir)) fileIo.mkdirSync(exportDir);
      } catch {
        try { fileIo.mkdirSync(exportDir); } catch { /* ignore */ }
      }
      const safeTitle = this.art.title.replace(/[\\/:*?"<>|]/g, '-').slice(0, 60) || 'artifact';
      if (format === 'pdf') {
        const b64 = await this.store.printArtifactPdf(this.art.hostId, this.art.id, this.shownVersion);
        if (b64 === null) throw new Error(this.copy().exportFailed);
        const bytes = decodeFlexibleBase64(b64);
        if (bytes === null) throw new Error(this.copy().exportFailed);
        const outPath = `${exportDir}/${safeTitle}-v${this.shownVersion}.pdf`;
        const f = fileIo.openSync(outPath, fileIo.OpenMode.CREATE | fileIo.OpenMode.TRUNC | fileIo.OpenMode.READ_WRITE);
        try { fileIo.writeSync(f.fd, bytes.buffer as ArrayBuffer); } finally { fileIo.closeSync(f); }
        this.store.showToast(`${this.copy().exportSaved}: ${safeTitle}.pdf`);
      } else {
        const exported = await this.store.exportArtifact(this.art.hostId, this.art.id, this.shownVersion, format);
        if (exported === null || exported.files.length === 0) throw new Error(this.copy().exportFailed);
        const picked = exported.files.find((f: ArtifactExportFile): boolean => f.path.endsWith('.' + format)) ?? exported.files[0];
        const bytes = decodeFlexibleBase64(picked.bytesBase64);
        if (bytes === null) throw new Error(this.copy().exportFailed);
        const outPath = `${exportDir}/${safeTitle}-v${this.shownVersion}.${format}`;
        const f = fileIo.openSync(outPath, fileIo.OpenMode.CREATE | fileIo.OpenMode.TRUNC | fileIo.OpenMode.READ_WRITE);
        try { fileIo.writeSync(f.fd, bytes.buffer as ArrayBuffer); } finally { fileIo.closeSync(f); }
        this.store.showToast(`${this.copy().exportSaved}: ${safeTitle}.${format}`);
      }
    } catch (err) {
      this.store.showToast(err instanceof Error ? err.message : this.copy().exportFailed);
    } finally {
      this.exporting = false;
    }
  }

  private async answerConsent(ask: ArtifactConsentAsk, allow: boolean): Promise<void> {
    if (this.consentBusy) return;
    this.consentBusy = true;
    try {
      await this.store.answerArtifactConsent(this.art.hostId, ask.requestId, allow);
      this.consentQueue = this.consentQueue.filter((c: ArtifactConsentAsk): boolean => c.requestId !== ask.requestId);
    } catch (err) {
      this.store.showToast(err instanceof Error ? err.message : String(err));
    } finally {
      this.consentBusy = false;
    }
  }

  private moreMenu(): MenuElement[] {
    const items: MenuElement[] = [];
    if (this.inTrash) {
      items.push({
        value: this.copy().restore,
        action: (): void => {
          void this.store.changeArtifact(this.art, 'undelete').then((): void => {
            this.store.showToast(this.zh() ? '已恢复产物' : 'Artifact restored');
            this.onClose();
          });
        },
      });
      return items;
    }
    if (this.art.kind === 'page' && !this.isCanvasArtifact()) {
      items.push({
        value: (this.desktopView ? '✓ ' : '') + this.copy().desktopView,
        action: (): void => {
          this.desktopView = !this.desktopView;
          void this.loadContent();
        },
      });
    }
    if (this.art.kind === 'document') {
      items.push({ value: this.copy().exportWord, action: (): void => { void this.handleExport('docx'); } });
      items.push({ value: this.copy().exportMarkdown, action: (): void => { void this.handleExport('md'); } });
    } else if (this.art.kind === 'slides') {
      items.push({ value: this.copy().exportPowerPoint, action: (): void => { void this.handleExport('pptx'); } });
      items.push({ value: this.copy().exportPdf, action: (): void => { void this.handleExport('pdf'); } });
    } else {
      items.push({ value: this.copy().exportPdf, action: (): void => { void this.handleExport('pdf'); } });
    }
    items.push({ value: this.copy().share, action: (): void => { this.shareOpen = true; } });
    items.push({
      value: this.copy().moveToTrash,
      action: (): void => {
        void this.store.changeArtifact(this.art, 'delete').then((): void => {
          this.store.showToast(
            this.zh() ? `已移至最近删除` : `Moved “${this.art.title}” to Recently deleted`,
            this.zh() ? '撤销' : 'Undo',
            (): void => { void this.store.changeArtifact(this.art, 'undelete'); },
          );
          this.onClose();
        });
      },
    });
    return items;
  }

  @Builder
  private CommentsSheetBuilder() {
    ArtifactCommentsSheet({
      store: this.store,
      art: this.art,
      headVersion: this.headVersion,
      currentPath: 'index.html',
      palette: this.palette,
      language: this.language,
      onClose: (): void => { this.commentsOpen = false; },
      onCommentsUpdated: (count: number): void => { this.openCommentsCount = count; },
    });
  }

  @Builder
  private VersionsSheetBuilder() {
    ArtifactVersionsSheet({
      store: this.store,
      art: this.art,
      shownVersion: this.shownVersion,
      headVersion: this.headVersion,
      inTrash: this.inTrash,
      palette: this.palette,
      language: this.language,
      onSelectVersion: (v: number): void => {
        this.shownVersion = v;
        void this.loadContent();
      },
      onRestored: (nextVer: number): void => {
        this.headVersion = nextVer;
        this.shownVersion = nextVer;
        this.versionsOpen = false;
        void this.loadContent();
      },
      onClose: (): void => { this.versionsOpen = false; },
    });
  }

  @Builder
  private ShareSheetBuilder() {
    ArtifactShareSheet({
      store: this.store,
      art: this.art,
      headVersion: this.headVersion,
      palette: this.palette,
      language: this.language,
      onClose: (): void => { this.shareOpen = false; },
    });
  }

  build() {
    Column({ space: 0 }) {
      // Top navigation bar
      Row({ space: 10 }) {
        Row() { KettuIcon({ icon: 'back', iconSize: 18, tint: this.palette.ink }); }
          .width(36).height(36).borderRadius(18).backgroundColor(this.palette.subtle)
          .justifyContent(FlexAlign.Center).onClick((): void => this.onClose());

        Column({ space: 2 }) {
          Row({ space: 5 }) {
            Text(this.content?.title ?? this.art.title)
              .fontSize(scaledFont(16, this.store.textSizeIndex)).fontWeight(600).fontColor(this.palette.ink)
              .maxLines(1).textOverflow({ overflow: TextOverflow.Ellipsis });
            Stack({ alignContent: Alignment.Center }) {
              KettuIcon({ icon: 'chevron-down', iconSize: 11, tint: this.palette.ink2 });
            }.width(18).height(18).borderRadius(9).backgroundColor(this.palette.subtle);
          }
          Text(this.shownVersion < this.headVersion
            ? `v${this.shownVersion} / v${this.headVersion} · ${this.art.hostName}`
            : `v${this.shownVersion} · ${this.art.hostName}`)
            .fontSize(11.5).fontColor(this.palette.ink3).maxLines(1);
        }
        .alignItems(HorizontalAlign.Start)
        .layoutWeight(1)
        .onClick((): void => { this.versionsOpen = true; });

        if (!this.inTrash) {
          Stack({ alignContent: Alignment.TopEnd }) {
            Row() { KettuIcon({ icon: 'chat', iconSize: 17, tint: this.palette.ink }); }
              .width(36).height(36).borderRadius(18).backgroundColor(this.palette.subtle)
              .justifyContent(FlexAlign.Center);
            if (this.openCommentsCount > 0) {
              Text(`${this.openCommentsCount}`)
                .fontSize(10).fontWeight(600).fontColor('#FFFFFF')
                .padding({ left: 5, right: 5, top: 1, bottom: 1 })
                .borderRadius(999).backgroundColor(this.palette.control);
            }
          }
          .onClick((): void => { this.commentsOpen = true; });
        }

        Row() { Text('•••').fontSize(14).fontWeight(600).fontColor(this.palette.ink); }
          .width(36).height(36).borderRadius(18).backgroundColor(this.palette.subtle)
          .justifyContent(FlexAlign.Center)
          .bindMenu(this.moreMenu());
      }
      .width('100%')
      .padding({ left: 14, right: 14, top: 12, bottom: 10 })
      .backgroundColor(this.palette.app)
      .alignItems(VerticalAlign.Center);

      Divider().color(this.palette.lineSubtle);

      // Trash banner
      if (this.inTrash) {
        Row({ space: 10 }) {
          Text(`${this.copy().deletedNotice} · ${artifactDaysLeftInTrash(this.art.deletedAt)} ${this.zh() ? '天后清除' : 'days left'}`)
            .fontSize(13).fontColor(this.palette.warning).layoutWeight(1);
          Button(this.copy().restore)
            .height(30).fontSize(12.5).fontColor(this.palette.onFill).backgroundColor(this.palette.control).borderRadius(10)
            .onClick((): void => {
              void this.store.changeArtifact(this.art, 'undelete').then((): void => {
                this.store.showToast(this.zh() ? '已恢复产物' : 'Artifact restored');
                this.onClose();
              });
            });
        }
        .width('100%').padding({ left: 14, right: 14, top: 8, bottom: 8 }).backgroundColor(this.palette.warningTint);
      }

      // Blocked navigation banner
      if (this.blockedUrl.length > 0) {
        Row({ space: 8 }) {
          Text(this.zh() ? `页面尝试打开 ${this.blockedUrl}` : `Page tried to open ${this.blockedUrl}`)
            .fontSize(12.5).fontColor(this.palette.ink).maxLines(1).textOverflow({ overflow: TextOverflow.Ellipsis }).layoutWeight(1);
          Button(this.copy().openInBrowser)
            .height(28).fontSize(12).fontColor(this.palette.control).backgroundColor(this.palette.controlTint).borderRadius(8)
            .onClick((): void => {
              const target = this.blockedUrl;
              this.blockedUrl = '';
              askLinkConfirmation(target);
            });
          KettuIcon({ icon: 'close', iconSize: 14, tint: this.palette.ink3 }).onClick((): void => { this.blockedUrl = ''; });
        }
        .width('100%').padding({ left: 14, right: 14, top: 8, bottom: 8 }).backgroundColor(this.palette.subtle);
      }

      // Active Consent Ask banner (page requesting `files` or `sample` capability)
      if (this.consentQueue.length > 0) {
        Column({ space: 8 }) {
          Text(this.consentQueue[0].capability === 'sample'
            ? (this.zh()
              ? `允许“${this.consentQueue[0].title}”向 ${this.consentQueue[0].agent ?? '智能体'} 提问？`
              : `Let “${this.consentQueue[0].title}” ask ${this.consentQueue[0].agent ?? 'your agent'}?`)
            : (this.zh()
              ? `允许“${this.consentQueue[0].title}”读取项目文件？`
              : `Let “${this.consentQueue[0].title}” read project files?`))
            .fontSize(14).fontWeight(600).fontColor(this.palette.ink).width('100%');
          Row({ space: 8 }) {
            Button(this.copy().dontAllow)
              .height(32).layoutWeight(1).fontSize(13).fontColor(this.palette.ink).backgroundColor(this.palette.card).borderRadius(10)
              .enabled(!this.consentBusy)
              .onClick((): void => { void this.answerConsent(this.consentQueue[0], false); });
            Button(this.copy().allow)
              .height(32).layoutWeight(1).fontSize(13).fontWeight(600).fontColor(this.palette.onFill).backgroundColor(this.palette.control).borderRadius(10)
              .enabled(!this.consentBusy)
              .onClick((): void => { void this.answerConsent(this.consentQueue[0], true); });
          }.width('100%');
        }
        .width('100%').padding(12).backgroundColor(this.palette.attTint)
        .border({ width: { bottom: 0.5 }, color: this.palette.line });
      }

      // Main viewer body
      Stack({ alignContent: Alignment.Center }) {
        if (this.loading) {
          Column() { TurnDots({ phase: 'read', color: this.palette.ink3, dotGridSize: 22 }); }
            .width('100%').height('100%').justifyContent(FlexAlign.Center);
        } else if (this.errorText.length > 0 || this.content === null) {
          Column({ space: 10 }) {
            Text(this.errorText || (this.zh() ? '无法打开此产物' : 'Could not open this artifact'))
              .fontSize(14).fontColor(this.palette.danger);
            Button(this.zh() ? '重试' : 'Retry').height(34).onClick((): void => { void this.loadContent(); });
          }.width('100%').height('100%').justifyContent(FlexAlign.Center).padding(24);
        } else if (this.art.kind === 'document') {
          ArtifactDocumentViewer({
            store: this.store,
            art: this.art,
            version: this.shownVersion,
            palette: this.palette,
            language: this.language,
            isDark: this.isDark,
          });
        } else if (this.art.kind === 'slides') {
          ArtifactSlidesViewer({
            store: this.store,
            art: this.art,
            version: this.shownVersion,
            palette: this.palette,
            language: this.language,
          });
        } else if (this.isCanvasArtifact()) {
          ArtifactCanvasViewer({
            store: this.store,
            art: this.art,
            version: this.shownVersion,
            content: this.content,
            palette: this.palette,
            language: this.language,
            isDark: this.isDark,
          });
        } else {
          Web({ src: this.homeUrl, controller: this.controller, incognitoMode: true })
            .width('100%').height('100%')
            .javaScriptAccess(true)
            .javaScriptOnDocumentStart([{ script: NO_PEERS_SCRIPT, scriptRules: ['*'] }])
            .fileAccess(false)
            .geolocationAccess(false)
            .databaseAccess(false)
            .domStorageAccess(false)
            .multiWindowAccess(false)
            .blockNetwork(!this.allowCdns)
            .onLoadIntercept((event): boolean => {
              const reqUrl = event.data.getRequestUrl();
              if (reqUrl === this.homeUrl || this.fileForUrl(reqUrl) !== undefined) return false;
              if (event.data.isMainFrame() && /^https?:\/\//i.test(reqUrl)) {
                this.blockedUrl = reqUrl;
                return true;
              }
              return event.data.isMainFrame();
            })
            .onInterceptRequest((event): WebResourceResponse | null => this.interceptPageRequest(event.request.getRequestUrl()))
            .onPageEnd((event): void => {
              if (event.url === this.homeUrl) this.attachRuntimePort();
            });
        }
      }
      .layoutWeight(1)
      .width('100%');
    }
    .width('100%')
    .height('100%')
    .backgroundColor(this.palette.app)
    .bindSheet($$this.commentsOpen, this.CommentsSheetBuilder, { height: SheetSize.MEDIUM, showClose: false })
    .bindSheet($$this.versionsOpen, this.VersionsSheetBuilder, { height: SheetSize.MEDIUM, showClose: false })
    .bindSheet($$this.shareOpen, this.ShareSheetBuilder, { height: SheetSize.LARGE, showClose: false });
  }
}
