// Run with: npm test   (plain Node, no test framework needed)
const assert = require('assert');
const fs = require('fs');
const path = require('path');

let passed = 0;
const test = (name, fn) => { fn(); passed++; console.log('ok  -', name); };

(async () => {
  const F = await import('../public/js/format.js');
  const { cleanForm } = require('../lib/gemini');
  const { matchForm } = await import('../public/js/forms.js');
  const NOW = new Date(2026, 10, 30);
  const v = (type, text, extra = {}) => F.validateAnswer({ id: 'x', type, ...extra }, text, NOW);

  test('digits from spoken words and Devanagari', () => {
    assert.strictEqual(F.digitsFrom('nine eight seven six'), '9876');
    assert.strictEqual(F.digitsFrom('९८७६ ५४३२१०'), '9876543210');
    assert.strictEqual(F.digitsFrom('double five three'), '553');
    assert.strictEqual(F.digitsFrom('नौ आठ सात'), '987');
  });

  test('dates become DD/MM/YYYY', () => {
    assert.strictEqual(F.parseDate('15 March 1950', NOW), '15/03/1950');
    assert.strictEqual(F.parseDate('March 5th, 1962', NOW), '05/03/1962');
    assert.strictEqual(F.parseDate('15/3/1950', NOW), '15/03/1950');
    assert.strictEqual(F.parseDate('15-03-50', NOW), '15/03/1950');
    assert.strictEqual(F.parseDate('15031950', NOW), '15/03/1950');
    assert.strictEqual(F.parseDate('१५ मार्च १९५०', NOW), '15/03/1950');
    assert.strictEqual(F.parseDate('31 February 1950', NOW), null);
    assert.strictEqual(F.parseDate('hello', NOW), null);
  });

  test('future birth date is rejected', () => {
    assert.strictEqual(v('date', '1 January 2030', { id: 'dob' }).error, 'errFuture');
    assert.ok(v('date', '1 January 2030', { id: 'visit_date' }).ok);
  });

  test('age is worked out from the date of birth', () => {
    assert.strictEqual(F.ageFromDob('15/03/1950', NOW), 76); // NOW = 30 Nov 2026, birthday already passed
    assert.strictEqual(F.ageFromDob('15/12/1950', NOW), 75); // birthday later this year
    assert.strictEqual(F.ageFromDob('30/11/1950', NOW), 76); // birthday today
    assert.strictEqual(F.ageFromDob('01/01/2026', NOW), 0);
    assert.strictEqual(F.ageFromDob('', NOW), null);
    assert.strictEqual(F.ageFromDob('31/12/2030', NOW), null);
  });

  test('amount in words (Indian system)', () => {
    assert.strictEqual(F.amountInWords('5000'), 'FIVE THOUSAND RUPEES ONLY');
    assert.strictEqual(F.amountInWords('50000'), 'FIFTY THOUSAND RUPEES ONLY');
    assert.strictEqual(F.amountInWords('125000'), 'ONE LAKH TWENTY FIVE THOUSAND RUPEES ONLY');
    assert.strictEqual(F.amountInWords('10000000'), 'ONE CRORE RUPEES ONLY');
    assert.strictEqual(F.amountInWords('1999'), 'ONE THOUSAND NINE HUNDRED NINETY NINE RUPEES ONLY');
    assert.strictEqual(F.amountInWords('50000', { bare: true }), 'FIFTY THOUSAND');
    assert.strictEqual(F.amountInWords('50000', { bare: true, rupees: true }), 'FIFTY THOUSAND RUPEES');
    assert.strictEqual(F.amountInWords('7650', { bare: true, rupees: true }), 'SEVEN THOUSAND SIX HUNDRED FIFTY RUPEES');
    assert.strictEqual(F.amountInWords('0'), null);
    assert.strictEqual(F.amountInWords('abc'), null);
    assert.strictEqual(F.todayDdMmYyyy(new Date(2026, 10, 5)), '05/11/2026');
  });

  test('answers are spoken naturally', async () => {
    const S = await import('../public/js/say.js');
    const f = (id, type, extra = {}) => ({ id, type, label: { en: id, hi: id }, ...extra });
    // amounts sound like amounts; identifiers stay digit by digit
    assert.strictEqual(S.spokenValue(f('income', 'number'), '50000', 'en'), 'fifty thousand rupees');
    assert.strictEqual(S.spokenValue(f('amount', 'number'), '125000', 'en'), 'one lakh twenty five thousand rupees');
    assert.strictEqual(S.spokenValue(f('deposit', 'number'), '5000', 'en'), 'five thousand rupees');
    assert.strictEqual(S.spokenValue(f('x', 'number', { label: { en: 'Annual income (Rs.)' } }), '200000', 'en'), 'two lakh rupees');
    assert.strictEqual(S.spokenValue(f('bank_account', 'number'), '1234', 'en'), '1, 2, 3, 4');
    assert.strictEqual(S.spokenValue(f('mobile', 'phone'), '9876543210', 'en'), '9, 8, 7, 6, 5, 4, 3, 2, 1, 0');
    assert.strictEqual(S.spokenValue(f('age', 'number'), '76', 'en'), '76');
    assert.strictEqual(S.spokenValue(f('dob', 'date'), '15/03/1950', 'en'), '15 March 1950');
    assert.strictEqual(S.spokenValue(f('dob', 'date'), '05/12/1962', 'hi'), '5 दिसंबर 1962');
    assert.strictEqual(S.spokenValue(f('email', 'email'), 'ramesh@gmail.com', 'en'), 'ramesh at gmail dot com');
    assert.strictEqual(S.spokenValue(f('income', 'number'), '50000', 'hi'), '50,000 रुपये');
    // full sentences for the review
    assert.strictEqual(S.sentenceFor(f('full_name', 'name'), 'RAMESH KUMAR SINGH', 'en'), 'Your name is ramesh kumar singh.');
    assert.strictEqual(S.sentenceFor(f('income', 'number'), '50000', 'en'), 'Your yearly income is fifty thousand rupees.');
    assert.strictEqual(S.sentenceFor(f('amount', 'number'), '5000', 'en'), 'You want to take out five thousand rupees.');
    assert.strictEqual(S.sentenceFor(f('dob', 'date'), '15/03/1950', 'en'), 'You were born on 15 March 1950.');
    assert.strictEqual(S.sentenceFor(f('full_name', 'name'), 'रमेश कुमार', 'hi'), 'आपका नाम रमेश कुमार है।');
    assert.strictEqual(S.sentenceFor(f('unknown_field', 'text', { label: { en: 'Pet name' } }), 'REX', 'en'), 'Pet name: rex.');
    // every field of every built-in form has a sentence, so the review never falls back to "label: value"
    for (const id of ['manipur-old-age-pension', 'au-withdrawal-slip', 'bank-account', 'old-age-pension']) {
      const form = JSON.parse(fs.readFileSync(path.join(__dirname, '..', 'public', 'forms', id + '.json'), 'utf8'));
      for (const fld of form.fields) {
        if (fld.derive && fld.derive.as !== 'age') continue;
        assert.ok(S.sentenceFor(fld, fld.type === 'choice' ? fld.options[0].en : fld.type === 'date' ? '15/03/1950' : '123456', 'en').match(/^(Your|You|The|It) /), `${id}.${fld.id} falls back to a plain label`);
      }
    }
  });

  test('by-hand steps for the withdrawal slip', async () => {
    const S = await import('../public/js/say.js');
    const au = JSON.parse(fs.readFileSync(path.join(__dirname, '..', 'public', 'forms', 'au-withdrawal-slip.json'), 'utf8'));
    assert.deepStrictEqual(au.handSteps.map((x) => x.id), ['sign'], 'only the signature is left to do by hand');
    for (const st of au.handSteps) {
      assert.ok(st.label.en && st.label.hi && st.text.en && st.text.hi, `step ${st.id} needs both languages`);
      assert.ok(st.box.x >= 0 && st.box.y >= 0 && st.box.x + st.box.w <= 1 && st.box.y + st.box.h <= 1, `step ${st.id} box is out of range`);
    }
    assert.strictEqual(S.handStepText(au.handSteps[0], 'en'), 'Sign here, as the account holder.');
    // every field box and the signature box lie inside the cropped slip
    for (const f of au.fields) assert.ok(f.box.x + f.box.w <= 1.0001, `${f.id} runs past the cropped edge`);
    // the notes table is gone from the picture: the slip is much less wide than the original 822 pt page
    assert.ok(Math.abs(au.fields.find((f) => f.id === 'full_name').box.x - 364 / 620.3) < 0.001, 'boxes are measured against the cropped width');
  });

  test('phone checks', () => {
    assert.strictEqual(v('phone', '98765 43210').value, '9876543210');
    assert.strictEqual(v('phone', '+91 9876543210').value, '9876543210');
    assert.strictEqual(v('phone', '09876543210').value, '9876543210');
    assert.strictEqual(v('phone', '12345 67890').error, 'errPhone');
    assert.strictEqual(v('phone', '98765').error, 'errPhone');
  });

  test('aadhaar and pincode length checks', () => {
    assert.strictEqual(v('aadhaar', '1234 5678 9012').value, '123456789012');
    assert.strictEqual(v('aadhaar', '1234 5678').error, 'errAadhaar');
    assert.strictEqual(v('pincode', '560 001').value, '560001');
    assert.strictEqual(v('pincode', '5600').error, 'errPincode');
  });

  test('numbers and amounts', () => {
    assert.strictEqual(v('number', '5,000').value, '5000');
    assert.strictEqual(v('number', '5 thousand').value, '5000');
    assert.strictEqual(v('number', '2 lakh').value, '200000');
    assert.strictEqual(v('number', 'no idea').error, 'errNumber');
  });

  test('names are capitalised and cleaned', () => {
    assert.strictEqual(v('name', 'ramesh kumar').value, 'RAMESH KUMAR');
    assert.strictEqual(v('name', 'sita 123 devi').value, 'SITA DEVI');
    assert.strictEqual(v('name', '12').error, 'errName');
  });

  test('choices match English, Hindi and synonyms', () => {
    const field = { id: 'g', type: 'choice', options: [
      { en: 'Male', hi: 'पुरुष', aliases: ['male', 'man'] },
      { en: 'Female', hi: 'महिला', aliases: ['female', 'woman'] },
    ] };
    assert.strictEqual(F.validateAnswer(field, 'I am a woman').value, 'Female');
    assert.strictEqual(F.validateAnswer(field, 'महिला').value, 'Female');
    assert.strictEqual(F.validateAnswer(field, 'male').value, 'Male');
    assert.strictEqual(F.validateAnswer(field, '2').value, 'Female');
    assert.strictEqual(F.validateAnswer(field, 'banana').error, 'errChoice');
  });

  test('voice commands in English and Hindi', () => {
    assert.strictEqual(F.parseCommand('Repeat.'), 'repeat');
    assert.strictEqual(F.parseCommand('दोबारा'), 'repeat');
    assert.strictEqual(F.parseCommand('skip'), 'skip');
    assert.strictEqual(F.parseCommand('छोड़ो'), 'skip');
    assert.strictEqual(F.parseCommand('Go back'), 'back');
    assert.strictEqual(F.parseCommand('हाँ'), 'yes');
    assert.strictEqual(F.parseCommand('नहीं'), 'no');
    assert.strictEqual(F.parseCommand('Ramesh Kumar'), null);
    assert.strictEqual(F.parseCommand("I don't know"), 'later');
    assert.strictEqual(F.parseCommand('I do not have it.'), 'later');
    assert.strictEqual(F.parseCommand('पता नहीं'), 'later');
    assert.strictEqual(F.parseCommand('Where do I find this?'), 'help');
    assert.strictEqual(F.parseCommand('मदद'), 'help');
    assert.strictEqual(F.parseCommand('no'), 'no'); // "no" is still a plain no
  });

  test('email and IFSC parsing', () => {
    assert.strictEqual(v('email', 'ramesh at gmail dot com').value, 'ramesh@gmail.com');
    assert.strictEqual(v('email', 'Ramesh.K@Gmail.com').value, 'ramesh.k@gmail.com');
    assert.strictEqual(v('email', 'not an email').error, 'errEmail');
    assert.strictEqual(v('ifsc', 'S B I N zero zero zero one two three four').value, 'SBIN0001234');
    assert.strictEqual(v('ifsc', 'sbin0001234').value, 'SBIN0001234');
    assert.strictEqual(v('ifsc', 'SBIN1001234').error, 'errIfsc');
    assert.strictEqual(v('ifsc', 'SBIN000').error, 'errIfsc');
  });

  const bank = JSON.parse(fs.readFileSync(path.join(__dirname, '..', 'public', 'forms', 'bank-account.json'), 'utf8'));
  const manipur = JSON.parse(fs.readFileSync(path.join(__dirname, '..', 'public', 'forms', 'manipur-old-age-pension.json'), 'utf8'));
  const withdrawal = JSON.parse(fs.readFileSync(path.join(__dirname, '..', 'public', 'forms', 'au-withdrawal-slip.json'), 'utf8'));
  const pension = JSON.parse(fs.readFileSync(path.join(__dirname, '..', 'public', 'forms', 'old-age-pension.json'), 'utf8'));

  test('"change address" finds the right field', () => {
    const i = F.findFieldByText(bank.fields, 'change address');
    assert.strictEqual(bank.fields[i].id, 'address');
    assert.strictEqual(bank.fields[F.findFieldByText(bank.fields, 'change father name')].id, 'father_name');
    assert.strictEqual(bank.fields[F.findFieldByText(bank.fields, 'edit 6')].id, 'aadhaar');
    assert.strictEqual(F.findFieldByText(bank.fields, 'change the weather'), -1);
  });

  test('Hindi "change ..." requests find the right field on the withdrawal slip', () => {
    const au = JSON.parse(fs.readFileSync(path.join(__dirname, '..', 'public', 'forms', 'au-withdrawal-slip.json'), 'utf8'));
    const which = (text) => { const i = F.findFieldByText(au.fields, text, 'hi'); return i >= 0 ? au.fields[i].id : null; };
    assert.strictEqual(which('खाता नंबर बदलो'), 'bank_account'); // used to pick the account holder's NAME
    assert.strictEqual(which('खाताधारक का नाम बदलो'), 'full_name');
    assert.strictEqual(which('नाम बदलो'), 'full_name');
    assert.strictEqual(which('शाखा बदलो'), 'branch');
    assert.strictEqual(which('राशि बदलो'), 'amount');
    assert.strictEqual(which('change account number'), 'bank_account');
    assert.strictEqual(which('change branch'), 'branch');
    assert.strictEqual(which('shaakha badlo'), 'branch');
    assert.strictEqual(which('khata number badlo'), 'bank_account');
    assert.strictEqual(which('naam badlo'), 'full_name');
    assert.strictEqual(which('rashi badlo'), 'amount');
    assert.ok(F.isChangeRequest('shaakha badlo'));
  });

  test('form library keyword matching', () => {
    const lib = [manipur, bank, withdrawal, pension];
    assert.strictEqual(matchForm(lib, 'I need a pension form').id, 'manipur-old-age-pension');
    assert.strictEqual(matchForm(lib, 'open a bank account').id, 'bank-account');
    assert.strictEqual(matchForm(lib, 'वृद्धावस्था पेंशन').id, 'manipur-old-age-pension');
    assert.strictEqual(matchForm(lib, 'I want to withdraw money').id, 'au-withdrawal-slip');
    assert.strictEqual(matchForm(lib, 'पैसे निकालना').id, 'au-withdrawal-slip');
    assert.strictEqual(matchForm(lib, 'passport'), null);
  });

  test('hard-to-know fields on the real form have help, IFSC opens it by default', () => {
    for (const id of ['aadhaar', 'ifsc', 'bank_account', 'pincode', 'income', 'category']) {
      assert.ok(manipur.fields.find((f) => f.id === id).help, `no help for ${id}`);
    }
    assert.strictEqual(manipur.fields.find((f) => f.id === 'ifsc').helpOpen, true);
  });

  test('sample form JSON is well formed', () => {
    for (const form of [bank, pension, manipur, withdrawal]) {
      const ids = new Set();
      for (const f of form.fields) {
        assert.ok(!ids.has(f.id), `duplicate id ${f.id}`); ids.add(f.id);
        assert.ok(f.label.en && f.label.hi && f.question.en && f.question.hi, `missing text in ${f.id}`);
        const b = f.box;
        assert.ok(b.x >= 0 && b.y >= 0 && b.x + b.w <= 1 && b.y + b.h <= 1, `box out of range in ${f.id}`);
        if (f.type === 'choice') assert.ok(f.options.length >= 2);
        for (const [name, tb] of Object.entries(f.optionBoxes || {})) {
          assert.ok(f.options.some((o) => o.en === name), `tick box ${name} is not an option of ${f.id}`);
          assert.ok(tb.x + tb.w <= 1 && tb.y + tb.h <= 1, `tick box out of range in ${f.id}`);
        }
      }
      assert.ok(fs.existsSync(path.join(__dirname, '..', 'public', form.image)), 'form image missing');
      // plain-language help and the keep-ready list must exist in both languages
      for (const f of form.fields) if (f.help) assert.ok(f.help.en && f.help.hi, `help missing a language in ${f.id}`);
      assert.ok(form.bring && form.bring.length >= 2, `${form.id} has no keep-ready list`);
      for (const b of form.bring) assert.ok(b.en && b.hi, `bring item missing a language in ${form.id}`);
    }
  });

  test('Gemini output is cleaned into a safe form', () => {
    const form = cleanForm({
      title_en: 'Test form',
      fields: [
        { label_en: 'Name', type: 'name', box_2d: [100, 200, 140, 800] },
        { label_en: 'Name', type: 'weird', box_2d: [200, 200, 240, 800] },
        { label_en: 'Sex', type: 'choice', box_2d: [300, 200, 340, 800], options: ['M', 'F'] },
        { label_en: 'Broken box', type: 'text', box_2d: [500, 500, 400, 400] },
        { type: 'text', box_2d: [1, 2, 3, 4] },
      ],
    });
    assert.strictEqual(form.fields.length, 3);
    assert.deepStrictEqual(form.fields.map((f) => f.id), ['name', 'name_2', 'sex']);
    assert.strictEqual(form.fields[1].type, 'text');
    assert.deepStrictEqual(form.fields[0].box, { x: 0.2, y: 0.1, w: 0.6, h: 0.04 });
    assert.strictEqual(form.fields[2].options.length, 2);
    assert.throws(() => cleanForm({ fields: [] }));
    assert.throws(() => cleanForm('nonsense'));
    // A blank the reader put one line below its label is pulled back onto the label's line
    const off = cleanForm({ fields: [{ label_en: "Father's Name", type: 'name', label_box_2d: [500, 100, 520, 300], box_2d: [522, 320, 542, 700] }] }).fields[0].box;
    assert.strictEqual(off.y, 0.5);
    const below = cleanForm({ fields: [{ label_en: 'Address', type: 'text', label_box_2d: [500, 100, 520, 300], box_2d: [522, 100, 542, 700] }] }).fields[0].box;
    assert.strictEqual(below.y, 0.522);
    const b = [100, 100, 200, 200];
    const slip = cleanForm({ fields: [
      { label_en: 'Date', type: 'date', box_2d: b }, { label_en: 'Amount (Rs.)', type: 'number', box_2d: b },
      { label_en: 'Please pay to me of Rupees', type: 'text', box_2d: b }, { label_en: '500', type: 'number', box_2d: b },
      { label_en: 'Denomination', type: 'number', box_2d: b }, { label_en: 'Date of Birth', type: 'date', box_2d: b },
      { label_en: 'Age', type: 'number', box_2d: b },
    ] }).fields;
    const d = Object.fromEntries(slip.map((x) => [x.id, x.derive || null]));
    assert.deepStrictEqual(Object.keys(d), ['date', 'amount_rs', 'please_pay_to_me_of_rupees', 'date_of_birth', 'age']);
    assert.deepStrictEqual(d.date, { as: 'today' });
    assert.strictEqual(d.please_pay_to_me_of_rupees.from, 'amount_rs');
    assert.strictEqual(d.date_of_birth, null);
    assert.deepStrictEqual(d.age, { from: 'date_of_birth', as: 'age' });
  });

  test('no key means demo mode', async () => {
    delete process.env.GEMINI_API_KEY;
    const { handleExtract, getKey } = require('../lib/extract');
    process.env.GEMINI_API_KEY = 'your-key-here';
    assert.strictEqual(getKey(), '');
    delete process.env.GEMINI_API_KEY;
    const out = await handleExtract({});
    assert.strictEqual(out.json.mode, 'demo');
  });

  console.log(`\n${passed} tests passed`);
})().catch((e) => { console.error('\nFAILED:', e.message); process.exit(1); });
