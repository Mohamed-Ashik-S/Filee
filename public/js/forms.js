// Built-in form library and keyword matching for "Fetch a form".
// The two real forms come first ("pension" opens the Manipur form, "withdraw" the AU Bank slip).
// The other two are our own sample layouts.
export const LIBRARY_IDS = ['manipur-old-age-pension', 'au-withdrawal-slip', 'bank-account', 'old-age-pension'];

let cache = null;

export async function loadLibrary() {
  if (cache) return cache;
  cache = await Promise.all(LIBRARY_IDS.map(async (id) => {
    const res = await fetch(`forms/${id}.json`);
    if (!res.ok) throw new Error(`Could not load form ${id}`);
    return res.json();
  }));
  return cache;
}

const norm = (s) => s.toLowerCase().replace(/[.,!?।"'’]/g, ' ').replace(/\s+/g, ' ').trim();

// Returns the best matching form or null. Matches keywords and title words, English or Hindi.
export function matchForm(forms, text) {
  const q = norm(text);
  if (!q) return null;
  let best = null;
  let bestScore = 0;
  for (const form of forms) {
    let score = 0;
    for (const kw of form.keywords) {
      const k = norm(kw);
      if (q.includes(k)) score += k.length + 3;
    }
    for (const w of norm(`${form.title.en} ${form.title.hi}`).split(' ')) {
      if (w.length > 3 && q.includes(w)) score += 1;
    }
    if (score > bestScore) { bestScore = score; best = form; }
  }
  return best;
}
