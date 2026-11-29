const { handleExtract } = require('../lib/extract');

module.exports = async (req, res) => {
  if (req.method !== 'POST') return res.status(405).json({ error: 'POST only' });
  const out = await handleExtract(req.body);
  res.status(out.status).json(out.json);
};
