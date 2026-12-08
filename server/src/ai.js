// Dart Counter – KI-Übersetzung frei beschriebener Spielmodi.
//
// POST /ai/mode  {"text": "...", "previous": {...}?, "feedback": "..."?, "error": "..."?}
// Antwort:       {"rules": {...}}  oder  {"error": "..."}
//
// Die KI wird nur beim Erstellen eines Modus gefragt. Gespielt wird in der
// App ohne KI. Genutzt wird Cloudflare Workers AI im Gratis-Kontingent;
// ein Tageslimit schützt davor, dass Kosten entstehen.

const MODELS = ['@cf/openai/gpt-oss-120b', '@cf/meta/llama-3.3-70b-instruct-fp8-fast'];
const DAILY_LIMIT = 50;
const MAX_TEXT = 1500;

const SYSTEM = `Du übersetzt frei beschriebene Dart-Spielmodi (Steeldart) in ein festes JSON-Regelformat, das eine App ohne KI ausführt. Antworte NUR mit einem JSON-Objekt, ohne Erklärung, ohne Markdown.

Format:
{
  "name": kurzer deutscher Name (max. 30 Zeichen),
  "description": die Regeln in 1-4 klaren deutschen Sätzen für die Spieler,
  "dartsPerTurn": Darts pro Aufnahme (Standard 3),
  "vars": {"name": Startwert, ...}  Zahlenwerte je Spieler (z. B. Punkte, Leben, Zielzahl). Namen mit _ am Anfang werden nicht angezeigt. Darf leer sein.
  "labels": {"name": "Anzeigename"},
  "targets": ["name", ...]  Variablen, deren Wert ein Feld auf dem Board ist (1-20, 25 = Bull), z. B. das aktuelle Ziel. Die App zeigt sie groß auf einer Dartscheibe an. Weglassen, wenn es kein Zielfeld gibt.
  "onLegStart": [ Aktionen ]  einmal je Spieler zu Spielbeginn (z. B. Zufallsziel festlegen),
  "onTurnStart": [ Aktionen ]  vor jeder Aufnahme des Spielers, der dran ist (z. B. neues Zufallsziel je Aufnahme),
  "onDart": [ {"if": Bedingung (optional), "set": {"var": Ausdruck, "others.var": Ausdruck}} ]  nach jedem Dart, der Reihe nach,
  "onTurnEnd": [ ... ]  nach jeder vollständigen Aufnahme (nicht nach Bust),
  "bust": Bedingung (optional): Aufnahme ungültig, alle Werte auf den Stand vor der Aufnahme, nächster Spieler,
  "endTurn": Bedingung (optional): Aufnahme endet vorzeitig,
  "win": Bedingung für den Werfer (Pflicht; "false", wenn nur das Rundenlimit oder Ausscheiden entscheidet),
  "winCheck": "dart" (nach jedem Dart prüfen, Standard) oder "turn" (erst nach der Aufnahme, z. B. bei "genau X Punkte in einer Aufnahme"),
  "eliminated": Bedingung (optional), gilt pro Spieler; wer sie erfüllt, scheidet aus; der letzte Übrige gewinnt,
  "maxRounds": Zahl (optional): Spiel endet nach so vielen Runden,
  "atLimit": {"var": "name", "best": "highest" | "lowest"}  wer nach maxRounds gewinnt (bei Gleichstand wird weitergespielt)
}

Ausdrücke (Text): Zahlen, + - * / %, == != < <= > >=, && || !, a ? b : c, Klammern. Wahr ist alles ungleich 0.
Namen:
- eigene Variablen aus "vars"; me.x = Wert des Werfers; start.x = Wert zu Beginn der Aufnahme
- dart = der aktuelle Dart, vergleichbar mit Literalen T17, D20, S5, BULL (Bullseye 50), SBULL (25), MISS
- dart.segment (0 bei Fehlwurf, 1-20, 25 = Bull), dart.mult (1-3), dart.score, dart.single, dart.double, dart.triple, dart.miss, dart.bull, dart.index (1. 2. 3. Dart)
- turn.sum (Punkte dieser Aufnahme bis jetzt), turn.darts, turn.singles, turn.doubles, turn.triples, turn.misses, turn.bulls
- round (Runde ab 1), players (Anzahl Spieler)
- hits(T17) = Darts dieser Aufnahme genau auf T17; segHits(17) = Darts auf Segment 17 egal welcher Ring; marks(17) = Summe der Multiplikatoren auf 17
- min(a,b,...), max(...), abs(x), floor(x)
- random(a,b) = ganze Zufallszahl von a bis b (beide eingeschlossen). Zufall NUR so erzeugen, Startwerte in "vars" sind feste Zahlen. Zufallsziele in onLegStart oder onTurnStart (bzw. nach einem Treffer in onDart) setzen.
- othersMax(x), othersMin(x), othersSum(x), othersCount(x) (Gegner mit x != 0), allMax(x), allMin(x)
- In "others.x": Ausdruck wird für jeden Gegner ausgewertet; Variablennamen meinen dort den Gegner, me.x den Werfer.
Keine anderen Namen oder Funktionen verwenden. Keine Strings in Ausdrücken.

Beispiele:
Beschreibung: Wer zuerst eine Aufnahme mit einer Triple 17 und mindestens 80 Punkten wirft, gewinnt.
{"name":"T17 + 80","description":"Wer zuerst in einer Aufnahme eine Triple 17 trifft und dabei mindestens 80 Punkte wirft, gewinnt.","dartsPerTurn":3,"vars":{},"win":"hits(T17) >= 1 && turn.sum >= 80","winCheck":"dart"}

Beschreibung: Around the Clock, 1 bis 20 und dann Bull, egal welcher Ring.
{"name":"Around the Clock","description":"Triff die Zahlen 1 bis 20 der Reihe nach, danach das Bull. Wer zuerst durch ist, gewinnt.","dartsPerTurn":3,"vars":{"target":1},"labels":{"target":"Ziel"},"targets":["target"],"onDart":[{"if":"dart.segment == target","set":{"target":"target == 20 ? 25 : target + 1"}}],"win":"target > 25"}

Beschreibung: 10 Runden, wer die meisten Punkte hat, gewinnt.
{"name":"Highscore 10","description":"Zehn Runden lang zählen alle Punkte. Wer am Ende die meisten hat, gewinnt.","dartsPerTurn":3,"vars":{"score":0},"labels":{"score":"Punkte"},"onDart":[{"set":{"score":"score + dart.score"}}],"win":"false","maxRounds":10,"atLimit":{"var":"score","best":"highest"}}

Beschreibung: Jeder hat 3 Leben. Wer in einer Aufnahme unter 40 bleibt, verliert ein Leben.
{"name":"Unter 40 raus","description":"Jeder startet mit 3 Leben. Wer in einer Aufnahme weniger als 40 Punkte wirft, verliert ein Leben. Wer keine Leben mehr hat, scheidet aus; der Letzte gewinnt.","dartsPerTurn":3,"vars":{"lives":3},"labels":{"lives":"Leben"},"onTurnEnd":[{"if":"turn.sum < 40","set":{"lives":"lives - 1"}}],"eliminated":"lives <= 0","win":"false"}

Beschreibung: 170 runterspielen, genau auf 0, überwerfen zählt nicht.
{"name":"170 Single-Out","description":"Jeder startet bei 170 und zieht seine Punkte ab. Wer genau 0 erreicht, gewinnt; wer überwirft, bekommt die Aufnahme nicht gewertet.","dartsPerTurn":3,"vars":{"score":170},"labels":{"score":"Rest"},"onDart":[{"set":{"score":"score - dart.score"}}],"bust":"score < 0","win":"score == 0"}

Beschreibung: Wer eine Triple trifft, zieht allen anderen 10 Punkte ab. Start 100, wer auf 0 fällt, ist raus.
{"name":"Triple-Angriff","description":"Alle starten mit 100 Punkten. Jede Triple zieht allen Gegnern 10 Punkte ab. Wer auf 0 fällt, scheidet aus; der Letzte gewinnt.","dartsPerTurn":3,"vars":{"hp":100},"labels":{"hp":"Punkte"},"onDart":[{"if":"dart.triple","set":{"others.hp":"hp - 10"}}],"eliminated":"hp <= 0","win":"false"}

Beschreibung: Jede Aufnahme wird eine zufällige Zahl von 1 bis 20 als Ziel gezogen. Single 1 Punkt, Double 2, Triple 3. Wer zuerst 15 Punkte hat, gewinnt.
{"name":"Zufallsziel","description":"Vor jeder Aufnahme wird eine Zahl von 1 bis 20 ausgelost. Treffer darauf zählen 1 (Single), 2 (Double) oder 3 (Triple) Punkte. Wer zuerst 15 Punkte hat, gewinnt.","dartsPerTurn":3,"vars":{"score":0,"target":0},"labels":{"score":"Punkte","target":"Ziel"},"targets":["target"],"onTurnStart":[{"set":{"target":"random(1, 20)"}}],"onDart":[{"if":"dart.segment == target","set":{"score":"score + dart.mult"}}],"win":"score >= 15"}

Wenn die Beschreibung Lücken hat, triff eine vernünftige, übliche Annahme und nenne sie in "description". Wenn das Spiel sonst nie enden würde, setze ein sinnvolles Rundenlimit.`;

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

/** Zieht den Text aus den verschiedenen Antwortformaten der Modelle. */
function extractText(result) {
  if (!result) return '';
  if (typeof result === 'string') return result;
  if (typeof result.response === 'string') return result.response;
  if (result.response && typeof result.response === 'object') {
    return JSON.stringify(result.response);
  }
  const choice = result.choices?.[0];
  if (choice?.message?.content) return choice.message.content;
  if (typeof choice?.text === 'string') return choice.text;
  if (typeof result.output_text === 'string') return result.output_text;
  if (Array.isArray(result.output)) {
    const parts = [];
    for (const item of result.output) {
      if (item.type === 'message' && Array.isArray(item.content)) {
        for (const c of item.content) if (typeof c.text === 'string') parts.push(c.text);
      }
    }
    return parts.join('');
  }
  return '';
}

/** Erstes vollständiges JSON-Objekt im Text. */
function extractJson(text) {
  const start = text.indexOf('{');
  if (start < 0) return null;
  let depth = 0;
  let inString = false;
  for (let i = start; i < text.length; i++) {
    const c = text[i];
    if (inString) {
      if (c === '\\') i++;
      else if (c === '"') inString = false;
      continue;
    }
    if (c === '"') inString = true;
    else if (c === '{') depth++;
    else if (c === '}' && --depth === 0) {
      try {
        return JSON.parse(text.slice(start, i + 1));
      } catch (_) {
        return null;
      }
    }
  }
  return null;
}

export async function handleAiMode(request, env) {
  if (request.method === 'OPTIONS') return json({});
  if (request.method !== 'POST') return json({ error: 'POST erwartet' }, 405);

  let body;
  try {
    body = await request.json();
  } catch (_) {
    return json({ error: 'Ungültige Anfrage' }, 400);
  }
  const text = typeof body.text === 'string' ? body.text.trim() : '';
  if (!text) return json({ error: 'Bitte beschreibe den Spielmodus.' }, 400);
  if (text.length > MAX_TEXT) {
    return json({ error: `Beschreibung ist zu lang (max. ${MAX_TEXT} Zeichen).` }, 400);
  }

  // Tageslimit (schützt das Gratis-Kontingent).
  const quota = env.QUOTA.get(env.QUOTA.idFromName('global'));
  const q = await (await quota.fetch('https://quota/take')).json();
  if (!q.ok) {
    return json({ error: 'Das Tageslimit für neue Modi ist erreicht. Bitte morgen erneut versuchen.' }, 429);
  }

  let user = `Beschreibung: ${text}`;
  if (body.previous && typeof body.previous === 'object') {
    user += `\n\nBisherige Regeln:\n${JSON.stringify(body.previous).slice(0, 4000)}`;
  }
  if (typeof body.feedback === 'string' && body.feedback.trim()) {
    user += `\n\nÄnderungswunsch des Spielers: ${body.feedback.trim().slice(0, MAX_TEXT)}`;
  }
  if (typeof body.error === 'string' && body.error.trim()) {
    user += `\n\nDie bisherigen Regeln sind fehlerhaft: ${body.error.trim().slice(0, 500)}\nKorrigiere das.`;
  }
  user += '\n\nAntworte nur mit dem JSON-Objekt.';

  const messages = [
    { role: 'system', content: SYSTEM },
    { role: 'user', content: user },
  ];

  let lastError = 'Die KI hat keine gültigen Regeln geliefert.';
  for (const model of MODELS) {
    try {
      const result = await env.AI.run(model, { messages, max_tokens: 4000 });
      const rules = extractJson(extractText(result));
      if (rules && typeof rules === 'object' && rules.name && rules.win !== undefined) {
        return json({ rules, model });
      }
    } catch (e) {
      lastError = `KI nicht erreichbar (${String(e).slice(0, 200)})`;
    }
  }
  return json({ error: lastError }, 502);
}

/** Zählt KI-Aufrufe pro Tag (UTC). */
export class Quota {
  constructor(state) {
    this.state = state;
  }

  // Optional: ?limit=N für andere Zähler (z. B. Feedback pro Absender).
  async fetch(request) {
    const param = Number(new URL(request.url).searchParams.get('limit'));
    const limit = param > 0 ? param : DAILY_LIMIT;
    const day = new Date().toISOString().slice(0, 10);
    const stored = (await this.state.storage.get('q')) || { day, n: 0 };
    const current = stored.day === day ? stored : { day, n: 0 };
    if (current.n >= limit) {
      return Response.json({ ok: false, n: current.n });
    }
    current.n++;
    await this.state.storage.put('q', current);
    return Response.json({ ok: true, n: current.n });
  }
}
