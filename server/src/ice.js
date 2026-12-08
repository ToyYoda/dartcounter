// Liefert ICE-Server (STUN + TURN) für WebRTC.
//
// TURN leitet Video und Daten über Cloudflare weiter, wenn sich zwei
// Geräte nicht direkt erreichen (Mobilfunk, DS-Lite, Firmennetz).
// Einmalig einrichten: im Cloudflare-Dashboard unter Realtime > TURN Server
// einen Schlüssel anlegen und dessen ID und Secret als Worker-Secrets setzen:
//   npx wrangler secret put TURN_KEY_ID
//   npx wrangler secret put TURN_KEY_API_TOKEN
// Ohne diese Secrets gibt es nur STUN (wie bisher).

const STUN_ONLY = [
  { urls: ['stun:stun.cloudflare.com:3478', 'stun:stun.l.google.com:19302'] },
];

// Gültigkeit der Zugangsdaten: länger als ein langer Spieleabend.
const TTL_SECONDS = 12 * 60 * 60;

export async function handleIce(request, env) {
  const headers = {
    'Content-Type': 'application/json',
    'Access-Control-Allow-Origin': '*',
    'Cache-Control': 'no-store',
  };
  if (request.method === 'OPTIONS') {
    return new Response(null, { status: 204, headers });
  }
  if (!env.TURN_KEY_ID || !env.TURN_KEY_API_TOKEN) {
    return new Response(JSON.stringify({ iceServers: STUN_ONLY, turn: false }),
        { headers });
  }
  try {
    const res = await fetch(
      `https://rtc.live.cloudflare.com/v1/turn/keys/${env.TURN_KEY_ID}` +
          '/credentials/generate-ice-servers',
      {
        method: 'POST',
        headers: {
          Authorization: `Bearer ${env.TURN_KEY_API_TOKEN}`,
          'Content-Type': 'application/json',
        },
        body: JSON.stringify({ ttl: TTL_SECONDS }),
      },
    );
    if (!res.ok) throw new Error('TURN ' + res.status);
    const data = await res.json();
    // Port 53 blockieren Browser; solche Adressen weglassen.
    const iceServers = (data.iceServers || []).map((s) => ({
      ...s,
      urls: (Array.isArray(s.urls) ? s.urls : [s.urls])
          .filter((u) => !/:53(\?|$)/.test(u)),
    })).filter((s) => s.urls.length > 0);
    return new Response(JSON.stringify({ iceServers, turn: true }), { headers });
  } catch (_) {
    return new Response(JSON.stringify({ iceServers: STUN_ONLY, turn: false }),
        { headers });
  }
}
