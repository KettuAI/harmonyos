// 自建中继免账号发现配置存储：
// - 非敏感元数据（中继地址、可选 SPKI 指纹、密钥末尾 4 位）保存在 Preferences；
// - 访问密钥（accessKey）仅加密存储在系统 @kit.AssetStoreKit，严禁写入 Preferences、AppStorage 或日志。

import { common } from '@kit.AbilityKit';
import { preferences } from '@kit.ArkData';
import { asset } from '@kit.AssetStoreKit';
import type { BusinessError } from '@kit.BasicServicesKit';
import {
  isOwnRelayAccessKey,
  isOwnRelayLoopbackHost,
  isOwnRelayOfficialHost,
  isValidPin,
  ownRelayDisplayName,
  ownRelayKeyTail,
  parseHttpOrigin,
  parseOwnRelayDiscoveryLink,
  pinnedTarget,
  utf8Decode,
  utf8Encode,
} from '@kettu/kit';

export const OWN_RELAY_DISCOVERY_SUMMARY_KEY: string = 'kettu_own_relay_discovery_summary';

const PREFS_NAME: string = 'kettu-own-relay-discovery';
const ASSET_ALIAS: string = 'kettu.own-relay-discovery.key';
const KEY_URL: string = 'url';
const KEY_PIN: string = 'pin';
const KEY_TAIL: string = 'keyTail';

/** 发布到 AppStorage 的非敏感自建中继发现摘要（严禁包含完整访问密钥）。 */
export interface OwnRelayDiscoverySummary {
  configured: boolean;
  url: string;
  label: string;
  pin: string;
  pinned: boolean;
  keyTail: string;
}

/** 保存自建中继发现链接的结果。 */
export interface SaveOwnRelayDiscoveryResult {
  ok: boolean;
  error?: 'invalid_link' | 'storage';
  summary?: OwnRelayDiscoverySummary;
}

export function emptyOwnRelayDiscoverySummary(): OwnRelayDiscoverySummary {
  return {
    configured: false,
    url: '',
    label: '',
    pin: '',
    pinned: false,
    keyTail: '',
  };
}

function buildSummary(url: string, pin: string, keyTail: string): OwnRelayDiscoverySummary {
  const parsed = parseHttpOrigin(url);
  if (parsed === null || isOwnRelayOfficialHost(parsed.origin)) {
    return emptyOwnRelayDiscoverySummary();
  }
  if (parsed.protocol === 'http:' && !isOwnRelayLoopbackHost(parsed.hostname)) {
    return emptyOwnRelayDiscoverySummary();
  }
  let validPin = '';
  if (pin.length > 0) {
    if (parsed.protocol !== 'https:' || !isValidPin(pin) || pinnedTarget(parsed.origin) === null) {
      return emptyOwnRelayDiscoverySummary();
    }
    validPin = pin;
  }
  return {
    configured: true,
    url: parsed.origin,
    label: ownRelayDisplayName(parsed.origin),
    pin: validPin,
    pinned: validPin.length > 0,
    keyTail: keyTail.slice(-4),
  };
}

function copySummary(source: OwnRelayDiscoverySummary): OwnRelayDiscoverySummary {
  return {
    configured: source.configured,
    url: source.url,
    label: source.label,
    pin: source.pin,
    pinned: source.pinned,
    keyTail: source.keyTail,
  };
}

export class OwnRelayDiscoveryStore {
  private storage: preferences.Preferences | undefined = undefined;
  private summary: OwnRelayDiscoverySummary = emptyOwnRelayDiscoverySummary();

  initialize(context: common.Context): void {
    try {
      this.storage = preferences.getPreferencesSync(context, { name: PREFS_NAME });
    } catch {
      this.storage = undefined;
    }
    const url = this.readString(KEY_URL);
    const pin = this.readString(KEY_PIN);
    const keyTail = this.readString(KEY_TAIL);
    this.summary = url.length > 0 ? buildSummary(url, pin, keyTail) : emptyOwnRelayDiscoverySummary();
    this.publish();
  }

  getSummary(): OwnRelayDiscoverySummary {
    return copySummary(this.summary);
  }

  /**
   * 校验并安全保存自建中继发现链接：
   * 先写入系统 AssetStore，成功后再持久化非敏感元数据并发布摘要。
   */
  async saveLink(rawLink: string): Promise<SaveOwnRelayDiscoveryResult> {
    const parsed = parseOwnRelayDiscoveryLink(rawLink);
    if (parsed === undefined) {
      return { ok: false, error: 'invalid_link' };
    }
    const attributes: asset.AssetMap = new Map();
    attributes.set(asset.Tag.ALIAS, utf8Encode(ASSET_ALIAS));
    attributes.set(asset.Tag.SECRET, utf8Encode(parsed.accessKey));
    attributes.set(asset.Tag.ACCESSIBILITY, asset.Accessibility.DEVICE_FIRST_UNLOCKED);
    attributes.set(asset.Tag.SYNC_TYPE, asset.SyncType.NEVER);
    attributes.set(asset.Tag.CONFLICT_RESOLUTION, asset.ConflictResolution.OVERWRITE);
    try {
      await asset.add(attributes);
    } catch {
      return { ok: false, error: 'storage' };
    }

    const pin = parsed.pin ?? '';
    const tail = ownRelayKeyTail(parsed.accessKey);
    const next = buildSummary(parsed.url, pin, tail);
    if (!next.configured) {
      return { ok: false, error: 'invalid_link' };
    }
    if (this.storage !== undefined) {
      try {
        this.storage.putSync(KEY_URL, next.url);
        this.storage.putSync(KEY_PIN, next.pin);
        this.storage.putSync(KEY_TAIL, next.keyTail);
        await this.storage.flush();
      } catch {
        // 密钥已写入 AssetStore；Preferences 刷盘失败仅影响重启恢复，仍更新本次会话摘要。
      }
    }
    this.summary = next;
    this.publish();
    return { ok: true, summary: copySummary(next) };
  }

  /** 从系统 AssetStore 按需读取加密保存的自建中继访问密钥。 */
  async loadAccessKey(): Promise<string | null> {
    if (!this.summary.configured) {
      return null;
    }
    const query: asset.AssetMap = new Map();
    query.set(asset.Tag.ALIAS, utf8Encode(ASSET_ALIAS));
    query.set(asset.Tag.RETURN_TYPE, asset.ReturnType.ALL);
    try {
      const rows: asset.AssetMap[] = await asset.query(query);
      if (rows.length === 0) {
        return null;
      }
      const secret = rows[0].get(asset.Tag.SECRET) as Uint8Array;
      if (secret === undefined || secret === null || secret.length === 0) {
        return null;
      }
      const key = utf8Decode(secret);
      return isOwnRelayAccessKey(key) ? key : null;
    } catch (error) {
      if ((error as BusinessError).code === asset.ErrorCode.NOT_FOUND) {
        return null;
      }
      return null;
    }
  }

  /** 彻底清除自建中继发现配置与 AssetStore 中的访问密钥。 */
  async clearLink(): Promise<void> {
    const query: asset.AssetMap = new Map();
    query.set(asset.Tag.ALIAS, utf8Encode(ASSET_ALIAS));
    try {
      await asset.remove(query);
    } catch (error) {
      if ((error as BusinessError).code !== asset.ErrorCode.NOT_FOUND) {
        // 即使 AssetStore 移除异常也继续清空本地非敏感元数据，避免残留界面状态。
      }
    }
    if (this.storage !== undefined) {
      try {
        this.storage.putSync(KEY_URL, '');
        this.storage.putSync(KEY_PIN, '');
        this.storage.putSync(KEY_TAIL, '');
        await this.storage.flush();
      } catch {
        // 忽略本地非敏感偏好清理失败。
      }
    }
    this.summary = emptyOwnRelayDiscoverySummary();
    this.publish();
  }

  private readString(key: string): string {
    if (this.storage === undefined) {
      return '';
    }
    try {
      const value = this.storage.getSync(key, '');
      return typeof value === 'string' ? value.trim() : '';
    } catch {
      return '';
    }
  }

  private publish(): void {
    AppStorage.setOrCreate<OwnRelayDiscoverySummary>(OWN_RELAY_DISCOVERY_SUMMARY_KEY, copySummary(this.summary));
  }
}

export const ownRelayDiscoveryStore: OwnRelayDiscoveryStore = new OwnRelayDiscoveryStore();

export function initializeOwnRelayDiscovery(context: common.Context): void {
  ownRelayDiscoveryStore.initialize(context);
}
