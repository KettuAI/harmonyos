// Bilingual EN / zh-CN copy for Interactive Terminals, Surfaces, KeyBar, TerminalLock,
// and Live Mobile Device Streaming.

import type { AppLanguage } from './Strings';

export interface TerminalDevicesCopy {
  terminalsAndDevices: string;
  newTerminal: string;
  terminalTurnedOff: string;
  terminalLocked: string;
  terminalLockedHint: string;
  unlock: string;
  takeOver: string;
  handBack: string;
  stopAgent: string;
  restart: string;
  rename: string;
  killTerminal: string;
  killConfirmTitle: string;
  killConfirmHint: string;
  agentUsingTerminal: string;
  takeOverToType: string;
  youHaveTerminal: string;
  agentWaiting: string;
  passwordPrompt: string;
  passwordHint: string;
  stoppedUnexpectedly: string;
  exitedWithCode: string;
  sendCommandPlaceholder: string;
  // Devices
  devicesTitle: string;
  allowedDevices: string;
  noAllowedDevices: string;
  forgetDevice: string;
  waitingForScreen: string;
  streamStopped: string;
  tryAgain: string;
  startingDevice: string;
  deviceUnavailable: string;
  deviceShutdown: string;
  startDevice: string;
  screenshot: string;
  screenshotSaved: string;
  typeOnDevice: string;
  hideKeyboard: string;
  hardwareKeys: string;
  appearanceLight: string;
  appearanceDark: string;
  disconnect: string;
  shutDown: string;
  beforeUsingDevice: string;
  agentUsingDevice: string;
  touchToTakeOver: string;
  youTookOverDevice: string;
  sendTextPlaceholder: string;
  cancel: string;
  save: string;
}

const EN: TerminalDevicesCopy = {
  terminalsAndDevices: 'Terminals & devices',
  newTerminal: 'New terminal',
  terminalTurnedOff: 'Terminal access was turned off on this computer.',
  terminalLocked: 'Terminal locked',
  terminalLockedHint: 'You were away for more than 5 minutes. The shells kept running on the computer.',
  unlock: 'Unlock',
  takeOver: 'Take over',
  handBack: 'Hand back',
  stopAgent: 'Stop agent',
  restart: 'Restart',
  rename: 'Rename',
  killTerminal: 'Close terminal',
  killConfirmTitle: 'End this terminal?',
  killConfirmHint: 'A command is still running inside this terminal.',
  agentUsingTerminal: 'Agent is using this terminal',
  takeOverToType: 'Take over to type here',
  youHaveTerminal: 'You have this terminal',
  agentWaiting: 'Agent is waiting',
  passwordPrompt: 'Type the password here and press Enter',
  passwordHint: 'It stays hidden as you type, and the agent cannot see it.',
  stoppedUnexpectedly: 'Terminal stopped unexpectedly',
  exitedWithCode: 'Exited with code',
  sendCommandPlaceholder: 'Type command or keys…',
  devicesTitle: 'Devices',
  allowedDevices: 'Allowed mobile devices',
  noAllowedDevices: 'No always-allowed mobile devices yet.',
  forgetDevice: 'Remove',
  waitingForScreen: 'Waiting for the screen…',
  streamStopped: 'The stream stopped.',
  tryAgain: 'Try again',
  startingDevice: 'Starting device…',
  deviceUnavailable: "This device isn't connected.",
  deviceShutdown: 'This device is shut down.',
  startDevice: 'Start device',
  screenshot: 'Screenshot',
  screenshotSaved: 'Screenshot captured',
  typeOnDevice: 'Type on device',
  hideKeyboard: 'Hide keyboard',
  hardwareKeys: 'Hardware keys',
  appearanceLight: 'Light mode',
  appearanceDark: 'Dark mode',
  disconnect: 'Disconnect',
  shutDown: 'Shut down',
  beforeUsingDevice: 'Before this device can be used',
  agentUsingDevice: 'Agent is using this device',
  touchToTakeOver: 'Touch the screen to take over',
  youTookOverDevice: 'You took over this device',
  sendTextPlaceholder: 'Type text to send to device…',
  cancel: 'Cancel',
  save: 'Save',
};

const ZH: TerminalDevicesCopy = {
  terminalsAndDevices: '终端与设备',
  newTerminal: '新建终端',
  terminalTurnedOff: '此电脑已关闭终端访问权限。',
  terminalLocked: '终端已锁定',
  terminalLockedHint: '你已离开超过 5 分钟。电脑上的 Shell 仍在继续运行。',
  unlock: '解锁',
  takeOver: '接管',
  handBack: '交还给智能体',
  stopAgent: '停止智能体',
  restart: '重启',
  rename: '重命名',
  killTerminal: '关闭终端',
  killConfirmTitle: '结束此终端？',
  killConfirmHint: '此终端里仍有命令正在运行。',
  agentUsingTerminal: '智能体正在使用此终端',
  takeOverToType: '接管后即可在此输入',
  youHaveTerminal: '你已接管此终端',
  agentWaiting: '智能体正在等待交还',
  passwordPrompt: '在此输入密码并按回车',
  passwordHint: '输入内容会保持隐藏，智能体无法看到。',
  stoppedUnexpectedly: '终端意外停止',
  exitedWithCode: '已退出，退出码',
  sendCommandPlaceholder: '输入命令或按键…',
  devicesTitle: '移动设备',
  allowedDevices: '已允许的移动设备',
  noAllowedDevices: '还没有设为始终允许的移动设备。',
  forgetDevice: '移除',
  waitingForScreen: '正在等待画面…',
  streamStopped: '画面流已停止。',
  tryAgain: '重试',
  startingDevice: '正在启动设备…',
  deviceUnavailable: '此设备未连接。',
  deviceShutdown: '此设备已关机。',
  startDevice: '启动设备',
  screenshot: '截屏',
  screenshotSaved: '已保存设备截屏',
  typeOnDevice: '输入文字',
  hideKeyboard: '隐藏输入栏',
  hardwareKeys: '硬件按键',
  appearanceLight: '浅色外观',
  appearanceDark: '深色外观',
  disconnect: '断开连接',
  shutDown: '关机',
  beforeUsingDevice: '使用此设备前需先完成以下项',
  agentUsingDevice: '智能体正在操作此设备',
  touchToTakeOver: '触摸屏幕即可接管控制',
  youTookOverDevice: '你已接管此设备',
  sendTextPlaceholder: '输入要发送到设备的文字…',
  cancel: '取消',
  save: '保存',
};

export function terminalDevicesCopy(language: AppLanguage): TerminalDevicesCopy {
  return language === 'zh-CN' ? ZH : EN;
}
