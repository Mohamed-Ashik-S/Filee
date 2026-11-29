// Read-aloud (speechSynthesis) and listening (Web Speech API). Wispr Flow needs no code:
// it simply types into whichever input box is focused.
export const LANG_CODE = { en: 'en-IN', hi: 'hi-IN' };

const SR = typeof window !== 'undefined' ? (window.SpeechRecognition || window.webkitSpeechRecognition) : null;

export const canListen = () => !!SR;
export const canSpeak = () => typeof window !== 'undefined' && 'speechSynthesis' in window;

let voices = [];
function loadVoices() { if (canSpeak()) voices = window.speechSynthesis.getVoices(); }
if (canSpeak()) {
  loadVoices();
  window.speechSynthesis.addEventListener?.('voiceschanged', loadVoices);
}

export function hasVoiceFor(lang) {
  loadVoices();
  const prefix = lang === 'hi' ? 'hi' : 'en';
  return voices.some((v) => v.lang.toLowerCase().startsWith(prefix));
}

function pickVoice(lang) {
  const code = LANG_CODE[lang].toLowerCase();
  const prefix = code.slice(0, 2);
  return voices.find((v) => v.lang.toLowerCase().replace('_', '-') === code)
    || voices.find((v) => v.lang.toLowerCase().startsWith(prefix))
    || null;
}

export function cancelSpeech() {
  if (canSpeak()) window.speechSynthesis.cancel();
}

// Resolves when the sentence has finished (or immediately if speaking is not possible).
export function speak(text, lang) {
  return new Promise((resolve) => {
    if (!canSpeak() || !text) return resolve(false);
    cancelSpeech();
    const u = new SpeechSynthesisUtterance(text);
    u.lang = LANG_CODE[lang];
    const v = pickVoice(lang);
    if (v) u.voice = v;
    u.rate = 0.92;
    let done = false;
    const finish = (ok) => { if (!done) { done = true; clearTimeout(timer); resolve(ok); } };
    // Some browsers never fire onend; do not hang the flow.
    const timer = setTimeout(() => finish(false), Math.max(3000, text.length * 130));
    u.onend = () => finish(true);
    u.onerror = () => finish(false);
    window.speechSynthesis.speak(u);
  });
}

// Speak several sentences one after another. Stops early if token() becomes false.
export async function speakAll(lines, lang, stillWanted = () => true) {
  for (const line of lines) {
    if (!stillWanted()) return;
    await speak(line, lang);
  }
}

// One-shot listener. handlers: onInterim(text), onFinal(text), onEnd(), onError(code)
export function createListener(lang, handlers = {}) {
  if (!SR) return null;
  const rec = new SR();
  rec.lang = LANG_CODE[lang];
  rec.interimResults = true;
  rec.continuous = false;
  rec.maxAlternatives = 1;
  let gotFinal = false;
  rec.onresult = (e) => {
    let interim = '';
    let final = '';
    for (let i = e.resultIndex; i < e.results.length; i++) {
      const r = e.results[i];
      if (r.isFinal) final += r[0].transcript; else interim += r[0].transcript;
    }
    if (final) { gotFinal = true; handlers.onFinal?.(final.trim()); }
    else if (interim) handlers.onInterim?.(interim.trim());
  };
  rec.onerror = (e) => handlers.onError?.(e.error);
  rec.onend = () => handlers.onEnd?.(gotFinal);
  return {
    start() { try { rec.start(); return true; } catch { return false; } },
    stop() { try { rec.stop(); } catch { /* already stopped */ } },
    abort() { try { rec.abort(); } catch { /* already stopped */ } },
  };
}
