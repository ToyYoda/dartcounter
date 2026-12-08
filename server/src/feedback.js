// Dart Counter – Feedback von der Webseite als GitHub-Issue anlegen.
//
// POST /feedback  {"type": "bug"|"idee"|"frage"|"lob", "title": "...",
//                  "message": "...", "name": "...", "platform": "...",
//                  "website": "" (Honeypot, muss leer bleiben), "elapsed": ms}
// Antwort:        {"ok": true, "number": 12}  oder  {"error": "..."}
//
// Benötigt das Secret GITHUB_TOKEN (fein granularer Token, nur
// "Issues: Read and write" auf das Repo) und die Variable FEEDBACK_REPO.
// Schutz vor Spam: Honeypot, Mindest-Ausfüllzeit, Limits pro Absender und Tag.

const TYPES = {
  bug: { label: 'bug', title: 'Fehler' },
  idee: { label: 'enhancement', title: 'Idee' },
  frage: { label: 'question', title: 'Frage' },
  lob: { label: 'feedback', title: 'Lob' },
};
const PLATFORMS = ['Android', 'Windows', 'Beides', 'Sonstiges'];
const PER_SENDER_PER_DAY = 5;
const TOTAL_PER_DAY = 100;

function json(data, status = 200) {
  return new Response(JSON.stringify(data), {
    status,
    headers: {
      'content-type': 'application/json; charset=utf-8',
      'access-control-allow-origin': '*',
      'access-control-allow-methods': 'POST, OPTIONS',
      'access-control-allow-headers': 'content-type',
    },
  });
}

function clean(value, max) {
  if (typeof value !== 'string') return '';
  return value
    .replace(/[\u0000-\u0008\u000B\u000C\u000E-\u001F\u007F]/g, '')
    .trim()
    .slice(0, max);
}

// Keine Erwähnungen (@name) und keine Issue-Verweise (#12) auslösen.
function defuse(text) {
  return text.replace(/@/g, '@​').replace(/#(\d)/g, '#​$1');
}

async function take(env, key, limit) {
  const stub = env.QUOTA.get(env.QUOTA.idFromName(key));
  const res = await stub.fetch(`https://quota/take?limit=${limit}`);
  return (await res.json()).ok === true;
}

export async function handleFeedback(request, env) {
  if (request.method === 'OPTIONS') return json({});
  if (request.method !== 'POST') return json({ error: 'POST erwartet' }, 405);
  if (!env.GITHUB_TOKEN || !env.FEEDBACK_REPO) {
    return json({ error: 'Feedback ist noch nicht eingerichtet.' }, 503);
  }

  let body;
  try {
    body = JSON.parse(await request.text());
  } catch (_) {
    return json({ error: 'Ungültige Anfrage' }, 400);
  }

  // Bots füllen versteckte Felder aus oder schicken sofort ab.
  if (clean(body.website, 200) !== '') return json({ ok: true, number: 0 });
  if (typeof body.elapsed === 'number' && body.elapsed < 3000) {
    return json({ error: 'Bitte kurz Zeit lassen und erneut senden.' }, 400);
  }

  const type = TYPES[body.type] ? body.type : 'idee';
  const title = clean(body.title, 100);
  const message = clean(body.message, 4000);
  const name = clean(body.name, 60);
  const platform = PLATFORMS.includes(body.platform) ? body.platform : '';
  if (message.length < 10) {
    return json({ error: 'Bitte schreib etwas mehr (mindestens 10 Zeichen).' }, 400);
  }

  const ip = request.headers.get('cf-connecting-ip') || 'unknown';
  if (!(await take(env, `feedback:${ip}`, PER_SENDER_PER_DAY))) {
    return json({ error: 'Danke! Für heute hast du genug Feedback geschickt.' }, 429);
  }
  if (!(await take(env, 'feedback:all', TOTAL_PER_DAY))) {
    return json({ error: 'Heute ist schon sehr viel Feedback eingegangen. Bitte morgen erneut versuchen.' }, 429);
  }

  const t = TYPES[type];
  const summary = title || message.split('\n')[0].slice(0, 60);
  const lines = [
    defuse(message),
    '',
    '---',
    `**Art:** ${t.title}`,
  ];
  if (platform) lines.push(`**Plattform:** ${platform}`);
  if (name) lines.push(`**Von:** ${defuse(name)}`);
  lines.push('', '_Über das Feedback-Formular der Webseite eingegangen._');

  const res = await fetch(`https://api.github.com/repos/${env.FEEDBACK_REPO}/issues`, {
    method: 'POST',
    headers: {
      authorization: `Bearer ${env.GITHUB_TOKEN}`,
      accept: 'application/vnd.github+json',
      'x-github-api-version': '2022-11-28',
      'user-agent': 'dartcounter-feedback',
      'content-type': 'application/json',
    },
    body: JSON.stringify({
      title: `[${t.title}] ${defuse(summary)}`,
      body: lines.join('\n'),
      labels: ['feedback', t.label].filter((v, i, a) => a.indexOf(v) === i),
    }),
  });
  if (!res.ok) {
    console.log('GitHub-Fehler', res.status, await res.text());
    return json({ error: 'Feedback konnte gerade nicht gespeichert werden. Bitte später erneut versuchen.' }, 502);
  }
  const issue = await res.json();
  return json({ ok: true, number: issue.number });
}
