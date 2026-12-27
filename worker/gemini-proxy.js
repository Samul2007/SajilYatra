// SajilYatra AI assistant: a tiny "waiter" between the app and Gemini.
// The secret key lives here (Cloudflare secret), never in the app.
//
// App sends:   POST { "messages": [{ "role": "user" | "model", "text": "..." }],
//                     "context": "routes, stops and fares the AI may use",
//                     "lang": "en" | "ne" }
// App gets:    { "reply": "..." }   or   { "error": "..." }

const MODEL = 'gemini-3.5-flash-lite'; // change here if Google renames it
const MAX_MESSAGES = 12; // only the last few turns are sent
const MAX_TEXT = 1000; // characters per message
const MAX_CONTEXT = 8000; // characters of route data
const MAX_IMAGE_BASE64 = 7_000_000;

async function recognizeVehicle(image, env) {
  if (!image || typeof image.data !== 'string' ||
      typeof image.mimeType !== 'string') {
    return json({ error: 'Choose a clear vehicle photo' }, 400);
  }
  if (!['image/jpeg', 'image/png', 'image/webp'].includes(image.mimeType)) {
    return json({ error: 'Use a JPEG, PNG, or WebP photo' }, 415);
  }
  if (image.data.length === 0 || image.data.length > MAX_IMAGE_BASE64 ||
      !/^[A-Za-z0-9+/]+={0,2}$/.test(image.data)) {
    return json({ error: 'The photo is empty or too large' }, 413);
  }

  const prompt = [
    'Classify the main public transport vehicle in this photo for a Kathmandu Valley transit app.',
    'Return only JSON with keys type, confidence, and description.',
    'type must be exactly one of: bus, microbus, tempo, unknown.',
    'Use bus for a full-size passenger bus, microbus for a small passenger minibus/van, and tempo for a three-wheeled passenger tempo.',
    'Use unknown when the vehicle is not one of these, is obscured, or the image is not clear enough. Do not guess.',
    'confidence must be a number from 0 to 1. description must be one short visual reason, with no plate number.',
  ].join(' ');
  let response;
  try {
    response = await fetch(
      `https://generativelanguage.googleapis.com/v1beta/models/${MODEL}:generateContent`,
      {
        method: 'POST',
        headers: {
          'content-type': 'application/json',
          'x-goog-api-key': env.GEMINI_API_KEY,
        },
        body: JSON.stringify({
          contents: [{
            role: 'user',
            parts: [
              { text: prompt },
              { inlineData: { mimeType: image.mimeType, data: image.data } },
            ],
          }],
          generationConfig: {
            temperature: 0,
            responseMimeType: 'application/json',
            maxOutputTokens: 160,
          },
        }),
      },
    );
  } catch {
    return json({ error: 'Could not reach the recognition service' }, 502);
  }

  if (!response.ok) {
    return json({ error: 'Vehicle recognition is temporarily unavailable' }, 502);
  }
  let output;
  try {
    const data = await response.json();
    output = data?.candidates?.[0]?.content?.parts
      ?.map((part) => part.text || '')
      .join('')
      .trim();
  } catch {
    return json({ error: 'The recognition service returned an invalid result' }, 502);
  }
  let result;
  try {
    result = JSON.parse(output);
  } catch {
    return json({ error: 'The recognition service returned an invalid result' }, 502);
  }
  const types = ['bus', 'microbus', 'tempo', 'unknown'];
  const type = types.includes(result?.type) ? result.type : 'unknown';
  const confidence = Number(result?.confidence);
  return json({
    type,
    confidence: Number.isFinite(confidence)
      ? Math.min(1, Math.max(0, confidence))
      : 0,
    description: typeof result?.description === 'string'
      ? result.description.slice(0, 160)
      : '',
  });
}

const json = (body, status = 200) =>
  new Response(JSON.stringify(body), {
    status,
    headers: { 'content-type': 'application/json; charset=utf-8' },
  });

export default {
  async fetch(request, env) {
    if (request.method !== 'POST') return json({ error: 'POST only' }, 405);

    // Optional shared password so random people on the internet cannot use your
    // free quota. Set APP_TOKEN in Cloudflare and send it as "x-app-token".
    if (env.APP_TOKEN && request.headers.get('x-app-token') !== env.APP_TOKEN) {
      return json({ error: 'Not allowed' }, 401);
    }

    let body;
    try {
      body = await request.json();
    } catch {
      return json({ error: 'Bad request' }, 400);
    }

    if (body.action === 'recognize_vehicle') {
      return recognizeVehicle(body.image, env);
    }

    const messages = Array.isArray(body.messages) ? body.messages : [];
    const contents = messages
      .slice(-MAX_MESSAGES)
      .filter((m) => m && typeof m.text === 'string' && m.text.trim())
      .map((m) => ({
        role: m.role === 'model' ? 'model' : 'user',
        parts: [{ text: m.text.slice(0, MAX_TEXT) }],
      }));
    if (contents.length === 0 || contents[contents.length - 1].role !== 'user') {
      return json({ error: 'Send a question' }, 400);
    }

    const context = String(body.context || '').slice(0, MAX_CONTEXT);
    const nepali = body.lang === 'ne';
    const system = [
      'You are the SajilYatra travel assistant for public transport in Kathmandu Valley, Nepal.',
      nepali
        ? 'Reply in Nepali (Devanagari) unless the user writes in English.'
        : 'Reply in English unless the user writes in Nepali, then reply in Nepali.',
      'Use ONLY the route, stop and fare data below. If the answer is not in it, say you do not know. Never invent buses, stops or prices.',
      'Keep answers short, friendly and simple (a few sentences).',
      'If the question is unclear, for example it does not say where the user starts or where they are going, ask one short follow-up question instead of guessing.',
      'If the user seems in danger, tell them to use the SOS button in the app or call 100 (police).',
      '--- DATA ---',
      context || '(no data given)',
    ].join('\n');

    const url = `https://generativelanguage.googleapis.com/v1beta/models/${MODEL}:generateContent`;
    let res;
    try {
      res = await fetch(url, {
        method: 'POST',
        headers: {
          'content-type': 'application/json',
          'x-goog-api-key': env.GEMINI_API_KEY,
        },
        body: JSON.stringify({
          systemInstruction: { parts: [{ text: system }] },
          contents,
          generationConfig: { temperature: 0.3, maxOutputTokens: 500 },
        }),
      });
    } catch {
      return json({ error: 'Could not reach the AI' }, 502);
    }

    if (!res.ok) {
      // 429 = free limit reached for now.
      if (res.status === 429) return json({ error: 'Busy, try again soon' }, 502);
      // Shows Google's reason while we set things up. Remove the detail later.
      let why = '';
      try {
        why = (await res.json())?.error?.message || '';
      } catch {}
      return json({ error: `AI error ${res.status}: ${why}`.slice(0, 300) }, 502);
    }
    const data = await res.json();
    const reply = data?.candidates?.[0]?.content?.parts
      ?.map((p) => p.text || '')
      .join('')
      .trim();
    return json({ reply: reply || 'Sorry, I could not answer that.' });
  },
};
