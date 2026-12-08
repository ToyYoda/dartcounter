// Dart Counter – öffentlicher Katalog eigener Spielmodi.
//
// Spieler können ihre eigenen Modi veröffentlichen, fremde Modi ansehen,
// übernehmen und mit Daumen hoch/runter bewerten. Es gibt keine Konten:
// jedes Gerät hat eine zufällige Geräte-ID, gespeichert wird nur ihr Hash.
// Eine Stimme pro Gerät und Modus; die eigene Veröffentlichung kann nur
// das Gerät ändern oder zurückziehen, das sie angelegt hat.
//
// Alles liegt in einem einzigen Durable Object mit SQLite (Gratis-Stufe).
//
//   GET  /modes?device=<ID>                 Liste (ohne Regeln), sortiert nach Bewertung
//   GET  /modes/<MID>?device=<ID>           ein Modus mit Regeln
//   POST /modes          {device, rules, prompt?, tags?, author?, id?}
//                        veröffentlicht; mit id die eigene Veröffentlichung ersetzen
//   POST /modes/<MID>/vote    {device, vote: 1 | -1 | 0}
//   POST /modes/<MID>/delete  {device}  (oder {admin: ADMIN_TOKEN})
//   POST /modes/<MID>/report  {device}  ab REPORT_HIDE Meldungen ausgeblendet
//
// POST-Anfragen dürfen als text/plain kommen (Browser ohne CORS-Vorabprüfung).

const DEVICE = /^[a-f0-9]{32}$/;
const MODE_ID = /^[a-z0-9]{8,16}$/;
const MAX_RULES = 20000;
const MAX_TAGS = 8;
const MAX_TAG = 24;
const PUBLISH_PER_DEVICE_PER_DAY = 20;
const PUBLISH_PER_DAY = 500;
const REPORT_HIDE = 3;
const LIST_LIMIT = 500;

function json(data, status = 200) {
  return new Response(JSON.stringify(data), {
    status,
    headers: {
      'content-type': 'application/json; charset=utf-8',
      'access-control-allow-origin': '*',
      'access-control-allow-methods': 'GET, POST, OPTIONS',
      'access-control-allow-headers': 'content-type',
      'cache-control': 'no-store',
    },
  });
}

function clean(value, max) {
  if (typeof value !== 'string') return '';
  return value
    .replace(/[\u0000-\u001F\u007F]/g, ' ')
    .replace(/\s+/g, ' ')
    .trim()
    .slice(0, max);
}

/** Bereinigte Tags: höchstens 8, je höchstens 24 Zeichen, ohne Doppelte. */
export function cleanTags(tags) {
  if (!Array.isArray(tags)) return [];
  const seen = new Set();
  const result = [];
  for (const t of tags) {
    const tag = clean(t, MAX_TAG).replace(/^#/, '');
    const key = tag.toLowerCase();
    if (!tag || seen.has(key)) continue;
    seen.add(key);
    result.push(tag);
    if (result.length >= MAX_TAGS) break;
  }
  return result;
}

/**
 * Untere Grenze des 95-%-Wilson-Intervalls für den Anteil positiver
 * Stimmen. Wenige Stimmen zählen so weniger als viele: 3 von 3 liegt
 * unter 95 von 100.
 */
export function wilson(up, down) {
  const n = up + down;
  if (n === 0) return 0;
  const z = 1.96;
  const p = up / n;
  return (p + (z * z) / (2 * n) -
      z * Math.sqrt((p * (1 - p) + (z * z) / (4 * n)) / n)) /
      (1 + (z * z) / n);
}

async function hash(device) {
  const data = new TextEncoder().encode('dartcounter:' + device);
  const digest = await crypto.subtle.digest('SHA-256', data);
  return [...new Uint8Array(digest)]
    .map((b) => b.toString(16).padStart(2, '0'))
    .join('');
}

function newModeId() {
  const bytes = crypto.getRandomValues(new Uint8Array(8));
  const abc = 'abcdefghijkmnpqrstuvwxyz23456789';
  return [...bytes].map((b) => abc[b % abc.length]).join('') +
      [...crypto.getRandomValues(new Uint8Array(4))]
        .map((b) => abc[b % abc.length]).join('');
}

/** Leitet /modes... an das eine Katalog-Objekt weiter. */
export async function handleCatalog(request, env) {
  if (request.method === 'OPTIONS') return json({});
  const id = env.CATALOG.idFromName('global');
  return env.CATALOG.get(id).fetch(request);
}

export class Catalog {
  constructor(state, env) {
    this.state = state;
    this.env = env;
    this.sql = state.storage.sql;
    this.sql.exec(`
      CREATE TABLE IF NOT EXISTS modes (
        id TEXT PRIMARY KEY,
        owner TEXT NOT NULL,
        name TEXT NOT NULL,
        description TEXT NOT NULL,
        tags TEXT NOT NULL,
        author TEXT NOT NULL,
        rules TEXT NOT NULL,
        prompt TEXT NOT NULL,
        up INTEGER NOT NULL DEFAULT 0,
        down INTEGER NOT NULL DEFAULT 0,
        reports INTEGER NOT NULL DEFAULT 0,
        created INTEGER NOT NULL,
        updated INTEGER NOT NULL
      );
      CREATE TABLE IF NOT EXISTS votes (
        mode TEXT NOT NULL,
        voter TEXT NOT NULL,
        v INTEGER NOT NULL,
        PRIMARY KEY (mode, voter)
      );
      CREATE TABLE IF NOT EXISTS reports (
        mode TEXT NOT NULL,
        voter TEXT NOT NULL,
        PRIMARY KEY (mode, voter)
      );
      CREATE TABLE IF NOT EXISTS publish_log (
        day TEXT NOT NULL,
        owner TEXT NOT NULL,
        n INTEGER NOT NULL,
        PRIMARY KEY (day, owner)
      );
    `);
  }

  async fetch(request) {
    const url = new URL(request.url);
    const parts = url.pathname.split('/').filter(Boolean); // ['modes', id?, action?]
    try {
      if (request.method === 'GET') {
        const device = url.searchParams.get('device') || '';
        const me = DEVICE.test(device) ? await hash(device) : '';
        if (parts.length === 1) return this.list(me);
        if (parts.length === 2 && MODE_ID.test(parts[1])) {
          return this.detail(parts[1], me);
        }
        return json({ error: 'Nicht gefunden' }, 404);
      }
      if (request.method !== 'POST') return json({ error: 'POST erwartet' }, 405);
      let body;
      try {
        body = JSON.parse(await request.text());
      } catch (_) {
        return json({ error: 'Ungültige Anfrage' }, 400);
      }
      if (!body || typeof body !== 'object') {
        return json({ error: 'Ungültige Anfrage' }, 400);
      }
      if (parts.length === 3 && parts[2] === 'delete' && MODE_ID.test(parts[1]) &&
          this.env.ADMIN_TOKEN && body.admin === this.env.ADMIN_TOKEN) {
        return this.remove(parts[1], null);
      }
      if (typeof body.device !== 'string' || !DEVICE.test(body.device)) {
        return json({ error: 'Ungültige Geräte-ID' }, 400);
      }
      const me = await hash(body.device);
      if (parts.length === 1) return this.publish(body, me);
      if (parts.length === 3 && MODE_ID.test(parts[1])) {
        if (parts[2] === 'vote') return this.vote(parts[1], body.vote, me);
        if (parts[2] === 'delete') return this.remove(parts[1], me);
        if (parts[2] === 'report') return this.report(parts[1], me);
      }
      return json({ error: 'Nicht gefunden' }, 404);
    } catch (e) {
      return json({ error: `Serverfehler (${String(e).slice(0, 200)})` }, 500);
    }
  }

  summary(row, me) {
    return {
      id: row.id,
      name: row.name,
      description: row.description,
      tags: JSON.parse(row.tags),
      author: row.author,
      up: row.up,
      down: row.down,
      created: row.created,
      updated: row.updated,
      myVote: row.myVote ?? 0,
      mine: me !== '' && row.owner === me,
    };
  }

  list(me) {
    const rows = this.sql.exec(
      `SELECT m.id, m.owner, m.name, m.description, m.tags, m.author,
              m.up, m.down, m.created, m.updated, v.v AS myVote
         FROM modes m LEFT JOIN votes v ON v.mode = m.id AND v.voter = ?
        WHERE m.reports < ? OR m.owner = ?`,
      me, REPORT_HIDE, me).toArray();
    const modes = rows.map((r) => this.summary(r, me));
    modes.sort((a, b) =>
      wilson(b.up, b.down) - wilson(a.up, a.down) || b.created - a.created);
    return json({ modes: modes.slice(0, LIST_LIMIT) });
  }

  detail(id, me) {
    const rows = this.sql.exec(
      `SELECT m.*, v.v AS myVote
         FROM modes m LEFT JOIN votes v ON v.mode = m.id AND v.voter = ?
        WHERE m.id = ?`, me, id).toArray();
    if (rows.length === 0) return json({ error: 'Dieser Modus wurde entfernt.' }, 404);
    const row = rows[0];
    return json({
      mode: {
        ...this.summary(row, me),
        rules: JSON.parse(row.rules),
        prompt: row.prompt,
      },
    });
  }

  publish(body, me) {
    const rules = body.rules;
    if (!rules || typeof rules !== 'object' || Array.isArray(rules)) {
      return json({ error: 'Regeln fehlen.' }, 400);
    }
    const rulesText = JSON.stringify(rules);
    if (rulesText.length > MAX_RULES) {
      return json({ error: 'Die Regeln sind zu umfangreich.' }, 400);
    }
    const name = clean(rules.name, 40);
    if (!name || rules.win === undefined) {
      return json({ error: 'Die Regeln sind unvollständig.' }, 400);
    }
    const description = clean(rules.description, 1000);
    const tags = cleanTags(body.tags);
    const author = clean(body.author, 30);
    const prompt = typeof body.prompt === 'string' ? body.prompt.trim().slice(0, 1500) : '';
    const now = Date.now();

    // Eigene Veröffentlichung ersetzen.
    if (typeof body.id === 'string' && MODE_ID.test(body.id)) {
      const existing = this.sql.exec('SELECT owner FROM modes WHERE id = ?', body.id).toArray();
      if (existing.length > 0) {
        if (existing[0].owner !== me) {
          return json({ error: 'Diesen Modus hat ein anderes Gerät veröffentlicht.' }, 403);
        }
        this.sql.exec(
          `UPDATE modes SET name = ?, description = ?, tags = ?, author = ?,
                  rules = ?, prompt = ?, updated = ? WHERE id = ?`,
          name, description, JSON.stringify(tags), author, rulesText, prompt,
          now, body.id);
        return json({ id: body.id, updated: true });
      }
    }

    // Limits gegen Spam.
    const day = new Date(now).toISOString().slice(0, 10);
    this.sql.exec('DELETE FROM publish_log WHERE day <> ?', day);
    const mine = this.sql.exec(
      'SELECT n FROM publish_log WHERE day = ? AND owner = ?', day, me).toArray();
    if ((mine[0]?.n ?? 0) >= PUBLISH_PER_DEVICE_PER_DAY) {
      return json({ error: 'Heute hast du schon genug Modi veröffentlicht. Bitte morgen wieder.' }, 429);
    }
    const total = this.sql.exec(
      'SELECT COALESCE(SUM(n), 0) AS n FROM publish_log WHERE day = ?', day).one().n;
    if (total >= PUBLISH_PER_DAY) {
      return json({ error: 'Das Tageslimit für Veröffentlichungen ist erreicht. Bitte morgen wieder.' }, 429);
    }

    const id = newModeId();
    this.sql.exec(
      `INSERT INTO modes (id, owner, name, description, tags, author, rules,
                          prompt, created, updated)
       VALUES (?, ?, ?, ?, ?, ?, ?, ?, ?, ?)`,
      id, me, name, description, JSON.stringify(tags), author, rulesText,
      prompt, now, now);
    this.sql.exec(
      `INSERT INTO publish_log (day, owner, n) VALUES (?, ?, 1)
       ON CONFLICT (day, owner) DO UPDATE SET n = n + 1`, day, me);
    return json({ id, updated: false });
  }

  vote(id, value, me) {
    const v = value === 1 ? 1 : value === -1 ? -1 : 0;
    const rows = this.sql.exec('SELECT owner FROM modes WHERE id = ?', id).toArray();
    if (rows.length === 0) return json({ error: 'Dieser Modus wurde entfernt.' }, 404);
    if (rows[0].owner === me) {
      return json({ error: 'Den eigenen Modus kannst du nicht bewerten.' }, 403);
    }
    if (v === 0) {
      this.sql.exec('DELETE FROM votes WHERE mode = ? AND voter = ?', id, me);
    } else {
      this.sql.exec(
        `INSERT INTO votes (mode, voter, v) VALUES (?, ?, ?)
         ON CONFLICT (mode, voter) DO UPDATE SET v = excluded.v`, id, me, v);
    }
    // Zähler aus den Stimmen neu berechnen (bleibt so immer stimmig).
    const c = this.sql.exec(
      `SELECT COALESCE(SUM(v = 1), 0) AS up, COALESCE(SUM(v = -1), 0) AS down
         FROM votes WHERE mode = ?`, id).one();
    this.sql.exec('UPDATE modes SET up = ?, down = ? WHERE id = ?', c.up, c.down, id);
    return json({ up: c.up, down: c.down, myVote: v });
  }

  remove(id, me) {
    const rows = this.sql.exec('SELECT owner FROM modes WHERE id = ?', id).toArray();
    if (rows.length === 0) return json({ ok: true });
    if (me !== null && rows[0].owner !== me) {
      return json({ error: 'Nur das Gerät, das den Modus veröffentlicht hat, kann ihn zurückziehen.' }, 403);
    }
    this.sql.exec('DELETE FROM modes WHERE id = ?', id);
    this.sql.exec('DELETE FROM votes WHERE mode = ?', id);
    this.sql.exec('DELETE FROM reports WHERE mode = ?', id);
    return json({ ok: true });
  }

  report(id, me) {
    const rows = this.sql.exec('SELECT owner FROM modes WHERE id = ?', id).toArray();
    if (rows.length === 0) return json({ ok: true });
    this.sql.exec(
      'INSERT OR IGNORE INTO reports (mode, voter) VALUES (?, ?)', id, me);
    const n = this.sql.exec(
      'SELECT COUNT(*) AS n FROM reports WHERE mode = ?', id).one().n;
    this.sql.exec('UPDATE modes SET reports = ? WHERE id = ?', n, id);
    return json({ ok: true });
  }
}
