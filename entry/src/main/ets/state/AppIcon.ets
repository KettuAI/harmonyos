// The app's icons and the one the home screen shows. Every icon but the default is an alternate icon
// of AppScope/app.json5 under the same name, which HarmonyOS switches since API 26.

import { bundleManager } from '@kit.AbilityKit';
import { deviceInfo } from '@kit.BasicServicesKit';

const ALTERNATE_ICONS_API: number = 26;

export type AppIconGroup = 'classic' | 'origami' | 'curled';

export interface AppIconOption {
  id: string;
  nameEn: string;
  nameZh: string;
  group: AppIconGroup;
  preview: Resource;
}

export const APP_ICON_GROUPS: AppIconGroup[] = ['classic', 'origami', 'curled'];

/** The first one is the default, the app's own icon. */
export const APP_ICON_CATALOG: AppIconOption[] = [
  { id: 'kettu', nameEn: 'Kettu', nameZh: 'Kettu', group: 'classic', preview: $r('app.media.app_icon_preview_kettu') },
  { id: 'ink', nameEn: 'Ink', nameZh: '墨黑', group: 'classic', preview: $r('app.media.app_icon_preview_ink') },
  { id: 'paper', nameEn: 'Paper', nameZh: '素纸', group: 'classic', preview: $r('app.media.app_icon_preview_paper') },
  { id: 'orange-flat', nameEn: 'Orange Flat', nameZh: '扁平橙', group: 'classic', preview: $r('app.media.app_icon_preview_orange_flat') },
  { id: 'ink-sheets', nameEn: 'Ink Sheets', nameZh: '叠纸黑', group: 'classic', preview: $r('app.media.app_icon_preview_ink_sheets') },
  { id: 'paper-sheets', nameEn: 'Paper Sheets', nameZh: '叠纸白', group: 'classic', preview: $r('app.media.app_icon_preview_paper_sheets') },
  { id: 'origami-kettu', nameEn: 'Origami Kettu', nameZh: '折纸橙', group: 'origami', preview: $r('app.media.app_icon_preview_origami_kettu') },
  { id: 'origami-warm', nameEn: 'Origami Warm', nameZh: '折纸暖杏', group: 'origami', preview: $r('app.media.app_icon_preview_origami_warm') },
  { id: 'origami-orange', nameEn: 'Origami Orange', nameZh: '折纸白狐', group: 'origami', preview: $r('app.media.app_icon_preview_origami_orange') },
  { id: 'origami-ink', nameEn: 'Origami Ink', nameZh: '折纸墨黑', group: 'origami', preview: $r('app.media.app_icon_preview_origami_ink') },
  { id: 'origami-paper', nameEn: 'Origami Paper', nameZh: '折纸素纸', group: 'origami', preview: $r('app.media.app_icon_preview_origami_paper') },
  { id: 'origami-night', nameEn: 'Origami Night', nameZh: '折纸雪夜', group: 'origami', preview: $r('app.media.app_icon_preview_origami_night') },
  { id: 'origami-sage', nameEn: 'Origami Sage', nameZh: '折纸松青', group: 'origami', preview: $r('app.media.app_icon_preview_origami_sage') },
  { id: 'origami-indigo', nameEn: 'Origami Indigo', nameZh: '折纸靛蓝', group: 'origami', preview: $r('app.media.app_icon_preview_origami_indigo') },
  { id: 'origami-rose', nameEn: 'Origami Rose', nameZh: '折纸玫红', group: 'origami', preview: $r('app.media.app_icon_preview_origami_rose') },
  { id: 'curled-warm', nameEn: 'Curled Warm', nameZh: '卷尾暖橙', group: 'curled', preview: $r('app.media.app_icon_preview_curled_warm') },
  { id: 'curled-night', nameEn: 'Curled Night', nameZh: '卷尾夜橙', group: 'curled', preview: $r('app.media.app_icon_preview_curled_night') },
  { id: 'curled-snow', nameEn: 'Curled Snow', nameZh: '卷尾白狐', group: 'curled', preview: $r('app.media.app_icon_preview_curled_snow') },
  { id: 'curled-ink', nameEn: 'Curled Ink', nameZh: '卷尾墨狐', group: 'curled', preview: $r('app.media.app_icon_preview_curled_ink') },
];

const DEFAULT_ICON: AppIconOption = APP_ICON_CATALOG[0];

export function canChangeAppIcon(): boolean {
  return deviceInfo.sdkApiVersion >= ALTERNATE_ICONS_API;
}

/** The icon the home screen shows now, as the system says. */
export async function currentAppIcon(): Promise<AppIconOption> {
  if (!canChangeAppIcon()) return DEFAULT_ICON;
  try {
    const enabled = (await bundleManager.getAlternateIcons()).find((icon) => icon.enabled);
    return APP_ICON_CATALOG.find((option) => option.id === enabled?.iconName) ?? DEFAULT_ICON;
  } catch {
    return DEFAULT_ICON;
  }
}

/** Shows the icon on the home screen. Rejects when the system does not take it. */
export async function changeAppIcon(option: AppIconOption): Promise<void> {
  // An empty name goes back to the app's own icon.
  await bundleManager.setAlternateIcon(option.id === DEFAULT_ICON.id ? '' : option.id);
}
