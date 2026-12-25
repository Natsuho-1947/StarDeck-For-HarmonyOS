import { webSocket } from '@kit.NetworkKit';
import { BusinessError } from '@kit.BasicServicesKit';
import { hilog } from '@kit.PerformanceAnalysisKit';
import {
  ActionResultMessage,
  BaseMessage,
  HelloMessage,
  TelemetryFrame
} from '../models/TelemetryModels';

const DOMAIN: number = 0x0001;
const TAG: string = 'TelemetryClient';

export interface TelemetryCallbacks {
  onStatusChange: (status: string, detail: string) => void;
  onHello: (hello: HelloMessage) => void;
  onTelemetry: (frame: TelemetryFrame) => void;
  onActionResult: (result: ActionResultMessage) => void;
}

interface TriggerActionCommand {
  type: string;
  reqId: string;
  actionId: string;
  holdMs: number;
}

interface SetPowerBoolCommand {
  type: string;
  reqId: string;
  key: string;
  value: boolean;
}

interface SetPipCommand {
  type: string;
  reqId: string;
  poolId: string;
  target: number;
}

export class TelemetryClient {
  private ws: webSocket.WebSocket | null = null;
  private callbacks: TelemetryCallbacks;
  private reqCounter: number = 0;

  constructor(callbacks: TelemetryCallbacks) {
    this.callbacks = callbacks;
  }

  private formatError(err: BusinessError | undefined, fallback: string): string {
    if (!err) {
      return fallback;
    }
    const codePart: string = err.code !== undefined ? `[${err.code}] ` : '';
    const msgPart: string = err.message && err.message.length > 0 ? err.message : fallback;
    return `${codePart}${msgPart}`;
  }

  connect(url: string): void {
    const cleanUrl: string = url.trim();
    this.disconnect();
    if (!cleanUrl.startsWith('ws://') && !cleanUrl.startsWith('wss://')) {
      this.callbacks.onStatusChange('ERROR', 'URL must start with ws:// or wss://');
      return;
    }
    this.callbacks.onStatusChange('CONNECTING', cleanUrl);

    const socket = webSocket.createWebSocket();
    this.ws = socket;

    socket.on('open', (err: BusinessError) => {
      if (this.ws !== socket) {
        return;
      }
      if (err) {
        this.callbacks.onStatusChange('ERROR', this.formatError(err, 'open_failed'));
        return;
      }
      this.callbacks.onStatusChange('CONNECTED', cleanUrl);
    });

    socket.on('message', (err: BusinessError, value: string | ArrayBuffer) => {
      if (this.ws !== socket || err || typeof value !== 'string') {
        return;
      }
      this.handleMessage(value);
    });

    socket.on('close', () => {
      if (this.ws !== socket) {
        return;
      }
      this.ws = null;
      this.callbacks.onStatusChange('DISCONNECTED', 'closed');
    });

    socket.on('error', (err: BusinessError) => {
      if (this.ws !== socket) {
        return;
      }
      hilog.warn(DOMAIN, TAG, 'WebSocket error: %{public}s', JSON.stringify(err));
      this.callbacks.onStatusChange('ERROR', this.formatError(err, 'socket_error'));
    });

    socket.connect(cleanUrl, (err: BusinessError) => {
      if (this.ws !== socket) {
        return;
      }
      if (err) {
        hilog.error(DOMAIN, TAG, 'WebSocket connect failed: %{public}s', JSON.stringify(err));
        this.callbacks.onStatusChange('ERROR', this.formatError(err, 'connect_failed'));
      }
    });
  }

  disconnect(): void {
    if (this.ws) {
      try {
        this.ws.close();
      } catch (err) {
        hilog.warn(DOMAIN, TAG, 'WebSocket close ignored');
      }
      this.ws = null;
    }
    this.callbacks.onStatusChange('DISCONNECTED', 'idle');
  }

  triggerAction(actionId: string, holdMs: number = 0): void {
    this.reqCounter += 1;
    const cmd: TriggerActionCommand = {
      type: 'trigger_action',
      reqId: `req-${this.reqCounter}`,
      actionId: actionId,
      holdMs: holdMs
    };
    this.sendRaw(JSON.stringify(cmd));
  }

  setPowerBool(key: string, value: boolean): void {
    this.reqCounter += 1;
    const cmd: SetPowerBoolCommand = {
      type: 'set_power_bool',
      reqId: `req-${this.reqCounter}`,
      key: key,
      value: value
    };
    this.sendRaw(JSON.stringify(cmd));
  }

  setPip(poolId: string, target: number): void {
    this.reqCounter += 1;
    const cmd: SetPipCommand = {
      type: 'set_pip',
      reqId: `req-${this.reqCounter}`,
      poolId: poolId,
      target: target
    };
    this.sendRaw(JSON.stringify(cmd));
  }

  private sendRaw(payload: string): void {
    if (!this.ws) {
      return;
    }
    this.ws.send(payload, (err: BusinessError) => {
      if (err) {
        hilog.warn(DOMAIN, TAG, 'Send failed: %{public}s', JSON.stringify(err));
      }
    });
  }

  private handleMessage(raw: string): void {
    try {
      const base = JSON.parse(raw) as BaseMessage;
      if (base.type === 'hello') {
        const hello = JSON.parse(raw) as HelloMessage;
        this.callbacks.onHello(hello);
      } else if (base.type === 'telemetry') {
        const frame = JSON.parse(raw) as TelemetryFrame;
        this.callbacks.onTelemetry(frame);
      } else if (base.type === 'action_result') {
        const result = JSON.parse(raw) as ActionResultMessage;
        this.callbacks.onActionResult(result);
      }
    } catch (err) {
      hilog.warn(DOMAIN, TAG, 'Failed to parse telemetry message');
    }
  }
}
