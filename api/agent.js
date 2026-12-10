const { handleAgent } = require('../lib/agent');

module.exports = async (req, res) => {
  if (req.method !== 'POST') return res.status(405).json({ error: 'POST only' });
  const ip = String(req.headers['x-forwarded-for'] || '').split(',')[0].trim() || 'unknown';
  const out = await handleAgent(req.body, ip);
  res.status(out.status).json(out.json);
};
