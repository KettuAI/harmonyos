import type { HostSummary } from '@kettu/kit';
import type { AppStore } from '../state/AppStore';
import { DARK_PALETTE, ThemePalette } from '../theme/Palette';
import { TurnDots } from '../components/TurnDots';
import type { KettuStrings } from '../theme/Strings';
import { scaledFont } from '../theme/Typography';
import { PageTitleBar } from '../components/PageTitleBar';

interface MarketplaceEntry {
  id: string;
  name: string;
  description: string;
}

interface MarketplaceDirectory {
  signedIn: boolean;
  items: MarketplaceEntry[];
  yours: MarketplaceEntry[];
  next: string | null;
  error: string | null;
}

interface MarketplaceQuery {
  cursor?: string;
  refresh?: boolean;
}

@Component
export struct SearchMarketplace {
  @ObjectLink store: AppStore;
  @Prop palette: ThemePalette;
  @Prop strings: KettuStrings;
  hostId: string = '';
  onBack: () => void = () => {};
  @State private entries: MarketplaceEntry[] = [];
  @State private loading: boolean = true;
  @State private failed: boolean = false;
  @State private signedIn: boolean = true;
  @State private next: string | null = null;
  private generation: number = 0;

  aboutToAppear(): void {
    void this.load();
  }

  aboutToDisappear(): void {
    this.generation++;
  }

  private word(zh: string, en: string): string {
    return this.strings.language === 'zh-CN' ? zh : en;
  }

  private async load(cursor: string | null = null): Promise<void> {
    const generation = ++this.generation;
    this.loading = true;
    this.failed = false;
    if (cursor === null) {
      this.entries = [];
      this.next = null;
      this.signedIn = true;
    }
    try {
      const params: MarketplaceQuery = cursor === null ? { refresh: true } : { cursor };
      const result = await this.store.requestHost(this.hostId, 'market.community', params) as MarketplaceDirectory | null;
      if (generation !== this.generation) return;
      if (result === null || typeof result !== 'object' || Array.isArray(result) ||
        typeof result.signedIn !== 'boolean' || !Array.isArray(result.items) || !Array.isArray(result.yours) ||
        (result.next !== null && (typeof result.next !== 'string' || result.next.length === 0 || result.next === cursor)) ||
        (result.error !== null && typeof result.error !== 'string')) {
        throw new Error('Invalid marketplace directory');
      }
      const incoming = result.yours.concat(result.items);
      for (const entry of incoming) {
        if (entry === null || typeof entry !== 'object' || Array.isArray(entry) ||
          typeof entry.id !== 'string' || entry.id.length === 0 ||
          typeof entry.name !== 'string' || typeof entry.description !== 'string') {
          throw new Error('Invalid marketplace entry');
        }
      }
      const entries = cursor === null ? [] as MarketplaceEntry[] : this.entries.slice();
      for (const entry of incoming) {
        if (!entries.some((existing: MarketplaceEntry): boolean => existing.id === entry.id)) entries.push(entry);
      }
      this.entries = entries;
      this.signedIn = result.signedIn;
      this.next = result.next;
      this.failed = result.error !== null;
    } catch {
      if (generation === this.generation) this.failed = true;
    } finally {
      if (generation === this.generation) this.loading = false;
    }
  }

  @Builder
  private Status(message: string) {
    Text(message)
      .fontSize(scaledFont(14, this.store.textSizeIndex))
      .fontColor(this.palette.ink3)
      .textAlign(TextAlign.Center)
      .width('100%')
      .padding({ top: 20, bottom: 12 });
  }

  @Builder
  private Retry() {
    Button(this.strings.retry)
      .fontSize(scaledFont(14, this.store.textSizeIndex))
      .fontColor(this.palette.info)
      .backgroundColor(this.palette.infoTint)
      .constraintSize({ minHeight: 44 })
      .enabled(!this.loading)
      .onClick(() => { void this.load(); });
  }

  build() {
    Column() {
      PageTitleBar({
        title: this.word('市场', 'Marketplace'), backLabel: this.strings.back,
        palette: this.palette, isDark: this.palette.app === DARK_PALETTE.app,
        textStep: this.store.textSizeIndex, onBack: () => this.onBack(),
      });
      List({ space: 12 }) {
        if (!this.store.hosts.some((host: HostSummary): boolean =>
          host.id === this.hostId && (host.signal ?? (host.connection !== 'offline' ? 'connected' : 'offline')) === 'connected')) {
          ListItem() {
            Column() {
              this.Status(this.strings.pfHostOffline);
              this.Retry();
            }.width('100%');
          }
        } else {
          if (!this.signedIn) {
            ListItem() {
              Column() {
                this.Status(this.word('请在这台电脑上登录 Kettu 并开启 Kettu 服务，以浏览市场。',
                  'Sign in to Kettu on this computer and enable Kettu services to browse the marketplace.'));
                this.Retry();
              }.width('100%');
            }
          }
          ForEach(this.entries, (entry: MarketplaceEntry) => {
            ListItem() {
              Column({ space: 6 }) {
                Text(entry.name)
                  .fontSize(scaledFont(16, this.store.textSizeIndex))
                  .fontWeight(FontWeight.Medium)
                  .fontColor(this.palette.ink);
                if (entry.description.length > 0) {
                  Text(entry.description)
                    .fontSize(scaledFont(14, this.store.textSizeIndex))
                    .fontColor(this.palette.ink2);
                }
              }
              .alignItems(HorizontalAlign.Start)
              .width('100%')
              .padding(16)
              .backgroundColor(this.palette.card)
              .borderRadius(16)
              .border({ width: 1, color: this.palette.lineSubtle })
              .accessibilityGroup(true);
            }
          }, (entry: MarketplaceEntry) => entry.id);
          if (this.loading) {
            ListItem() {
              Row() {
                TurnDots({ phase: 'search', color: this.palette.ink3, dotGridSize: 22, reduceMotion: this.store.reduceMotion });
              }.width('100%').justifyContent(FlexAlign.Center).padding(20);
            }
          } else if (this.failed) {
            ListItem() {
              Column() {
                this.Status(this.word('未能完整加载市场，请重试。', 'The marketplace could not be fully loaded. Try again.'));
                this.Retry();
              }.width('100%');
            }
          } else if (this.signedIn && this.entries.length === 0) {
            ListItem() {
              this.Status(this.word('暂无市场条目', 'No marketplace entries available'));
            }
          }
          if (this.signedIn && this.next !== null && !this.failed) {
            ListItem() {
              Row() {
                Button(this.word('加载更多', 'Load more'))
                  .fontSize(scaledFont(14, this.store.textSizeIndex))
                  .fontColor(this.palette.info)
                  .backgroundColor(this.palette.infoTint)
                  .constraintSize({ minHeight: 44 })
                  .enabled(!this.loading)
                  .onClick(() => { void this.load(this.next); });
              }.width('100%').justifyContent(FlexAlign.Center);
            }
          }
        }
      }
      .width('100%')
      .layoutWeight(1)
      .padding({ left: 16, right: 16, top: 12, bottom: 24 });
    }
    .width('100%')
    .height('100%')
    .backgroundColor(this.palette.app);
  }
}
