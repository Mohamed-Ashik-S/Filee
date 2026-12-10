const { getKey } = require('../lib/extract');

module.exports = (req, res) => {
  res.status(200).json({ ok: true, mode: getKey() ? 'real' : 'demo', agent: !!getKey() });
};
