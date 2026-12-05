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

export function buildHarmonyHello(
  appVersion: string,
  osVersion: string,
  device?: DeviceDescriptor,
  account?: string
): HelloMessage {
  const hello: HelloMessage = {
    type: 'hello',
    protocol: { min: MIN_PROTOCOL_VERSION, max: PROTOCOL_VERSION },
    client: {
      kind: 'harmonyos',
      version: appVersion,
      platform: osVersion,
    },
    // Only what this client implements: incremental tool output. Declaring response-stream
    // without stream reassembly makes the host answer large requests as byte streams the
    // session layer cannot decode, and image-refs/tool-digests defer content to fetches
    // the client does not make.
    features: [TOOL_OUTPUT_APPEND_FEATURE],
  };
  if (device !== undefined) {
    hello.device = device;
  }
  if (account !== undefined && account.length > 0) {
    hello.account = account;
  }
  return hello;
}
