// The words of Search.

import type { AppLanguage } from './Strings';

export interface SearchWords {
  search: string;
  cancel: string;
  clear: string;
  clearText: string;
  remove: string;
  all: string;
  allCount: string;
  bots: string;
  sessions: string;
  projects: string;
  library: string;
  settings: string;
  recent: string;
  recentSearches: string;
  none: string;
  offline: string;
  older: string;
  failed: string;
  indexing: string;
  routine: string;
  noProject: string;
  yesterday: string;
  thisPhone: string;
  page: string;
  document: string;
  slides: string;
  sheet: string;
  canvas: string;
}

const EN: SearchWords = {
  search: 'Search',
  cancel: 'Cancel',
  clear: 'Clear',
  clearText: 'Clear text',
  remove: 'Remove',
  all: 'All',
  allCount: 'All {n}',
  bots: 'Bots',
  sessions: 'Sessions',
  projects: 'Projects',
  library: 'Library',
  settings: 'Settings',
  recent: 'Recent',
  recentSearches: 'Recent searches',
  none: 'No results for “{n}”',
  offline: '{n} is offline and was not searched.',
  older: '{n} needs a newer Kettu before its conversations can be searched.',
  failed: '{n} could not be searched. Tap to try again.',
  indexing: 'A computer is still indexing its conversations, so more may turn up later.',
  routine: 'Routine · {n}',
  noProject: 'No project',
  yesterday: 'Yesterday',
  thisPhone: 'This device',
  page: 'Page',
  document: 'Document',
  slides: 'Slides',
  sheet: 'Sheet',
  canvas: 'Canvas',
};

const ZH: SearchWords = {
  search: '搜索',
  cancel: '取消',
  clear: '清除',
  clearText: '清除文字',
  remove: '移除',
  all: '全部',
  allCount: '全部 {n}',
  bots: 'Bot',
  sessions: '会话',
  projects: '项目',
  library: '资料库',
  settings: '设置',
  recent: '最近',
  recentSearches: '最近搜索',
  none: '没有找到“{n}”',
  offline: '{n} 离线，未搜索。',
  older: '{n} 上的 Kettu 版本较旧，没有搜索对话内容。',
  failed: '{n} 没能搜索，轻点重试。',
  indexing: '有电脑还在为对话建立索引，稍后可能会找到更多。',
  routine: '定时任务 · {n}',
  noProject: '无项目',
  yesterday: '昨天',
  thisPhone: '这台设备',
  page: '页面',
  document: '文档',
  slides: '幻灯片',
  sheet: '表格',
  canvas: '画布',
};

export function searchWordsFor(lang: AppLanguage): SearchWords {
  return lang === 'zh-CN' ? ZH : EN;
}
