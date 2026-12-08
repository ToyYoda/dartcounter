// Dart Counter – Vermittlungsserver (Signaling) für Online-Spiele.
//
// Zwei Geräte verbinden sich per WebSocket mit /room/<CODE>. Der Server
// leitet jede Nachricht an das jeweils andere Gerät weiter (WebRTC-Angebot,
// -Antwort, ICE-Kandidaten). Video und Würfe laufen danach direkt zwischen
// den Geräten; der Server speichert nichts.

const CODE = /^\/room\/([A-Z0-9]{4,8})$/;
// Ab Protokoll 2: mehrere Geräte pro Raum (je Spieler Hauptgerät + Kamera).
const CODE2 = /^\/room2\/([A-Z0-9]{4,8})$/;
// Dauerhafte Kopplung Hauptgerät <-> Kamera-Gerät.
const PAIR = /^\/pair\/([A-Z0-9]{10,32})$/;
const PEER = /^[A-Za-z0-9_-]{4,64}$/;
const MAX_MESSAGE = 64 * 1024;
const MAX_PEERS_V2 = 4;

import { handleAiMode } from './ai.js';
import { handleFeedback } from './feedback.js';
import { handleIce } from './ice.js';
import { handleCatalog } from './catalog.js';

export { Quota } from './ai.js';
export { Catalog } from './catalog.js';

export default {
  async fetch(request, env) {
    const url = new URL(request.url);
    if (url.pathname === '/feedback') {
      return handleFeedback(request, env);
    }
    if (url.pathname === '/ice') {
      return handleIce(request, env);
    }
    if (url.pathname === '/modes' || url.pathname.startsWith('/modes/')) {
      return handleCatalog(request, env);
    }
    if (url.pathname === '/ai/mode') {
      return handleAiMode(request, env);
    }
    let name = null;
    let m;
    if ((m = url.pathname.match(CODE))) name = m[1];
    else if ((m = url.pathname.match(CODE2))) name = 'v2:' + m[1];
    else if ((m = url.pathname.match(PAIR))) name = 'pair:' + m[1];
    if (!name) {
      return new Response('Dart Counter Signaling', { status: 200 });
    }
    if (request.headers.get('Upgrade') !== 'websocket') {
      return new Response('WebSocket erwartet', { status: 426 });
    }
    const id = env.ROOMS.idFromName(name);
    return env.ROOMS.get(id).fetch(request);
  },
};

// Ein Raum. Drei Arten, je nach Adresse:
//  /room/<CODE>   – Protokoll 1: zwei Geräte, alles wird an das andere
//                   Gerät weitergeleitet (ältere App-Versionen).
//  /room2/<CODE>  – Protokoll 2: bis zu 4 Geräte (Hauptgerät + Kamera je
//                   Spieler). Nachrichten tragen "to" und werden nur an
//                   dieses Gerät zugestellt, der Server ergänzt "from".
//  /pair/<ID>     – Kopplungskanal: ein Hauptgerät und ein Kamera-Gerät.
//                   Ein neu verbundenes Gerät ersetzt eine alte Verbindung
//                   derselben Rolle (z. B. nach Netzwechsel).
// Textnachricht "ping" beantwortet Cloudflare direkt mit "pong"
// (hält die Verbindung offen, ohne den Raum aufzuwecken).
export class Room {
  constructor(state) {
    this.state = state;
    try {
      state.setWebSocketAutoResponse(
          new WebSocketRequestResponsePair('ping', 'pong'));
    } catch (_) {}
  }

  async fetch(request) {
    const url = new URL(request.url);
    if (url.pathname.startsWith('/room2/')) return this.acceptV2(url);
    if (url.pathname.startsWith('/pair/')) return this.acceptPair(url);
    return this.acceptV1();
  }

  info(ws) {
    try {
      return ws.deserializeAttachment() || null;
    } catch (_) {
      return null;
    }
  }

  open() {
    return this.state.getWebSockets().filter(
        (ws) => ws.readyState === undefined || ws.readyState <= 1);
  }

  acceptPair(url) {
    const role = url.searchParams.get('role') === 'cam' ? 'cam' : 'main';
    const others = [];
    for (const ws of this.open()) {
      const i = this.info(ws);
      if (i && i.pairRole === role) {
        // Alte Verbindung derselben Rolle ablösen.
        try { ws.close(4000, 'ersetzt'); } catch (_) {}
      } else {
        others.push(ws);
      }
    }
    const pair = new WebSocketPair();
    this.state.acceptWebSocket(pair[1]);
    pair[1].serializeAttachment({ pairRole: role });
    if (others.length > 0) {
      const msg = JSON.stringify({ t: 'peer-joined' });
      try { pair[1].send(msg); } catch (_) {}
      for (const ws of others) {
        try { ws.send(msg); } catch (_) {}
      }
    }
    return new Response(null, { status: 101, webSocket: pair[0] });
  }

  acceptV2(url) {
    const peer = url.searchParams.get('peer') || '';
    const role = url.searchParams.get('role') === 'cam' ? 'cam' : 'main';
    const owner = url.searchParams.get('owner') || peer;
    if (!PEER.test(peer) || !PEER.test(owner)) {
      return new Response('Ungültige Geräte-ID', { status: 400 });
    }
    const others = [];
    for (const ws of this.open()) {
      const i = this.info(ws);
      if (i && i.peer === peer) {
        try { ws.close(4000, 'ersetzt'); } catch (_) {}
      } else if (i && i.peer) {
        others.push(ws);
      }
    }
    const mains = others.filter((ws) => this.info(ws).role === 'main').length;
    if (others.length >= MAX_PEERS_V2 || (role === 'main' && mains >= 2)) {
      return new Response('Raum ist voll', { status: 409 });
    }
    const me = { peer, role, owner };
    const pair = new WebSocketPair();
    this.state.acceptWebSocket(pair[1]);
    pair[1].serializeAttachment(me);
    try {
      pair[1].send(JSON.stringify({
        t: 'peers',
        peers: others.map((ws) => this.info(ws)),
      }));
    } catch (_) {}
    const joined = JSON.stringify({ t: 'peer-joined', peer: me });
    for (const ws of others) {
      try { ws.send(joined); } catch (_) {}
    }
    return new Response(null, { status: 101, webSocket: pair[0] });
  }

  async acceptV1() {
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
    const me = this.info(ws);
    if (me && me.peer) {
      let msg;
      try {
        msg = JSON.parse(message);
      } catch (_) {
        return;
      }
      if (!msg || typeof msg !== 'object' || typeof msg.to !== 'string') return;
      msg.from = me.peer;
      const text = JSON.stringify(msg);
      for (const other of this.open()) {
        const i = this.info(other);
        if (other !== ws && i && i.peer === msg.to) {
          try { other.send(text); } catch (_) {}
        }
      }
      return;
    }
    for (const other of this.state.getWebSockets()) {
      if (other !== ws) {
        try { other.send(message); } catch (_) {}
      }
    }
  }

  webSocketClose(ws) {
    const me = this.info(ws);
    // Wurde die Verbindung durch eine neue desselben Geräts ersetzt,
    // nichts melden.
    const replaced = this.open().some((other) => {
      if (other === ws || !me) return false;
      const i = this.info(other);
      return i && ((me.peer && i.peer === me.peer) ||
          (me.pairRole && i.pairRole === me.pairRole));
    });
    if (replaced) return;
    if (me && me.peer) {
      const left = JSON.stringify({ t: 'peer-left', peer: me.peer });
      for (const other of this.open()) {
        if (other !== ws) {
          try { other.send(left); } catch (_) {}
        }
      }
      return;
    }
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
