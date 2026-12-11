const { handleTts } = require('../lib/tts');

module.exports = async (req, res) => {
  if (req.method !== 'POST') return res.status(405).json({ error: 'POST only' });
  const ip = String(req.headers['x-forwarded-for'] || '').split(',')[0].trim() || 'unknown';
  const out = await handleTts(req.body, ip);
  if (out.audio) { res.setHeader('Content-Type', 'audio/wav'); return res.status(200).send(out.audio); }
  res.status(out.status).json(out.json);
};
