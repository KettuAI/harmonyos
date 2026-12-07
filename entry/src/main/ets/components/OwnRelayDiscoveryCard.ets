// 自建中继免账号发现配置卡片：
// 复用于「本机连接设置 / ConnectionSettings」与「添加电脑 / PairingSheet」。
// 支持粘贴标准 `#key=krk_...[&pin=...]` 或旧版 `kettu://relay?...` 链接，
// 实时预览解析出的域名、脱敏密钥尾号与证书锁定状态，保存后密钥仅加密存入系统 AssetStore。

import { pasteboard } from '@kit.BasicServicesKit';
import {
  ownRelayDisplayName,
  ownRelayKeyTail,
  parseOwnRelayDiscoveryLink,
} from '@kettu/kit';
import type { OwnRelayDiscoveryLink } from '@kettu/kit';
import type { AppStore } from '../state/AppStore';
import {
  emptyOwnRelayDiscoverySummary,
  OWN_RELAY_DISCOVERY_SUMMARY_KEY,
  OwnRelayDiscoverySummary,
} from '../state/OwnRelayDiscoveryStore';
import type { ThemePalette } from '../theme/Palette';
import type { KettuStrings } from '../theme/Strings';
import { KettuType, MONO_FONT_FAMILY, scaledFont } from '../theme/Typography';
import { KettuIcon } from './KettuIcon';
import { TurnDots } from './TurnDots';

@Component
export struct OwnRelayDiscoveryCard {
  @StorageLink(OWN_RELAY_DISCOVERY_SUMMARY_KEY) summary: OwnRelayDiscoverySummary = emptyOwnRelayDiscoverySummary();
  @ObjectLink store: AppStore;
  @Prop palette: ThemePalette;
  @Prop strings: KettuStrings;
  /** 紧凑模式（用于 PairingSheet 弹窗底部入口，未配置时默认收起为一行可展开）。 */
  @Prop compact: boolean = false;
  onSaved?: () => void;

  @State expanded: boolean = false;
  @State editing: boolean = false;
  @State linkDraft: string = '';
  @State saving: boolean = false;
  @State errorText: string = '';

  private preview(): OwnRelayDiscoveryLink | undefined {
    const trimmed = this.linkDraft.trim();
    if (trimmed.length === 0) {
      return undefined;
    }
    return parseOwnRelayDiscoveryLink(trimmed);
  }

  private isEditorVisible(): boolean {
    if (this.editing) {
      return true;
    }
    if (!this.summary.configured) {
      return !this.compact || this.expanded;
    }
    return false;
  }

  private async pasteFromClipboard(): Promise<void> {
    try {
      const data = await pasteboard.getSystemPasteboard().getData();
      const text = data.getPrimaryText();
      if (text !== undefined && text !== null && text.trim().length > 0) {
        this.linkDraft = text.trim();
        this.errorText = '';
      }
    } catch {
      // 剪贴板为空或不可读时静默忽略。
    }
  }

  private async handleSave(): Promise<void> {
    const raw = this.linkDraft.trim();
    if (raw.length === 0 || this.saving) {
      return;
    }
    this.saving = true;
    this.errorText = '';
    try {
      const result = await this.store.saveOwnRelayDiscoveryLink(raw);
      if (result.ok) {
        // 保存后立即清空输入框，防止明文密钥停留在界面状态中。
        this.linkDraft = '';
        this.editing = false;
        this.expanded = false;
        if (this.onSaved !== undefined) {
          this.onSaved();
        }
      } else if (result.error === 'storage') {
        this.errorText = this.strings.ownDiscStorageFailed;
      } else {
        this.errorText = this.strings.ownDiscInvalidLink;
      }
    } finally {
      this.saving = false;
    }
  }

  private async handleClear(): Promise<void> {
    if (this.saving) {
      return;
    }
    this.saving = true;
    this.errorText = '';
    try {
      await this.store.clearOwnRelayDiscoveryLink();
      this.linkDraft = '';
      this.editing = false;
    } finally {
      this.saving = false;
    }
  }

  @Builder
  private EditorBlock() {
    Column({ space: 10 }) {
      Row({ space: 8 }) {
        Text(this.strings.ownDiscConfigSubtitle)
          .fontSize(scaledFont(12.5, this.store.textSizeIndex))
          .lineHeight(scaledFont(18, this.store.textSizeIndex))
          .fontColor(this.palette.ink3)
          .layoutWeight(1);
        PasteButton({ text: PasteDescription.PASTE, buttonType: ButtonType.Normal })
          .fontSize(scaledFont(12, this.store.textSizeIndex))
          .fontWeight(FontWeight.Medium)
          .fontColor(this.palette.primaryInk)
          .backgroundColor(this.palette.subtle)
          .borderRadius(8)
          .padding({ left: 8, right: 8, top: 4, bottom: 4 })
          .onClick((_event: ClickEvent, result: PasteButtonOnClickResult) => {
            if (result === PasteButtonOnClickResult.SUCCESS) {
              void this.pasteFromClipboard();
            }
          });
      }
      .width('100%')
      .alignItems(VerticalAlign.Top);

      TextInput({ placeholder: this.strings.ownDiscLinkPlaceholder, text: this.linkDraft })
        .height(44)
        .fontFamily(MONO_FONT_FAMILY)
        .fontSize(scaledFont(13, this.store.textSizeIndex))
        .fontColor(this.palette.ink)
        .placeholderColor(this.palette.faint)
        .backgroundColor(this.palette.subtle)
        .borderRadius(10)
        .padding({ left: 12, right: 12 })
        .enabled(!this.saving)
        .onChange((val: string) => {
          this.linkDraft = val;
          this.errorText = '';
        });

      if (this.preview() !== undefined) {
        Row({ space: 8 }) {
          KettuIcon({ icon: 'check-circle', iconSize: 15, tint: this.palette.success });
          Text(ownRelayDisplayName(this.preview()!.url))
            .fontSize(scaledFont(12.5, this.store.textSizeIndex))
            .fontFamily(MONO_FONT_FAMILY)
            .fontColor(this.palette.ink)
            .maxLines(1)
            .textOverflow({ overflow: TextOverflow.Ellipsis })
            .flexShrink(1);
          if (ownRelayKeyTail(this.preview()!.accessKey).length > 0) {
            Text(`••••${ownRelayKeyTail(this.preview()!.accessKey)}`)
              .fontSize(scaledFont(12, this.store.textSizeIndex))
              .fontFamily(MONO_FONT_FAMILY)
              .fontColor(this.palette.ink3);
          }
          if (this.preview()!.pin !== undefined) {
            Text(this.strings.raOwnCertPinned)
              .fontSize(scaledFont(11, this.store.textSizeIndex))
              .fontWeight(FontWeight.Medium)
              .fontColor(this.palette.success)
              .padding({ left: 6, right: 6, top: 2, bottom: 2 })
              .backgroundColor(this.palette.successTint)
              .borderRadius(999);
          }
        }
        .width('100%')
        .alignItems(VerticalAlign.Center);
      }

      if (this.errorText.length > 0) {
        Text(this.errorText)
          .fontSize(scaledFont(12.5, this.store.textSizeIndex))
          .lineHeight(scaledFont(17.5, this.store.textSizeIndex))
          .fontColor(this.palette.dangerStrong)
          .width('100%');
      }

      Row({ space: 8 }) {
        if (this.editing || (this.compact && this.expanded && !this.summary.configured)) {
          Button(this.strings.actionCancel)
            .height(40)
            .fontSize(scaledFont(14, this.store.textSizeIndex))
            .fontColor(this.palette.ink2)
            .backgroundColor(this.palette.subtle)
            .borderRadius(10)
            .padding({ left: 14, right: 14 })
            .enabled(!this.saving)
            .onClick(() => {
              this.linkDraft = '';
              this.errorText = '';
              this.editing = false;
              this.expanded = false;
            });
        }
        Button() {
          Row({ space: 6 }) {
            if (this.saving) {
              TurnDots({
                color: this.palette.primaryInk,
                dotGridSize: 12,
                reduceMotion: this.store.reduceMotion,
              });
            }
            Text(this.strings.ownDiscSave)
              .fontSize(scaledFont(14, this.store.textSizeIndex))
              .fontWeight(FontWeight.Medium)
              .fontColor(this.palette.primaryInk);
          }
        }
        .height(40)
        .layoutWeight(1)
        .backgroundColor(this.linkDraft.trim().length > 0 ? this.palette.primaryBg : this.palette.disabled)
        .borderRadius(10)
        .enabled(this.linkDraft.trim().length > 0 && !this.saving)
        .onClick(() => {
          void this.handleSave();
        });
      }
      .width('100%');
    }
    .width('100%');
  }

  build() {
    Column({ space: 0 }) {
      if (this.compact && !this.summary.configured && !this.expanded) {
        // PairingSheet 紧凑入口行：点击展开自建中继链接粘贴面板。
        Row({ space: 10 }) {
          KettuIcon({ icon: 'relay', iconSize: 18, tint: this.palette.control });
          Column({ space: 2 }) {
            Text(this.strings.ownDiscConfigureEntry)
              .fontSize(scaledFont(14.5, this.store.textSizeIndex))
              .fontWeight(FontWeight.Medium)
              .fontColor(this.palette.ink);
            Text(this.strings.ownDiscConfigureHint)
              .fontSize(scaledFont(12, this.store.textSizeIndex))
              .fontColor(this.palette.ink3)
              .maxLines(2);
          }
          .alignItems(HorizontalAlign.Start)
          .layoutWeight(1);
          KettuIcon({ icon: 'chevron-down', iconSize: 15, tint: this.palette.faint });
        }
        .width('100%')
        .padding({ left: 12, right: 12, top: 11, bottom: 11 })
        .backgroundColor(this.palette.subtle)
        .borderRadius(12)
        .onClick(() => {
          this.expanded = true;
        });
      } else {
        Column({ space: 10 }) {
          Row({ space: 10 }) {
            KettuIcon({
              icon: 'relay',
              iconSize: 19,
              tint: this.summary.configured ? this.palette.success : this.palette.iconInk,
            });
            Column({ space: 2 }) {
              Row({ space: 6 }) {
                Text(this.strings.ownDiscConfigTitle)
                  .fontSize(scaledFont(15.5, this.store.textSizeIndex))
                  .fontWeight(FontWeight.Medium)
                  .fontColor(this.palette.ink);
                if (this.summary.configured && this.summary.pinned) {
                  Text(this.strings.raOwnCertPinned)
                    .fontSize(scaledFont(11, this.store.textSizeIndex))
                    .fontWeight(FontWeight.Medium)
                    .fontColor(this.palette.success)
                    .padding({ left: 7, right: 7, top: 2, bottom: 2 })
                    .backgroundColor(this.palette.successTint)
                    .borderRadius(999);
                }
              }
              .alignItems(VerticalAlign.Center);

              if (this.summary.configured) {
                Text(this.summary.label)
                  .fontSize(scaledFont(13, this.store.textSizeIndex))
                  .fontFamily(MONO_FONT_FAMILY)
                  .fontColor(this.palette.ink2)
                  .maxLines(1)
                  .textOverflow({ overflow: TextOverflow.Ellipsis });
              }
            }
            .alignItems(HorizontalAlign.Start)
            .layoutWeight(1);
          }
          .width('100%');

          if (this.summary.configured && !this.editing) {
            Row({ space: 8 }) {
              Text(this.strings.ownDiscKeyLabel)
                .fontSize(scaledFont(12.5, this.store.textSizeIndex))
                .fontColor(this.palette.ink3);
              Text(this.summary.keyTail.length > 0 ? `••••${this.summary.keyTail}` : '••••')
                .fontSize(scaledFont(12.5, this.store.textSizeIndex))
                .fontFamily(MONO_FONT_FAMILY)
                .fontColor(this.palette.ink2);
              Blank();
              Text(this.strings.ownDiscReplace)
                .fontSize(scaledFont(12.5, this.store.textSizeIndex))
                .fontWeight(FontWeight.Medium)
                .fontColor(this.palette.control)
                .padding({ left: 9, right: 9, top: 4, bottom: 4 })
                .backgroundColor(this.palette.subtle)
                .borderRadius(8)
                .onClick(() => {
                  this.editing = true;
                  this.errorText = '';
                });
              Text(this.strings.ownDiscClear)
                .fontSize(scaledFont(12.5, this.store.textSizeIndex))
                .fontWeight(FontWeight.Medium)
                .fontColor(this.palette.dangerStrong)
                .padding({ left: 9, right: 9, top: 4, bottom: 4 })
                .backgroundColor(this.palette.dangerTint)
                .borderRadius(8)
                .onClick(() => {
                  void this.handleClear();
                });
            }
            .width('100%')
            .alignItems(VerticalAlign.Center);
          }

          if (this.isEditorVisible()) {
            this.EditorBlock();
          }
        }
        .width('100%')
        .padding({ left: 14, right: 14, top: 13, bottom: 13 })
        .backgroundColor(this.compact ? this.palette.subtle : this.palette.card)
        .borderRadius(this.compact ? 14 : 15)
        .border({ width: 0.5, color: this.palette.line });

        if (!this.compact) {
          Text(this.strings.ownDiscConfiguredNote)
            .fontSize(scaledFont(KettuType.facts.size, this.store.textSizeIndex))
            .lineHeight(scaledFont(17, this.store.textSizeIndex))
            .fontColor(this.palette.faint)
            .textAlign(TextAlign.Center)
            .padding({ left: 12, right: 12, top: 7 })
            .width('100%');
        }
      }
    }
    .width('100%');
  }
}
