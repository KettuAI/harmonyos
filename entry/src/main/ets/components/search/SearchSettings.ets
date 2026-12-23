// The settings pages Search can find: this device's own, and what each computer's page leads to.
// No computer lists its settings, so the app keeps this index of what it draws.

import type { HostSummary } from '@kettu/kit';
import type { AppStore } from '../../state/AppStore';
import { hostAdminStrings } from '../../theme/HostAdminStrings';
import { providersThemesStrings } from '../../theme/ProvidersThemesStrings';
import type { AppLanguage } from '../../theme/Strings';
import type { HostManageDestination } from '../../pages/HostViewPage';
import type { YouSubPage } from '../../pages/SettingsPage';

export class SettingEntry {
  id: string = '';
  title: string = '';
  /** What it is about, or the computer it belongs to. */
  detail: string = '';
  icon: string = '';
  /** This device's page, when it belongs to no computer. */
  page: YouSubPage = 'none';
  host: HostSummary | undefined = undefined;
  /** The computer's section; none opens the computer itself. */
  section: HostManageDestination | undefined = undefined;
}

type OwnRow = [YouSubPage, string, string, string, string, string];

// page, icon, English and Chinese title, English and Chinese detail
const OWN: OwnRow[] = [
  ['none', 'user', 'You', '你', 'Account, computers, this device and the connection', '账号、电脑、这台设备和连接'],
  ['account', 'user', 'Account', '账号', 'Your Kettu account, its plan and where it is signed in',
    '你的 Kettu 账号、套餐和登录的设备'],
  ['notifications', 'bell', 'Notifications', '通知', 'What Kettu tells you about, and how', 'Kettu 通知你什么，以及怎么通知'],
  ['security', 'lock', 'App lock', '应用锁', 'Biometrics, passcode and when Kettu locks', '生物识别、密码和何时锁定'],
  ['input', 'keyboard', 'Input', '输入', 'Return key and sending while a turn runs', '回车键发送与运行中发送方式'],
  ['appearance', 'appearance', 'Appearance', '外观', 'Theme, color mode and text size', '主题、外观模式与文字大小'],
  ['themeLibrary', 'paint', 'Theme library', '主题库', 'Themes and fonts to install', '可安装的主题和字体'],
  ['appIcon', 'apps', 'App icon', 'App 图标', 'Kettu’s icon on the home screen', '桌面上的 Kettu 图标'],
  ['language', 'language', 'Language', '语言', 'The language Kettu speaks', 'Kettu 使用的语言'],
  ['storage', 'database', 'Storage', '存储', 'What this device keeps, and clearing it', '这台设备保留了什么，以及清除'],
  ['connection', 'relay', 'Relay', '中继', 'Reach your computers from any network, or keep to your own',
    '从任何网络连到你的电脑，或只用你自己的网络'],
  ['help', 'help', 'Help', '帮助', 'Docs, reporting a problem and GitHub', '文档、报告问题和 GitHub'],
  ['report', 'bug', 'Report a problem', '报告问题', 'Send what went wrong to the Kettu team', '把出错的情况发给 Kettu 团队'],
  ['whatsNew', 'sparkles', 'What’s new', '新功能', 'What each version of the app brought', '每个版本带来了什么'],
  ['about', 'info', 'About Kettu', '关于 Kettu', 'The version, the source and privacy', '版本、源代码和隐私'],
];

interface HostSection {
  section: HostManageDestination | undefined;
  icon: string;
  title: string;
}

function hostSections(lang: AppLanguage): HostSection[] {
  const zh = lang === 'zh-CN';
  const admin = hostAdminStrings(lang);
  const more = providersThemesStrings(lang);
  return [
    { section: undefined, icon: 'settings', title: zh ? '电脑设置' : 'Computer settings' },
    { section: 'general', icon: 'sliders', title: admin.hostManageGeneral },
    { section: 'agents', icon: 'bot', title: admin.hostManageAgents },
    { section: 'providers', icon: 'plug', title: more.providersTitle },
    { section: 'remote', icon: 'activity', title: admin.hostManageRemote },
    { section: 'remoteAccess', icon: 'shield', title: more.remoteAccessTitle },
    { section: 'ownRelay', icon: 'relay', title: admin.hostManageOwnRelay },
    { section: 'notifications', icon: 'bell', title: admin.hostManageNotifications },
    { section: 'updates', icon: 'download', title: admin.hostManageUpdates },
    { section: 'report', icon: 'bug', title: zh ? '报告问题' : 'Report a problem' },
    { section: 'memory', icon: 'brain', title: admin.hostManageMemory },
    { section: 'ssh', icon: 'server', title: more.sshTitle },
    { section: 'sync', icon: 'cloud', title: more.syncTitle },
    { section: 'harnesses', icon: 'wrench', title: admin.hostManageHarnesses },
    { section: 'computerUse', icon: 'computer', title: admin.hostManageComputerUse },
    { section: 'sharing', icon: 'globe', title: admin.hostManageSharing },
    { section: 'plugins', icon: 'apps', title: admin.hostManagePlugins },
    { section: 'artifactsPermissions', icon: 'lock', title: zh ? '产物页面权限' : 'Page permissions' },
    { section: 'mobileDevices', icon: 'phone', title: zh ? '移动设备' : 'Mobile devices' },
    { section: 'archived', icon: 'archive-box', title: admin.hostManageArchived },
    { section: 'diagnostics', icon: 'bug', title: admin.hostManageDiagnostics },
  ];
}

export function settingEntries(lang: AppLanguage, hosts: HostSummary[]): SettingEntry[] {
  const zh = lang === 'zh-CN';
  const out: SettingEntry[] = OWN.map((row: OwnRow): SettingEntry => {
    const entry = new SettingEntry();
    entry.id = row[0];
    entry.page = row[0];
    entry.icon = row[1];
    entry.title = zh ? row[3] : row[2];
    entry.detail = zh ? row[5] : row[4];
    return entry;
  });
  const sections = hostSections(lang);
  for (const host of hosts) {
    for (const part of sections) {
      const entry = new SettingEntry();
      entry.id = part.section ?? 'settings';
      entry.title = part.title;
      entry.detail = host.name;
      entry.icon = part.icon;
      entry.host = host;
      entry.section = part.section;
      out.push(entry);
    }
  }
  return out;
}
