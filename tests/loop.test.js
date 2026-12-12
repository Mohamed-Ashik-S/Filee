// The agent loop with a scripted fake model: failed tools, long chats, the keypad rule and silent turns.
// Run with: npm test
const assert = require('assert');
const fs = require('fs');
const path = require('path');
const { buildInstructions } = require('../lib/agent');

let passed = 0;
const test = async (name, fn) => { await fn(); passed++; console.log('ok  -', name); };

// What Gemini needs: starts with the person, and every function call is answered in the next entry
function assertValidHistory(contents) {
  assert.strictEqual(contents[0].role, 'user', 'the chat starts with the person');
  contents.forEach((c, i) => {
    const calls = c.parts.filter((p) => p.functionCall).map((p) => p.functionCall.name);
    if (!calls.length) return;
    const next = contents[i + 1];
    assert.ok(next && next.role === 'user', `call at ${i} has no answer`);
    const answers = next.parts.filter((p) => p.functionResponse).map((p) => p.functionResponse.name);
    assert.deepStrictEqual(answers.slice().sort(), calls.slice().sort(), `calls at ${i} are not all answered`);
  });
}

// A fake model that plays a script and checks every conversation it is sent
function fakeModel(session, script) {
  const sent = [];
  const callModel = async () => {
    assertValidHistory(session.contents);
    sent.push(session.contents.length);
    const step = script.shift();
    if (!step) throw new Error('the script ran out');
    return { role: 'model', parts: step };
  };
  return { callModel, sent };
}
const say = (text) => ({ text });
const call = (name, args = {}) => ({ functionCall: { name, args } });

(async () => {
  const A = await import('../public/js/agent-core.js');
  const load = (id) => JSON.parse(fs.readFileSync(path.join(__dirname, '..', 'public', 'forms', `${id}.json`), 'utf8'));
  const au = load('au-withdrawal-slip');
  const fresh = () => A.newSession([au]);
  const person = (s, text) => s.contents.push({ role: 'user', parts: [{ text: A.prepareUserMessage(s, text) }] });

  await test('a tool that throws still gets an answer, and the next turn works', async () => {
    const s = fresh();
    const keypadOpens = [];
    const ui = { openKeypad: async (f) => { keypadOpens.push(f.id); throw new Error('screen busy'); } };
    person(s, 'AU bank se paise nikalne hain');
    const m = fakeModel(s, [
      [say('Opening the form.'), call('open_form', { form_id: 'au-withdrawal-slip' }), call('request_typing', { field_id: 'bank_account' })],
      [say('Sorry, the keypad did not open. What is your name?')],
      [say('Thank you.')],
    ]);
    const t1 = await A.agentTurn(s, { callModel: m.callModel, ui });
    assert.deepStrictEqual(keypadOpens, ['bank_account']);
    assert.strictEqual(s.awaiting, null, 'a failed keypad does not leave the app waiting');
    assert.ok(!t1.waiting);
    const answers = s.contents[2].parts.map((p) => p.functionResponse);
    assert.strictEqual(answers.length, 2);
    assert.ok(answers[1].response.error, 'the failed call is answered with an error');
    assertValidHistory(s.contents);
    person(s, 'Ramesh Kumar');
    await A.agentTurn(s, { callModel: m.callModel, ui });
    assertValidHistory(s.contents);
  });

  await test('a call left without an answer is closed before the next request', () => {
    const contents = [
      { role: 'user', parts: [{ text: 'hello' }] },
      { role: 'model', parts: [call('open_form', { form_id: 'x' }), call('set_fields', { fields: [] })] },
      { role: 'user', parts: [{ functionResponse: { name: 'open_form', response: { ok: true } } }, { text: 'and again' }] },
      { role: 'model', parts: [call('show_review')] },
    ];
    A.closeDanglingCalls(contents);
    assertValidHistory(contents);
    assert.strictEqual(contents.length, 5);
    assert.ok(contents[2].parts[1].functionResponse.response.error);
    assert.strictEqual(contents[2].parts[2].text, 'and again', 'the person\'s words stay, after the answers');
  });

  await test('a 100-entry chat is trimmed under the server limit without splitting a call from its answer', async () => {
    const s = fresh();
    while (s.contents.length < 100) {
      s.contents.push({ role: 'user', parts: [{ text: `message ${s.contents.length}` }] });
      s.contents.push({ role: 'model', parts: [say('ok'), call('set_fields', { fields: [] })] });
      s.contents.push({ role: 'user', parts: [{ functionResponse: { name: 'set_fields', response: { results: [] } } }] });
      s.contents.push({ role: 'model', parts: [say('next?')] });
    }
    person(s, 'last message');
    const m = fakeModel(s, [[say('Got it.')]]);
    await A.agentTurn(s, { callModel: m.callModel, ui: {} });
    assert.ok(m.sent[0] <= A.MAX_SENT_CONTENTS, `sent ${m.sent[0]} entries`);
    assert.ok(m.sent[0] <= 80, 'under the server limit');
    assert.strictEqual(s.contents[0].parts[0].text, A.TRIM_NOTE, 'the model is told the chat was shortened');
    assert.ok(JSON.stringify(s.contents).length < 60000);
    assert.ok(s.contents.some((c) => c.parts.some((p) => p.text && p.text.includes('last message'))), 'the newest message is kept');
    assertValidHistory(s.contents);
  });

  await test('a long scripted chat never reaches the server limit', async () => {
    const s = fresh();
    for (let i = 0; i < 60; i++) {
      person(s, `answer ${i}`);
      const m = fakeModel(s, [[say('ok'), call('clear_field', { field_id: 'branch' })], [say('next?')]]);
      await A.agentTurn(s, { callModel: m.callModel, ui: {} });
      assert.ok(m.sent.every((n) => n <= A.MAX_SENT_CONTENTS + 2), `sent ${m.sent}`);
    }
    assertValidHistory(s.contents);
  });

  await test('the keypad opens from the tool call, and the fixed rule ignores the model\'s words', async () => {
    const s = fresh();
    const opened = [];
    const ui = { openKeypad: async (f) => { opened.push(f.id); } };
    person(s, 'AU bank withdrawal');
    let m = fakeModel(s, [[say('Please type your account number.'), call('open_form', { form_id: 'au-withdrawal-slip' }), call('request_typing', { field_id: 'bank_account' })]]);
    const t = await A.agentTurn(s, { callModel: m.callModel, ui });
    assert.ok(t.waiting);
    assert.deepStrictEqual(opened, ['bank_account']);
    assert.strictEqual(A.nextTypedField(s), null, 'nothing more while the keypad waits');

    // The model says "type" while the next empty field is a name: the app does not open a keypad
    const s2 = fresh();
    await A.execTool(s2, 'open_form', { form_id: 'au-withdrawal-slip' });
    person(s2, 'hello');
    m = fakeModel(s2, [[say('Please type your account number.')]]);
    await A.agentTurn(s2, { callModel: m.callModel, ui });
    assert.strictEqual(A.nextTypedField(s2), null, 'full_name comes first and is spoken');

    // The account number is next, but spoken fields remain: the voice and the keypad must not differ
    A.prepareUserMessage(s2, 'Ramesh Kumar');
    await A.execTool(s2, 'set_fields', { fields: [{ field_id: 'full_name', value: 'Ramesh Kumar' }] });
    assert.strictEqual(A.nextTypedField(s2), null, 'the branch is still to be asked aloud');
    for (const f of au.fields) if (A.inputMethod(f) !== 'type' && !s2.answers[f.id]) s2.answers[f.id] = 'X';
    assert.strictEqual(A.nextTypedField(s2).id, 'bank_account');
    s2.typingDeclined.add('bank_account');
    assert.strictEqual(A.nextTypedField(s2), null, 'a keypad the person closed is not forced open again');
    s2.typingDeclined.clear();
    s2.unconfirmed.add('amount');
    assert.strictEqual(A.nextTypedField(s2), null, 'confirming spoken numbers comes first');
  });

  await test('a turn that runs out of rounds without speaking gets a line from the app', async () => {
    const s = fresh();
    await A.execTool(s, 'open_form', { form_id: 'au-withdrawal-slip' });
    person(s, 'hmm');
    const loop = Array.from({ length: 5 }, () => [call('clear_field', { field_id: 'branch' })]);
    const m = fakeModel(s, loop);
    const t = await A.agentTurn(s, { callModel: m.callModel, ui: {}, maxRounds: 5 });
    assert.ok(t.limit);
    assert.deepStrictEqual(t.spoken, []);
    assertValidHistory(s.contents);
    const line = A.silentTurnLine(s);
    assert.strictEqual(line.key, 'askField');
    assert.strictEqual(line.field.id, 'full_name');
    s.awaiting = { kind: 'typing', ids: ['bank_account'] };
    assert.strictEqual(A.silentTurnLine(s).key, 'askType');
    assert.strictEqual(A.silentTurnLine(fresh()).key, 'sayAgain');
  });

  await test('the fast path stops after one call only when every action worked', async () => {
    const s = fresh();
    person(s, 'AU bank');
    const m = fakeModel(s, [[say('Opened.'), call('open_form', { form_id: 'au-withdrawal-slip' })], [say('second')]]);
    const t = await A.agentTurn(s, { callModel: m.callModel, ui: {}, fastPath: true });
    assert.deepStrictEqual(t.spoken, ['Opened.']);
    const s2 = fresh();
    person(s2, 'AU bank');
    const m2 = fakeModel(s2, [[say('Opened.'), call('open_form', { form_id: 'nope' })], [say('Sorry, which form?')]]);
    const t2 = await A.agentTurn(s2, { callModel: m2.callModel, ui: {}, fastPath: true });
    assert.deepStrictEqual(t2.spoken, ['Opened.', 'Sorry, which form?']);
  });

  await test('a name field whose id contains "account" is spoken, not an account number', async () => {
    const holder = { id: 'name_of_the_account_holder', type: 'name' };
    assert.strictEqual(A.inputMethod(holder), 'voice');
    assert.strictEqual(A.inputMethod({ id: 'type_of_account', type: 'text' }), 'voice');
    assert.strictEqual(A.inputMethod({ id: 'account_no', type: 'number' }), 'type');
    assert.strictEqual(A.inputMethod({ id: 'savings_account_number', type: 'text' }), 'type');
  });

  await test('a Hindi form filled by talking in English: Hindi writing, Hindi amount words', async () => {
    const s = fresh();
    await A.execTool(s, 'open_form', { form_id: 'au-withdrawal-slip' });
    await A.execTool(s, 'set_form_language', { lang: 'hi' });
    A.prepareUserMessage(s, 'My name is Ramesh Kumar, I want to withdraw 15000');
    const r = await A.execTool(s, 'set_fields', { fields: [{ field_id: 'full_name', value: 'रमेश कुमार' }, { field_id: 'amount', value: '15000' }] });
    assert.deepStrictEqual(r.response.results.map((x) => x.status), ['filled', 'filled']);
    assert.strictEqual(s.answers.amount_words, 'पंद्रह हज़ार रुपये');
    assert.match(buildInstructions({ skill: A.buildSkill(s.form, 'en', A.formLangOf(s)), lang: 'en' }), /Hindi, in Devanagari/);
  });

  await test('asking for the mobile number in words opens its keypad', async () => {
    const s = A.newSession([au]);
    A.openFormIn(s, { id: 'x', title: { en: 'x' }, fields: [{ id: 'address', type: 'text', label: { en: 'Address' } }, { id: 'mobile', type: 'phone', label: { en: 'Mobile number' } }] });
    assert.strictEqual(A.askedTypedField(s, 'What is your mobile number?').id, 'mobile');
    assert.strictEqual(A.askedTypedField(s, 'What is your address?'), null);
  });

  console.log(`\n${passed} loop tests passed`);
})().catch((e) => { console.error(e); process.exit(1); 
});
