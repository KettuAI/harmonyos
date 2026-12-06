// Bilingual EN / zh-CN copy for Artifacts Viewer, Collaboration Comments, Version History,
// Export, Share, Consents / Page Permissions, and Recently Deleted.

import type { AppLanguage } from './Strings';

export interface ArtifactCopy {
  comments: string;
  noComments: string;
  addCommentPlaceholder: string;
  reply: string;
  replyPlaceholder: string;
  markResolved: string;
  reopen: string;
  sentToAgent: string;
  showResolved: string;
  hideResolved: string;
  sendOpenTo: string;
  send: string;
  versionHistory: string;
  latestTag: string;
  restoreVersion: string;
  restoreVersionNote: string;
  tapVersionHint: string;
  youLabel: string;
  desktopView: string;
  exportWord: string;
  exportMarkdown: string;
  exportPowerPoint: string;
  exportPdf: string;
  share: string;
  published: string;
  publish: string;
  unpublish: string;
  updatePublished: string;
  accessPrivate: string;
  accessCode: string;
  accessPublic: string;
  newCode: string;
  copyLink: string;
  openInBrowser: string;
  moveToTrash: string;
  restore: string;
  recentlyDeleted: string;
  trashFooter: string;
  deletedNotice: string;
  emptyCanvas: string;
  emptyCanvasHint: string;
  focusMode: string;
  canvasMode: string;
  presenterNotes: string;
  fitPage: string;
  pagePermissions: string;
  noPagePermissions: string;
  noPagePermissionsHint: string;
  revoke: string;
  readFilesCap: string;
  askAgentCap: string;
  allow: string;
  dontAllow: string;
  searchByTitle: string;
  createDocPrompt: string;
  createSlidesPrompt: string;
  createPagePrompt: string;
  createCanvasPrompt: string;
  noArtifactsYet: string;
  newSession: string;
  exportSaved: string;
  exportFailed: string;
  conflictRestore: string;
}

const EN: ArtifactCopy = {
  comments: 'Comments',
  noComments: 'No comments yet. Leave one on the page, and send it to an agent when you are ready.',
  addCommentPlaceholder: 'Add a comment on this page…',
  reply: 'Reply',
  replyPlaceholder: 'Write a reply…',
  markResolved: 'Mark resolved',
  reopen: 'Reopen',
  sentToAgent: 'Sent to the agent',
  showResolved: 'Show resolved',
  hideResolved: 'Hide resolved',
  sendOpenTo: 'Send open comments to',
  send: 'Send',
  versionHistory: 'Version history',
  latestTag: 'Latest',
  restoreVersion: 'Restore this version',
  restoreVersionNote: 'Restoring writes this version again as the latest version. History is never rewritten.',
  tapVersionHint: 'Tap a version to preview it above.',
  youLabel: 'You',
  desktopView: 'Desktop view',
  exportWord: 'Export as Word (.docx)…',
  exportMarkdown: 'Export as Markdown (.md)…',
  exportPowerPoint: 'Export as PowerPoint (.pptx)…',
  exportPdf: 'Export as PDF…',
  share: 'Share',
  published: 'Published',
  publish: 'Publish',
  unpublish: 'Unpublish',
  updatePublished: 'Update published version',
  accessPrivate: 'Private',
  accessCode: 'Access code',
  accessPublic: 'Public',
  newCode: 'New code',
  copyLink: 'Copy link',
  openInBrowser: 'Open in browser',
  moveToTrash: 'Move to Recently deleted',
  restore: 'Restore',
  recentlyDeleted: 'Recently deleted',
  trashFooter: 'Deleted artifacts stay here for 30 days, then they and every version of them are removed for good.',
  deletedNotice: 'In Recently deleted',
  emptyCanvas: 'This canvas has no frames yet',
  emptyCanvasHint: 'Ask an agent in a session to draw one.',
  focusMode: 'Focus',
  canvasMode: 'Canvas',
  presenterNotes: 'Presenter notes',
  fitPage: 'Fit',
  pagePermissions: 'Artifacts',
  noPagePermissions: 'No page permissions',
  noPagePermissionsHint: 'When a page asks to read project files or ask your agent and you allow it, it shows here.',
  revoke: 'Revoke',
  readFilesCap: 'Read files',
  askAgentCap: 'Ask agent',
  allow: 'Allow',
  dontAllow: "Don't allow",
  searchByTitle: 'Filter by title',
  createDocPrompt: 'Make a document artifact: ',
  createSlidesPrompt: 'Make a slides artifact: ',
  createPagePrompt: 'Make a web page artifact: ',
  createCanvasPrompt: 'Make a canvas artifact: ',
  noArtifactsYet: 'No artifacts yet',
  newSession: 'New session',
  exportSaved: 'Export saved to cache',
  exportFailed: 'Could not export artifact',
  conflictRestore: 'A newer version was written first. Refresh and try again.',
};

const ZH: ArtifactCopy = {
  comments: '批注',
  noComments: '还没有批注。在页面上留言后，可一键发给智能体修改。',
  addCommentPlaceholder: '为此页面添加批注…',
  reply: '回复',
  replyPlaceholder: '写一条回复…',
  markResolved: '标为已解决',
  reopen: '重新打开',
  sentToAgent: '已发送给智能体',
  showResolved: '显示已解决',
  hideResolved: '隐藏已解决',
  sendOpenTo: '将未解决批注发送给',
  send: '发送',
  versionHistory: '版本历史',
  latestTag: '最新',
  restoreVersion: '恢复此版本',
  restoreVersionNote: '恢复会将此版本另存为最新版本号，历史记录不会被覆盖。',
  tapVersionHint: '点击任意版本可在上方预览。',
  youLabel: '你',
  desktopView: '桌面视图',
  exportWord: '导出为 Word (.docx)…',
  exportMarkdown: '导出为 Markdown (.md)…',
  exportPowerPoint: '导出为 PowerPoint (.pptx)…',
  exportPdf: '导出为 PDF…',
  share: '分享',
  published: '已发布',
  publish: '发布',
  unpublish: '取消发布',
  updatePublished: '更新到最新版本',
  accessPrivate: '仅自己可见',
  accessCode: '访问码',
  accessPublic: '公开',
  newCode: '更换访问码',
  copyLink: '复制链接',
  openInBrowser: '在浏览器中打开',
  moveToTrash: '移至最近删除',
  restore: '恢复',
  recentlyDeleted: '最近删除',
  trashFooter: '已删除的产物会在此保留 30 天，之后连同所有历史版本一并永久清除。',
  deletedNotice: '在最近删除中',
  emptyCanvas: '此画布还没有画面',
  emptyCanvasHint: '可以在会话中让智能体绘制页面。',
  focusMode: '聚焦',
  canvasMode: '画布',
  presenterNotes: '演讲者备注',
  fitPage: '适应',
  pagePermissions: '产物权限',
  noPagePermissions: '暂无页面权限',
  noPagePermissionsHint: '当交互页面请求读取项目文件或向智能体提问并获你允许后，会显示在这里。',
  revoke: '撤销',
  readFilesCap: '读取文件',
  askAgentCap: '询问智能体',
  allow: '允许',
  dontAllow: '不允许',
  searchByTitle: '按标题筛选',
  createDocPrompt: '制作一个文档产物：',
  createSlidesPrompt: '制作一个幻灯片产物：',
  createPagePrompt: '制作一个交互网页产物：',
  createCanvasPrompt: '制作一个多页画布产物：',
  noArtifactsYet: '暂无产物',
  newSession: '新建会话',
  exportSaved: '已导出并保存',
  exportFailed: '导出失败',
  conflictRestore: '已有更新版本写入，请刷新后重试。',
};

export function artifactCopy(language: AppLanguage): ArtifactCopy {
  return language === 'zh-CN' ? ZH : EN;
}
