// The voice agent's brain on the phone: masking, form skills, tool execution and the safety rules.
// No DOM here (screen effects go through the `ui` object), so it is unit-tested in Node.
//
// Principle: the model suggests, this code decides. Every value is checked here, personal numbers
// are masked before anything leaves the phone, and finishing needs the person's confirmation.
import { validateAnswer, CONFIRM_TYPES, amountInWords, hindiAmountInWords, ageFromDob, todayDdMmYyyy, toAsciiDigits, parseCommand } from './format.js';

const pickL = (obj, lang) => (obj && (obj[lang] || obj.en)) || '';

// ---------- how each field is collected ----------
const TYPED_TYPES = ['aadhaar', 'phone', 'ifsc', 'email'];
// The account NUMBER only: "Account holder name", "Type of account" and the like are not numbers
export function isAccountNumber(field) {
  return (field.type === 'number' || field.type === 'text')
    && /account/i.test(field.id) && !/name|holder|type|branch/i.test(field.id);
}

export function inputMethod(field) {
  if (field.input) return field.input;
  if (TYPED_TYPES.includes(field.type)) return 'type';
  if (isAccountNumber(field)) return 'type';
  if (field.type === 'choice') return 'choose';
  return 'voice';
}

export const isAuto = (form, field) => !!field.derive
  && (field.derive.as === 'today' || form.fields.some((g) => g.id === field.derive.from));

export function derivedValue(field, answers, formLang = 'en') {
  const d = field.derive;
  if (!d) return '';
  const kind = d.as || 'age';
  if (kind === 'today') return todayDdMmYyyy();
  const src = answers[d.from];
  if (!src) return '';
  if (kind === 'words') return (formLang === 'hi' ? hindiAmountInWords(src, { bare: !!d.bare }) : amountInWords(src, { bare: !!d.bare, rupees: !!d.rupees })) || '';
  const age = ageFromDob(src);
  return age === null ? '' : String(age);
}

// ---------- what the agent is told about a form (no positions, no answers) ----------
// The language written on the form (asked for, or printed on it), which may differ from the chat's
export const formLangOf = (session) => session.wantFormLang || (session.form && session.form.language) || 'en';

export function buildSkill(form, lang = 'en', writeIn) {
  if (!form) return null;
  return {
    writeIn: writeIn || form.language || 'en',
    id: form.id,
    title: pickL(form.title, lang),
    uploaded: form.id === 'uploaded',
    fields: form.fields.map((f) => {
      const s = { id: f.id, label: pickL(f.label, 'en') + (f.label && f.label.hi ? ` / ${f.label.hi}` : ''), type: f.type };
      if (isAuto(form, f)) s.auto = true;
      else s.input = inputMethod(f);
      if (f.options) s.options = f.options.map((o) => o.en);
      if (f.help) s.help = pickL(f.help, 'en');
      return s;
    }),
    bring: (form.bring || []).map((b) => pickL(b, 'en')),
    handSteps: (form.handSteps || []).map((h) => pickL(h.text, 'en')),
  };
}

export function buildCatalog(forms) {
  return forms.map((f) => ({ id: f.id, title: `${f.title.en} / ${f.title.hi}`, about: (f.keywords || []).slice(0, 5).join(', ') }));
}

// ---------- masking: personal numbers never leave the phone ----------
// Runs of digits (Hindi digits too, with spaces or dashes between groups) of 4 or more digits, and emails,
// become <NUM_1>, <EMAIL_1>. The real values stay in this map and are put back only inside set_fields.
export class Masker {
  constructor() { this.map = new Map(); this.n = {}; }
  token(kind, value) {
    for (const [k, v] of this.map) if (v === value && k.startsWith(`<${kind}_`)) return k;
    this.n[kind] = (this.n[kind] || 0) + 1;
    const k = `<${kind}_${this.n[kind]}>`;
    this.map.set(k, value);
    return k;
  }
  mask(text) {
    let s = toAsciiDigits(String(text || ''));
    s = s.replace(/[A-Za-z0-9._%+-]+@[A-Za-z0-9.-]+\.[A-Za-z]{2,}/g, (m) => this.token('EMAIL', m));
    s = s.replace(/\d(?:[ -]?\d){3,}/g, (m) => this.token('NUM', m.replace(/[ -]/g, '')));
    return s;
  }
  unmask(value) {
    return String(value || '').replace(/<(NUM|EMAIL)_\d+>/g, (k) => (this.map.has(k) ? this.map.get(k) : k));
  }
}

// ---------- the session (one person, one form) ----------
export function newSession(library) {
  return {
    library, form: null, answers: {}, typed: new Set(), confirmed: new Set(), unconfirmed: new Set(), skipped: new Set(),
    review: 'not shown', awaiting: null, contents: [], masker: new Masker(), heard: [], lang: 'en',
    typingDeclined: new Set(), // typed fields whose keypad the person closed: the app does not reopen it by itself
  };
}

export function openFormIn(session, form) {
  session.form = form;
  session.answers = {};
  session.typed.clear(); session.confirmed.clear(); session.unconfirmed.clear(); session.skipped.clear();
  if (session.typingDeclined) session.typingDeclined.clear(); else session.typingDeclined = new Set();
  session.review = 'not shown';
  session.awaiting = null;
  for (const f of form.fields) if (f.derive && f.derive.as === 'today') session.answers[f.id] = todayDdMmYyyy();
}

function recomputeDerived(session, changedId) {
  for (const f of session.form.fields) {
    if (f.derive && f.derive.from === changedId) {
      const v = derivedValue(f, session.answers, formLangOf(session));
      if (v) session.answers[f.id] = v; else delete session.answers[f.id];
    }
  }
}

export const needed = (session) => session.form
  ? session.form.fields.filter((f) => !isAuto(session.form, f) && !session.skipped.has(f.id))
  : [];
export const missing = (session) => needed(session).filter((f) => !session.answers[f.id]);

export function stateSummary(session) {
  if (!session.form) return null;
  const aw = session.awaiting;
  return {
    filled: needed(session).filter((f) => session.answers[f.id]).map((f) => f.id),
    missing: missing(session).map((f) => f.id),
    skipped: [...session.skipped],
    unconfirmed: [...session.unconfirmed],
    awaiting: aw ? `${aw.kind}${aw.ids ? ` (${aw.ids.join(', ')})` : ''}` : null,
    review: session.review,
  };
}

// ---------- checks ----------
const REASONS = {
  errEmpty: 'the value is empty', errDate: 'not a valid date', errFuture: 'a date of birth cannot be in the future',
  errPhone: 'a mobile number has 10 digits and starts with 6, 7, 8 or 9', errAadhaar: 'an Aadhaar number has 12 digits',
  errPincode: 'a PIN code has 6 digits', errEmail: 'not a valid email address', errIfsc: 'an IFSC code has 11 characters, like SBIN0001234',
  errNumber: 'not a valid number', errName: 'not a valid name', errChoice: 'not one of the options',
};
const norm = (s) => toAsciiDigits(String(s || '')).toLowerCase().normalize('NFC').replace(/[^\p{L}\p{M}\p{N}\s]/gu, ' ').replace(/\s+/g, ' ').trim();

// ---------- Hindi in English letters ----------
// Rough Devanagari -> Latin, only to check that an English-letter name sounds like what was said
const CONS = { क: 'k', ख: 'kh', ग: 'g', घ: 'gh', ङ: 'n', च: 'ch', छ: 'chh', ज: 'j', झ: 'jh', ञ: 'n', ट: 't', ठ: 'th', ड: 'd', ढ: 'dh', ण: 'n',
  त: 't', थ: 'th', द: 'd', ध: 'dh', न: 'n', प: 'p', फ: 'ph', ब: 'b', भ: 'bh', म: 'm', य: 'y', र: 'r', ल: 'l', व: 'v', श: 'sh', ष: 'sh', स: 's', ह: 'h', ळ: 'l' };
const VOW = { अ: 'a', आ: 'aa', इ: 'i', ई: 'ee', उ: 'u', ऊ: 'oo', ऋ: 'ri', ए: 'e', ऐ: 'ai', ओ: 'o', औ: 'au', 'ा': 'a', 'ि': 'i', 'ी': 'ee', 'ु': 'u', 'ू': 'oo', 'ृ': 'ri', 'े': 'e', 'ै': 'ai', 'ो': 'o', 'ौ': 'au', 'ं': 'n', 'ँ': 'n', 'ः': 'h', 'ॅ': 'e', 'ॉ': 'o' };
const NUKTA = { 'क़': 'q', 'ख़': 'kh', 'ग़': 'g', 'ज़': 'z', 'ड़': 'r', 'ढ़': 'rh', 'फ़': 'f' };
export function toLatin(text) {
  let s = String(text || '').normalize('NFC');
  for (const [k, v] of Object.entries(NUKTA)) s = s.split(k).join(v);
  s = s.replace(/\u093C/g, '');
  let out = '';
  for (const ch of s) {
    if (CONS[ch]) out += CONS[ch];
    else if (VOW[ch] !== undefined) out += VOW[ch];
    else if (ch === '\u094D') out += ''; // halant
    else out += ch;
  }
  return out;
}
// The consonant "skeleton" of a word: Ramesh / रमेश -> rms, Singh / सिंह -> sng, Mohammed / मोहम्मद -> mmd
export function skeleton(word) {
  return toLatin(word).toLowerCase()
    .replace(/ph/g, 'f').replace(/w/g, 'v').replace(/z/g, 'j').replace(/q/g, 'k').replace(/x/g, 'ks').replace(/c(?!h)/g, 'k')
    .replace(/[^a-z]/g, '').replace(/[aeiouyh]/g, '').replace(/(.)\1+/g, '$1');
}
function editDistance(a, b) {
  const d = Array.from({ length: a.length + 1 }, (_, i) => [i, ...Array(b.length).fill(0)]);
  for (let j = 1; j <= b.length; j++) d[0][j] = j;
  for (let i = 1; i <= a.length; i++) for (let j = 1; j <= b.length; j++) {
    d[i][j] = Math.min(d[i - 1][j] + 1, d[i][j - 1] + 1, d[i - 1][j - 1] + (a[i - 1] === b[j - 1] ? 0 : 1));
  }
  return d[a.length][b.length];
}
const soundsLike = (a, b) => a === b || (Math.min(a.length, b.length) >= 3 && editDistance(a, b) <= 1);
const hasDevanagari = (t) => /[\u0900-\u097F]/.test(t);

// A name or text value must come from the person's own words (stops the model inventing names).
// It may be the same words in English letters: "RAMESH KUMAR" for "रमेश कुमार".
export function grounded(value, heard) {
  const said = norm(heard.join(' '));
  const words = norm(value).split(' ').filter((w) => w.length >= 2);
  if (!words.length) return true;
  if (words.some((w) => said.includes(w))) return true;
  const saidSk = said.split(' ').map(skeleton).filter(Boolean);
  return words.some((w) => { const k = skeleton(w); return k && saidSk.some((h) => soundsLike(k, h)); });
}

const ACCOUNT_RULE = (field, v) => (isAccountNumber(field) && !/^\d{9,18}$/.test(v) ? 'an account number has 9 to 18 digits' : null);

export function checkValue(session, field, rawValue, { typed = false } = {}) {
  const value = session.masker.unmask(rawValue);
  if (/<(NUM|EMAIL)_\d+>/.test(value)) return { ok: false, reason: 'that token is not in the person\'s message; pass the number as digits (for example 5000), or ask them' };
  const r = validateAnswer(field, value);
  if (!r.ok) return { ok: false, reason: REASONS[r.error] || 'not valid' };
  const extra = ACCOUNT_RULE(field, r.value);
  if (extra) return { ok: false, reason: extra };
  if (!typed && ['name', 'text'].includes(field.type) && !grounded(value, session.heard)) {
    return { ok: false, reason: 'the person did not say this; use only their own words' };
  }
  // Said in Hindi letters, written in English letters: the spelling must be confirmed
  const spelled = !typed && ['name', 'text'].includes(field.type) && !hasDevanagari(value) && hasDevanagari(session.heard.join(' '));
  return { ok: true, value: r.value, needsConfirm: (!typed && CONFIRM_TYPES.includes(field.type)) || spelled };
}

export function setAnswer(session, field, value, { typed = false, needsConfirm = false } = {}) {
  session.answers[field.id] = value;
  session.skipped.delete(field.id);
  if (typed) { session.typed.add(field.id); session.confirmed.add(field.id); session.unconfirmed.delete(field.id); }
  else if (needsConfirm) { session.unconfirmed.add(field.id); session.confirmed.delete(field.id); }
  if (session.review === 'confirmed') session.review = 'not shown'; // any change needs a fresh review
  recomputeDerived(session, field.id);
}

// Yes / no inside a natural sentence: "haan sahi hai", "जी हाँ बिल्कुल", "no, it is wrong"
const NO_WORDS = new Set(['no', 'nope', 'not', 'wrong', 'incorrect', 'nahi', 'nahin', 'nai', 'galat', 'नहीं', 'नही', 'ना', 'गलत', 'ग़लत']);
const YES_WORDS = new Set(['yes', 'yeah', 'yep', 'ok', 'okay', 'correct', 'right', 'sure', 'confirm', 'haan', 'han', 'ha', 'ji', 'sahi', 'theek', 'thik', 'bilkul',
  'हाँ', 'हां', 'हा', 'जी', 'सही', 'ठीक', 'बिल्कुल', 'बिलकुल', 'पक्का']);
export function yesNo(text) {
  const cmd = parseCommand(text);
  if (cmd === 'yes' || cmd === 'no') return cmd;
  const words = norm(text).split(' ');
  if (words.length > 8) return null; // a long sentence is an answer, not a yes / no
  if (words.some((w) => NO_WORDS.has(w))) return 'no';
  if (words.some((w) => YES_WORDS.has(w))) return 'yes';
  return null;
}

// ---------- the person's message, before it goes to the agent ----------
// Handles yes / no locally when the app is waiting for a confirmation, so confirmations are enforced
// by code. Returns the text to send (masked) with any app notes.
export function prepareUserMessage(session, text) {
  const raw = String(text || '').trim();
  session.heard.push(raw);
  if (session.heard.length > 6) session.heard.shift();
  const cmd = yesNo(raw);
  const notes = [];
  const aw = session.awaiting;
  if (aw && aw.kind === 'confirm') {
    if (cmd === 'yes') {
      aw.ids.forEach((id) => { session.unconfirmed.delete(id); session.confirmed.add(id); });
      notes.push(`app: the person confirmed ${aw.ids.join(', ')}`);
    } else if (cmd === 'no') {
      aw.ids.forEach((id) => { delete session.answers[id]; session.unconfirmed.delete(id); recomputeDerived(session, id); });
      notes.push(`app: the person said ${aw.ids.join(', ')} is wrong and it was cleared; if this message gives the new value, fill it now, otherwise ask for it`);
    }
    session.awaiting = null;
  } else if (aw && aw.kind === 'review') {
    if (cmd === 'yes' && !session.unconfirmed.size && !missing(session).length) {
      session.review = 'confirmed';
      notes.push('app: the person confirmed the review is correct; you may call finish');
    }
    session.awaiting = null;
  }
  const masked = session.masker.mask(raw);
  return notes.length ? `${masked}\n[${notes.join('; ')}]` : masked;
}

// ---------- tools ----------
// ui: { openForm(form), requestPhoto(), refresh(fieldId), openKeypad(field), showConfirm(fields),
//       showGuide(field), setLang(lang), showReview(), finish() }  (may be async)
// Returns { response, waiting }
export async function execTool(session, name, args = {}, ui = {}) {
  const field = (id) => session.form && session.form.fields.find((f) => f.id === id);
  const noForm = { response: { error: 'no form is open; call open_form or request_photo first' } };
  switch (name) {
    case 'open_form': {
      const form = session.library.find((f) => f.id === args.form_id);
      if (!form) return { response: { error: `no form with id ${args.form_id}` } };
      openFormIn(session, form);
      await ui.openForm?.(form);
      return { response: { ok: true, opened: form.title.en, ask_for: missing(session).map((f) => f.id) } };
    }
    case 'request_photo': {
      session.awaiting = { kind: 'photo' };
      await ui.requestPhoto?.();
      return { response: { ok: true, note: 'camera opened; wait for the result' }, waiting: true };
    }
    case 'set_fields': {
      if (!session.form) return noForm;
      const results = [];
      for (const item of Array.isArray(args.fields) ? args.fields : []) {
        const f = field(item.field_id);
        if (!f) { results.push({ field_id: item.field_id, status: 'rejected', reason: 'no such field' }); continue; }
        if (isAuto(session.form, f)) { results.push({ field_id: f.id, status: 'rejected', reason: 'filled automatically' }); continue; }
        const c = checkValue(session, f, item.value);
        if (!c.ok) { results.push({ field_id: f.id, status: 'rejected', reason: c.reason }); continue; }
        setAnswer(session, f, c.value, { needsConfirm: c.needsConfirm });
        await ui.refresh?.(f.id);
        results.push({ field_id: f.id, status: 'filled', needs_confirmation: c.needsConfirm || undefined });
      }
      return { response: { results, still_empty: missing(session).map((f) => f.id) } };
    }
    case 'clear_field': {
      const f = field(args.field_id);
      if (!f) return { response: { error: 'no such field' } };
      delete session.answers[f.id];
      session.unconfirmed.delete(f.id);
      session.skipped.add(f.id);
      recomputeDerived(session, f.id);
      await ui.refresh?.(f.id);
      return { response: { ok: true, still_empty: missing(session).map((x) => x.id) } };
    }
    case 'request_typing': {
      const f = field(args.field_id);
      if (!f) return session.form ? { response: { error: 'no such field' } } : noForm;
      session.awaiting = { kind: 'typing', ids: [f.id] };
      await ui.openKeypad?.(f);
      return { response: { ok: true, note: 'keypad open; wait for the person to type' }, waiting: true };
    }
    case 'confirm_values': {
      if (!session.form) return noForm;
      const ids = (args.field_ids || []).filter((id) => session.answers[id] && field(id));
      if (!ids.length) return { response: { error: 'none of these fields has a value to confirm' } };
      session.awaiting = { kind: 'confirm', ids };
      await ui.showConfirm?.(ids.map(field));
      return { response: { ok: true, note: 'values shown and read aloud; wait for yes or no' }, waiting: true };
    }
    case 'show_find_guide': {
      const f = field(args.field_id);
      if (!f) return session.form ? { response: { error: 'no such field' } } : noForm;
      await ui.showGuide?.(f);
      return { response: { ok: true, guide: pickL(f.help, 'en') || 'no guide for this field' } };
    }
    case 'set_form_language': {
      session.wantFormLang = args.lang === 'hi' ? 'hi' : 'en';
      if (session.form) {
        for (const f of session.form.fields) if (f.derive && f.derive.from) recomputeDerived(session, f.derive.from);
        for (const f of session.form.fields) await ui.refresh?.(f.id);
      }
      return { response: { ok: true, note: 'write the text values on the form in this language from now on; write any names or addresses already filled again with set_fields' } };
    }
    case 'find_form_online':
      return { response: { error: 'web search is not available on this page; ask them to upload a photo of the form' } };
    case 'set_language': {
      session.lang = args.lang === 'hi' ? 'hi' : 'en';
      await ui.setLang?.(session.lang);
      return { response: { ok: true } };
    }
    case 'show_review': {
      if (!session.form) return noForm;
      const empty = missing(session).map((f) => f.id);
      if (empty.length) return { response: { refused: true, reason: 'these fields are still empty', fields: empty } };
      if (session.unconfirmed.size) return { response: { refused: true, reason: 'confirm these first with confirm_values', fields: [...session.unconfirmed] } };
      session.review = 'shown';
      session.awaiting = { kind: 'review' };
      await ui.showReview?.();
      return { response: { ok: true, note: 'review shown; ask if everything is correct and wait' }, waiting: true };
    }
    case 'finish': {
      if (!session.form) return noForm;
      if (session.review !== 'confirmed') return { response: { refused: true, reason: 'the person has not confirmed the review yet; call show_review' } };
      session.awaiting = null;
      await ui.finish?.();
      return { response: { ok: true, note: 'final form shown with the steps to do by hand' } };
    }
    default:
      return { response: { error: `unknown tool ${name}` } };
  }
}

// The keypad's Done button: typed values go straight onto the form and never reach the model
export function typedValue(session, field, text) {
  const c = checkValue(session, field, text, { typed: true });
  if (!c.ok) return c;
  setAnswer(session, field, c.value, { typed: true });
  if (session.awaiting && session.awaiting.kind === 'typing') session.awaiting = null;
  return { ok: true };
}

// ---------- the agent loop (used by the talk screen, tested in Node with a fake model) ----------
export const MAX_SENT_CONTENTS = 40; // the server refuses more than 80 entries
export const MAX_SENT_CHARS = 30000; // and bodies over 60000 characters
export const TRIM_NOTE = '[app: earlier messages were removed to keep the chat short. The open form and what is filled are in your instructions; do not greet again and do not ask for fields that are filled]';

const callsOf = (c) => (c && c.role === 'model' && Array.isArray(c.parts) ? c.parts.filter((p) => p && p.functionCall) : []);
const isPlainUserTurn = (c) => !!c && c.role === 'user' && Array.isArray(c.parts) && c.parts.length > 0
  && !c.parts.some((p) => p && p.functionResponse);

// Every function call must be answered in the next entry, or Gemini refuses the whole conversation
export function closeDanglingCalls(contents) {
  for (let i = 0; i < contents.length; i++) {
    const calls = callsOf(contents[i]);
    if (!calls.length) continue;
    const next = contents[i + 1];
    const reply = next && next.role === 'user' && Array.isArray(next.parts) ? next : null;
    const answered = reply ? reply.parts.filter((p) => p && p.functionResponse).map((p) => p.functionResponse.name) : [];
    const added = [];
    for (const c of calls) {
      const k = answered.indexOf(c.functionCall.name);
      if (k >= 0) answered.splice(k, 1);
      else added.push({ functionResponse: { name: c.functionCall.name, response: { error: 'this action did not run' } } });
    }
    if (!added.length) continue;
    if (reply) {
      const resp = reply.parts.filter((p) => p && p.functionResponse);
      reply.parts = [...resp, ...added, ...reply.parts.filter((p) => !(p && p.functionResponse))];
    } else {
      contents.splice(i + 1, 0, { role: 'user', parts: added });
    }
  }
  return contents;
}

// Keep the conversation short enough for the server: drop the oldest turns, cutting only where the
// person (or the app) spoke, so a function call is never separated from its answer.
export function compactContents(contents, { maxEntries = MAX_SENT_CONTENTS, maxChars = MAX_SENT_CHARS } = {}) {
  const fits = (from) => contents.length - from <= maxEntries && JSON.stringify(contents.slice(from)).length <= maxChars;
  if (fits(0)) return false;
  let cut = -1;
  for (let i = 1; i < contents.length; i++) {
    if (!isPlainUserTurn(contents[i])) continue;
    cut = i;
    if (fits(i)) break; // the earliest cut that fits keeps the most
  }
  if (cut < 0) return false;
  const kept = contents.slice(cut);
  const first = kept[0].parts.filter((p) => !(p && p.text === TRIM_NOTE));
  kept[0] = { role: 'user', parts: [{ text: TRIM_NOTE }, ...first] };
  contents.splice(0, contents.length, ...kept);
  return true;
}

// Run the model's tool calls. Every call gets an answer, even when the app fails to do it.
export async function runTools(session, calls, ui = {}) {
  const responses = [];
  let waiting = false;
  for (const p of calls) {
    const name = String(p.functionCall.name || '');
    const before = session.awaiting;
    let r;
    try {
      r = await execTool(session, name, p.functionCall.args || {}, ui);
    } catch (e) {
      console.error('tool failed', name, e && e.message);
      session.awaiting = before;
      r = { response: { error: 'the app could not do this just now; tell the person briefly and carry on' } };
    }
    responses.push({ functionResponse: { name, response: r.response } });
    if (r.waiting) waiting = true;
  }
  return { responses, waiting };
}

const allOk = (responses) => responses.every(({ functionResponse: { response: r } }) => !r.error && r.refused !== true
  && (r.results || []).every((x) => x.status !== 'rejected'));

// One turn of the agent: ask the model, run its tools, repeat until it waits or has spoken.
// callModel() sends session.contents (and the current form state) and returns {role, parts}.
// Returns { spoken: [lines], waiting, limit } where limit means maxRounds ran out.
export async function agentTurn(session, { callModel, ui = {}, maxRounds = 5, onSay = () => {}, fastPath = false }) {
  const spoken = [];
  for (let round = 0; round < maxRounds; round++) {
    closeDanglingCalls(session.contents);
    compactContents(session.contents);
    const content = await callModel();
    const parts = content && Array.isArray(content.parts) ? content.parts : [];
    session.contents.push({ ...content, role: 'model', parts });
    const calls = parts.filter((p) => p && p.functionCall);
    // The keypad has its own words on screen, so the model's words are not shown or spoken with it
    const keypad = parts.some((p) => p && p.functionCall && p.functionCall.name === 'request_typing');
    const texts = parts.filter((p) => p && p.text && !p.thought).map((p) => String(p.text).trim()).filter(Boolean);
    if (texts.length && !keypad) { const said = texts.join(' '); spoken.push(said); onSay(said); }
    if (!calls.length) return { spoken, waiting: false, limit: false };
    const { responses, waiting } = await runTools(session, calls, ui);
    session.contents.push({ role: 'user', parts: responses });
    if (waiting) return { spoken, waiting: true, limit: false };
    if (fastPath && texts.length && allOk(responses)) return { spoken, waiting: false, limit: false };
  }
  return { spoken, waiting: false, limit: true };
}

// The keypad opens from the request_typing tool. If the model forgets, the app opens it only by
// this fixed rule (never by reading the model's words): the next empty field in form order is
// typed, nothing else is open or waiting, and the person has not closed that keypad before.
export function nextTypedField(session) {
  if (!session.form || session.awaiting || session.unconfirmed.size) return null;
  const left = missing(session);
  // Only when nothing is left to ask aloud: otherwise the keypad could ask for one thing
  // while the voice asks for another
  if (left.some((x) => inputMethod(x) !== 'type')) return null;
  const f = left[0];
  if (!f || inputMethod(f) !== 'type' || (session.typingDeclined && session.typingDeclined.has(f.id))) return null;
  return f;
}

// The model sometimes asks for a typed field in words and forgets request_typing. The person is
// then left with a question and no keypad, so: the first missing typed field the reply names.
const ASKED_WORDS = { phone: 'mobile|phone|contact number|मोबाइल|फ़ोन|फोन', aadhaar: 'aadhaa?r|adhar|आधार', ifsc: 'ifsc|आईएफ', email: 'e-?mail|ईमेल|ई-मेल' };
export function askedTypedField(session, said) {
  if (!session.form || session.awaiting || session.unconfirmed.size) return null;
  let best = null;
  let at = Infinity;
  for (const f of missing(session)) {
    if (inputMethod(f) !== 'type' || (session.typingDeclined && session.typingDeclined.has(f.id))) continue;
    const pattern = ASKED_WORDS[f.type] || (isAccountNumber(f) ? 'account (number|no\\b)|खाता (संख्या|नंबर|क्रमांक)|अकाउंट नंबर'
      : String((f.label && f.label.en) || f.id).replace(/[.*+?^${}()|[\]\\]/g, '\\$&'));
    const i = String(said || '').search(new RegExp(pattern, 'i'));
    if (i >= 0 && i < at) { best = f; at = i; }
  }
  return best;
}

// What the app says when a turn would end in silence: a key for the screen's own words
// (typeWhy, confirmTitle, reviewTitle, photoWhy, askField with the field, or sayAgain)
export function silentTurnLine(session) {
  const kind = session.awaiting && session.awaiting.kind;
  if (kind === 'typing' && session.form) {
    const typing = session.form.fields.find((x) => (session.awaiting.ids || []).includes(x.id));
    if (typing) return { key: 'askType', field: typing };
  }
  const byKind = { typing: 'typeWhy', confirm: 'confirmTitle', review: 'reviewTitle', photo: 'photoWhy' };
  if (byKind[kind]) return { key: byKind[kind] };
  const f = session.form && missing(session)[0];
  return f ? { key: 'askField', field: f } : { key: 'sayAgain' };
}
