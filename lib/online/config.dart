/// Adresse des Vermittlungsservers (Cloudflare Worker, siehe server/README.md).
/// Nach `wrangler deploy` hier die ausgegebene Adresse mit wss:// eintragen.
const String signalingUrl = 'wss://dartcounter-signal.dancecalendar.workers.dev';

/// STUN-Server helfen Geräten hinter Routern, sich direkt zu finden.
/// Für schwierige Netze kann hier später ein TURN-Server ergänzt werden.
const List<Map<String, dynamic>> iceServers = [
  {
    'urls': [
      'stun:stun.l.google.com:19302',
      'stun:stun1.l.google.com:19302',
    ],
  },
];

/// Version des Online-Protokolls; beide Geräte müssen dieselbe haben.
/// 2: Räume mit mehreren Geräten (/room2), gekoppelte Kamera-Geräte.
/// 3: Cricket mit Zufallszahlen (ältere Stände würden 15 bis 20 spielen).
const int onlineProtocolVersion = 3;

/// Adresse der Web-Version (für den Kopplungs-QR-Code).
const String webAppUrl = 'https://toyyoda.github.io/dartcounter/app/';
