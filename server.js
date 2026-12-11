// Express server used for Docker / local runs. Vercel uses the functions in /api instead.
const express = require('express');
const path = require('path');
const { handleExtract, getKey } = require('./lib/extract');
const { handleAgent } = require('./lib/agent');
const { handleTts } = require('./lib/tts');

const app = express();
const PORT = process.env.PORT || 3000;

app.use(express.json({ limit: '8mb' }));
app.use(express.static(path.join(__dirname, 'public')));

app.get('/api/health', (req, res) => {
  res.json({ ok: true, mode: getKey() ? 'real' : 'demo', agent: !!getKey() });
});

app.post('/api/agent', async (req, res) => {
  const out = await handleAgent(req.body, req.ip);
  res.status(out.status).json(out.json);
});

app.post('/api/tts', async (req, res) => {
  const out = await handleTts(req.body, req.ip);
  if (out.audio) return res.type('audio/wav').send(out.audio);
  res.status(out.status).json(out.json);
});

app.post('/api/extract', async (req, res) => {
  const out = await handleExtract(req.body);
  res.status(out.status).json(out.json);
});

app.listen(PORT, '0.0.0.0', () => {
  console.log(`Filee running on http://localhost:${PORT}`);
  console.log(getKey() ? 'Upload mode: real (Gemini key found)' : 'Upload mode: demo (no GEMINI_API_KEY set)');
});
