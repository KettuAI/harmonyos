// The pages a session has open in the browser of its computer. A computer tells a phone which pages are open and
// takes nothing back about them: the pages themselves, and everything done to them, stay in Kettu on the computer.
// So this lists them, to open here, copy, or name in the conversation.

import { pasteboard } from '@kit.BasicServicesKit';
import { browserTabMentionToken, formatBrowserTabAddress } from '@kettu/kit';
import type { SessionBrowserTab } from '@kettu/kit';
import type { AppStore } from '../state/AppStore';
import type { ThemePalette } from '../theme/Palette';
import type { AppLanguage } from '../theme/Strings';
import { terminalDevicesCopy } from '../theme/TerminalDevicesStrings';
import type { TerminalDevicesCopy } from '../theme/TerminalDevicesStrings';
import { MONO_FONT_FAMILY, scaledFont } from '../theme/Typography';
import { BackArrow } from '../components/BackStep';
import { KettuIcon } from '../components/KettuIcon';
import { askLinkConfirmation } from '../components/LinkConfirmationSheet';
import { formatLiveCopy } from '../components/LiveSurfaceParts';
import { TurnDots } from '../components/TurnDots';

@Component
export struct BrowserLivePage {
  @ObjectLink store: AppStore;
  @Prop hostId: string = '';
  @Prop sessionId: string = '';
  @Prop palette: ThemePalette;
  @Prop language: AppLanguage = 'en';
  @Prop isDark: boolean = false;
  @Prop embedded: boolean = false;
  onClose?: () => void;
  onReferenceInConversation?: (text: string) => void;

  @State private loading: boolean = true;

  aboutToAppear(): void {
    void this.store.refreshBrowserTabs(this.sessionId)
      .catch((): SessionBrowserTab[] => [])
      .then((): void => { this.loading = false; });
  }

  private copy(): TerminalDevicesCopy {
    return terminalDevicesCopy(this.language);
  }

  private hostName(): string {
    return this.store.hostById(this.hostId)?.name ?? (this.language === 'zh-CN' ? '电脑' : 'Host');
  }

  private agentName(): string {
    const summary = this.sessionId.length > 0 ? this.store.findSession(this.sessionId) : undefined;
    if (summary !== undefined && summary.agentName.length > 0) return summary.agentName;
    return this.language === 'zh-CN' ? '智能体' : 'Agent';
  }

  /** Read from the store, which follows what the computer reports. */
  private tabs(): SessionBrowserTab[] {
    return this.store.browserTabsForSession(this.sessionId);
  }

  private agentTabs(): SessionBrowserTab[] {
    return this.tabs().filter((t: SessionBrowserTab): boolean => t.by === 'agent');
  }

  private userTabs(): SessionBrowserTab[] {
    return this.tabs().filter((t: SessionBrowserTab): boolean => t.by !== 'agent');
  }

  private address(tab: SessionBrowserTab): string {
    return formatBrowserTabAddress(tab.url) ?? '';
  }

  private tabTitleOf(tab: SessionBrowserTab): string {
    const title = (tab.title ?? '').trim();
    if (title.length > 0) return title;
    const address = this.address(tab);
    return address.length > 0 ? address : this.copy().emptyTab;
  }

  private copyTabLink(url: string): void {
    try {
      const data = pasteboard.createData(pasteboard.MIMETYPE_TEXT_PLAIN, url);
      void pasteboard.getSystemPasteboard().setData(data);
      this.store.showToast(this.copy().copiedLink);
    } catch {
      // Ignore pasteboard unavailability in preview/test environments.
    }
  }

  private referenceTab(tab: SessionBrowserTab): void {
    const snippet = `${browserTabMentionToken(tab)} `;
    if (this.onReferenceInConversation !== undefined) {
      this.onReferenceInConversation(snippet);
    } else if (this.sessionId.length > 0) {
      this.store.setDraft(this.sessionId, snippet);
      this.store.showToast(this.copy().referenceInConversation);
    }
  }

  private tabMenu(tab: SessionBrowserTab): MenuElement[] {
    const items: MenuElement[] = [];
    const url = tab.url ?? '';
    if (this.address(tab).length > 0) {
      items.push({ value: this.copy().openInBrowser, action: (): void => { askLinkConfirmation(url); } });
      items.push({ value: this.copy().copyLink, action: (): void => this.copyTabLink(url) });
    }
    items.push({ value: this.copy().referenceInConversation, action: (): void => this.referenceTab(tab) });
    return items;
  }

  @Builder
  private TabRow(tab: SessionBrowserTab) {
    Row({ space: 10 }) {
      KettuIcon({ icon: 'globe', iconSize: 16, tint: tab.active ? this.palette.control : this.palette.ink3 });
      Column({ space: 2 }) {
        Text(this.tabTitleOf(tab))
          .fontSize(scaledFont(14.5, this.store.textSizeIndex)).fontWeight(FontWeight.Medium).fontColor(this.palette.ink)
          .maxLines(2).textOverflow({ overflow: TextOverflow.Ellipsis });
        if (this.address(tab).length > 0 && this.address(tab) !== this.tabTitleOf(tab)) {
          Text(this.address(tab))
            .fontSize(scaledFont(12, this.store.textSizeIndex)).fontFamily(MONO_FONT_FAMILY).fontColor(this.palette.ink3)
            .maxLines(1).textOverflow({ overflow: TextOverflow.Ellipsis });
        }
        if (tab.active) {
          Text(this.copy().shownOnComputer)
            .fontSize(scaledFont(12, this.store.textSizeIndex)).fontColor(this.palette.control);
        }
      }
      .alignItems(HorizontalAlign.Start)
      .layoutWeight(1);
      Text('•••').fontSize(14).fontColor(this.palette.ink3);
    }
    .width('100%')
    .constraintSize({ minHeight: 52 })
    .padding({ left: 14, right: 14, top: 10, bottom: 10 })
    .borderRadius(14)
    .backgroundColor(this.palette.card)
    .border({ width: 0.5, color: this.palette.line })
    .alignItems(VerticalAlign.Center)
    .bindMenu(this.tabMenu(tab));
  }

  @Builder
  private GroupTitle(title: string) {
    Text(title)
      .fontSize(scaledFont(12.5, this.store.textSizeIndex)).fontWeight(600).fontColor(this.palette.ink3)
      .width('100%').padding({ left: 4, top: 6 });
  }

  build() {
    Column({ space: 0 }) {
      if (!this.embedded) {
        Row({ space: 10 }) {
          if (this.onClose !== undefined) {
            Row() { BackArrow({ iconSize: 17, tint: this.palette.ink, onBack: (): void => { this.onClose?.(); } }); }
              .width(34).height(34).borderRadius(17).backgroundColor(this.palette.subtle)
              .justifyContent(FlexAlign.Center)
              .onClick((): void => { this.onClose?.(); });
          }
          Text(this.copy().browserTitle)
            .fontSize(16.5).fontWeight(600).fontColor(this.palette.ink).layoutWeight(1);
        }
        .width('100%')
        .padding({ left: 14, right: 14, top: 10, bottom: 8 })
        .backgroundColor(this.palette.app)
        .alignItems(VerticalAlign.Center);
      }

      if (this.tabs().length === 0 && this.loading) {
        Column() { TurnDots({ phase: 'read', color: this.palette.ink3, dotGridSize: 22 }); }
          .layoutWeight(1).width('100%').justifyContent(FlexAlign.Center);
      } else {
        Scroll() {
          Column({ space: 8 }) {
            if (this.tabs().length === 0) {
              Column({ space: 10 }) {
                KettuIcon({ icon: 'browser', iconSize: 32, tint: this.palette.faint });
                Text(this.copy().noPageOpen)
                  .fontSize(scaledFont(16, this.store.textSizeIndex)).fontWeight(600).fontColor(this.palette.ink);
                Text(formatLiveCopy(this.copy().noPageOpenHint, 'agent', this.agentName()))
                  .fontSize(scaledFont(13, this.store.textSizeIndex)).fontColor(this.palette.ink2).textAlign(TextAlign.Center);
              }
              .width('100%')
              .padding({ top: 44, bottom: 16, left: 12, right: 12 });
            }
            if (this.agentTabs().length > 0) {
              this.GroupTitle(formatLiveCopy(this.copy().openedByAgent, 'agent', this.agentName()));
              ForEach(this.agentTabs(), (tab: SessionBrowserTab) => {
                this.TabRow(tab);
              }, (t: SessionBrowserTab): string => `a:${t.id}:${t.title ?? ''}:${t.url ?? ''}:${t.active}`);
            }
            if (this.userTabs().length > 0) {
              this.GroupTitle(this.copy().openedByYou);
              ForEach(this.userTabs(), (tab: SessionBrowserTab) => {
                this.TabRow(tab);
              }, (t: SessionBrowserTab): string => `u:${t.id}:${t.title ?? ''}:${t.url ?? ''}:${t.active}`);
            }
            Text(formatLiveCopy(this.copy().browserRunsOnHost, 'host', this.hostName()))
              .fontSize(scaledFont(12, this.store.textSizeIndex)).fontColor(this.palette.ink3)
              .width('100%').padding({ left: 4, right: 4, top: 4 });
          }
          .width('100%')
          .padding(16);
        }
        .align(Alignment.Top)
        .layoutWeight(1)
        .width('100%')
        .backgroundColor(this.palette.desk);
      }
    }
    .width('100%')
    .height('100%')
    .backgroundColor(this.palette.app);
  }
}
