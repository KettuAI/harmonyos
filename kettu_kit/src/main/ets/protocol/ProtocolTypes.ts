// Kettu host-device wire protocol types (v1-v4).

export const PROTOCOL_VERSION = 4;
export const MIN_PROTOCOL_VERSION = 1;
export const RESUME_VERSION = 2;
export const PUSH_PROTOCOL_VERSION = 4;

export const IMAGE_REFS_FEATURE = 'image-refs';
export const TOOL_DIGESTS_FEATURE = 'tool-digests';
export const TOOL_OUTPUT_APPEND_FEATURE = 'tool-output-append';
export const SESSION_LIST_DELTA_FEATURE = 'session-list-delta';
export const RESPONSE_STREAM_FEATURE = 'response-stream';
export const DEVICE_LIST_WATCH_FEATURE = 'device-list-watch';
export const STANDBY_FEATURE = 'standby';
export const PUSH_FEATURE = 'push';
export const LOAD_FEATURE = 'load';
export const ACCOUNT_ATTACH_FEATURE = 'account-attach';
// Upload support is announced by the host's welcome.
export const BYTES_FEATURE = 'bytes';
export const MAX_UPLOAD_BYTES = 20 * 1024 * 1024;

export interface ProtocolRange {
  min: number;
  max: number;
}

export interface DirectAddress {
  host: string;
  port: number;
}

export interface ClientDescriptor {
  kind: 'harmonyos' | 'ios' | 'android' | 'web' | 'desktop';
  version: string;
  platform: string;
}

export interface DeviceDescriptor {
  name: string;
  model: string;
}

export interface ResumeRequest {
  token: string;
  received: number;
}

export interface HelloMessage {
  type: 'hello';
  protocol: ProtocolRange;
  client: ClientDescriptor;
  device?: DeviceDescriptor;
  features?: string[];
  resume?: ResumeRequest;
  standby?: 'keep' | 'join';
  account?: string;
}

export interface OwnRelayEndpoint {
  url: string;
  pin?: string;
}

export type HostRelayRoutePreference = 'auto' | 'own' | 'official';

export function parseHostRelayRoutePreference(value: unknown): HostRelayRoutePreference {
  if (value === 'own' || value === 'official') {
    return value;
  }
  return 'auto';
}

export interface HostRelay {
  id: string;
  urls: string[];
  pin?: string;
  own?: OwnRelayEndpoint;
}

export interface WelcomeHostInfo {
  name: string;
  platform: string;
  version: string;
}

export interface WelcomeDeviceInfo {
  id: string;
  name: string;
}

export interface WelcomeMessage {
  type: 'welcome';
  protocol: number;
  host: WelcomeHostInfo;
  features: string[];
  role: 'owner';
  device: WelcomeDeviceInfo;
  terminal: boolean;
  addresses: DirectAddress[];
  relay?: HostRelay;
  resume?: string;
  resumed?: { request: number };
  account?: string;
}

export interface AckMessage {
  type: 'ack';
  received: number;
}

export interface PaceMessage {
  type: 'pace';
  ms: number;
}

export const MAX_DEVICE_NAME = 64;

/** 智能体自定义名称最大长度（按 Unicode 码点计数，与宿主 `AGENT_NAME_CHARS` 一致）。 */
export const MAX_AGENT_NAME = 40;

function isJsWhitespaceCodePoint(cp: number): boolean {
  return (cp >= 0x09 && cp <= 0x0d) || cp === 0x20 || cp === 0xa0 || cp === 0x1680 ||
    (cp >= 0x2000 && cp <= 0x200a) || cp === 0x2028 || cp === 0x2029 || cp === 0x202f ||
    cp === 0x205f || cp === 0x3000 || cp === 0xfeff;
}

function trimJsSpace(chars: string[]): string[] {
  let start = 0;
  let end = chars.length;
  while (start < end && isJsWhitespaceCodePoint(chars[start].codePointAt(0) ?? 0)) {
    start++;
  }
  while (end > start && isJsWhitespaceCodePoint(chars[end - 1].codePointAt(0) ?? 0)) {
    end--;
  }
  return chars.slice(start, end);
}

function trimmedNonControlChars(text: string): string[] {
  const kept: string[] = [];
  for (const ch of text) {
    const cp = ch.codePointAt(0) ?? 0;
    if (cp >= 0x20 && cp !== 0x7f) {
      kept.push(ch);
    }
  }
  return trimJsSpace(kept);
}

/** Normalizes a user-typed device or host name matching iOS RemoteProtocol.normalizedDeviceName. */
export function normalizedDeviceName(text: string): string | null {
  if (text.length > 1024) return null;
  const trimmed = trimmedNonControlChars(text);
  const cut = trimJsSpace(trimmed.slice(0, MAX_DEVICE_NAME));
  if (cut.length === 0) return null;
  return cut.join('');
}

/** 校验并规整智能体名称：剔除控制字符并裁剪首尾空白，为空或超过最大字符数时返回 null（不静默截断）。 */
export function normalizedAgentName(text: string, maxLength: number = MAX_AGENT_NAME): string | null {
  const trimmed = trimmedNonControlChars(text);
  if (trimmed.length === 0 || trimmed.length > maxLength) return null;
  return trimmed.join('');
}

/** 判断智能体名称去除控制字符与首尾空白后是否超出允许的最大字符数。 */
export function isAgentNameTooLong(text: string, maxLength: number = MAX_AGENT_NAME): boolean {
  return trimmedNonControlChars(text).length > maxLength;
}

export function buildHarmonyHello(
  appVersion: string,
  osVersion: string,
  device?: DeviceDescriptor,
  account?: string,
  extraFeatures?: string[],
): HelloMessage {
  const features: string[] = [
    IMAGE_REFS_FEATURE,
    TOOL_DIGESTS_FEATURE,
    TOOL_OUTPUT_APPEND_FEATURE,
    RESPONSE_STREAM_FEATURE,
    DEVICE_LIST_WATCH_FEATURE,
  ];
  if (extraFeatures !== undefined) {
    for (let i = 0; i < extraFeatures.length; i++) {
      const feature = extraFeatures[i];
      if (feature.length > 0 && !features.includes(feature)) {
        features.push(feature);
      }
    }
  }
  const hello: HelloMessage = {
    type: 'hello',
    protocol: { min: MIN_PROTOCOL_VERSION, max: PROTOCOL_VERSION },
    client: {
      kind: 'harmonyos',
      version: appVersion,
      platform: osVersion,
    },
    features,
  };
  if (device !== undefined) {
    hello.device = device;
  }
  if (account !== undefined && account.length > 0) {
    hello.account = account;
  }
  return hello;
}
