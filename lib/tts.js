// Natural voice for Fillyyy's replies: Google's AI voice (Gemini TTS), returned as WAV audio.
// The phone falls back to its own voice if this fails. Key stays on the server.
const { getKey } = require('./agent');

const MODEL = process.env.GEMINI_TTS_MODEL || 'gemini-3.8-flash-lite-tts';
const VOICE = process.env.GEMINI_TTS_VOICE || 'Kore';
const MAX_CHARS = 400;

const hits = new Map();
function rateLimited(ip) {
  const now = Date.now();
  const list = (hits.get(ip) || []).filter((t) => now - t < 60000);
  list.push(now);
  hits.set(ip, list);
  if (hits.size > 5000) hits.clear();
  return list.length > 60;
}

// body: { text, lang } -> { status, audio (Buffer, audio/wav) } or { status, json }
async function handleTts(body, ip = 'local') {
  const key = getKey();
  if (!key) return { status: 503, json: { error: 'no_key' } };
  if (rateLimited(ip)) return { status: 429, json: { error: 'rate' } };
  const text = String((body && body.text) || '').trim();
  if (!text || text.length > MAX_CHARS) return { status: 400, json: { error: 'bad_request' } };
  const style = body.lang === 'hi'
    ? 'Speak in natural Hindi, warmly and calmly, at a relaxed pace, like a kind helper at a bank counter:'
    : 'Speak in natural Indian English, warmly and calmly, at a relaxed pace, like a kind helper at a bank counter:';
  const ctrl = new AbortController();
  const timer = setTimeout(() => ctrl.abort(), 12000);
  try {
    const r = await fetch(`https://generativelanguage.googleapis.com/v1beta/models/${encodeURIComponent(MODEL)}:generateContent`, {
      method: 'POST',
      signal: ctrl.signal,
      headers: { 'Content-Type': 'application/json', 'x-goog-api-key': key },
      body: JSON.stringify({
        contents: [{ parts: [{ text: `${style} ${text}` }] }],
        generationConfig: { responseModalities: ['AUDIO'], speechConfig: { voiceConfig: { prebuiltVoiceConfig: { voiceName: VOICE } } } },
      }),
    });
    const j = await r.json().catch(() => ({}));
    const part = j.candidates && j.candidates[0] && (j.candidates[0].content.parts || []).find((p) => p.inlineData);
    if (!r.ok || !part) return { status: 502, json: { error: 'tts' } };
    let audio = Buffer.from(part.inlineData.data, 'base64');
    if (!/wav/i.test(part.inlineData.mimeType)) audio = wav(audio, 24000); // raw PCM -> WAV
    return { status: 200, audio };
  } catch {
    return { status: 504, json: { error: 'tts_timeout' } };
  } finally {
    clearTimeout(timer);
  }
}

// 16-bit mono PCM -> WAV file
function wav(pcm, rate) {
  const h = Buffer.alloc(44);
  h.write('RIFF', 0); h.writeUInt32LE(36 + pcm.length, 4); h.write('WAVE', 8); h.write('fmt ', 12);
  h.writeUInt32LE(16, 16); h.writeUInt16LE(1, 20); h.writeUInt16LE(1, 22); h.writeUInt32LE(rate, 24);
  h.writeUInt32LE(rate * 2, 28); h.writeUInt16LE(2, 32); h.writeUInt16LE(16, 34); h.write('data', 36); h.writeUInt32LE(pcm.length, 40);
  return Buffer.concat([h, pcm]);
}

module.exports = { handleTts };
