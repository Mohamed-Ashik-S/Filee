// Voice agent rules on the phone side: masking, checks, confirmations, finishing. Run with: npm test
const assert = require('assert');
const fs = require('fs');
const path = require('path');

let passed = 0;
const test = async (name, fn) => { await fn(); passed++; console.log('ok  -', name); };

(async () => {
  const A = await import('../public/js/agent-core.js');
  const { buildInstructions, TOOLS } = require('../lib/agent');
  const load = (id) => JSON.parse(fs.readFileSync(path.join(__dirname, '..', 'public', 'forms', `${id}.json`), 'utf8'));
  const au = load('au-withdrawal-slip');
  const manipur = load('manipur-old-age-pension');
  const fresh = () => { const s = A.newSession([au, manipur]); return s; };
  const say = (s, text) => A.prepareUserMessage(s, text);

  await test('personal numbers are masked before they leave the phone, and put back only on the form', () => {
    const m = new A.Masker();
    const out = m.mask('my account is 1234 5678 9012 and email ramesh@gmail.com, amount 500');
    assert.ok(!/1234|9012|ramesh@/.test(out), out);
    assert.ok(/<NUM_1>/.test(out) && /<EMAIL_1>/.test(out));
    assert.ok(/amount 500/.test(out), 'short numbers stay readable');
    assert.strictEqual(m.unmask('<NUM_1>'), '123456789012');
    assert.strictEqual(m.mask('१२३४५६'), '<NUM_2>', 'Hindi digits are masked too');
    assert.strictEqual(m.mask('again 123456789012'), 'again <NUM_1>', 'same number, same token');
  });

  await test('the agent skill hides positions and answers, marks typed and automatic fields', () => {
    const skill = A.buildSkill(au);
    const json = JSON.stringify(skill);
    assert.ok(!/"box"|"x":/.test(json));
    const f = Object.fromEntries(skill.fields.map((x) => [x.id, x]));
    assert.strictEqual(f.bank_account.input, 'type');
    assert.strictEqual(f.full_name.input, 'voice');
    assert.ok(f.amount_words.auto && f.date.auto);
    const m = Object.fromEntries(A.buildSkill(manipur).fields.map((x) => [x.id, x]));
    assert.strictEqual(m.aadhaar.input, 'type');
    assert.strictEqual(m.ifsc.input, 'type');
    assert.strictEqual(m.gender.input, 'choose');
  });

  await test('set_fields fills several answers, words the amount, and needs a confirm for spoken amounts', async () => {
    const s = fresh();
    await A.execTool(s, 'open_form', { form_id: 'au-withdrawal-slip' });
    assert.ok(s.answers.date, 'today is filled automatically');
    say(s, 'मेरा नाम रमेश कुमार सिंह है, पाँच हज़ार निकालने हैं, branch T Nagar');
    const r = await A.execTool(s, 'set_fields', { fields: [
      { field_id: 'full_name', value: 'रमेश कुमार सिंह' }, { field_id: 'amount', value: '5000' }, { field_id: 'branch', value: 'T Nagar' }] });
    assert.deepStrictEqual(r.response.results.map((x) => x.status), ['filled', 'filled', 'filled']);
    assert.strictEqual(s.answers.amount_words, 'FIVE THOUSAND RUPEES');
    assert.ok(s.unconfirmed.has('amount'));
    assert.deepStrictEqual(r.response.still_empty, ['bank_account']);
  });

  await test('an invented name is rejected (the model may only use the person\'s words)', async () => {
    const s = fresh();
    await A.execTool(s, 'open_form', { form_id: 'au-withdrawal-slip' });
    say(s, 'mujhe paise nikalne hain');
    const r = await A.execTool(s, 'set_fields', { fields: [{ field_id: 'full_name', value: 'Gokulnath Ravi' }] });
    assert.strictEqual(r.response.results[0].status, 'rejected');
    assert.ok(!s.answers.full_name);
  });

  await test('bad values are rejected with a reason the agent can explain', async () => {
    const s = fresh();
    await A.execTool(s, 'open_form', { form_id: 'au-withdrawal-slip' });
    say(s, 'account 12345');
    const masked = s.masker.mask('12345');
    const r = await A.execTool(s, 'set_fields', { fields: [{ field_id: 'bank_account', value: masked }, { field_id: 'date', value: '01/01/2020' }] });
    assert.match(r.response.results[0].reason, /9 to 18 digits/);
    assert.match(r.response.results[1].reason, /automatically/);
  });

  await test('typed values go on the form, count as confirmed, and the model only learns "filled"', async () => {
    const s = fresh();
    await A.execTool(s, 'open_form', { form_id: 'au-withdrawal-slip' });
    const w = await A.execTool(s, 'request_typing', { field_id: 'bank_account' });
    assert.ok(w.waiting);
    const f = au.fields.find((x) => x.id === 'bank_account');
    assert.strictEqual(A.typedValue(s, f, '12345').ok, false);
    assert.ok(A.typedValue(s, f, '123456789012').ok);
    assert.strictEqual(s.answers.bank_account, '123456789012');
    assert.ok(s.confirmed.has('bank_account') && !s.awaiting);
    assert.ok(!JSON.stringify(A.stateSummary(s)).includes('123456789012'));
  });

  await test('review and finish are refused until everything is filled and confirmed', async () => {
    const s = fresh();
    await A.execTool(s, 'open_form', { form_id: 'au-withdrawal-slip' });
    say(s, 'Ramesh Kumar Singh, 5000, T Nagar');
    await A.execTool(s, 'set_fields', { fields: [{ field_id: 'full_name', value: 'Ramesh Kumar Singh' }, { field_id: 'amount', value: '5000' }, { field_id: 'branch', value: 'T Nagar' }] });
    assert.ok((await A.execTool(s, 'show_review')).response.refused, 'account number still empty');
    A.typedValue(s, au.fields.find((x) => x.id === 'bank_account'), '123456789012');
    assert.ok((await A.execTool(s, 'show_review')).response.refused, 'amount not confirmed');
    assert.ok((await A.execTool(s, 'finish')).response.refused);
    await A.execTool(s, 'confirm_values', { field_ids: ['amount'] });
    say(s, 'haan sahi hai');
    assert.ok(s.confirmed.has('amount') && !s.unconfirmed.size);
    const rv = await A.execTool(s, 'show_review');
    assert.ok(rv.waiting && !rv.response.refused);
    assert.ok((await A.execTool(s, 'finish')).response.refused, 'review not confirmed yet');
    const note = say(s, 'हाँ, सब सही है');
    assert.match(note, /confirmed the review/);
    assert.ok((await A.execTool(s, 'finish')).response.ok);
  });

  await test('saying no to a confirmation clears the value so it is asked again', async () => {
    const s = fresh();
    await A.execTool(s, 'open_form', { form_id: 'au-withdrawal-slip' });
    say(s, '5000');
    await A.execTool(s, 'set_fields', { fields: [{ field_id: 'amount', value: s.masker.mask('5000') }] });
    await A.execTool(s, 'confirm_values', { field_ids: ['amount'] });
    const note = say(s, 'नहीं, गलत है');
    assert.match(note, /wrong/);
    assert.ok(!s.answers.amount && !s.answers.amount_words);
  });

  await test('yes / no inside natural sentences', () => {
    for (const t of ['haan', 'haan sahi hai', 'जी हाँ', 'हाँ, सब सही है', 'yes that is right', 'ok']) assert.strictEqual(A.yesNo(t), 'yes', t);
    for (const t of ['nahi', 'नहीं, गलत है', 'no it is wrong', 'galat hai']) assert.strictEqual(A.yesNo(t), 'no', t);
    assert.strictEqual(A.yesNo('mera naam Ramesh hai'), null);
  });

  await test('server instructions include the form skill and state but never positions', () => {
    const s = fresh();
    A.openFormIn(s, au);
    const text = buildInstructions({ skill: A.buildSkill(au), catalog: A.buildCatalog([au, manipur]), state: A.stateSummary(s), lang: 'hi' });
    assert.match(text, /bank_account.*input type/);
    assert.match(text, /amount_words.*FILLED AUTOMATICALLY/);
    assert.match(text, /manipur-old-age-pension/);
    assert.ok(!/"x":|box/.test(text));
    assert.deepStrictEqual(TOOLS.map((t) => t.name).sort(), ['clear_field', 'confirm_values', 'find_form_online', 'finish', 'open_form', 'request_photo', 'request_typing', 'set_fields', 'set_form_language', 'set_language', 'show_find_guide', 'show_review']);
  });

  await test('photo reader JSON: extra text after it, or cut off part way', () => {
    const { parseJson } = require('../lib/gemini');
    assert.deepStrictEqual(parseJson('{"fields":[{"a":1}]} and some notes'), { fields: [{ a: 1 }] });
    const cut = parseJson('{"title_en":"X","fields":[{"a":1,"b":"has } inside"},{"a":2},{"a":3,"b":"cut');
    assert.deepStrictEqual(cut.fields.map((f) => f.a), [1, 2]);
  });

  await test('names said in Hindi may be written in English letters, invented ones may not', () => {
    assert.ok(A.grounded('RAMESH KUMAR SINGH', ['मेरा नाम रमेश कुमार सिंह है']));
    assert.ok(A.grounded('Mohamed Ashik', ['मेरा नाम मोहम्मद आशिक है']));
    assert.ok(A.grounded('Chennai', ['मैं चेन्नई में रहता हूँ']));
    assert.ok(!A.grounded('Gokulnath Ravi', ['मुझे पैसे निकालने हैं']));
    assert.ok(!A.grounded('Rahul Sharma', ['मेरा नाम रमेश है']));
  });

  await test('a Hindi name written in English letters needs the spelling confirmed', async () => {
    const s = fresh();
    await A.execTool(s, 'open_form', { form_id: 'au-withdrawal-slip' });
    say(s, 'मेरा नाम रमेश कुमार सिंह है');
    const r = await A.execTool(s, 'set_fields', { fields: [{ field_id: 'full_name', value: 'Ramesh Kumar Singh' }] });
    assert.strictEqual(r.response.results[0].status, 'filled');
    assert.ok(s.unconfirmed.has('full_name'));
  });

  console.log(`\n${passed} agent tests passed`);
})().catch((e) => { console.error('\nFAILED:', e.message); process.exit(1); });
