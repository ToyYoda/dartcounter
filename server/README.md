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
