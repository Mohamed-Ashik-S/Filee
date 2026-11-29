// Shared by server.js (Docker) and api/extract.js (Vercel).
// With no GEMINI_API_KEY we answer {mode:"demo"} and the browser uses a sample form.
const { readFormWithGemini } = require('./gemini');

// The placeholder from .env.example ("your-key-here") counts as "no key".
function getKey() {
  const k = (process.env.GEMINI_API_KEY || '').trim();
  if (!k || /^your[-_ ]/i.test(k)) return '';
  return k;
}

async function handleExtract(body) {
  const key = getKey();
  if (!key) {
    return { status: 200, json: { mode: 'demo', message: 'key not set' } };
  }
  if (!body || typeof body.image !== 'string' || body.image.length < 100) {
    return { status: 400, json: { error: 'No image received.' } };
  }
  try {
    const form = await readFormWithGemini(body.image, body.mimeType || 'image/jpeg', key);
    return { status: 200, json: { mode: 'real', form } };
  } catch (err) {
    console.error('Gemini error:', err.message);
    return { status: 502, json: { error: err.message } };
  }
}

module.exports = { handleExtract, getKey };
