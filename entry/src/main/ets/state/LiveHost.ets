import { asset } from '@kit.AssetStoreKit';
import { BusinessError } from '@kit.BasicServicesKit';
import {
  currentCryptoPrimitives, decodeBase64Url, HostConnection, HarmonyChannelCompression,
  HarmonyTransportDialer, LiveHostCallbacks, LiveHostOptions, PairedHost, parsePairingLink,
  registerHarmonyCrypto, utf8Decode, utf8Encode, X25519KeyPair,
} from '@kettu/kit';

export { LiveHostCallbacks, LiveHostOptions, PairedHost } from '@kettu/kit';

const HOST_ASSET_GROUP = 'kettu.paired-host.v1';

function assetQuery(id?: string): asset.AssetMap {
  const query: asset.AssetMap = new Map();
  query.set(asset.Tag.DATA_LABEL_NORMAL_1, utf8Encode(HOST_ASSET_GROUP));
  if (id !== undefined) query.set(asset.Tag.ALIAS, utf8Encode(`kettu.host.${id}`));
  return query;
}

/** Native host service. Credentials are retained in the OS Asset Store after approval. */
export class LiveHost {
  private connection: HostConnection | null = null;
  private generation: number = 0;
  private busy: boolean = false;
  private readonly options: LiveHostOptions;
  private readonly callbacks: LiveHostCallbacks;

  constructor(options: LiveHostOptions, callbacks: LiveHostCallbacks) {
    this.options = options;
    this.callbacks = callbacks;
    registerHarmonyCrypto();
  }

  static async loadPairedHosts(): Promise<PairedHost[]> {
    const query = assetQuery();
    query.set(asset.Tag.RETURN_TYPE, asset.ReturnType.ATTRIBUTES);
    let rows: asset.AssetMap[];
    try {
      rows = await asset.query(query);
    } catch (error) {
      if ((error as BusinessError).code === asset.ErrorCode.NOT_FOUND) return [];
      throw error as Error;
    }
    const hosts: PairedHost[] = [];
    for (const row of rows) {
      const data = row.get(asset.Tag.DATA_LABEL_NORMAL_2) as Uint8Array;
      const host = JSON.parse(utf8Decode(data)) as PairedHost;
      if (typeof host.hostKey !== 'string' || decodeBase64Url(host.hostKey)?.length !== 32 ||
        host.id !== host.hostKey || !Array.isArray(host.addresses)) {
        throw new Error('Stored host metadata is invalid');
      }
      hosts.push(host);
    }
    return hosts;
  }

  static async forgetHost(id: string): Promise<void> {
    try {
      await asset.remove(assetQuery(id));
    } catch (error) {
      if ((error as BusinessError).code !== asset.ErrorCode.NOT_FOUND) throw error as Error;
    }
  }

  async pair(link: string): Promise<PairedHost> {
    const payload = parsePairingLink(link);
    if (payload === null) throw new Error('Invalid pairing link');
    const generation = this.begin();
    try {
      const key = await currentCryptoPrimitives().generateX25519KeyPair();
      const connection = this.createConnection(generation);
      const host = await connection.pair(payload, key);
      this.checkActive(generation);
      const attributes = assetQuery(host.id);
      attributes.set(asset.Tag.SECRET, key.privateKey);
      attributes.set(asset.Tag.DATA_LABEL_NORMAL_2, utf8Encode(JSON.stringify(host)));
      attributes.set(asset.Tag.ACCESSIBILITY, asset.Accessibility.DEVICE_FIRST_UNLOCKED);
      attributes.set(asset.Tag.SYNC_TYPE, asset.SyncType.NEVER);
      attributes.set(asset.Tag.CONFLICT_RESOLUTION, asset.ConflictResolution.OVERWRITE);
      await asset.add(attributes);
      this.checkActive(generation);
      return host;
    } catch (error) {
      this.fail(generation, error as Error);
      throw error as Error;
    }
  }

  async connect(host: PairedHost): Promise<PairedHost> {
    const generation = this.begin();
    try {
      const query = assetQuery(host.id);
      query.set(asset.Tag.RETURN_TYPE, asset.ReturnType.ALL);
      const rows = await asset.query(query);
      if (rows.length !== 1) throw new Error('Paired host credentials are unavailable');
      const privateKey = rows[0].get(asset.Tag.SECRET) as Uint8Array;
      const key: X25519KeyPair = await currentCryptoPrimitives().importX25519KeyPair(privateKey);
      const result = await this.createConnection(generation).connect(host, key);
      this.checkActive(generation);
      const attributes: asset.AssetMap = new Map();
      attributes.set(asset.Tag.DATA_LABEL_NORMAL_2, utf8Encode(JSON.stringify(result)));
      await asset.update(assetQuery(host.id), attributes);
      this.checkActive(generation);
      return result;
    } catch (error) {
      this.fail(generation, error as Error);
      throw error as Error;
    }
  }

  confirmPairing(matches: boolean): void {
    if (this.connection === null) throw new Error('Pairing has not started');
    this.connection.confirmPairing(matches);
  }

  async send(rawJson: string): Promise<void> {
    if (this.connection === null) throw new Error('Host is not connected');
    await this.connection.send(rawJson);
  }

  disconnect(): void {
    this.generation++;
    this.busy = false;
    const connection = this.connection;
    this.connection = null;
    connection?.disconnect();
  }

  private begin(): number {
    if (this.busy) throw new Error('Host connection is already active');
    this.busy = true;
    return ++this.generation;
  }

  private checkActive(generation: number): void {
    if (this.generation !== generation || !this.busy) throw new Error('Connection cancelled');
  }

  private createConnection(generation: number): HostConnection {
    this.checkActive(generation);
    const callbacks: LiveHostCallbacks = {
      onReceive: (json: string): void => this.callbacks.onReceive(json),
      onVerificationCode: (code: string): void => this.callbacks.onVerificationCode(code),
      onDisconnect: (error: Error): void => {
        if (this.generation === generation) {
          this.busy = false;
          this.callbacks.onDisconnect(error);
        }
      },
    };
    const connection = new HostConnection(new HarmonyTransportDialer(), this.options, callbacks,
      new HarmonyChannelCompression());
    this.connection = connection;
    return connection;
  }

  private fail(generation: number, error: Error): void {
    if (this.generation === generation) {
      this.busy = false;
      this.connection?.disconnect(error);
    }
  }
}
