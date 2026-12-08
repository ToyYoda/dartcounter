// Dart Counter – Vermittlungsserver (Signaling) für Online-Spiele.
//
// Zwei Geräte verbinden sich per WebSocket mit /room/<CODE>. Der Server
// leitet jede Nachricht an das jeweils andere Gerät weiter (WebRTC-Angebot,
// -Antwort, ICE-Kandidaten). Video und Würfe laufen danach direkt zwischen
// den Geräten; der Server speichert nichts.

const CODE = /^\/room\/([A-Z0-9]{4,8})$/;
const MAX_MESSAGE = 64 * 1024;

import { handleAiMode } from './ai.js';
import { handleFeedback } from './feedback.js';

export { Quota } from './ai.js';

export default {
  async fetch(request, env) {
    const url = new URL(request.url);
    if (url.pathname === '/feedback') {
      return handleFeedback(request, env);
    }
    if (url.pathname === '/ai/mode') {
      return handleAiMode(request, env);
    }
    const match = url.pathname.match(CODE);
    if (!match) {
      return new Response('Dart Counter Signaling', { status: 200 });
    }
    if (request.headers.get('Upgrade') !== 'websocket') {
      return new Response('WebSocket erwartet', { status: 426 });
    }
    const id = env.ROOMS.idFromName(match[1]);
    return env.ROOMS.get(id).fetch(request);
  },
};

export class Room {
  constructor(state) {
    this.state = state;
  }

  async fetch() {
    const peers = this.state.getWebSockets();
    if (peers.length >= 2) {
      return new Response('Raum ist voll', { status: 409 });
    }
    const pair = new WebSocketPair();
    this.state.acceptWebSocket(pair[1]);
    if (peers.length === 1) {
      const msg = JSON.stringify({ t: 'peer-joined' });
      for (const ws of this.state.getWebSockets()) {
        try { ws.send(msg); } catch (_) {}
      }
    }
    return new Response(null, { status: 101, webSocket: pair[0] });
  }

  webSocketMessage(ws, message) {
    if (typeof message !== 'string' || message.length > MAX_MESSAGE) return;
    for (const other of this.state.getWebSockets()) {
      if (other !== ws) {
        try { other.send(message); } catch (_) {}
      }
    }
  }

  webSocketClose(ws) {
    const msg = JSON.stringify({ t: 'peer-left' });
    for (const other of this.state.getWebSockets()) {
      if (other !== ws) {
        try { other.send(msg); } catch (_) {}
      }
    }
  }

  webSocketError(ws) {
    this.webSocketClose(ws);
  }
}
