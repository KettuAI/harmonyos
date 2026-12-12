// 统一的应用版本读取助手：优先从系统 BundleManager 读取当前 HAP 的真实 versionName / versionCode，
// 读取失败时安全降级到与 AppScope/app.json5 保持一致的兜底常量，确保设置页、账号登录与宿主机连接共用单一版本源。

import { bundleManager } from '@kit.AbilityKit';

// 与 AppScope/app.json5 同步的兜底版本常量，仅在系统包信息不可用时降级使用。
export const FALLBACK_APP_VERSION: string = '0.1.14';
export const FALLBACK_APP_VERSION_CODE: number = 16;

export interface AppBundleVersion {
  versionName: string;
  versionCode: number;
}

let cachedBundleVersion: AppBundleVersion | null = null;

/**
 * 直接从系统 BundleManager 读取当前应用的版本信息；
 * 若成功读到有效的 versionName 则缓存结果，失败或为空时安全降级到兜底版本（不锁死缓存以便后续重试）。
 */
export function readAppBundleVersion(): AppBundleVersion {
  try {
    const info = bundleManager.getBundleInfoForSelfSync(bundleManager.BundleFlag.GET_BUNDLE_INFO_DEFAULT);
    const name = info.versionName;
    const code = info.versionCode;
    const hasLiveName = name !== undefined && name.length > 0;
    const hasLiveCode = typeof code === 'number' && code > 0;
    const resolved: AppBundleVersion = {
      versionName: hasLiveName ? name : FALLBACK_APP_VERSION,
      versionCode: hasLiveCode ? code : FALLBACK_APP_VERSION_CODE,
    };
    if (hasLiveName) {
      cachedBundleVersion = resolved;
    }
    return resolved;
  } catch {
    return {
      versionName: FALLBACK_APP_VERSION,
      versionCode: FALLBACK_APP_VERSION_CODE,
    };
  }
}

/**
 * 获取当前应用版本信息（命中缓存后直接复用，避免重复跨进程查询）。
 */
export function getAppBundleVersion(): AppBundleVersion {
  if (cachedBundleVersion !== null) {
    return cachedBundleVersion;
  }
  return readAppBundleVersion();
}

/**
 * 获取当前应用的展示版本号（versionName）。
 */
export function getAppVersionName(): string {
  return getAppBundleVersion().versionName;
}

/**
 * 获取当前应用的构建版本号（versionCode）。
 */
export function getAppVersionCode(): number {
  return getAppBundleVersion().versionCode;
}
