# Vermittlungsserver (Cloudflare Worker)

Einmalig einrichten (braucht ein kostenloses Cloudflare-Konto und Node.js):

```
cd server
npm install
npx wrangler login      # öffnet den Browser zur Anmeldung bei Cloudflare
npx wrangler deploy
```

`wrangler deploy` gibt eine Adresse wie
`https://dartcounter-signal.<name>.workers.dev` aus. Diese in
`lib/online/config.dart` als `signalingUrl` eintragen (mit `wss://` statt
`https://`) und die App neu bauen.

Kosten: Die Gratis-Stufe von Workers und Durable Objects reicht für private
Spiele bei weitem. Der Server leitet nur den Verbindungsaufbau weiter.

## Adressen

- `/room/<CODE>` – Online-Raum, Protokoll 1 (zwei Geräte, ältere App-Versionen).
- `/room2/<CODE>?peer=<ID>&role=main|cam&owner=<ID>` – Online-Raum ab App-Protokoll 2:
  bis zu 4 Geräte (je Spieler Hauptgerät + optional Kamera-Gerät). Nachrichten
  tragen `to`, der Server ergänzt `from` und stellt nur dort zu.
- `/pair/<ID>?role=main|cam` – Kopplungskanal zwischen Hauptgerät und gekoppeltem
  Kamera-Gerät (dauerhaft, gleiche ID auf beiden Geräten gespeichert).
- `POST /ai/mode`, `POST /feedback` – siehe `src/ai.js`, `src/feedback.js`.
- `/modes…` – öffentlicher Katalog eigener Spielmodi (veröffentlichen, bewerten,
  melden), siehe `src/catalog.js`. Optional: `npx wrangler secret put ADMIN_TOKEN`,
  dann kann mit `POST /modes/<ID>/delete {"admin": "<Token>"}` jeder Modus
  entfernt werden.
