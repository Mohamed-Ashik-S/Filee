// Copies the agent's instructions, tools and the form-reader prompt into the phone app, so the
// app and the web version behave the same. Run after changing lib/agent.js or lib/gemini.js:
//   node tools/export-mobile-agent.js
const fs = require('fs');
const path = require('path');
const { INSTRUCTIONS, TOOLS } = require('../lib/agent');
const { PROMPT } = require('../lib/gemini');

const dir = path.join(__dirname, '..', 'mobile', 'assets', 'agent');
fs.mkdirSync(dir, { recursive: true });
fs.writeFileSync(path.join(dir, 'config.json'), `${JSON.stringify({ instructions: INSTRUCTIONS, tools: TOOLS, readerPrompt: PROMPT }, null, 1)}\n`);
console.log('wrote mobile/assets/agent/config.json');
