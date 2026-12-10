// Filee voice agent screen. The person talks (Wispr Flow types into the box, or the browser mic),
// the agent replies and acts through tools, and this file shows it: the live form, the conversation,
// and bottom sheets for typing numbers, confirming, find-it guides, photos, review and the result.
import {
  newSession, prepareUserMessage, execTool, typedValue, buildSkill, buildCatalog, stateSummary, openFormIn, inputMethod,
} from './agent-core.js';
import { loadLibrary } from './forms.js';
import { drawFilled, fieldBounds, downloadCanvas } from './render.js';
import { speak, cancelSpeech, createListener, canListen } from './voice.js';
import { spokenValue } from './say.js';
import { localValue } from './format.js';
import { resizeImage, extractForm } from './upload.js';

const $ = (id) => document.getElementById(id);
const MAX_ROUNDS = 5;

// ---------- words on the screen ----------
const TEXT = {
  en: {
    noForm: 'Your form will appear here.', statusIdle: 'Turn on Wispr Flow and speak, or type.', placeholder: 'Speak with Wispr Flow, or type here',
    micTitle: 'Speak (browser microphone)', send: 'Send', restart: 'Start again', startLine: "Don't fill the form. Just talk to it.",
    startBtn: 'Start talking', privacy: 'What you say goes to an AI service to understand it. Numbers you type stay on this phone.',
    guided: 'Prefer step by step? Use guided mode', thinking: 'Filee is thinking…', speaking: 'Filee is speaking. Start talking to interrupt.',
    listening: 'Listening… speak now', sending: 'Sending…', typeTitle: 'Please type', typeWhy: 'Numbers are easy to mishear, so please type this. It stays on your phone.',
    done: 'Done', cancel: 'Cancel', sayInstead: "I'd rather say it", confirmTitle: 'Is this right?', yes: 'Yes, correct', no: 'No, change it',
    guideTitle: 'Where to find it', close: 'Got it', photoTitle: 'Show me your form', photoWhy: 'Place the blank form flat, in good light, and take a photo.',
    takePhoto: 'Take a photo', choosePhoto: 'Choose a photo', reading: 'Reading your form…', reviewTitle: 'Please check your form',
    allCorrect: 'All correct', changeSomething: 'Change something', resultTitle: 'Your form is ready', byHand: 'Do these by hand:',
    download: 'Download', again: 'Fill another form', error: "Sorry, I couldn't reach the assistant.", retry: 'Try again', useGuided: 'Use guided mode',
    noKey: 'The assistant is not set up on this server yet.', typedNote: 'typed on the phone', hello: 'Hello',
  },
  hi: {
    noForm: 'आपका फ़ॉर्म यहाँ दिखेगा।', statusIdle: 'Wispr Flow चालू करके बोलिए, या लिखिए।', placeholder: 'Wispr Flow से बोलिए, या यहाँ लिखिए',
    micTitle: 'बोलिए (ब्राउज़र माइक)', send: 'भेजें', restart: 'फिर से शुरू करें', startLine: 'फ़ॉर्म मत भरिए। बस उससे बात कीजिए।',
    startBtn: 'बात शुरू करें', privacy: 'आप जो बोलते हैं, उसे समझने के लिए AI सेवा को भेजा जाता है। आप जो नंबर टाइप करते हैं, वे इसी फ़ोन पर रहते हैं।',
    guided: 'एक-एक सवाल वाला तरीका चाहिए? गाइडेड मोड', thinking: 'Filee सोच रहा है…', speaking: 'Filee बोल रहा है। बीच में बोलने के लिए बोलना शुरू करें।',
    listening: 'सुन रहा हूँ… बोलिए', sending: 'भेज रहा हूँ…', typeTitle: 'कृपया टाइप करें', typeWhy: 'नंबर सुनने में गलती हो सकती है, इसलिए इसे टाइप करें। यह आपके फ़ोन पर ही रहता है।',
    done: 'हो गया', cancel: 'रद्द करें', sayInstead: 'मैं बोलकर बताऊँगा', confirmTitle: 'क्या यह सही है?', yes: 'हाँ, सही है', no: 'नहीं, बदलें',
    guideTitle: 'यह कहाँ मिलेगा', close: 'ठीक है', photoTitle: 'अपना फ़ॉर्म दिखाइए', photoWhy: 'खाली फ़ॉर्म को रोशनी में सीधा रखकर फ़ोटो लीजिए।',
    takePhoto: 'फ़ोटो लें', choosePhoto: 'फ़ोटो चुनें', reading: 'आपका फ़ॉर्म पढ़ रहा हूँ…', reviewTitle: 'कृपया अपना फ़ॉर्म जाँच लें',
    allCorrect: 'सब सही है', changeSomething: 'कुछ बदलना है', resultTitle: 'आपका फ़ॉर्म तैयार है', byHand: 'ये काम हाथ से करें:',
    download: 'डाउनलोड', again: 'दूसरा फ़ॉर्म भरें', error: 'माफ़ कीजिए, सहायक से संपर्क नहीं हो पाया।', retry: 'फिर से कोशिश करें', useGuided: 'गाइडेड मोड',
    noKey: 'इस सर्वर पर सहायक अभी तैयार नहीं है।', typedNote: 'फ़ोन पर टाइप किया', hello: 'नमस्ते',
  },
};
const tx = (k) => (TEXT[session.lang] || TEXT.en)[k] || TEXT.en[k] || k;
const pick = (o) => (o && (o[session.lang] || o.en)) || '';

function applyText() {
  document.documentElement.lang = session.lang;
  document.querySelectorAll('[data-t]').forEach((el) => { el.textContent = tx(el.dataset.t); });
  document.querySelectorAll('[data-t-placeholder]').forEach((el) => { el.placeholder = tx(el.dataset.tPlaceholder); });
  document.querySelectorAll('[data-t-title]').forEach((el) => { el.title = tx(el.dataset.tTitle); });
  document.querySelectorAll('.lang button').forEach((b) => b.setAttribute('aria-pressed', String(b.dataset.lang === session.lang)));
  if (session.form) $('form-title').textContent = pick(session.form.title);
}

// ---------- state ----------
let session;
let busy = false;
const queue = [];
let highlightId = null;
let speakToken = 0;

function setState(s) {
  document.body.dataset.state = s;
  $('status').textContent = s === 'thinking' ? tx('thinking') : s === 'speaking' ? tx('speaking') : s === 'listening' ? tx('listening') : tx('statusIdle');
}

// ---------- conversation view ----------
function addMsg(kind, text) {
  const el = document.createElement('div');
  el.className = `msg ${kind}`;
  el.textContent = text;
  $('chat').appendChild(el);
  el.scrollIntoView({ block: 'end', behavior: 'smooth' });
  return el;
}
let dots = null;
function showDots(on) {
  if (on && !dots) {
    dots = document.createElement('div');
    dots.className = 'msg filee';
    dots.innerHTML = '<span class="typing-dots"><i></i><i></i><i></i></span>';
    $('chat').appendChild(dots);
    dots.scrollIntoView({ block: 'end' });
  } else if (!on && dots) { dots.remove(); dots = null; }
}

const langOf = (text) => (/[ऀ-ॿ]/.test(text) ? 'hi' : (session.lang === 'hi' && !/[a-z]{3,}/i.test(text) ? 'hi' : 'en'));

async function sayAloud(lines) {
  const token = ++speakToken;
  for (const line of lines.filter(Boolean)) {
    if (token !== speakToken) return;
    setState('speaking');
    await speak(line, langOf(line));
  }
  if (token === speakToken) setState('idle');
}
function interrupt() { speakToken++; cancelSpeech(); if (!busy) setState('idle'); }

// ---------- the form ----------
async function drawForm(target = $('form-canvas'), opts = {}) {
  if (!session.form) return;
  const box = target.closest('.paper') || $('paper');
  const width = Math.min(1600, Math.max(320, (box.clientWidth || 360) * (window.devicePixelRatio || 1)));
  await drawFilled(target, session.form, session.form.image, session.answers, { maxWidth: width, highlightId: opts.highlightId ?? highlightId });
}

function showFormPanel() {
  $('form-empty').hidden = !!session.form;
  $('paper').hidden = !session.form;
  $('form-title').hidden = !session.form;
  if (session.form) $('form-title').textContent = pick(session.form.title);
}

function scrollFieldIntoView(fieldId) {
  const f = session.form && session.form.fields.find((x) => x.id === fieldId);
  if (!f || !f.box) return;
  const b = fieldBounds(f);
  const paper = $('paper');
  const canvas = $('form-canvas');
  const y = b.y * canvas.clientHeight - paper.clientHeight / 3;
  paper.scrollTo({ top: Math.max(0, y), behavior: 'smooth' });
}

// ---------- bottom sheet ----------
let sheetClose = null;
function openSheet(title, build, onClose) {
  $('sheet-title').textContent = title;
  const body = $('sheet-body');
  body.innerHTML = '';
  build(body);
  $('sheet').hidden = false;
  $('sheet-backdrop').hidden = false;
  sheetClose = onClose || null;
}
function closeSheet(silent = false) {
  if ($('sheet').hidden) return;
  $('sheet').hidden = true;
  $('sheet-backdrop').hidden = true;
  const cb = sheetClose;
  sheetClose = null;
  if (!silent && cb) cb();
  setTimeout(() => $('say').focus(), 50);
}
function button(label, cls, onClick) {
  const b = document.createElement('button');
  b.type = 'button';
  b.className = cls;
  b.textContent = label;
  b.addEventListener('click', onClick);
  return b;
}
function el(tag, cls, text) {
  const e = document.createElement(tag);
  if (cls) e.className = cls;
  if (text !== undefined) e.textContent = text;
  return e;
}

// ---------- what each tool does on screen ----------
const ui = {
  async openForm(form) {
    highlightId = null;
    showFormPanel();
    await drawForm();
    addMsg('app', pick(form.title));
  },
  async requestPhoto() {
    openSheet(tx('photoTitle'), (body) => {
      body.appendChild(el('p', 'why', tx('photoWhy')));
      const wrap = el('div', 'photo-choice');
      wrap.appendChild(button(tx('takePhoto'), 'primary big', () => $('photo-camera').click()));
      wrap.appendChild(button(tx('choosePhoto'), 'secondary', () => $('photo-pick').click()));
      body.appendChild(wrap);
    }, () => { if (session.awaiting && session.awaiting.kind === 'photo') { session.awaiting = null; send('[app: the person closed the camera without a photo]', { hidden: true }); } });
  },
  async refresh(fieldId) {
    highlightId = fieldId;
    await drawForm();
    scrollFieldIntoView(fieldId);
  },
  async openKeypad(field) {
    highlightId = field.id;
    await drawForm();
    scrollFieldIntoView(field.id);
    const numeric = ['number', 'aadhaar', 'phone', 'pincode'].includes(field.type);
    openSheet(`${tx('typeTitle')}: ${pick(field.label)}`, (body) => {
      body.appendChild(el('p', 'why', tx('typeWhy')));
      const input = document.createElement('input');
      input.className = 'key-input';
      input.inputMode = numeric ? 'numeric' : field.type === 'email' ? 'email' : 'text';
      input.autocomplete = 'off';
      input.autocapitalize = field.type === 'ifsc' ? 'characters' : 'off';
      input.spellcheck = false;
      const err = el('p', 'err-line', '');
      const help = pick(field.help);
      body.appendChild(input);
      body.appendChild(err);
      if (help) body.appendChild(el('p', 'why', help));
      const row = el('div', 'row');
      const done = () => {
        const r = typedValue(session, field, input.value);
        if (!r.ok) { err.textContent = r.reason; input.focus(); return; }
        closeSheet(true);
        ui.refresh(field.id);
        addMsg('app', `${pick(field.label)}: ${tx('typedNote')}`);
        send(`[app: the person typed ${field.id}; it is filled and confirmed]`, { hidden: true });
      };
      row.appendChild(button(tx('cancel'), 'secondary', () => closeSheet()));
      row.appendChild(button(tx('done'), 'primary', done));
      body.appendChild(row);
      body.appendChild(button(tx('sayInstead'), 'linkish', () => {
        closeSheet(true);
        session.awaiting = null;
        send(`[app: the person wants to say ${field.id} instead of typing it]`, { hidden: true });
      }));
      input.addEventListener('keydown', (e) => { if (e.key === 'Enter') { e.preventDefault(); done(); } });
      setTimeout(() => input.focus(), 80);
    }, () => {
      if (session.awaiting && session.awaiting.kind === 'typing') {
        session.awaiting = null;
        send(`[app: the person closed the keypad without typing ${field.id}]`, { hidden: true });
      }
    });
  },
  async showConfirm(fields) {
    highlightId = fields[0].id;
    await drawForm();
    scrollFieldIntoView(fields[0].id);
    openSheet(tx('confirmTitle'), (body) => {
      for (const f of fields) {
        const v = el('div', 'bigval');
        v.appendChild(el('small', '', pick(f.label)));
        v.appendChild(document.createTextNode(localValue(f, session.answers[f.id], session.lang)));
        body.appendChild(v);
      }
      const row = el('div', 'row');
      row.appendChild(button(tx('no'), 'secondary', () => { closeSheet(true); userSays(session.lang === 'hi' ? 'नहीं' : 'no'); }));
      row.appendChild(button(tx('yes'), 'primary yes', () => { closeSheet(true); userSays(session.lang === 'hi' ? 'हाँ' : 'yes'); }));
      body.appendChild(row);
    });
    // read the values back the way they should sound (digit by digit for numbers, as an amount for money)
    pendingSpeech.push(fields.map((f) => `${pick(f.label)}: ${spokenValue(f, session.answers[f.id], session.lang)}`).join('. '));
  },
  async showGuide(field) {
    highlightId = field.id;
    await drawForm();
    scrollFieldIntoView(field.id);
    openSheet(`${tx('guideTitle')}: ${pick(field.label)}`, (body) => {
      body.appendChild(el('p', '', pick(field.help) || ''));
      body.appendChild(button(tx('close'), 'primary', () => closeSheet()));
    });
  },
  async setLang(lang) { session.lang = lang; applyText(); },
  async showReview() {
    highlightId = null;
    document.querySelector('.form-panel').classList.add('expanded');
    openSheet(tx('reviewTitle'), (body) => {
      const paper = el('div', 'paper');
      const c = document.createElement('canvas');
      paper.appendChild(c);
      body.appendChild(paper);
      const list = el('ul', 'answers');
      for (const f of session.form.fields) {
        const v = session.answers[f.id];
        if (!v) continue;
        const li = el('li');
        li.appendChild(el('span', '', pick(f.label)));
        li.appendChild(el('span', '', session.typed.has(f.id) ? `${localValue(f, v, session.lang)}` : localValue(f, v, session.lang)));
        list.appendChild(li);
      }
      body.appendChild(list);
      const row = el('div', 'row');
      row.appendChild(button(tx('changeSomething'), 'secondary', () => { closeSheet(true); $('say').focus(); }));
      row.appendChild(button(tx('allCorrect'), 'primary yes', () => { closeSheet(true); userSays(session.lang === 'hi' ? 'हाँ, सब सही है' : 'yes, all correct'); }));
      body.appendChild(row);
      setTimeout(() => drawForm(c, { highlightId: null }), 30);
    });
  },
  async finish() {
    highlightId = null;
    await drawForm();
    openSheet(tx('resultTitle'), (body) => {
      const paper = el('div', 'paper');
      const c = document.createElement('canvas');
      paper.appendChild(c);
      body.appendChild(paper);
      const steps = session.form.handSteps || [];
      if (steps.length) {
        body.appendChild(el('p', '', tx('byHand')));
        const ol = el('ol', 'steps');
        steps.forEach((s) => ol.appendChild(el('li', '', `${pick(s.label)}: ${pick(s.text)}`)));
        body.appendChild(ol);
      }
      const row = el('div', 'row');
      row.appendChild(button(tx('download'), 'primary', () => downloadCanvas(c, `${session.form.id}-filled.png`)));
      row.appendChild(button(tx('again'), 'secondary', () => location.reload()));
      body.appendChild(row);
      setTimeout(async () => {
        await drawFilled(c, session.form, session.form.image, session.answers, {});
      }, 30);
    });
  },
};
let pendingSpeech = [];

// ---------- talking to the agent ----------
// One quiet retry before showing an error (the model is sometimes briefly busy)
async function callAgent() {
  try { return await callAgentOnce(); } catch (e) {
    if (e.code === 'no_key' || e.code === 'bad_request') throw e;
    return callAgentOnce();
  }
}
async function callAgentOnce() {
  const res = await fetch('/api/agent', {
    method: 'POST',
    headers: { 'Content-Type': 'application/json' },
    body: JSON.stringify({
      contents: session.contents,
      skill: buildSkill(session.form, session.lang),
      catalog: buildCatalog(session.library),
      state: stateSummary(session),
      lang: session.lang,
    }),
  });
  const body = await res.json().catch(() => ({}));
  if (!res.ok) { const e = new Error(body.message || `error ${res.status}`); e.code = body.error; throw e; }
  return body.content;
}

function addUserContent(text) {
  const last = session.contents[session.contents.length - 1];
  if (last && last.role === 'user') last.parts.push({ text });
  else session.contents.push({ role: 'user', parts: [{ text }] });
}

async function runAgent() {
  busy = true;
  setState('thinking');
  showDots(true);
  const spoken = [];
  try {
    for (let round = 0; round < MAX_ROUNDS; round++) {
      const content = await callAgent();
      session.contents.push(content);
      const calls = content.parts.filter((p) => p.functionCall);
      const texts = content.parts.filter((p) => p.text && !p.thought).map((p) => p.text.trim()).filter(Boolean);
      if (texts.length) {
        showDots(false);
        const said = texts.join(' ');
        addMsg('filee', said);
        spoken.push(said);
      }
      if (!calls.length) break;
      const responses = [];
      let waiting = false;
      for (const p of calls) {
        const r = await execTool(session, p.functionCall.name, p.functionCall.args || {}, ui);
        responses.push({ functionResponse: { name: p.functionCall.name, response: r.response } });
        if (r.waiting) waiting = true;
      }
      session.contents.push({ role: 'user', parts: responses });
      if (waiting) {
        if (!texts.length && !spoken.length) {
          const kind = session.awaiting && session.awaiting.kind;
          const line = kind === 'typing' ? tx('typeWhy') : kind === 'confirm' ? tx('confirmTitle') : kind === 'review' ? tx('reviewTitle') : kind === 'photo' ? tx('photoWhy') : '';
          if (line) { addMsg('filee', line); spoken.push(line); }
        }
        break;
      }
      showDots(true);
    }
  } catch (e) {
    showDots(false);
    const box = addMsg('err', e.code === 'no_key' ? tx('noKey') : `${tx('error')} `);
    if (e.code !== 'no_key') {
      box.appendChild(button(tx('retry'), 'linkish', () => { box.remove(); runAgent(); }));
    }
    const a = document.createElement('a');
    a.href = 'index.html#guided';
    a.textContent = ` ${tx('useGuided')}`;
    box.appendChild(a);
  } finally {
    showDots(false);
    busy = false;
    setState('idle');
  }
  await enforceNextStep(spoken.join(' '));
  const extra = pendingSpeech;
  pendingSpeech = [];
  sayAloud([...spoken, ...extra]);
  if (queue.length) send(queue.shift());
}

// The app, not the model, makes sure spoken numbers get confirmed and typed fields get the keypad
const TYPE_WORDS = /\btype\b|typing|keypad|टाइप|लिखिए|लिखें|likh/i;
async function enforceNextStep(said) {
  if (!session.form || session.awaiting || !$('sheet').hidden) return;
  if (session.unconfirmed.size) {
    const ids = [...session.unconfirmed];
    session.awaiting = { kind: 'confirm', ids };
    await ui.showConfirm(ids.map((id) => session.form.fields.find((f) => f.id === id)));
    session.contents.push({ role: 'user', parts: [{ text: `[app: the app is showing ${ids.join(', ')} for the person to confirm]` }] });
    return;
  }
  if (TYPE_WORDS.test(said)) {
    const f = session.form.fields.find((x) => !session.answers[x.id] && !session.skipped.has(x.id) && inputMethod(x) === 'type');
    if (f) {
      session.awaiting = { kind: 'typing', ids: [f.id] };
      await ui.openKeypad(f);
      session.contents.push({ role: 'user', parts: [{ text: `[app: the keypad is open for ${f.id}]` }] });
    }
  }
}

// text: what the person said; hidden: an app event, not shown as a bubble
function send(text, { hidden = false } = {}) {
  const t = String(text || '').trim();
  if (!t) return;
  if (busy) { queue.push(t); return; }
  if (!hidden && !$('sheet').hidden) {
    closeSheet(true);
    if (session.awaiting && ['typing', 'photo'].includes(session.awaiting.kind)) session.awaiting = null;
  }
  if (!hidden) addMsg('you', t);
  const prepared = hidden ? t : prepareUserMessage(session, t);
  addUserContent(prepared);
  runAgent();
}
function userSays(text) { interrupt(); send(text); }

// ---------- input: Wispr Flow types into the box; we send by ourselves when it stops ----------
function bindComposer() {
  const input = $('say');
  let timer = null;
  let lastAt = 0;
  let burst = 0;
  const submit = () => { clearTimeout(timer); timer = null; const v = input.value; input.value = ''; userSays(v); };
  $('composer').addEventListener('submit', (e) => { e.preventDefault(); submit(); });
  input.addEventListener('input', (e) => {
    clearTimeout(timer);
    if (speakToken && document.body.dataset.state === 'speaking') interrupt(); // talking over Filee stops it
    const now = performance.now();
    const gap = now - lastAt;
    lastAt = now;
    const bulk = (e.data && e.data.length >= 2) || ['insertFromPaste', 'insertFromDrop', 'insertReplacementText'].includes(e.inputType);
    burst = bulk ? 3 : gap < 45 ? burst + 1 : 0; // dictation arrives in bursts, a person types one key at a time
    if (burst >= 3 && input.value.trim()) {
      $('status').textContent = tx('sending');
      timer = setTimeout(submit, 900);
    }
  });
  // keep the box ready for Wispr Flow, unless a sheet is open
  document.addEventListener('click', (e) => {
    if ($('sheet').hidden && !e.target.closest('button, a, input, .lang')) input.focus();
  });
}

// Browser microphone (backup when Wispr Flow is not installed)
function bindMic() {
  let listener = null;
  $('orb').addEventListener('click', () => {
    interrupt();
    if (!canListen()) { $('say').focus(); return; }
    if (listener) { listener.stop(); return; }
    listener = createListener(session.lang, {
      onInterim: (t) => { $('say').value = t; },
      onFinal: (t) => { $('say').value = ''; userSays(t); },
      onEnd: () => { listener = null; if (!busy) setState('idle'); },
      onError: () => { listener = null; setState('idle'); },
    });
    if (listener && listener.start()) setState('listening');
  });
}

// Photo of a new form
async function handlePhoto(file) {
  if (!file) return;
  openSheet(tx('photoTitle'), (body) => { body.appendChild(el('p', 'busy', tx('reading'))); });
  try {
    const { dataUrl, mimeType } = await resizeImage(file);
    const out = await extractForm(dataUrl, mimeType);
    let form;
    if (out.mode === 'real' && out.form) form = { ...out.form, image: dataUrl, badges: false, sample: false, uploaded: true };
    else form = session.library.find((f) => f.id === 'au-withdrawal-slip');
    closeSheet(true);
    session.awaiting = null;
    openFormIn(session, form);
    await ui.openForm(form);
    const note = out.mode === 'real'
      ? `[app: the photo was read: "${form.title.en}" with fields ${form.fields.map((f) => f.id).join(', ')}]`
      : '[app: demo mode, no photo reader on this server; the AU Bank withdrawal slip was opened instead]';
    send(note, { hidden: true });
  } catch (e) {
    closeSheet(true);
    session.awaiting = null;
    send(`[app: the photo could not be read (${e.message}); ask the person to try again with a clearer photo, or pick a form from the library]`, { hidden: true });
  }
}

// ---------- start ----------
async function init() {
  const library = await loadLibrary();
  session = newSession(library);
  session.lang = /^hi/i.test(navigator.language || '') ? 'hi' : 'en';
  applyText();
  setState('idle');
  bindComposer();
  bindMic();
  document.querySelectorAll('.lang button').forEach((b) => b.addEventListener('click', () => { session.lang = b.dataset.lang; applyText(); }));
  $('restart').addEventListener('click', () => location.reload());
  $('sheet-backdrop').addEventListener('click', () => closeSheet());
  $('photo-camera').addEventListener('change', (e) => handlePhoto(e.target.files[0]));
  $('photo-pick').addEventListener('change', (e) => handlePhoto(e.target.files[0]));
  window.addEventListener('resize', () => drawForm());
  $('start-btn').addEventListener('click', () => {
    $('start').hidden = true;
    try { window.speechSynthesis.speak(new SpeechSynthesisUtterance(' ')); } catch { /* no speech on this device */ } // unlocks sound on phones
    $('say').focus();
    send(`[app: the person opened Filee; greet them in ${session.lang === 'hi' ? 'Hindi' : 'English'} and ask what form they need help with]`, { hidden: true });
  });
}

init();

// for tests in the browser
window.__filee = { get session() { return session; }, send, userSays, inputMethod };
