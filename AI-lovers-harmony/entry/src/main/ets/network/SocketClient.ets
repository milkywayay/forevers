import { webSocket } from '@kit.NetworkKit';
import { ApiConfig } from '../common/ApiConfig';
import { Prefs } from '../common/Prefs';

export type SocketPayload = Record<string, Object | string | number | boolean | undefined>;
export type SocketHandler = (payload: SocketPayload) => void;

/**
 * Engine.IO / Socket.IO 简易客户端。
 * 接口：connect / disconnect / on / off / emit
 */
export class SocketClient {
  private socket?: webSocket.WebSocket;
  private handlers: Map<string, SocketHandler[]> = new Map();
  private connected: boolean = false;

  connect(sessionId?: number): void {
    if (this.socket) {
      if (sessionId !== undefined) {
        this.emit('join_session', { 'session_id': sessionId });
      }
      return;
    }
    this.socket = webSocket.createWebSocket();
    this.socket.on('open', () => {
      this.connected = true;
      this.socket?.send('40');
      if (sessionId !== undefined) {
        this.emit('join_session', { 'session_id': sessionId });
      }
    });
    this.socket.on('message', (_error: Object, value: string | ArrayBuffer) => {
      const raw = typeof value === 'string' ? value : '';
      if (raw === '2') {
        this.socket?.send('3');
        return;
      }
      if (!raw.startsWith('42')) {
        return;
      }
      try {
        const pair = JSON.parse(raw.substring(2)) as Object[];
        const eventName = `${pair[0]}`;
        const data = (pair[1] || {}) as SocketPayload;
        const list = this.handlers.get(eventName) || [];
        for (let i = 0; i < list.length; i++) {
          list[i](data);
        }
      } catch (_) {
      }
    });
    this.socket.on('close', () => {
      this.connected = false;
      this.socket = undefined;
    });
    this.socket.on('error', () => {
      this.connected = false;
    });
    const token = encodeURIComponent(Prefs.getToken());
    const wsBase = ApiConfig.SOCKET_URL.replace('https://', 'wss://').replace('http://', 'ws://');
    this.socket.connect(`${wsBase}/socket.io/?EIO=4&transport=websocket&token=${token}`);
  }

  disconnect(): void {
    if (this.socket) {
      this.socket.close();
    }
    this.socket = undefined;
    this.connected = false;
  }

  on(event: string, handler: SocketHandler): void {
    const values = this.handlers.get(event) || [];
    values.push(handler);
    this.handlers.set(event, values);
  }

  off(event: string): void {
    this.handlers.delete(event);
  }

  emit(event: string, payload: SocketPayload): void {
    if (!this.connected || !this.socket) {
      return;
    }
    this.socket.send(`42${JSON.stringify([event, payload])}`);
  }

  isConnected(): boolean {
    return this.connected;
  }
}

export const socketClient: SocketClient = new SocketClient();
