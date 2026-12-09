// Browser preview of the Android app (android/app). Same form skills, same web checks (format.js), and a JS port
// of the Kotlin engine's Session, extra checks and drawing layout (android/engine). Not the compiled app.
import * as F from './format.js';

const IDS = ['manipur-old-age-pension', 'au-withdrawal-slip', 'bank-account', 'old-age-pension'];
const CONFIRM = new Set(['phone', 'aadhaar', 'pincode', 'number', 'ifsc', 'pan']);

// ---------- Extra checks (Format.kt) ----------
const VD = [[0,1,2,3,4,5,6,7,8,9],[1,2,3,4,0,6,7,8,9,5],[2,3,4,0,1,7,8,9,5,6],[3,4,0,1,2,8,9,5,6,7],[4,0,1,2,3,9,5,6,7,8],
  [5,9,8,7,6,0,4,3,2,1],[6,5,9,8,7,1,0,4,3,2],[7,6,5,9,8,2,1,0,4,3],[8,7,6,5,9,3,2,1,0,4],[9,8,7,6,5,4,3,2,1,0]];
const VP = [[0,1,2,3,4,5,6,7,8,9],[1,5,7,6,2,8,3,0,9,4],[5,8,0,3,7,9,6,1,4,2],[8,9,1,6,0,4,3,5,2,7],
  [9,4,5,3,1,2,6,8,7,0],[4,2,8,6,5,7,3,9,0,1],[2,7,9,3,8,0,6,4,1,5],[7,0,4,6,9,1,3,2,5,8]];
const VINV = [0,4,3,2,1,5,6,7,8,9];
const verhoeffValid = (s) => { if (!/^\d+$/.test(s)) return false; let c = 0; [...s].reverse().forEach((ch, i) => { c = VD[c][VP[i % 8][+ch]]; }); return c === 0; };
const verhoeffCheck = (s) => { let c = 0; [...s].reverse().forEach((ch, i) => { c = VD[c][VP[(i + 1) % 8][+ch]]; }); return VINV[c]; };
const aadhaarValid = (d) => /^[2-9]\d{11}$/.test(d) && verhoeffValid(d);
const panValid = (p) => /^[A-Z]{3}[ABCFGHJLPT][A-Z]\d{4}[A-Z]$/.test(p);
const SAMPLE_AADHAAR = '23412341234' + verhoeffCheck('23412341234');

const WORD_DIGITS = new Set(['zero','oh','one','two','three','four','five','six','seven','eight','nine','shunya','ek','do','teen','char','chaar','paanch','panch','chhe','che','chhah','saat','aath','nau',
  'शून्य','ज़ीरो','जीरो','एक','दो','तीन','चार','पांच','पाँच','छह','छः','छे','छ','सात','आठ','नौ','double','triple','डबल','ट्रिपल']);
const EDGE = /^[^\p{L}\p{N}\p{M}]+|[^\p{L}\p{N}\p{M}]+$/gu;

// Any run of 4+ digits, written or spoken, becomes [number] before text may reach a model.
export function maskNumbers(text) {
  let out = ''; let run = []; let digits = 0;
  const flush = () => {
    if (!run.length) return;
    const trailing = [];
    while (run.length && /^\s+$/.test(run[run.length - 1])) trailing.unshift(run.pop());
    if (digits >= 4) out += run[0].match(/^[^\p{L}\p{N}\p{M}]*/u)[0] + '[number]' + run[run.length - 1].match(/[^\p{L}\p{N}\p{M}]*$/u)[0];
    else out += run.join('');
    out += trailing.join(''); run = []; digits = 0;
  };
  for (const p of text.split(/(\s+)/)) {
    if (!p) continue;
    if (/^\s+$/.test(p)) { if (run.length) run.push(p); else out += p; continue; }
    const w = F.toAsciiDigits(p).toLowerCase().replace(EDGE, '');
    let n = -1;
    if (w && /^[\d\-./,]+$/.test(w) && /\d/.test(w)) n = (w.match(/\d/g) || []).length;
    else if (WORD_DIGITS.has(w)) n = 1;
    if (n < 0) { flush(); out += p; } else { run.push(p); digits += n; }
  }
  flush();
  return out;
}

function validate(field, raw, now) {
  const t = String(raw || '').trim();
  const bad = (error) => ({ ok: false, error });
  if (!t) return bad('errEmpty');
  if (field.type === 'aadhaar') {
    const v = F.digitsFrom(t);
    if (!/^\d{12}$/.test(v)) return bad('errAadhaar');
    if (!aadhaarValid(v)) return bad('errAadhaarCheck');
    return { ok: true, value: v };
  }
  if (field.type === 'pan') { const v = F.spellOut(t); return panValid(v) ? { ok: true, value: v } : bad('errPan'); }
  const r = F.validateAnswer(field, t, now);
  if (r.ok && field.type === 'pincode' && r.value.startsWith('0')) return bad('errPincode');
  return r;
}

// ---------- Session (Session.kt) ----------
class Session {
  constructor(form, now) {
    this.form = form; this.now = now;
    this.askable = form.fields.filter((f) => !f.derive);
    this.answers = new Map(); this.later = new Set();
    this.index = 0; this.backToReview = false; this.finished = false; this.log = [];
    this.current = this.askable.length ? { prompt: { kind: 'ask', field: this.askable[0] } } : { prompt: { kind: 'review' } };
  }
  derived(d) {
    if (d.as === 'age') { const a = F.ageFromDob(this.answers.get(d.from), this.now); return a === null ? null : String(a); }
    if (d.as === 'words') return F.amountInWords(this.answers.get(d.from), { bare: d.bare, rupees: d.rupees });
    if (d.as === 'today') return F.todayDdMmYyyy(this.now);
    return null;
  }
  values() {
    const out = {};
    for (const f of this.form.fields) { const v = f.derive ? this.derived(f.derive) : this.answers.get(f.id); if (v) out[f.id] = v; }
    return out;
  }
  laterFields() { return this.askable.filter((f) => this.later.has(f.id) && !this.answers.has(f.id)); }
  note(kind, text) { this.log.push({ kind, text }); }
  handle(input) {
    const p = this.current.prompt;
    if (p.kind === 'ask') this.current = this.onAnswer(p.field, input);
    else if (p.kind === 'confirm') this.current = this.onConfirm(p, input);
    else if (p.kind === 'review') this.current = this.onReview(input);
    return this.current;
  }
  sourceOf(id) {
    const f = this.form.fields.find((x) => x.id === id);
    if (!f) return null;
    if (f.derive) return f.derive.from ? this.askable.find((x) => x.id === f.derive.from) || null : null;
    return f;
  }
  edit(id) {
    if (this.finished) return this.current;
    const t = this.sourceOf(id);
    if (!t) return this.current;
    this.index = this.askable.indexOf(t); this.backToReview = true;
    this.note('engine', `Going to “${t.label.en}”, then back to the review.`);
    this.current = { prompt: { kind: 'ask', field: t } };
    return this.current;
  }
  onAnswer(field, input) {
    const cmd = F.parseCommand(input);
    const ask = (f, notice) => ({ prompt: { kind: 'ask', field: f }, notice });
    if (cmd === 'repeat') { this.note('engine', 'Command: repeat.'); return ask(field); }
    if (cmd === 'help') { this.note('engine', 'Command: help.'); return ask(field, field.help ? 'help' : 'noHelp'); }
    if (cmd === 'skip') { this.later.add(field.id); this.note('engine', `Command: skip. “${field.label.en}” is left for later.`); return this.next(); }
    if (cmd === 'later') { this.later.add(field.id); this.note('engine', `Command: don't know. “${field.label.en}” goes on the still-to-find list.`); return this.next('laterNoted'); }
    if (cmd === 'back') { if (this.index > 0) this.index--; this.note('engine', 'Command: back.'); return ask(this.askable[this.index]); }
    const r = validate(field, input, this.now);
    if (!r.ok) { this.note('bad', `Checked by code: rejected (${r.error}). Nothing kept.`); return ask(field, r.error); }
    if (CONFIRM.has(field.type)) {
      this.note('engine', `Checked by code: ${r.value}. Not kept until you say yes.`);
      return { prompt: { kind: 'confirm', field, value: r.value } };
    }
    this.keep(field, r.value);
    return this.next();
  }
  onConfirm(p, input) {
    const cmd = F.parseCommand(input);
    if (cmd === 'yes') { this.keep(p.field, p.value); return this.next(); }
    if (cmd === 'no') { this.note('engine', 'You said no. The number was not kept.'); return { prompt: { kind: 'ask', field: p.field }, notice: 'sayAgain' }; }
    if (cmd === 'repeat') return { prompt: p };
    return this.onAnswer(p.field, input);
  }
  onReview(input) {
    const cmd = F.parseCommand(input);
    if (cmd === 'yes') {
      if (!this.answers.size) { this.note('bad', 'Nothing answered yet, so the form cannot be final.'); return { prompt: { kind: 'review' }, notice: 'reviewNeedAny' }; }
      this.finished = true;
      this.note('ok', 'Review confirmed. Only now is the form final.');
      return { prompt: { kind: 'finished' } };
    }
    if (cmd === 'repeat') return { prompt: { kind: 'review' } };
    const i = F.findFieldByText(this.form.fields, input);
    if (i >= 0 && (F.isChangeRequest(input) || cmd === null)) {
      const t = this.edit(this.form.fields[i].id);
      if (t.prompt.kind === 'ask') return t;
    }
    this.note('bad', 'Not understood as “change …” or “yes”.');
    return { prompt: { kind: 'review' }, notice: 'reviewNoMatch' };
  }
  keep(field, value) { this.answers.set(field.id, value); this.later.delete(field.id); this.note('ok', `Kept: ${field.label.en} = ${value}`); }
  next(notice) {
    if (this.backToReview) { this.backToReview = false; return { prompt: { kind: 'review' }, notice }; }
    this.index++;
    return this.index >= this.askable.length ? { prompt: { kind: 'review' }, notice } : { prompt: { kind: 'ask', field: this.askable[this.index] }, notice };
  }
}

// ---------- Drawing layout (Drawing.kt) ----------
const cellChars = (f, v) => (f.type === 'date' ? v.replace(/\//g, '') : v.replace(/\s+/g, ''));
function splitForCells(text, n) {
  const rows = []; let row = '';
  for (const word of text.split(/\s+/).filter(Boolean)) {
    let w = word;
    while (w.length > n) { if (row) { rows.push(row); row = ''; } rows.push(w.slice(0, n)); w = w.slice(n); }
    if (!w) continue;
    if (!row) row = w; else if (row.length + 1 + w.length <= n) row += ` ${w}`; else { rows.push(row); row = w; }
  }
  if (row) rows.push(row);
  return rows;
}
function layout(form, values) {
  const ops = [];
  for (const f of form.fields) {
    const v = values[f.id];
    if (!v) continue;
    if (f.erase) ops.push({ op: 'erase', box: f.box });
    const tick = f.optionBoxes && f.optionBoxes[v];
    if (tick) { ops.push({ op: 'tick', box: tick }); continue; }
    const cells = f.cells || 0;
    if (f.rows && f.rows.length && cells) {
      const rows = splitForCells(v.toUpperCase(), cells);
      if (rows.length <= f.rows.length) rows.forEach((t, r) => ops.push({ op: 'cells', text: t, box: f.rows[r], count: cells }));
      else { const a = f.rows[0]; const b = f.rows[f.rows.length - 1]; ops.push({ op: 'fit', text: v, box: { x: a.x, y: a.y, w: a.w, h: b.y + b.h - a.y } }); }
      continue;
    }
    const chars = cells ? cellChars(f, v) : '';
    if (cells && chars.length <= cells) ops.push({ op: 'cells', text: chars, box: f.box, count: cells });
    else if (cells) ops.push({ op: 'cells', text: chars, box: f.box, count: chars.length });
    else ops.push({ op: 'fit', text: F.displayValue(f, v), box: f.box });
  }
  return ops;
}
const FONT = '"Roboto", "Noto Sans Devanagari", sans-serif';
function paint(canvas, img, form, values, highlight) {
  const W = img.naturalWidth; const H = img.naturalHeight;
  canvas.width = W; canvas.height = H;
  const ctx = canvas.getContext('2d');
  ctx.drawImage(img, 0, 0);
  const R = (b) => [b.x * W, b.y * H, b.w * W, b.h * H];
  if (highlight) { ctx.fillStyle = 'rgba(255, 214, 0, 0.38)'; ctx.fillRect(...R(highlight)); }
  ctx.fillStyle = '#0d2a8a'; ctx.strokeStyle = '#0d2a8a'; ctx.textBaseline = 'middle';
  for (const o of layout(form, values)) {
    const [x, y, w, h] = R(o.box);
    if (o.op === 'erase') { ctx.fillStyle = '#fff'; ctx.fillRect(x, y, w, h); ctx.fillStyle = '#0d2a8a'; }
    else if (o.op === 'tick') {
      ctx.lineWidth = Math.max(2, h * 0.15); ctx.lineCap = 'round';
      ctx.beginPath(); ctx.moveTo(x + w * 0.2, y + h / 2); ctx.lineTo(x + w * 0.42, y + h * 0.8); ctx.lineTo(x + w * 0.85, y + h * 0.15); ctx.stroke();
    } else if (o.op === 'cells') {
      const cw = w / o.count; ctx.textAlign = 'center';
      ctx.font = `bold ${Math.min(h * 0.75, cw * 1.1)}px ${FONT}`;
      [...o.text].forEach((ch, i) => ctx.fillText(ch, x + cw * (i + 0.5), y + h / 2));
    } else {
      ctx.textAlign = 'left'; let size = h * 0.7;
      ctx.font = `bold ${size}px ${FONT}`;
      const tw = ctx.measureText(o.text).width;
      if (tw > w * 0.98) { size *= (w * 0.98) / tw; ctx.font = `bold ${size}px ${FONT}`; }
      ctx.fillText(o.text, x + 2, y + h / 2);
    }
  }
}

// ---------- Words (Messages.kt, UiText.kt) ----------
const MSG = {
  errEmpty: ['I did not get an answer. Please try again.', 'मुझे जवाब नहीं मिला। कृपया फिर कोशिश करें।'],
  errDate: ['I could not understand that date. Say it like “15 March 1950” or “15/03/1950”.', 'मैं वह तारीख़ समझ नहीं पाया। ऐसे बोलिए: “15 मार्च 1950” या “15/03/1950”।'],
  errFuture: ['That date is in the future. Please say your birth date again.', 'यह तारीख़ भविष्य की है। कृपया जन्म तिथि फिर बताइए।'],
  errPhone: ['A mobile number has 10 digits and starts with 6, 7, 8 or 9. Please say it again.', 'मोबाइल नंबर 10 अंकों का होता है और 6, 7, 8 या 9 से शुरू होता है। कृपया फिर बताइए।'],
  errAadhaar: ['An Aadhaar number has 12 digits. Please say it again.', 'आधार नंबर 12 अंकों का होता है। कृपया फिर बताइए।'],
  errAadhaarCheck: ['That Aadhaar number does not look right. Please check the card and say it again.', 'यह आधार नंबर सही नहीं लग रहा। कृपया कार्ड देखकर फिर बताइए।'],
  errPincode: ['A PIN code has 6 digits. Please say it again.', 'पिन कोड 6 अंकों का होता है। कृपया फिर बताइए।'],
  errNumber: ['I could not find a number. Please say it again.', 'मुझे कोई संख्या नहीं मिली। कृपया फिर बताइए।'],
  errName: ['I could not understand that name. Please say it again.', 'मैं वह नाम समझ नहीं पाया। कृपया फिर बताइए।'],
  errChoice: ['Please choose one of the options shown.', 'कृपया दिखाए गए विकल्पों में से एक चुनिए।'],
  errEmail: ['I could not understand that email. Say it like “ramesh at gmail dot com”, or skip.', 'मैं वह ईमेल समझ नहीं पाया। ऐसे बोलिए: “ramesh at gmail dot com”, या छोड़ दीजिए।'],
  errIfsc: ['An IFSC code has 11 characters: 4 letters, then 0, then 6 letters or digits. Say each one, like “S B I N zero zero zero one two three four”.', 'आईएफ़एससी कोड में 11 अक्षर होते हैं: पहले 4 अक्षर, फिर 0, फिर 6 अक्षर या अंक। हर एक अलग बोलिए, जैसे “S B I N zero zero zero one two three four”।'],
  errPan: ['A PAN has 10 characters: 5 letters, 4 digits, then 1 letter. Please say each one.', 'पैन में 10 अक्षर होते हैं: 5 अक्षर, 4 अंक, फिर 1 अक्षर। कृपया हर एक अलग बोलिए।'],
  confirmSpeak: ['I heard {digits}. Is that correct? Say yes or no.', 'मैंने सुना {digits}। क्या यह सही है? हाँ या नहीं बोलिए।'],
  sayAgain: ['Okay. Please say it again.', 'ठीक है। कृपया फिर बताइए।'],
  laterNoted: ['Noted. We will list it at the end.', 'ठीक है। हम अंत में इसकी सूची देंगे।'],
  noHelp: ['I do not have more help for this one. You can say skip.', 'इसके लिए मेरे पास और जानकारी नहीं है। आप छोड़ो बोल सकते हैं।'],
  reviewHeading: ['Check your answers', 'अपने जवाब जाँचिए'],
  reviewIntro: ['Please check your answers.', 'कृपया अपने जवाब जाँचिए।'],
  reviewLead: ['Say “change address” or tap Change to fix an answer. Say “yes” when all are correct.', 'जवाब बदलने के लिए “पता बदलो” बोलिए या बदलें दबाइए। सब सही हो तो “हाँ” बोलिए।'],
  reviewNoMatch: ['I did not understand. Say “change” and the field name, or “yes” if all is correct.', 'मैं समझा नहीं। “बदलो” और खाने का नाम बोलिए, या सब सही हो तो “हाँ”।'],
  reviewNeedAny: ['You have not answered any question yet.', 'आपने अभी तक कोई सवाल नहीं भरा।'],
  finished: ['Your form is ready.', 'आपका फ़ॉर्म तैयार है।'],
  tagline: ['Fill any form by speaking. Works without internet.', 'बोलकर कोई भी फ़ॉर्म भरिए। बिना इंटरनेट के चलता है।'],
  whichForm: ['Which form do you need?', 'आपको कौन सा फ़ॉर्म चाहिए?'],
  find: ['Find', 'खोजें'],
  noMatch: ['No form in the library matches. Pick one below.', 'लाइब्रेरी में ऐसा फ़ॉर्म नहीं मिला। नीचे से चुनिए।'],
  library: ['Form library', 'फ़ॉर्म लाइब्रेरी'],
  sample: ['Sample layout', 'नमूना फ़ॉर्म'],
  photo: ['Read a new form from a photo', 'फ़ोटो से नया फ़ॉर्म पढ़ें'],
  photoSoon: ['Coming in a later version.', 'अगले संस्करण में आएगा।'],
  keepReady: ['Keep these ready', 'ये तैयार रखिए'],
  typeAnswer: ['Type your answer', 'अपना जवाब लिखिए'],
  send: ['Send', 'भेजें'],
  speak: ['Speak', 'बोलें'],
  repeat: ['Repeat', 'दोबारा'], skip: ['Skip', 'छोड़ें'], back: ['Back', 'पीछे'],
  help: ['Where do I find it?', 'कहाँ मिलेगा?'], dontKnow: ["I don't know", 'पता नहीं'],
  yes: ['Yes', 'हाँ'], no: ['No', 'नहीं'], change: ['Change', 'बदलें'], allCorrect: ['All correct', 'सब सही है'],
  notAnswered: ['Not answered', 'जवाब नहीं दिया'],
  answerList: ['Copy these onto the paper form', 'इन्हें काग़ज़ के फ़ॉर्म पर लिखिए'],
  byHand: ['Do these by hand', 'ये हाथ से कीजिए'], stillToFind: ['Still to find', 'अभी ढूँढना है'],
  newForm: ['Fill another form', 'दूसरा फ़ॉर्म भरें'],
  noPreview: ['No picture of this sample form on the phone yet. Your answers are listed below.', 'इस नमूना फ़ॉर्म की तस्वीर अभी फ़ोन पर नहीं है। आपके जवाब नीचे लिखे हैं।'],
  question: ['Question {n} of {total}', 'सवाल {n} / {total}'],
};

// ---------- App ----------
const state = { lang: 'en', forms: [], images: {}, session: null, turn: null, query: '', noMatch: false, log: [], speak: false, now: new Date() };
const L = () => (state.lang === 'hi' ? 1 : 0);
const t = (key, args = {}) => { let s = (MSG[key] || [key])[L()] || MSG[key][0]; for (const [k, v] of Object.entries(args)) s = s.replace(`{${k}}`, v); return s; };
const tx = (o) => (o ? (state.lang === 'hi' && o.hi ? o.hi : o.en) : '');
const esc = (s) => String(s).replace(/[&<>"']/g, (c) => ({ '&': '&amp;', '<': '&lt;', '>': '&gt;', '"': '&quot;', "'": '&#39;' }[c]));

function noticeText(turn) {
  if (!turn || !turn.notice) return null;
  if (turn.notice === 'help') return tx(turn.prompt.field && turn.prompt.field.help);
  return t(turn.notice);
}
function promptText(p) {
  if (p.kind === 'ask') return tx(p.field.question);
  if (p.kind === 'confirm') return t('confirmSpeak', { digits: F.speakableDigits(p.value) });
  if (p.kind === 'review') return `${t('reviewIntro')} ${t('reviewLead')}`;
  return t('finished');
}
function speak() {
  if (!state.speak || !state.turn) return;
  try {
    const u = new SpeechSynthesisUtterance([noticeText(state.turn), promptText(state.turn.prompt)].filter(Boolean).join(' '));
    u.lang = state.lang === 'hi' ? 'hi-IN' : 'en-IN';
    speechSynthesis.cancel(); speechSynthesis.speak(u);
  } catch { /* no voices in this browser */ }
}

function examples(field) {
  const byType = {
    name: ['ramesh kumar', 'रमेश कुमार', '12'],
    date: ['15 March 1950', '१५ मार्च १९५०', '1 January 2030'],
    phone: ['nine eight seven six five four three two one zero', '12345 67890'],
    aadhaar: [SAMPLE_AADHAAR.replace(/(\d{4})(?=\d)/g, '$1 '), '1234 5678 9012'],
    pincode: ['795001', '060001'],
    number: field.id === 'bank_account' ? ['one two three four five six seven eight', 'no idea'] : ['5 thousand', 'दो लाख'],
    email: ['ramesh at gmail dot com', 'not an email'],
    ifsc: ['S B I N zero zero zero one two three four', 'SBIN1001234'],
    choice: (field.options || []).length ? [field.options[1] ? field.options[1].hi : field.options[0].hi, '1', 'banana'] : [],
    text: ['Imphal East'],
  };
  return [...(byType[field.type] || ['test']), 'pata nahi'];
}
const chips = (list) => `<div class="m-try"><span>Try:</span>${list.map((s) => `<button class="m-chip-btn" data-action="say" data-text="${esc(s)}">${esc(s)}</button>`).join('')}</div>`;

function input(numeric) {
  return `<div class="m-row">
    <input id="answer" class="m-input" placeholder="${esc(t('typeAnswer'))}" inputmode="${numeric ? 'numeric' : 'text'}" data-enter="send" autocomplete="off" aria-label="${esc(t('typeAnswer'))}">
    <button class="m-btn" data-action="send">${t('send')}</button></div>
    <button class="m-btn m-wide m-mic" disabled title="The page cannot use your microphone. Type or tap what you would say.">🎤 ${t('speak')} <small>(mic off in this preview)</small></button>`;
}

function homeHtml() {
  return `<div class="m-top"><span class="m-brand">Filee</span><button class="m-text" data-action="lang">${state.lang === 'en' ? 'हिंदी' : 'English'}</button></div>
  <div class="m-scroll"><p>${t('tagline')}</p>
  <label class="m-title" for="q">${t('whichForm')}</label>
  <div class="m-row"><input id="q" class="m-input" value="${esc(state.query)}" data-enter="find" autocomplete="off" placeholder="pension / पैसे निकालना"><button class="m-btn" data-action="find">${t('find')}</button></div>
  ${state.noMatch ? `<p class="m-err">${t('noMatch')}</p>` : ''}
  <h3 class="m-title">${t('library')}</h3>
  ${state.forms.map((f) => `<button class="m-card" data-action="open" data-id="${f.id}"><strong>${esc(tx(f.title))}</strong>
     ${f.sample ? `<span class="m-tag">${t('sample')}</span>` : ''}
     ${f.bring && f.bring.length ? `<span class="m-small">${t('keepReady')}: ${esc(f.bring.map(tx).join(', '))}</span>` : ''}</button>`).join('')}
  <div class="m-card m-off"><strong>${t('photo')}</strong><span class="m-small">${t('photoSoon')}</span></div></div>`;
}

function fillHtml() {
  const s = state.session; const p = state.turn.prompt; const form = s.form; const values = s.values();
  const field = p.field;
  const jpg = /\.(jpe?g|png)$/i.test(form.image);
  const notice = noticeText(state.turn);
  const isErr = state.turn.notice && (state.turn.notice.startsWith('err') || state.turn.notice === 'reviewNoMatch' || state.turn.notice === 'reviewNeedAny');
  let body = '';
  if (p.kind === 'ask') {
    const n = s.askable.indexOf(field) + 1;
    body = `<span class="m-label">${t('question', { n, total: s.askable.length })}</span>
      <h2 class="m-q">${esc(tx(field.question))}</h2>
      ${field.helpOpen && field.help ? `<p class="m-small">${esc(tx(field.help))}</p>` : ''}
      ${field.type === 'choice' ? `<div class="m-flow">${field.options.map((o) => `<button class="m-outline" data-action="say" data-text="${esc(o.en)}">${esc(state.lang === 'hi' ? o.hi || o.en : o.en)}</button>`).join('')}</div>` : ''}
      ${input(['phone', 'aadhaar', 'pincode', 'number'].includes(field.type))}
      <div class="m-flow">
        <button class="m-text" data-action="say" data-text="repeat">${t('repeat')}</button>
        <button class="m-text" data-action="say" data-text="back">${t('back')}</button>
        ${field.help ? `<button class="m-text" data-action="say" data-text="help">${t('help')}</button>` : ''}
        <button class="m-text" data-action="say" data-text="i dont know">${t('dontKnow')}</button>
        <button class="m-text" data-action="say" data-text="skip">${t('skip')}</button>
      </div>${chips(examples(field))}`;
  } else if (p.kind === 'confirm') {
    const shown = F.displayValue(field, p.value);
    body = `<span class="m-label">${esc(tx(field.label))}</span><div class="m-big">${esc(shown)}</div>
      <p>${esc(t('confirmSpeak', { digits: shown }))}</p>
      <div class="m-row"><button class="m-btn m-grow" data-action="say" data-text="yes">${t('yes')}</button><button class="m-outline m-grow" data-action="say" data-text="no">${t('no')}</button></div>
      ${input(field.type !== 'ifsc' && field.type !== 'pan')}${chips(['haan', 'galat', 'nine nine nine nine nine one one one one one'])}`;
  } else if (p.kind === 'review') {
    const first = s.askable[0];
    body = `<h2 class="m-q">${t('reviewHeading')}</h2><p class="m-small">${t('reviewLead')}</p>
      <ol class="m-review">${form.fields.map((f) => {
        const v = values[f.id];
        return `<li><div><span class="m-label">${esc(tx(f.label))}</span><span class="${v ? '' : 'm-err'}">${esc(v ? F.localValue(f, v, state.lang) : t('notAnswered'))}</span></div>
          ${f.derive && f.derive.as === 'today' ? '' : `<button class="m-text" data-action="edit" data-id="${f.id}">${t('change')}</button>`}</li>`;
      }).join('')}</ol>
      <button class="m-btn m-wide" data-action="say" data-text="yes">${t('allCorrect')}</button>
      ${input(false)}${chips([`change ${first ? first.label.en.toLowerCase() : 'name'}`, 'naam badlo', 'banana', 'सब सही'])}`;
  } else {
    const fin = s.values(); const later = s.laterFields();
    body = `<h2 class="m-q">${t('finished')}</h2><h3 class="m-title">${t('answerList')}</h3>
      <ol class="m-list">${form.fields.map((f) => (fin[f.id] ? `<li><span class="m-label">${esc(tx(f.label))}</span> ${esc(F.localValue(f, fin[f.id], state.lang))}</li>` : '')).join('')}</ol>
      ${form.handSteps && form.handSteps.length ? `<h3 class="m-title">${t('byHand')}</h3><ul class="m-list">${form.handSteps.map((h) => `<li>${esc(tx(h.text))}</li>`).join('')}</ul>` : ''}
      ${later.length ? `<h3 class="m-title">${t('stillToFind')}</h3><ul class="m-list">${later.map((f) => `<li>${esc(tx(f.label))}${f.help ? `: <span class="m-small">${esc(tx(f.help))}</span>` : ''}</li>`).join('')}</ul>` : ''}
      <button class="m-btn m-wide" data-action="home">${t('newForm')}</button>`;
  }
  return `<div class="m-top"><button class="m-text" data-action="home" aria-label="Back to home">←</button><span class="m-name">${esc(tx(form.title))}</span>
      <button class="m-text" data-action="lang">${state.lang === 'en' ? 'हिंदी' : 'English'}</button></div>
    <div class="m-preview ${p.kind === 'finished' ? 'm-preview-big' : ''}">${jpg ? `<canvas data-preview role="img" aria-label="${esc(tx(form.title))} with your answers" data-action="zoom" title="Tap to enlarge"></canvas>` : `<p class="m-small">${t('noPreview')}</p>`}</div>
    <div class="m-scroll">${notice ? `<p class="${isErr ? 'm-err' : 'm-note'}">${esc(notice)}</p>` : ''}${body}</div>`;
}

function paintAll() {
  const s = state.session; if (!s) return;
  const img = state.images[s.form.id];
  const p = state.turn.prompt;
  const hl = p.field ? p.field.box : null;
  document.querySelectorAll('canvas[data-preview]').forEach((c) => {
    if (!img) return;
    if (img.complete && img.naturalWidth) paint(c, img, s.form, s.values(), c.closest('#zoom') ? null : hl);
    else img.addEventListener('load', () => render(), { once: true });
  });
}

function renderLog() {
  const el = document.getElementById('log');
  el.innerHTML = state.log.length ? state.log.slice(-80).map((e) => `<li class="log-${e.kind}">${esc(e.text)}</li>`).join('') : '<li class="log-engine">Open a form on the phone to start. Each step the engine takes shows here.</li>';
  el.scrollTop = el.scrollHeight;
}

function render(focus = true) {
  const screen = document.getElementById('screen');
  screen.innerHTML = state.session ? fillHtml() : homeHtml();
  screen.lang = state.lang;
  paintAll(); renderLog();
  const a = screen.querySelector('#answer');
  if (a && focus && window.matchMedia('(pointer: fine)').matches) a.focus({ preventScroll: true });
}

function say(text) {
  const s = state.session; if (!s || !text.trim()) return;
  state.log.push({ kind: 'you', text: `You: ${text}` });
  const masked = maskNumbers(text);
  if (masked !== text) state.log.push({ kind: 'mask', text: `What a language model would get: ${masked}` });
  s.log = [];
  state.turn = s.handle(text);
  state.log.push(...s.log);
  render(); speak();
}

function open(id) {
  const form = state.forms.find((f) => f.id === id);
  state.session = new Session(form, state.now);
  state.turn = state.session.current;
  state.log.push({ kind: 'engine', text: `Opened “${form.title.en}”: ${state.session.askable.length} questions, ${form.fields.length - state.session.askable.length} worked out by code.` });
  render(); speak();
}

document.addEventListener('click', (e) => {
  const b = e.target.closest('[data-action]');
  if (!b || b.disabled) return;
  const a = b.dataset.action;
  if (a === 'lang') { state.lang = state.lang === 'en' ? 'hi' : 'en'; render(); speak(); }
  else if (a === 'open') open(b.dataset.id);
  else if (a === 'home') { try { speechSynthesis.cancel(); } catch { /* none */ } state.session = null; state.turn = null; render(); }
  else if (a === 'find') {
    const m = matchForm(state.forms, state.query);
    state.noMatch = !m;
    if (m) { state.log.push({ kind: 'engine', text: `Search “${state.query}” matched “${m.title.en}”.` }); open(m.id); } else render();
  }
  else if (a === 'say') say(b.dataset.text);
  else if (a === 'send') { const i = document.getElementById('answer'); if (i && i.value.trim()) say(i.value); }
  else if (a === 'edit') { state.session.log = []; state.turn = state.session.edit(b.dataset.id); state.log.push(...state.session.log); render(); speak(); }
  else if (a === 'zoom') openZoom();
  else if (a === 'close-zoom') closeZoom();
  else if (a === 'speak') { state.speak = !state.speak; b.setAttribute('aria-pressed', String(state.speak)); b.textContent = state.speak ? 'Reading aloud: on' : 'Read questions aloud'; if (state.speak) speak(); else try { speechSynthesis.cancel(); } catch { /* none */ } }
  else if (a === 'reset-log') { state.log = []; renderLog(); }
});
document.addEventListener('input', (e) => { if (e.target.id === 'q') { state.query = e.target.value; } });
document.addEventListener('keydown', (e) => {
  if (e.key === 'Escape') closeZoom();
  if (e.key !== 'Enter') return;
  const act = e.target.dataset && e.target.dataset.enter;
  if (act === 'send' && e.target.value.trim()) { e.preventDefault(); say(e.target.value); }
  if (act === 'find') { e.preventDefault(); document.querySelector('[data-action="find"]').click(); }
});

function openZoom() {
  const z = document.getElementById('zoom');
  z.hidden = false;
  z.querySelector('.zoom-inner').innerHTML = '<canvas data-preview></canvas>';
  paintAll();
  z.querySelector('button').focus();
}
function closeZoom() { const z = document.getElementById('zoom'); if (!z.hidden) { z.hidden = true; z.querySelector('.zoom-inner').innerHTML = ''; } }

// forms.js matchForm (same as SkillTest)
function matchForm(forms, text) {
  const norm = (s) => s.toLowerCase().replace(/[.,!?।"'’]/g, ' ').replace(/\s+/g, ' ').trim();
  const q = norm(text); if (!q) return null;
  let best = null; let bestScore = 0;
  for (const form of forms) {
    let score = 0;
    for (const kw of form.keywords) { const k = norm(kw); if (k && q.includes(k)) score += k.length + 3; }
    for (const w of norm(`${form.title.en} ${form.title.hi}`).split(' ')) if (w.length > 3 && q.includes(w)) score += 1;
    if (score > bestScore) { bestScore = score; best = form; }
  }
  return best;
}

async function start() {
  try {
    state.forms = await Promise.all(IDS.map((id) => fetch(`forms/${id}.json`).then((r) => { if (!r.ok) throw new Error(id); return r.json(); })));
  } catch (err) {
    document.getElementById('screen').innerHTML = `<p class="m-err" style="padding:16px">Could not load the form files (${esc(err.message)}).</p>`;
    return;
  }
  for (const f of state.forms) {
    if (/\.(jpe?g|png)$/i.test(f.image)) { const img = new Image(); img.src = f.image; state.images[f.id] = img; }
  }
  render(false);
}
start();
