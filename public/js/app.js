// Screens and state for Filee. Answers live only in this object (browser memory).
import { t, pick, setLang, getLang, applyTranslations } from './i18n.js';
import {
  validateAnswer, parseCommand, findFieldByText, isChangeRequest,
  CONFIRM_TYPES, displayValue, localValue, speakableDigits, ageFromDob, amountInWords, todayDdMmYyyy,
} from './format.js';
import { loadLibrary, matchForm } from './forms.js';
import { sentenceFor, spokenValue, handStepText } from './say.js';
import {
  speak, speakAll, cancelSpeech, createListener, canListen, canSpeak, hasVoiceFor,
} from './voice.js';
import { resizeImage, extractForm } from './upload.js';
import { playGuide, stopGuide } from './guide.js';
import { drawFilled, fieldBounds, downloadCanvas, copyText } from './render.js';

const $ = (id) => document.getElementById(id);
const SCREENS = ['landing', 'lang', 'voice', 'home', 'fetch', 'upload', 'bring', 'fill', 'review', 'result'];

const state = {
  form: null,        // { id, title, fields[], image, sample }
  answers: {},       // fieldId -> stored value
  cur: 0,            // index of the field being asked
  queue: [],         // field indexes still to ask
  trail: [],         // field indexes already visited (for "back")
  skippedOnce: new Set(),
  confirm: null,     // { value } while waiting for a yes / no on a number
  editing: false,    // true when changing one answer from the review screen
  askToken: 0,       // cancels stale read-aloud -> auto-listen chains
  listener: null,
  listeningFor: null,
  later: new Set(),  // field ids the person said they do not have / know yet
  pendingStart: null, // { form, image } waiting on the "keep these ready" screen
  screen: null,       // name of the screen being shown
  guidePromise: null, // resolves when the voice guide for this screen has finished (the first question waits for it)
  guideTicket: 0,
  guideSeen: new Set(), // screens whose guide has already played (in memory only: every page load is a first visit)
  guideOff: false,
  justFilled: null,  // id of the answer that was just given (fades in on the live form)
  voiceMethod: null, // 'wispr' | 'browser' (chosen on the voice screen)
  afterVoice: null,  // where to go once a voice method is picked
  pending: null,     // form found by Upload, waiting for "Start filling"
  library: [],
};

// ---------- small helpers ----------
const field = () => state.form.fields[state.cur];

function show(name) {
  haltGuide();
  stopListening();
  cancelSpeech();
  state.askToken++;
  SCREENS.forEach((s) => { $(`screen-${s}`).hidden = s !== name; });
  $('main').classList.toggle('full-bleed', name === 'landing'); // landing sections run edge to edge; app screens keep their width
  window.scrollTo(0, 0);
  state.screen = name;
  state.guidePromise = scheduleGuide(name);
}

// ---------- VOICE GUIDE ----------
// First time a screen is shown, a voice tells the person what to do and glows the button it means.
// People who cannot read the screen can follow it by ear. The ? button in the header plays it again.
function haltGuide() {
  state.guideTicket++;
  stopGuide();
}

function guideScript(name) {
  const wispr = state.voiceMethod === 'wispr';
  switch (name) {
    case 'lang': // spoken before a language is chosen, so each card is announced in its own language
      return [
        { sel: '#lang-en', text: 'Say English if your preferred language is English.', lang: 'en', minShow: 600 },
        { sel: '#lang-hi', text: 'अगर आपकी पसंदीदा भाषा हिन्दी है, तो हिन्दी बोलिए।', lang: 'hi', minShow: 600 },
      ];
    case 'voice':
      // The question, then each answer is spoken as its card glows: "Yes" (Wispr Flow), "No" (browser microphone)
      return [
        { text: t('g_voice1'), minShow: 500 },
        { sel: '#voice-wispr', text: t('g_voiceYes'), minShow: 600 },
        { sel: '#voice-browser', text: t('g_voiceNo'), minShow: 600 },
      ];
    case 'home':
      return [
        { sel: '#btn-fetch', text: t('g_home1') },
        { sel: '#btn-upload', text: t('g_home2') },
        { sel: '[data-say="home"]', text: t('g_home4') },
        { sel: '#guide-btn', text: t('g_home3') },
      ];
    case 'fetch':
      return [
        wispr ? { sel: '#fetch-q', text: t('g_fetch1w') } : { sel: ['#fetch-mic', '#fetch-q'], text: t('g_fetch1b') },
        { sel: '#form-list', text: t('g_fetch2') },
      ];
    case 'upload':
      return [{ sel: '.dropzone', text: t('g_upload1') }];
    case 'bring': { // one ordered sequence: intro, then each document as it lights up, then "say I am ready"
      const items = state.pendingStart ? state.pendingStart.form.bring || [] : [];
      return [
        { sel: '#bring-list', text: t('g_bring1') },
        ...items.map((it, i) => ({ sel: `#bring-list li:nth-child(${i + 1})`, text: pick(it), minShow: 700 })),
        { sel: '#bring-start', text: t('g_bring2') },
      ];
    }
    case 'fill':
      return [
        { sel: '.live-form', text: t('g_fill1') },
        wispr ? { sel: '#answer', text: t('g_fill2w') } : { sel: ['#btn-mic', '#answer'], text: t('g_fill2b') },
        { sel: '#btn-next', text: t('g_fill3') },
      ];
    case 'review':
      return [
        { sel: '#screen-review .live-form', text: t('g_review0') },
        { sel: '#review-list', text: t('g_review1') },
        { sel: '#review-list button', text: t('g_review2') },
        { sel: '#review-confirm', text: t('g_review3') },
      ];
    case 'result': {
      const lang = getLang();
      const hand = (state.form && state.form.handSteps) || [];
      const clear = () => hotClear('result');
      const steps = [{ sel: '#screen-result .paper', text: t('g_result1'), onShow: clear }];
      if (hand.length) { // each by-hand step is read aloud while its place on the form lights up
        // keep the FORM at the top of the screen, and bright while everything else is dimmed
        const onForm = { scrollTo: '#screen-result .paper', scrollBlock: 'start', lift: '#screen-result .paper' };
        steps.push({ sel: '#hand-card', text: t('g_resultHand'), onShow: clear, ...onForm });
        hand.forEach((st, i) => steps.push({
          sel: `#hand-list li:nth-child(${i + 1})`,
          text: handStepText(st, lang, state.answers),
          onShow: () => hotFocusKey('result', `hand:${st.id}`),
          ...onForm,
        }));
      }
      steps.push({ sel: ['#btn-download', '#btn-print'], text: t('g_result2'), onShow: clear });
      steps.push({ sel: '#btn-finish', text: t('g_result3'), onShow: clear });
      return steps;
    }
    default:
      return [];
  }
}

// Forms have their own guide for the question, review and result screens
const guideKey = (name) => {
  if (name === 'bring') return `bring:${state.pendingStart ? state.pendingStart.form.id : ''}`;
  return ['fill', 'review', 'result'].includes(name) && state.form ? `${name}:${state.form.id}` : name;
};

function scheduleGuide(name) {
  if (state.guideOff) return Promise.resolve();
  const key = guideKey(name);
  if (state.guideSeen.has(key)) return Promise.resolve();
  state.guideSeen.add(key);
  const ticket = ++state.guideTicket;
  return new Promise((resolve) => {
    setTimeout(async () => {
      // the person already tapped something or moved on: stay quiet
      if (ticket !== state.guideTicket || state.screen !== name) return resolve();
      const finished = await playGuide(guideScript(name), getLang());
      if (finished && !state.guideOff && SAY_SCREENS.includes(name) && state.screen === name) listenChoice(name);
      resolve();
    }, 500);
  });
}

function replayGuide() {
  haltGuide();
  const name = state.screen;
  state.guidePromise = playGuide(guideScript(name), getLang()).then((finished) => {
    if (finished && SAY_SCREENS.includes(name) && state.screen === name) listenChoice(name);
  });
}

// ---------- SPOKEN CHOICES ----------
// On the first screens people can just answer out loud instead of tapping: "English" / "Hindi",
// "yes" / "no" (do you have Wispr Flow?), "list" / "photo". Uses the browser microphone.
const SAY_SCREENS = ['lang', 'voice', 'home', 'bring'];
const RE = {
  hi: /hindi|हिंदी|हिन्दी|हिंदि|हिन्दि|hindee/i,
  en: /english|इंग्लिश|अंग्रेज|angrez|inglish/i,
  wispr: /wispr|whisper|whisper flow|विस्पर|व्हिस्पर|flow|फ्लो|फ़्लो/i,
  browser: /browser|microphone|\bmic\b|ब्राउज़र|ब्राउजर|माइक/i,
  ready: /ready|start|begin|go ahead|let's go|lets go|तैयार|शुरू|चलो|ठीक है/i,
  upload: /photo|picture|camera|upload|take|फोटो|फ़ोटो|तस्वीर|कैमरा|अपलोड|खींच/i,
  fetch: /list|fetch|choose|pick|सूची|लिस्ट|चुन|pension|withdraw|पेंशन|निकासी/i,
};

function handleChoice(name, text) {
  const say = text.toLowerCase();
  const msgId = `say-msg-${name}`;
  let action = null;
  if (name === 'lang') {
    action = RE.hi.test(say) ? () => state.actions.chooseLang('hi') : RE.en.test(say) ? () => state.actions.chooseLang('en') : null;
  } else if (name === 'voice') {
    const cmd = parseCommand(say);
    if (RE.wispr.test(say) || cmd === 'yes') action = () => state.actions.chooseVoice('wispr');
    else if (RE.browser.test(say) || cmd === 'no') action = () => state.actions.chooseVoice('browser');
  } else if (name === 'bring') {
    if (RE.ready.test(say) || parseCommand(say) === 'yes') action = () => { if (state.pendingStart) startForm(state.pendingStart.form, state.pendingStart.image); };
  } else if (name === 'home') {
    if (RE.upload.test(say)) action = showUpload;
    else if (RE.fetch.test(say)) action = showFetch;
  }
  if (action) { setMsg(msgId, ''); state.choiceTries = 0; action(); return; }
  // not understood: say so (in both languages on the first screen) and listen once or twice more
  const retry = name === 'lang' ? 'Sorry, I did not catch that. Please say English or Hindi. / माफ़ कीजिए, कृपया अंग्रेज़ी या हिन्दी बोलिए।' : t('sayRetry');
  setMsg(msgId, retry, 'warn');
  if ((state.choiceTries = (state.choiceTries || 0) + 1) < 3) listenChoice(name, true);
}

function listenChoice(name, keepMsg = false) {
  if (!canListen()) return;
  if ((name === 'home' || name === 'bring') && state.voiceMethod === 'wispr') return; // Wispr users type; nothing to listen for here
  stopListening();
  cancelSpeech();
  const btn = document.querySelector(`.say-btn[data-say="${name}"]`);
  const msgId = `say-msg-${name}`;
  const l = createListener(name === 'lang' ? 'en' : getLang(), {
    onFinal: (txt) => { stopListening(); handleChoice(name, txt); },
    onError: (code) => {
      if (code === 'not-allowed' || code === 'service-not-allowed') setMsg(msgId, t('micDenied'), 'warn');
      else if (code === 'no-speech') setMsg(msgId, t('noSpeechHeard'), 'warn');
      else if (code !== 'aborted') setMsg(msgId, t('cantListen', { err: code }), 'warn');
    },
    onEnd: () => { if (state.listener === l) stopListening(); },
  });
  if (!l) return;
  state.listener = l;
  btn?.classList.add('on');
  if (!keepMsg) setMsg(msgId, t('listening'), 'ok'); // after an unclear reply, keep the "try again" text visible
  if (!l.start()) stopListening();
}

function setMsg(id, text, kind = '') {
  const el = $(id);
  el.textContent = text || '';
  el.className = `msg ${kind}`.trim();
}

const voiceOn = () => $('opt-voice').checked && canSpeak();

// Speak only if the person left read-aloud on
async function say(text) {
  if (voiceOn()) await speak(text, getLang());
}

// ---------- listening ----------
function stopListening() {
  if (state.listener) { state.listener.abort(); state.listener = null; }
  state.listeningFor = null;
  $('listening').hidden = true;
  document.querySelectorAll('.mic.on, .say-btn.on').forEach((b) => b.classList.remove('on'));
}

// Listen once and put the words in `input`, then call onDone(text)
function listenInto(input, micBtn, onDone, msgId) {
  if (state.voiceMethod === 'wispr') return; // Wispr Flow types into the box by itself
  if (!canListen()) { setMsg(msgId, t('voiceNoMic'), 'warn'); return; }
  stopListening();
  cancelSpeech();
  state.askToken++;
  const l = createListener(getLang(), {
    onInterim: (txt) => { input.value = txt; },
    onFinal: (txt) => { input.value = txt; stopListening(); onDone(txt); },
    onError: (code) => {
      if (code === 'not-allowed' || code === 'service-not-allowed') setMsg(msgId, t('micDenied'), 'warn');
      else if (code === 'no-speech') setMsg(msgId, t('noSpeechHeard'), 'warn');
      else if (code !== 'aborted') setMsg(msgId, t('cantListen', { err: code }), 'warn');
    },
    onEnd: () => { if (state.listener === l) stopListening(); },
  });
  state.listener = l;
  state.listeningFor = input;
  micBtn.classList.add('on');
  if (input.id === 'answer') $('listening').hidden = false;
  if (!l.start()) stopListening();
}

// ---------- LANDING PAGE, THEN SETUP: LANGUAGE, THEN VOICE INPUT ----------
function showLanding() { show('landing'); }

function showLang() { show('lang'); }

function refreshVoiceTexts() {
  const m = state.voiceMethod;
  $('voice-current').hidden = !m;
  if (m) $('voice-current-text').textContent = t(m === 'wispr' ? 'voiceCurrentWispr' : 'voiceCurrentBrowser');
  $('voice-tip').textContent = m ? t(m === 'wispr' ? 'tipWispr' : 'tipBrowser') : '';
  $('voice-switch').textContent = m ? t(m === 'wispr' ? 'switchToBrowser' : 'switchToWispr') : '';
  $('voice-browser').disabled = !canListen();
  $('voice-browser-warn').hidden = canListen();
}

// Wispr Flow: hide our mic buttons and auto-listen (Wispr types into the focused box).
// Browser mic: show them, and listen automatically after each question.
function applyVoiceMethod(m) {
  state.voiceMethod = m;
  document.body.dataset.voice = m;
  $('opt-auto').checked = m === 'browser' && canListen();
  if (m === 'wispr') stopListening();
  refreshVoiceTexts();
}

function showVoiceChoice(next) {
  state.afterVoice = next;
  show('voice');
  refreshVoiceTexts();
}

// ---------- HOME ----------
function showHome() {
  show('home');
  refreshVoiceTexts();
  const note = $('voice-support-note');
  note.textContent = state.voiceMethod === 'wispr' || canListen() ? t('voiceOk') : t('voiceNoMic');
  note.classList.toggle('warn', state.voiceMethod !== 'wispr' && !canListen());
}

// ---------- KIOSK MODE: bigger UI, clears itself when nobody is using it ----------
const IDLE_MS = 120000;
let idleTimer = null;

function armIdle() {
  clearTimeout(idleTimer);
  if (!$('opt-kiosk').checked) return;
  idleTimer = setTimeout(() => {
    if (state.form || !$('screen-fetch').hidden || !$('screen-upload').hidden) {
      finishAndClear(); // in kiosk mode this returns to the language screen for the next person
    }
    armIdle();
  }, IDLE_MS);
}

function setKiosk(on) {
  document.documentElement.classList.toggle('kiosk', on);
  armIdle();
}

// ---------- FETCH ----------
async function showFetch() {
  show('fetch');
  setMsg('fetch-msg', '');
  $('fetch-q').value = '';
  if (!state.library.length) {
    try { state.library = await loadLibrary(); } catch (e) { setMsg('fetch-msg', e.message, 'warn'); return; }
  }
  renderFormList();
  $('fetch-q').focus();
}

function renderFormList() {
  const list = $('form-list');
  list.innerHTML = '';
  state.library.forEach((form) => {
    const b = document.createElement('button');
    b.type = 'button';
    b.className = 'form-card';
    b.innerHTML = '<span class="fc-icon"><svg class="ic"><use href="#i-file"/></svg></span><span class="fc-body"><span class="fc-title"></span><span class="fc-sub"></span></span><svg class="ic fc-arrow"><use href="#i-right"/></svg>';
    b.querySelector('.fc-title').textContent = pick(form.title);
    b.querySelector('.fc-sub').textContent = t('fieldsCount', { n: form.fields.filter((x) => !(x.derive && (x.derive.as === 'today' || form.fields.some((g) => g.id === x.derive.from)))).length });
    b.addEventListener('click', () => openForm(form, form.image));
    list.appendChild(b);
  });
}

async function fetchSearch(text) {
  const form = matchForm(state.library, text);
  if (!form) {
    setMsg('fetch-msg', t('fetchNoMatch'), 'warn');
    say(t('fetchNoMatch'));
    return;
  }
  setMsg('fetch-msg', t('fetchOpening', { title: pick(form.title) }), 'ok');
  openForm(form, form.image);
}

// ---------- UPLOAD ----------
function showUpload() {
  show('upload');
  uploadTicket++; // cancels a form that was about to open
  setMsg('upload-msg', '');
  $('demo-banner').hidden = true;
  $('photo-preview').hidden = true;
  $('photo-input').value = '';
  state.pending = null;
}

let uploadTicket = 0;
const sleep = (ms) => new Promise((r) => setTimeout(r, ms));

async function onPhoto(file) {
  if (!file) return;
  const ticket = ++uploadTicket;
  setMsg('upload-msg', t('reading'));
  $('demo-banner').hidden = true;
  let photo;
  try {
    photo = await resizeImage(file);
  } catch {
    setMsg('upload-msg', t('imageFailed'), 'warn');
    return;
  }
  const preview = $('photo-preview');
  preview.src = photo.dataUrl;
  preview.hidden = false;

  let notice = '';
  let readTime = 1400;
  try {
    const out = await extractForm(photo.dataUrl, photo.mimeType);
    if (out.mode === 'demo') {
      if (!state.library.length) state.library = await loadLibrary();
      // Demo mode does not read the photo. It picks a built-in form from the file name
      // (withdrawal / bank / pension), and otherwise shows the real Manipur pension form.
      const byName = (re) => state.library.find((f) => re.test(f.id));
      const name = file.name || '';
      const sample = (/withdraw|cash|slip/i.test(name) && byName(/withdrawal/))
        || (/bank|account/i.test(name) && byName(/^bank-account$/))
        || state.library[0];
      state.pending = { form: sample, image: sample.image };
      const banner = $('demo-banner'); // shown on screen only. It is never read aloud.
      banner.textContent = t('demoBanner');
      banner.hidden = false;
      notice = '';
      readTime = 2800; // long enough to read the banner
    } else {
      state.pending = { form: out.form, image: photo.dataUrl };
      notice = t('realBanner');
      readTime = 2600;
    }
    // No ticking or unticking of fields: the people this is for cannot judge which fields are right.
    // Show the banner (demo build) or say the form was read (Gemini), then go straight on to the questions.
    setMsg('upload-msg', t('openingForm'), 'ok');
    await Promise.all([sleep(readTime), voiceOn() && notice ? speak(notice, getLang()) : null]); // only the real-mode "form read" message is spoken
    if (ticket !== uploadTicket || state.screen !== 'upload' || !state.pending) return; // they went back or chose another photo
    openForm(state.pending.form, state.pending.image);
  } catch (e) {
    setMsg('upload-msg', t('uploadFailed', { err: e.message }), 'warn');
  }
}

// ---------- KEEP THESE READY ----------
// Many people do not have an IFSC code or account number in their head. Before the first
// question we list what to have in hand, taken from the form itself.
function openForm(form, image) {
  if (form.bring && form.bring.length) showBring(form, image);
  else startForm(form, image);
}

function showBring(form, image) {
  state.pendingStart = { form, image };
  // When the guide is going to play, it reads the documents itself, in order. Otherwise (guide off, or already
  // heard for this form) read them here, so two voices never talk at once.
  const guided = !state.guideOff && !state.guideSeen.has(guideKey('bring'));
  show('bring');
  $('bring-form').textContent = pick(form.title);
  const ul = $('bring-list');
  ul.innerHTML = '';
  form.bring.forEach((item) => {
    const li = document.createElement('li');
    li.innerHTML = '<svg class="ic"><use href="#i-check"/></svg><span></span>';
    li.querySelector('span').textContent = pick(item);
    ul.appendChild(li);
  });
  if (!guided && voiceOn()) speak(`${t('bringSpeak')} ${form.bring.map(pick).join(', ')}`, getLang());
  $('bring-start').focus();
}

// ---------- FILL ----------
function startForm(form, image) {
  state.form = { ...form, image };
  state.answers = {};
  state.trail = [];
  state.skippedOnce = new Set();
  state.later = new Set();
  state.queue = form.fields.map((_, i) => i);
  // Fields that are always today's date (the Date box on a withdrawal slip) are filled in straight away
  form.fields.forEach((fld) => { if (fld.derive && fld.derive.as === 'today') state.answers[fld.id] = todayDdMmYyyy(); });
  state.editing = false;
  state.confirm = null;
  $('fill-form-name').textContent = pick(form.title);
  advance(false);
  if (getLang() === 'hi' && canSpeak() && !hasVoiceFor('hi')) setMsg('fill-msg', t('noHindiVoice'), 'warn');
}

// Move to the next unanswered field; when none are left go to review
// Fields that can be worked out from another answer (age from date of birth) are filled
// in for the person instead of being asked.
function derivedValue(fld) {
  const d = fld.derive;
  if (!d) return '';
  const kind = d.as || 'age';
  if (kind === 'today') return todayDdMmYyyy();
  const src = state.answers[d.from];
  if (!src) return '';
  if (kind === 'words') return amountInWords(src, { bare: !!d.bare, rupees: !!d.rupees }) || '';
  const age = ageFromDob(src);
  return age === null ? '' : String(age);
}

const isDerivable = (fld) => !!fld.derive && (fld.derive.as === 'today' || state.form.fields.some((g) => g.id === fld.derive.from));

function recomputeDerived(changedId) {
  state.form.fields.forEach((fld) => {
    if (fld.derive && fld.derive.from === changedId) {
      const v = derivedValue(fld);
      if (v) state.answers[fld.id] = v; else delete state.answers[fld.id];
    }
  });
}

function advance(pushTrail = true) {
  if (pushTrail && state.form) state.trail.push(state.cur);
  while (state.queue.length) {
    const i = state.queue.shift();
    const fld = state.form.fields[i];
    const auto = derivedValue(fld);
    if (auto) { state.answers[fld.id] = auto; continue; } // worked out, no need to ask
    if (state.answers[fld.id]) continue; // already answered (e.g. after going back)
    state.cur = i;
    showQuestion();
    return;
  }
  showReview();
}

// ---------- LIVE FORM PREVIEW ----------
// The real form sits beside the question. The field being asked is highlighted and each
// answer is written onto it (and fades in) the moment it is given.
let paintToken = 0;
const reduceMotion = () => window.matchMedia && window.matchMedia('(prefers-reduced-motion: reduce)').matches;

// Wide forms (a withdrawal slip is about 3:1) go on top at full width instead of beside the question
function markWide(canvas, container) {
  if (canvas && container) container.classList.toggle('wide', canvas.width / canvas.height > 1.4);
}

// Phone only: a zoomed crop of the form around the field being answered
function updateLens() {
  const lens = $('lens-canvas');
  const src = $('live-canvas');
  const f = state.form && state.form.fields[state.cur];
  if (!f || !f.box || src.width < 10 || lens.parentElement.offsetParent === null) return;
  const b = fieldBounds(f);
  const sw = Math.min(src.width, Math.max(b.w * src.width * 1.35, src.width * 0.5));
  const sh = sw * (lens.height / lens.width);
  const cx = (b.x + b.w / 2) * src.width;
  const cy = (b.y + b.h / 2) * src.height;
  const sx = Math.min(Math.max(cx - sw / 2, 0), src.width - sw);
  const sy = Math.min(Math.max(cy - sh / 2, 0), Math.max(0, src.height - sh));
  const ctx = lens.getContext('2d');
  ctx.fillStyle = '#fff';
  ctx.fillRect(0, 0, lens.width, lens.height);
  ctx.drawImage(src, sx, sy, sw, sh, 0, 0, lens.width, lens.height);
}

function paintLive(revealId = null) {
  if (!state.form) return;
  const canvas = $('live-canvas');
  const token = ++paintToken;
  const draw = (reveal) => drawFilled(canvas, state.form, state.form.image, state.answers,
    { maxWidth: 1400, highlightId: state.form.fields[state.cur]?.id, reveal }).then(() => { markWide($('live-canvas'), document.querySelector('.fill-layout')); updateLens(); }).catch((e) => console.error(e));
  if (!revealId || reduceMotion()) { draw(null); return; }
  const start = performance.now();
  const step = async (now) => {
    if (token !== paintToken) return;
    const alpha = Math.min(1, (now - start) / 420);
    await draw({ id: revealId, alpha });
    if (alpha < 1 && token === paintToken) requestAnimationFrame(step);
  };
  requestAnimationFrame(step);
}

function showQuestion() {
  show('fill');
  const f = field();
  // Questions that are worked out automatically are not counted, so numbering has no gaps
  const askable = state.form.fields.filter((x) => !isDerivable(x));
  const total = askable.length;
  const number = Math.max(1, askable.indexOf(f) + 1);
  state.confirm = null;
  $('confirm-panel').hidden = true;
  $('answer-panel').hidden = false;
  $('progress-text').textContent = t('questionOf', { n: number, total });
  $('progress-bar').style.width = `${(askable.filter((x) => state.answers[x.id]).length / total) * 100}%`;
  $('q-text').textContent = pick(f.question) || pick(f.label);
  const hintKey = `hint_${f.type}`;
  let hint = t(hintKey) === hintKey ? '' : t(hintKey);
  if (state.skippedOnce.has(state.cur)) hint = `${t('askedAgain')} ${hint}`.trim();
  $('q-hint').textContent = hint;
  setMsg('fill-msg', '');

  // Plain-language help: where to find this (IFSC, account number, ...), and an "I don't have this" way out
  $('help-box').hidden = !f.help;
  $('btn-later').hidden = !f.help;
  if (f.help) {
    $('help-text').textContent = pick(f.help);
    setHelpOpen(!!f.helpOpen);
  }

  const opts = $('q-options');
  opts.innerHTML = '';
  if (f.type === 'choice') {
    (f.options || []).forEach((o) => {
      const b = document.createElement('button');
      b.type = 'button';
      b.className = 'secondary opt';
      b.textContent = getLang() === 'hi' ? o.hi : o.en;
      b.addEventListener('click', () => { $('answer').value = o.en; submitAnswer(o.en); });
      opts.appendChild(b);
    });
  }
  const input = $('answer');
  // Start empty. Pre-filling the old answer made new typing or dictation get ADDED to it when changing an answer.
  // The current answer is shown as a note instead.
  input.value = '';
  const current = state.answers[f.id] ? localValue(f, state.answers[f.id], getLang()) : '';
  if (current) $('q-hint').textContent = `${t('currentAnswer', { v: current })} ${$('q-hint').textContent}`.trim();
  input.inputMode = ['phone', 'aadhaar', 'pincode', 'number'].includes(f.type) ? 'numeric' : f.type === 'email' ? 'email' : 'text';
  input.focus();
  paintLive(state.justFilled);
  state.justFilled = null;
  askAloud(pick(f.question) || pick(f.label));
}

function setHelpOpen(open) {
  $('help-body').hidden = !open;
  $('help-toggle').setAttribute('aria-expanded', String(open));
}

// Read the question, then (if allowed) start listening
async function askAloud(text) {
  const token = ++state.askToken;
  if (state.guidePromise) await state.guidePromise; // let the guide finish before the first question is read
  if (token !== state.askToken) return;
  if (voiceOn()) await speak(text, getLang());
  if (token !== state.askToken) return;
  if ($('opt-auto').checked && canListen() && !$('screen-fill').hidden && !state.confirm) {
    listenInto($('answer'), $('btn-mic'), submitAnswer, 'fill-msg');
  }
}

function commit(value) {
  const f = field();
  state.answers[f.id] = value;
  recomputeDerived(f.id);
  state.later.delete(f.id);
  state.confirm = null;
  if (!state.editing) state.justFilled = f.id;
  if (state.editing) { state.editing = false; showReview(); return; }
  advance();
}

function startConfirm(value) {
  const f = field();
  state.confirm = { value };
  $('confirm-digits').textContent = displayValue(f, value);
  $('confirm-panel').hidden = false;
  // Keep the answer box visible and focused so Wispr Flow or typing can say "yes" / "no"
  $('answer').value = '';
  $('answer').focus();
  setMsg('fill-msg', '');
  const token = ++state.askToken;
  (async () => {
    if (voiceOn()) await speak(t('confirmSpeak', { digits: spokenValue(f, value, getLang()) }), getLang());
    if (token !== state.askToken) return;
    if ($('opt-auto').checked && canListen() && state.confirm) {
      listenInto($('answer'), $('btn-mic'), submitAnswer, 'fill-msg');
    }
  })();
}

function rejectAnswer(errKey) {
  const msg = t(errKey);
  setMsg('fill-msg', msg, 'warn');
  $('answer').focus();
  $('answer').select(); // next typing or Wispr Flow dictation replaces the rejected text
  const token = ++state.askToken;
  (async () => {
    await say(msg);
    if (token !== state.askToken) return;
    if ($('opt-auto').checked && canListen() && !state.confirm) listenInto($('answer'), $('btn-mic'), submitAnswer, 'fill-msg');
  })();
}

function doSkip() {
  if (state.editing) { state.editing = false; showReview(); return; }
  if (!state.skippedOnce.has(state.cur)) {
    state.skippedOnce.add(state.cur);
    state.queue.push(state.cur); // ask once more at the end
  }
  advance();
}

// "I don't have this / I don't know": leave it blank, do not ask again, list it on the result
function doLater() {
  if (state.editing) { state.editing = false; showReview(); return; }
  state.later.add(field().id);
  advance();
}

function doBack() {
  if (state.editing) { state.editing = false; showReview(); return; }
  if (!state.trail.length) { setMsg('fill-msg', t('firstQuestion'), 'warn'); say(t('firstQuestion')); return; }
  state.queue.unshift(state.cur);
  state.cur = state.trail.pop();
  delete state.answers[field().id]; // let the person answer it again
  recomputeDerived(field().id);
  showQuestion();
}

function submitAnswer(raw) {
  stopListening();
  cancelSpeech();
  state.askToken++;
  const text = String(raw ?? '').trim();
  const cmd = parseCommand(text);

  if (state.confirm) {
    if (cmd === 'yes') return commit(state.confirm.value);
    if (cmd === 'no') {
      state.confirm = null;
      $('confirm-panel').hidden = true;
      $('answer-panel').hidden = false;
      $('answer').value = '';
      $('answer').focus();
      setMsg('fill-msg', t('noRetry'));
      return askAloud(`${t('noRetry')} ${pick(field().question)}`);
    }
    $('answer').value = '';
    setMsg('fill-msg', t('sayYesNo'), 'warn');
    return startListenAfter(t('sayYesNo'));
  }

  if (cmd === 'repeat') return showQuestion();
  if (cmd === 'skip') return doSkip();
  if (cmd === 'back') return doBack();
  if (cmd === 'later') return doLater();
  if (cmd === 'help') {
    const hf = field();
    if (!hf.help) return showQuestion();
    setHelpOpen(true);
    $('answer').value = '';
    return askAloud(pick(hf.help));
  }

  const f = field();
  if (!text && state.editing && state.answers[f.id]) { state.editing = false; return showReview(); } // keep the current answer
  const res = validateAnswer(f, text);
  if (!res.ok) return rejectAnswer(res.error);
  if (CONFIRM_TYPES.includes(f.type)) return startConfirm(res.value);
  commit(res.value);
}

async function startListenAfter(msg) {
  const token = ++state.askToken;
  await say(msg);
  if (token !== state.askToken) return;
  if ($('opt-auto').checked && canListen()) listenInto($('answer'), $('btn-mic'), submitAnswer, 'fill-msg');
}

// ---------- FORM <-> ANSWER HIGHLIGHTING ----------
// An overlay box sits on top of the form picture (so downloads and prints never get a highlight baked in).
// Hover, focus or tap an answer and its place on the form lights up; touch a field on the form and its answer lights up.
const hotState = { review: { items: [], pinned: null }, result: { items: [], pinned: null } };

function hotShow(name, item) {
  const hot = $(`${name}-hot`);
  const st = hotState[name];
  st.items.forEach((it) => it.el.classList.toggle('hl', it === item));
  if (!item) { hot.hidden = true; return; }
  const b = item.b;
  const pad = 0.004;
  hot.style.left = `${(b.x - pad) * 100}%`;
  hot.style.top = `${(b.y - pad * 1.5) * 100}%`;
  hot.style.width = `${(b.w + pad * 2) * 100}%`;
  hot.style.height = `${(b.h + pad * 3) * 100}%`;
  hot.hidden = false;
}

function hotClear(name) { hotState[name].pinned = null; hotShow(name, null); }
function hotFocusKey(name, key) { hotShow(name, hotState[name].items.find((it) => it.key === key) || null); }

// items: [{ key, el (list row), b ({x,y,w,h} fractions of the form) }]
function hotBind(name, items) {
  const st = hotState[name];
  st.items = items;
  st.pinned = null;
  $(`${name}-hot`).hidden = true;
  items.forEach((it) => {
    it.el.tabIndex = 0;
    const back = () => hotShow(name, st.pinned);
    it.el.addEventListener('mouseenter', () => hotShow(name, it));
    it.el.addEventListener('mouseleave', back);
    it.el.addEventListener('focus', () => hotShow(name, it));
    it.el.addEventListener('blur', back);
    it.el.addEventListener('click', () => { st.pinned = it; hotShow(name, it); });
  });
}

function hotAt(name, ev) {
  const r = $(`${name}-canvas`).getBoundingClientRect();
  const x = (ev.clientX - r.left) / r.width;
  const y = (ev.clientY - r.top) / r.height;
  let best = null;
  let area = Infinity;
  for (const it of hotState[name].items) {
    const b = it.b;
    const inside = x >= b.x - 0.004 && x <= b.x + b.w + 0.004 && y >= b.y - 0.006 && y <= b.y + b.h + 0.006;
    if (inside && b.w * b.h < area) { best = it; area = b.w * b.h; }
  }
  return best;
}

function hotBindCanvas(name) {
  const canvas = $(`${name}-canvas`);
  const box = canvas.parentElement;
  const st = hotState[name];
  canvas.addEventListener('pointermove', (e) => { const it = hotAt(name, e); box.classList.toggle('pointing', !!it); hotShow(name, it || st.pinned); });
  canvas.addEventListener('pointerleave', () => { box.classList.remove('pointing'); hotShow(name, st.pinned); });
  canvas.addEventListener('click', (e) => {
    const it = hotAt(name, e);
    if (!it) return;
    st.pinned = it;
    hotShow(name, it);
    it.el.scrollIntoView({ block: 'nearest', behavior: 'smooth' });
  });
}

// ---------- REVIEW ----------
function showReview() {
  show('review');
  setMsg('review-msg', '');
  $('review-cmd').value = '';
  const ol = $('review-list');
  ol.innerHTML = '';
  const lang = getLang();
  const items = [];
  state.form.fields.forEach((f, i) => {
    const li = document.createElement('li');
    const v = state.answers[f.id];
    if (f.box) items.push({ key: f.id, el: li, b: fieldBounds(f) });
    li.innerHTML = '<span class="r-label"></span><span class="r-value"></span>';
    li.querySelector('.r-label').textContent = `${i + 1}. ${pick(f.label)}`;
    const val = li.querySelector('.r-value');
    val.textContent = v ? localValue(f, v, lang) : t('notAnswered');
    if (!v) val.classList.add('empty');
    const b = document.createElement('button');
    b.type = 'button';
    b.className = 'secondary small';
    b.textContent = t('change');
    b.addEventListener('click', () => editField(i));
    li.appendChild(b);
    ol.appendChild(li);
  });
  hotBind('review', items);
  drawFilled($('review-canvas'), state.form, state.form.image, state.answers, { maxWidth: 1400 })
    .then(() => {
      markWide($('review-canvas'), document.querySelector('#screen-review .fill-layout'));
      $('review-canvas').closest('.paper').style.setProperty('--ar', $('review-canvas').width / $('review-canvas').height);
    })
    .catch((e) => console.error(e));
  if (voiceOn()) speak(t('reviewIntro'), lang);
}

function editField(i) {
  state.cur = i;
  state.editing = true;
  showQuestion();
}

async function readAllAnswers() {
  const lang = getLang();
  const token = ++state.askToken;
  const lines = [];
  state.form.fields.forEach((f) => {
    const v = state.answers[f.id];
    if (!v) return;
    if (f.derive && f.derive.as !== 'age') return; // today's date and amount-in-words are filled in for the person; no need to read them out
    lines.push(sentenceFor(f, v, lang)); // for example: "Your name is Ramesh Kumar Singh."
  });
  if (!lines.length) { setMsg('review-msg', t('reviewNeedAny'), 'warn'); return; }
  await speakAll(lines, lang, () => token === state.askToken && !$('screen-review').hidden);
}

function reviewCommand(raw) {
  stopListening();
  const text = String(raw ?? '').trim();
  if (!text) return;
  const cmd = parseCommand(text);
  if (cmd === 'yes') return showResult();
  if (cmd === 'back') return;
  if (isChangeRequest(text) || cmd === null) {
    const i = findFieldByText(state.form.fields, text, getLang());
    if (i >= 0) return editField(i);
  }
  setMsg('review-msg', t('reviewNoMatch'), 'warn');
  say(t('reviewNoMatch'));
}

// ---------- RESULT ----------
async function showResult() {
  show('result');
  const list = $('result-list');
  list.innerHTML = '';
  const lang = getLang();
  const items = [];
  state.form.fields.forEach((f) => {
    const li = document.createElement('li');
    const v = state.answers[f.id];
    if (f.box) items.push({ key: f.id, el: li, b: fieldBounds(f) });
    li.innerHTML = '<strong></strong> <span></span>';
    li.querySelector('strong').textContent = `${pick(f.label)}:`;
    const span = li.querySelector('span');
    span.textContent = v ? localValue(f, v, lang) : '—';
    if (!v) span.classList.add('empty');
    list.appendChild(li);
  });
  // Steps the person does by hand on the paper form (the notes count on a withdrawal slip), each tied to a place on the form
  const hand = state.form.handSteps || [];
  $('hand-card').hidden = !hand.length;
  const handList = $('hand-list');
  handList.innerHTML = '';
  hand.forEach((st) => {
    const li = document.createElement('li');
    li.innerHTML = '<b></b><span></span>';
    li.querySelector('b').textContent = pick(st.label);
    li.querySelector('span').textContent = handStepText(st, lang, state.answers);
    handList.appendChild(li);
    items.push({ key: `hand:${st.id}`, el: li, b: st.box });
  });
  hotBind('result', items);

  // Anything left blank is listed with where to find it, so nothing is forgotten
  const pending = state.form.fields.filter((f) => !state.answers[f.id]);
  $('still-card').hidden = !pending.length;
  const still = $('still-list');
  still.innerHTML = '';
  pending.forEach((f) => {
    const li = document.createElement('li');
    li.innerHTML = '<b></b><span></span>';
    li.querySelector('b').textContent = pick(f.label);
    li.querySelector('span').textContent = f.help ? pick(f.help) : t('stillGeneric');
    still.appendChild(li);
  });
  try {
    await drawFilled($('result-canvas'), state.form, state.form.image, state.answers);
    markWide($('result-canvas'), document.querySelector('.result-grid'));
    $('result-canvas').closest('.paper').style.setProperty('--ar', $('result-canvas').width / $('result-canvas').height);
  } catch (e) {
    console.error(e);
  }
}

function answersAsText() {
  const lang = getLang();
  return state.form.fields
    .map((f, i) => `${i + 1}. ${pick(f.label)}: ${state.answers[f.id] ? localValue(f, state.answers[f.id], lang) : '-'}`)
    .join('\n');
}

function finishAndClear() {
  state.answers = {};
  state.form = null;
  state.pending = null;
  state.pendingStart = null;
  state.later = new Set();
  state.queue = [];
  state.trail = [];
  const c = $('result-canvas');
  c.getContext('2d').clearRect(0, 0, c.width, c.height);
  c.width = c.height = 1;
  const lc = $('live-canvas');
  lc.width = lc.height = 1;
  state.justFilled = null;
  $('result-list').innerHTML = '';
  $('review-list').innerHTML = '';
  $('answer').value = '';
  $('photo-preview').removeAttribute('src');
  if ($('opt-kiosk').checked) { state.guideSeen = new Set(); showLang(); return; } // next person starts from the language choice, with the guide again
  showHome();
  $('voice-support-note').textContent = t('cleared');
}

// ---------- wiring ----------
function applyLanguage(lang) {
  setLang(lang);
  document.querySelectorAll('[data-lang]').forEach((b) => b.setAttribute('aria-pressed', String(b.dataset.lang === lang)));
  applyTranslations();
  // Re-render dynamic parts of whichever screen is open
  if (!$('screen-fetch').hidden) renderFormList();
  if (!$('screen-home').hidden) showHome();
  refreshVoiceTexts();
  if (!$('screen-fill').hidden && state.form) showQuestion();
  if (!$('screen-bring').hidden && state.pendingStart) showBring(state.pendingStart.form, state.pendingStart.image);
  if (!$('screen-review').hidden && state.form) showReview();
  if (!$('screen-result').hidden && state.form) showResult();
}

// Enter submits. With Wispr Flow chosen, dictation also submits by itself: Wispr types
// the whole phrase into the box in one go (a paste or a fast burst of keys) but never
// presses Enter, so we wait a moment and move on. Slow manual typing is not affected,
// and any further typing within the delay cancels it so the person can still edit.
const DICTATION_DELAY_MS = 1100;

function bindEnter(input, handler) {
  let timer = null;
  let lastAt = 0;
  let burst = 0;
  const cancel = () => { clearTimeout(timer); timer = null; };

  input.addEventListener('keydown', (e) => {
    if (e.key === 'Enter') { cancel(); e.preventDefault(); handler(input.value); }
  });

  input.addEventListener('input', (e) => {
    cancel();
    const now = performance.now();
    const gap = now - lastAt;
    lastAt = now;
    // Several characters arriving in a single input event = a paste or injected dictation
    const bulk = (e.data && e.data.length >= 2)
      || ['insertFromPaste', 'insertFromDrop', 'insertReplacementText', 'insertFromYank'].includes(e.inputType);
    burst = bulk ? 3 : gap < 45 ? burst + 1 : 0; // 3+ keys within ~45 ms each = dictation, not a person
    const text = input.value.trim();
    if (state.voiceMethod !== 'wispr' || burst < 3 || !text) return;
    setMsg(input.id === 'answer' ? 'fill-msg' : input.id === 'review-cmd' ? 'review-msg' : 'fetch-msg', t('autoSending'), 'ok');
    timer = setTimeout(() => {
      timer = null;
      if (input.value.trim() === text && input.offsetParent !== null) handler(input.value); // skip if the screen changed or the text was edited
    }, DICTATION_DELAY_MS);
  });
}

function init() {
  document.querySelectorAll('[data-lang]').forEach((b) => b.addEventListener('click', () => applyLanguage(b.dataset.lang)));
  document.querySelectorAll('[data-goto]').forEach((b) => b.addEventListener('click', () => (state.voiceMethod ? showHome() : showLang())));
  hotBindCanvas('review');
  hotBindCanvas('result');

  // Voice guide controls. Any tap or key press by the person stops the guide, so it never talks over them.
  $('guide-btn').addEventListener('click', replayGuide);
  document.querySelectorAll('.say-btn').forEach((b) => b.addEventListener('click', () => { state.choiceTries = 0; listenChoice(b.dataset.say); }));
  // On / off switch for the guide. The choice is remembered on this device (a harmless setting, not an answer).
  const guideSwitch = $('opt-guide');
  try { if (localStorage.getItem('filee-guide-off') === '1') { state.guideOff = true; guideSwitch.checked = false; } } catch { /* storage blocked: guide stays on */ }
  guideSwitch.addEventListener('change', () => {
    state.guideOff = !guideSwitch.checked;
    try { localStorage.setItem('filee-guide-off', state.guideOff ? '1' : '0'); } catch { /* ignore */ }
    if (state.guideOff) { haltGuide(); stopListening(); } else replayGuide();
  });
  $('coach-replay').addEventListener('click', replayGuide);
  $('coach-stop').addEventListener('click', haltGuide);
  $('coach-off').addEventListener('click', () => { $('opt-guide').checked = false; $('opt-guide').dispatchEvent(new Event('change')); });
  document.addEventListener('pointerdown', (e) => { if (!e.target.closest('#coach, #guide-btn')) haltGuide(); }, true);
  document.addEventListener('keydown', (e) => { if (e.key !== 'Tab' && e.key !== 'Shift') haltGuide(); }, true);

  $('brand').addEventListener('click', () => (state.voiceMethod ? showHome() : showLanding()));
  // Get started opens the voice agent; the step-by-step flow stays as "guided mode"
  const toTalk = () => { location.href = 'talk.html'; };
  $('landing-start').addEventListener('click', toTalk);
  $('landing-start2').addEventListener('click', toTalk);
  $('landing-guided').addEventListener('click', showLang);
  $('landing-how-btn').addEventListener('click', () => $('landing-how').scrollIntoView({ behavior: 'smooth', block: 'start' }));
  $('lang-back').addEventListener('click', showLanding);

  // Step 1: language. Step 2: voice input. Then home.
  const chooseLang = (l) => { applyLanguage(l); showVoiceChoice(showHome); };
  $('lang-en').addEventListener('click', () => chooseLang('en'));
  $('lang-hi').addEventListener('click', () => chooseLang('hi'));
  const chooseVoice = (m) => { applyVoiceMethod(m); (state.afterVoice || showHome)(); };
  state.actions = { chooseLang, chooseVoice };
  $('voice-wispr').addEventListener('click', () => chooseVoice('wispr'));
  $('voice-browser').addEventListener('click', () => chooseVoice('browser'));
  $('voice-change').addEventListener('click', () => showVoiceChoice(showHome));
  $('voice-switch').addEventListener('click', () => {
    applyVoiceMethod(state.voiceMethod === 'wispr' ? 'browser' : 'wispr');
    cancelSpeech();
    $('answer').focus();
  });
  $('opt-kiosk').addEventListener('change', (e) => setKiosk(e.target.checked));
  ['pointerdown', 'keydown', 'input'].forEach((ev) => document.addEventListener(ev, armIdle, { passive: true }));

  $('btn-fetch').addEventListener('click', showFetch);
  $('btn-upload').addEventListener('click', showUpload);

  bindEnter($('fetch-q'), fetchSearch);
  $('fetch-go').addEventListener('click', () => fetchSearch($('fetch-q').value));
  $('fetch-mic').addEventListener('click', () => listenInto($('fetch-q'), $('fetch-mic'), fetchSearch, 'fetch-msg'));

  $('photo-input').addEventListener('change', (e) => onPhoto(e.target.files[0]));

  bindEnter($('answer'), submitAnswer);
  $('btn-next').addEventListener('click', () => submitAnswer($('answer').value));
  $('btn-mic').addEventListener('click', () => listenInto($('answer'), $('btn-mic'), submitAnswer, 'fill-msg'));
  $('btn-repeat').addEventListener('click', () => { if (state.confirm) startConfirm(state.confirm.value); else showQuestion(); });
  $('btn-back').addEventListener('click', doBack);
  $('btn-skip').addEventListener('click', doSkip);
  $('btn-later').addEventListener('click', doLater);
  $('help-toggle').addEventListener('click', () => setHelpOpen($('help-body').hidden));
  $('help-read').addEventListener('click', () => { const hf = field(); if (hf && hf.help) speak(pick(hf.help), getLang()); });
  $('bring-start').addEventListener('click', () => { if (state.pendingStart) startForm(state.pendingStart.form, state.pendingStart.image); });
  $('bring-back').addEventListener('click', () => (state.voiceMethod ? showHome() : showLang()));
  $('confirm-yes').addEventListener('click', () => submitAnswer('yes'));
  $('confirm-no').addEventListener('click', () => submitAnswer('no'));
  $('fill-exit').addEventListener('click', () => { state.editing = false; showHome(); });
  $('opt-voice').addEventListener('change', () => { if (!$('opt-voice').checked) cancelSpeech(); });

  bindEnter($('review-cmd'), reviewCommand);
  $('review-go').addEventListener('click', () => reviewCommand($('review-cmd').value));
  $('review-mic').addEventListener('click', () => listenInto($('review-cmd'), $('review-mic'), reviewCommand, 'review-msg'));
  $('review-read').addEventListener('click', readAllAnswers);
  $('review-confirm').addEventListener('click', showResult);

  $('btn-download').addEventListener('click', () => downloadCanvas($('result-canvas'), `${state.form?.id || 'form'}-filled.png`));
  $('btn-print').addEventListener('click', () => window.print());
  $('btn-copy').addEventListener('click', async () => {
    const ok = await copyText(answersAsText());
    $('btn-copy-label').textContent = ok ? t('copied') : t('copy');
    setTimeout(() => { $('btn-copy-label').textContent = t('copy'); }, 1800);
  });
  $('btn-edit-more').addEventListener('click', showReview);
  $('btn-finish').addEventListener('click', finishAndClear);

  // Leaving the page clears nothing on disk because nothing is stored; stop any speech.
  window.addEventListener('pagehide', cancelSpeech);
  // Rotating the phone or resizing the window: redraw the zoomed strip for the new layout
  window.addEventListener('resize', () => { if (!$('screen-fill').hidden) updateLens(); });

  applyLanguage('en');
  if (location.hash === '#guided') showLang(); else showLanding();
}

init();
