// External web link confirmation modal ported 1:1 from Kettu for iOS LinkConfirmation.swift.
// Displays the registrable site prominently, highlights the real host in bold inside the full URL,
// and warns when userinfo before `@` makes the URL look like a different host.

import { common } from '@kit.AbilityKit';
import type { ThemePalette } from '../theme/Palette';
import type { AppLanguage } from '../theme/Strings';
import { MONO_FONT_FAMILY, scaledFont } from '../theme/Typography';
import { KettuIcon } from './KettuIcon';
import { BOTTOM_INSET_KEY } from '../entryability/EntryAbility';

export const LINK_CONFIRM_KEY: string = 'kettu.pendingLinkUrl';

export interface ParsedLinkInfo {
  valid: boolean;
  url: string;
  site: string;
  host: string;
  lookalike: string;
  prefix: string;
  suffix: string;
}

/** Parses an http(s) URL into site, raw host, optional lookalike userinfo, and highlight spans. */
export function parseLinkConfirmation(raw: string): ParsedLinkInfo {
  const trimmed = raw.trim();
  const match = /^(https?:\/\/)([^/?#]*)(.*)$/i.exec(trimmed);
  if (match === null) {
    return { valid: false, url: trimmed, site: '', host: '', lookalike: '', prefix: trimmed, suffix: '' };
  }
  const schemePrefix = match[1];
  const authority = match[2];
  const rest = match[3];
  const atIndex = authority.lastIndexOf('@');
  let lookalike = '';
  let hostPort = authority;
  let beforeHost = schemePrefix;
  if (atIndex >= 0) {
    const userInfo = authority.substring(0, atIndex);
    const colon = userInfo.indexOf(':');
    const rawUser = colon >= 0 ? userInfo.substring(0, colon) : userInfo;
    try {
      lookalike = decodeURIComponent(rawUser);
    } catch {
      lookalike = rawUser;
    }
    hostPort = authority.substring(atIndex + 1);
    beforeHost = schemePrefix + authority.substring(0, atIndex + 1);
  }
  let host = hostPort;
  let portPart = '';
  if (hostPort.startsWith('[')) {
    const close = hostPort.indexOf(']');
    if (close > 0) {
      host = hostPort.substring(0, close + 1);
      portPart = hostPort.substring(close + 1);
    }
  } else {
    const colon = hostPort.lastIndexOf(':');
    if (colon >= 0) {
      host = hostPort.substring(0, colon);
      portPart = hostPort.substring(colon);
    }
  }
  if (host.length === 0) {
    return { valid: false, url: trimmed, site: '', host: '', lookalike: '', prefix: trimmed, suffix: '' };
  }
  let decodedHost = host;
  try {
    decodedHost = decodeURIComponent(host);
  } catch {
    decodedHost = host;
  }
  const site = decodedHost.toLowerCase().startsWith('www.') ? decodedHost.substring(4) : decodedHost;
  return {
    valid: true,
    url: trimmed,
    site,
    host,
    lookalike,
    prefix: beforeHost,
    suffix: portPart + rest,
  };
}

/** Asks the user before opening an http(s) web link. Returns false for non-http(s) URLs. */
export function askLinkConfirmation(url: string): boolean {
  const info = parseLinkConfirmation(url);
  if (!info.valid) {
    return false;
  }
  AppStorage.setOrCreate<string>(LINK_CONFIRM_KEY, info.url);
  return true;
}

export function dismissLinkConfirmation(): void {
  AppStorage.setOrCreate<string>(LINK_CONFIRM_KEY, '');
}

@Component
export struct LinkConfirmationOverlay {
  @StorageLink(LINK_CONFIRM_KEY) pendingUrl: string = '';
  @StorageProp(BOTTOM_INSET_KEY) bottomInset: number = 0;
  @Prop palette: ThemePalette;
  @Prop language: AppLanguage = 'en';
  @Prop textSizeIndex: number = 2;

  private isZh(): boolean {
    return this.language === 'zh-CN';
  }

  private openConfirmed(url: string): void {
    dismissLinkConfirmation();
    const ctx = this.getUIContext().getHostContext() as common.UIAbilityContext | undefined;
    if (ctx !== undefined) {
      void ctx.openLink(url).catch((): void => {});
    }
  }

  @Builder
  private Card(info: ParsedLinkInfo) {
    Column({ space: 0 }) {
      Row({ space: 12 }) {
        Stack({ alignContent: Alignment.Center }) {
          KettuIcon({ icon: 'globe', iconSize: 18, tint: this.palette.ink2 });
        }
        .width(40)
        .height(40)
        .borderRadius(10)
        .backgroundColor(this.palette.codeBlock);

        Column({ space: 2 }) {
          Text(info.site)
            .fontSize(scaledFont(20, this.textSizeIndex))
            .fontWeight(FontWeight.Medium)
            .fontColor(this.palette.ink)
            .maxLines(1)
            .textOverflow({ overflow: TextOverflow.Ellipsis });
          Text(this.isZh() ? '打开此链接？' : 'Open this link?')
            .fontSize(scaledFont(13, this.textSizeIndex))
            .fontColor(this.palette.ink3);
        }
        .alignItems(HorizontalAlign.Start)
        .layoutWeight(1);
      }
      .width('100%')
      .alignItems(VerticalAlign.Center);

      Text() {
        Span(info.prefix).fontColor(this.palette.ink2);
        Span(info.host).fontColor(this.palette.ink).fontWeight(FontWeight.Medium);
        Span(info.suffix).fontColor(this.palette.ink2);
      }
      .fontSize(scaledFont(12.5, this.textSizeIndex))
      .fontFamily(MONO_FONT_FAMILY)
      .lineHeight(scaledFont(18, this.textSizeIndex))
      .copyOption(CopyOptions.LocalDevice)
      .width('100%')
      .padding({ left: 12, right: 12, top: 10, bottom: 10 })
      .backgroundColor(this.palette.codeBlock)
      .borderRadius(10)
      .margin({ top: 14 });

      if (info.lookalike.length > 0) {
        Row({ space: 8 }) {
          KettuIcon({ icon: 'alert', iconSize: 14, tint: this.palette.warning });
          Text(this.isZh()
            ? `此链接实际前往 ${info.site}，而非 ${info.lookalike}。`
            : `This link goes to ${info.site}, not ${info.lookalike}.`)
            .fontSize(scaledFont(13, this.textSizeIndex))
            .fontColor(this.palette.warning)
            .layoutWeight(1);
        }
        .width('100%')
        .alignItems(VerticalAlign.Top)
        .margin({ top: 10 });
      }

      Row({ space: 10 }) {
        Button(this.isZh() ? '取消' : 'Cancel', { type: ButtonType.Normal })
          .fontSize(scaledFont(15, this.textSizeIndex))
          .fontWeight(FontWeight.Medium)
          .fontColor(this.palette.ink)
          .backgroundColor(this.palette.subtle)
          .borderRadius(14)
          .height(46)
          .layoutWeight(1)
          .onClick((): void => dismissLinkConfirmation());

        Button(this.isZh() ? '打开' : 'Open', { type: ButtonType.Normal })
          .fontSize(scaledFont(15, this.textSizeIndex))
          .fontWeight(FontWeight.Medium)
          .fontColor('#FFFFFF')
          .backgroundColor(this.palette.control)
          .borderRadius(14)
          .height(46)
          .layoutWeight(1)
          .onClick((): void => this.openConfirmed(info.url));
      }
      .width('100%')
      .margin({ top: 16 });
    }
    .width('100%')
    .padding({ left: 18, right: 18, top: 20, bottom: 22 + this.bottomInset })
    .backgroundColor(this.palette.card)
    .borderRadius({ topLeft: 24, topRight: 24 })
    .border({ width: { top: 0.5 }, color: this.palette.line })
    .shadow({ radius: 24, color: '#33000000', offsetY: -4 });
  }

  build() {
    if (this.pendingUrl.length > 0 && parseLinkConfirmation(this.pendingUrl).valid) {
      Stack({ alignContent: Alignment.Bottom }) {
        Column()
          .width('100%')
          .height('100%')
          .backgroundColor('#55000000')
          .onClick((): void => dismissLinkConfirmation());
        this.Card(parseLinkConfirmation(this.pendingUrl));
      }
      .width('100%')
      .height('100%');
    }
  }
}
