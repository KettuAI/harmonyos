// Words of the pictures on the web in a reply.

import type { RemoteImageFailure } from '@kettu/kit';
import type { AppLanguage } from './Strings';

export interface WebPictureStrings {
  notShown: string;
  /** `{site}` gets what the address carries. */
  carriesKey: string;
  carriesText: string;
  tooMany: string;
  show: string;
  showOthers: string;
  showAlways: string;
  shownFromNow: string;
  undo: string;
  viewAddress: string;
  address: string;
  copyAddress: string;
  copyPictureAddress: string;
  copied: string;
  loading: string;
  cancel: string;
  offline: string;
  failed: string;
  retry: string;
  openLink: string;
  /** `{code}` is what the site answered. */
  gone: string;
  forbidden: string;
  siteError: string;
  timeout: string;
  tooLarge: string;
  unsupported: string;
  unreachable: string;
  refused: string;
  storage: string;
}

const EN: WebPictureStrings = {
  notShown: 'This picture is not shown yet',
  carriesKey: 'Its address seems to carry a key. Showing it sends the key to {site}',
  carriesText: 'Its address carries {count} characters of text. Showing it sends them to {site}',
  tooMany: 'This reply has more than {count} pictures, so the rest wait',
  show: 'Show this picture',
  showOthers: 'Show the other {count}',
  showAlways: 'Always show',
  shownFromNow: 'From now on everything is shown without asking',
  undo: 'Undo',
  viewAddress: 'View address',
  address: 'Picture address',
  copyAddress: 'Copy address',
  copyPictureAddress: 'Copy picture address',
  copied: 'Copied',
  loading: 'Loading…',
  cancel: 'Cancel',
  offline: 'Computer is offline',
  failed: 'The picture did not load',
  retry: 'Try again',
  openLink: 'Open link',
  gone: 'The picture is gone ({code})',
  forbidden: 'The site does not allow it ({code})',
  siteError: 'The site had an error ({code})',
  timeout: 'No answer after 15 seconds',
  tooLarge: 'The picture is too large',
  unsupported: 'It is not a picture Kettu can show',
  unreachable: 'The site can’t be reached',
  refused: 'The address is not on the public web',
  storage: 'It could not be saved on the computer',
};

const ZH: WebPictureStrings = {
  notShown: '这张图先没显示',
  carriesKey: '地址里像是有密钥，显示时会发给 {site}',
  carriesText: '地址里带着 {count} 个字符的内容，显示时会发给 {site}',
  tooMany: '这条回复的图片超过 {count} 张，后面的先停下',
  show: '显示这张',
  showOthers: '显示剩下 {count} 张',
  showAlways: '以后都显示',
  shownFromNow: '以后都直接显示，不再提醒',
  undo: '撤销',
  viewAddress: '查看地址',
  address: '图片地址',
  copyAddress: '复制地址',
  copyPictureAddress: '复制图片地址',
  copied: '已复制',
  loading: '正在加载…',
  cancel: '取消',
  offline: '电脑已离线',
  failed: '图片没加载出来',
  retry: '重试',
  openLink: '打开链接',
  gone: '图片已不存在（{code}）',
  forbidden: '网站不允许查看（{code}）',
  siteError: '网站出错了（{code}）',
  timeout: '等了 15 秒没有回应',
  tooLarge: '图片太大',
  unsupported: '这不是能显示的图片',
  unreachable: '连不上这个网站',
  refused: '这个地址不在公网上',
  storage: '存不到电脑的磁盘上',
};

export function webPictureStrings(language: AppLanguage): WebPictureStrings {
  return language === 'zh-CN' ? ZH : EN;
}

/** Why a picture did not come. */
export function webPictureFailure(language: AppLanguage, reason: RemoteImageFailure, status?: number): string {
  const s = webPictureStrings(language);
  if (reason === 'status') {
    if (status === undefined) return s.unreachable;
    const words = status === 404 || status === 410 ? s.gone
      : status === 401 || status === 403 ? s.forbidden : s.siteError;
    return words.replace('{code}', String(status));
  }
  if (reason === 'timeout') return s.timeout;
  if (reason === 'too_large') return s.tooLarge;
  if (reason === 'unsupported') return s.unsupported;
  if (reason === 'refused') return s.refused;
  return reason === 'storage' ? s.storage : s.unreachable;
}
