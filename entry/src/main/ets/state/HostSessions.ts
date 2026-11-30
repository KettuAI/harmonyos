import { LiveSessions } from './LiveSessions';
import type { LiveSessionRequest, LiveSessionUpdate } from './LiveSessions';

interface PendingCall {
  resolve(update: LiveSessionUpdate): void;
  reject(error: Error): void;
  timer: ReturnType<typeof setTimeout>;
}

export class HostSessions {
  readonly wire: LiveSessions;
  private calls = new Map<number, PendingCall>();

  private readonly send: (message: string) => Promise<void>;
  private readonly publish: (update: LiveSessionUpdate) => void;

  constructor(hostId: string, hostName: string, send: (message: string) => Promise<void>,
    publish: (update: LiveSessionUpdate) => void) {
    this.send = send;
    this.publish = publish;
    this.wire = new LiveSessions(hostId, hostName);
  }

  call(request: LiveSessionRequest): Promise<LiveSessionUpdate> {
    return new Promise((resolve, reject) => {
      const timer = setTimeout(() => this.fail(request.id), 30000);
      this.calls.set(request.id, { resolve, reject, timer });
      void this.send(JSON.stringify(request)).catch(() => this.fail(request.id));
    });
  }

  receive(raw: string): void {
    const update = this.wire.receive(raw);
    if (update === null) return;
    const id = update.ack?.requestId ?? update.error?.requestId;
    if (id !== undefined) {
      const call = this.calls.get(id);
      if (!call) return;
      clearTimeout(call.timer);
      this.calls.delete(id);
      if (update.error) call.reject(new Error('Host request failed'));
      else call.resolve(update);
    }
    this.publish(update);
  }

  private fail(id: number): void {
    const call = this.calls.get(id);
    if (!call) return;
    this.wire.failRequest(id, 'Transport failure');
    clearTimeout(call.timer);
    this.calls.delete(id);
    call.reject(new Error('Host request was not confirmed'));
  }

  close(): void {
    for (const id of this.calls.keys()) this.fail(id);
    this.wire.reset();
  }
}
