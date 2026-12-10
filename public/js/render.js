// Draws the answers onto the form image with Canvas (not AI image generation),
// so what you see is exactly what you said. Also download and copy helpers.
import { displayValue } from './format.js';

const CELL_COUNT = { aadhaar: 12, phone: 10, pincode: 6 };
const INK = '#0b3d91';
const FONT = '"Segoe UI", "Noto Sans Devanagari", "Nirmala UI", Arial, sans-serif';

// Decoded images are cached, so redrawing the live preview after every answer is instant
const imageCache = new Map();
export function loadImage(src) {
  if (imageCache.has(src)) return imageCache.get(src);
  const p = new Promise((resolve, reject) => {
    const img = new Image();
    img.onload = () => resolve(img);
    img.onerror = () => { imageCache.delete(src); reject(new Error('Could not load the form image')); };
    img.src = src;
  });
  imageCache.set(src, p);
  return p;
}

export function forgetImages() { imageCache.clear(); }

// Bounding box (in fractions) of everything a field occupies on the form
export function fieldBounds(field) {
  const boxes = [field.box, ...(field.rows || []), ...Object.values(field.optionBoxes || {})].filter(Boolean);
  const x0 = Math.min(...boxes.map((b) => b.x));
  const y0 = Math.min(...boxes.map((b) => b.y));
  const x1 = Math.max(...boxes.map((b) => b.x + b.w));
  const y1 = Math.max(...boxes.map((b) => b.y + b.h));
  return { x: x0, y: y0, w: x1 - x0, h: y1 - y0 };
}

function wrapLines(ctx, text, maxWidth) {
  const words = text.split(' ');
  const lines = [];
  let line = '';
  for (const w of words) {
    const test = line ? `${line} ${w}` : w;
    if (ctx.measureText(test).width <= maxWidth || !line) line = test;
    else { lines.push(line); line = w; }
  }
  if (line) lines.push(line);
  return lines;
}

function drawFitted(ctx, text, px, py, pw, ph, scale) {
  const pad = 8 * scale;
  let size = Math.min(ph * 0.72, 40 * scale);
  let lines;
  for (;;) {
    ctx.font = `600 ${size}px ${FONT}`;
    lines = wrapLines(ctx, text, pw - pad * 2);
    const need = lines.length * size * 1.18;
    if (need <= ph - pad * 0.5 || size <= 10 * scale) break;
    size *= 0.92;
  }
  const total = lines.length * size * 1.18;
  let y = py + (ph - total) / 2 + size * 0.95;
  ctx.textAlign = 'left';
  for (const l of lines) { ctx.fillText(l, px + pad, y); y += size * 1.18; }
}

// One character per printed cell, filled from the left
function drawCells(ctx, value, px, py, pw, ph, n) {
  const cw = pw / n;
  ctx.font = `700 ${Math.min(ph * 0.7, cw * 0.8)}px ${FONT}`;
  ctx.textAlign = 'center';
  ctx.textBaseline = 'middle';
  [...value].forEach((ch, i) => ctx.fillText(ch, px + cw * i + cw / 2, py + ph / 2 + 1));
  ctx.textBaseline = 'alphabetic';
}

// What goes in the cells: dates lose their slashes, everything else loses spaces
const cellChars = (field, value) => (field.type === 'date' ? value.replace(/\//g, '') : value.replace(/\s+/g, ''));

// Split text into rows of at most n characters, breaking at spaces where possible
function splitForCells(text, n) {
  const rows = [];
  let row = '';
  for (const word of text.split(/\s+/).filter(Boolean)) {
    let w = word;
    while (w.length > n) { // a very long word is cut at the cell limit
      if (row) { rows.push(row); row = ''; }
      rows.push(w.slice(0, n));
      w = w.slice(n);
    }
    if (!w) continue;
    if (!row) row = w;
    else if (row.length + 1 + w.length <= n) row += ` ${w}`;
    else { rows.push(row); row = w; }
  }
  if (row) rows.push(row);
  return rows;
}

// A tick mark inside a printed tick box (Male / Female, SC / ST, ...)
function drawTick(ctx, px, py, pw, ph) {
  const s = Math.max(pw, ph);
  const cx = px + pw / 2;
  const cy = py + ph / 2;
  ctx.strokeStyle = INK;
  ctx.lineWidth = Math.max(2.5, s * 0.16);
  ctx.lineCap = 'round';
  ctx.lineJoin = 'round';
  ctx.beginPath();
  ctx.moveTo(cx - s * 0.32, cy + s * 0.02);
  ctx.lineTo(cx - s * 0.08, cy + s * 0.3);
  ctx.lineTo(cx + s * 0.42, cy - s * 0.38);
  ctx.stroke();
}

// answers: { fieldId: value }. Returns the canvas.
// opts (all optional, used by the live preview while answering):
//   maxWidth     draw at this pixel width instead of the print-quality default
//   highlightId  field to highlight as "the one being answered now"
//   reveal       { id, alpha } fades one answer in
export async function drawFilled(canvas, form, imageSrc, answers, opts = {}) {
  const img = await loadImage(imageSrc);
  const nw = img.naturalWidth || 1000;
  const nh = img.naturalHeight || 1400;
  const scale = opts.maxWidth ? opts.maxWidth / nw : (nw < 1400 ? 1600 / nw : 1);
  canvas.width = Math.round(nw * scale);
  canvas.height = Math.round(nh * scale);
  const ctx = canvas.getContext('2d');
  ctx.fillStyle = '#fff';
  ctx.fillRect(0, 0, canvas.width, canvas.height);
  ctx.drawImage(img, 0, 0, canvas.width, canvas.height);

  // Highlight the field being answered: soft amber glow under the (future) answer
  const target = opts.highlightId && form.fields.find((f) => f.id === opts.highlightId);
  if (target && target.box) {
    const hb = fieldBounds(target);
    const pad = 5 * scale;
    const hx = hb.x * canvas.width - pad;
    const hy = hb.y * canvas.height - pad;
    const hw = hb.w * canvas.width + pad * 2;
    const hh = hb.h * canvas.height + pad * 2;
    ctx.save();
    ctx.shadowColor = 'rgba(245, 158, 11, 0.55)';
    ctx.shadowBlur = 16 * scale;
    ctx.fillStyle = 'rgba(251, 191, 36, 0.30)';
    ctx.strokeStyle = '#f59e0b';
    ctx.lineWidth = 2.5 * scale;
    ctx.beginPath();
    ctx.roundRect(hx, hy, hw, hh, 6 * scale);
    ctx.fill();
    ctx.shadowBlur = 0;
    ctx.stroke();
    ctx.restore();
  }

  form.fields.forEach((field, i) => {
    ctx.globalAlpha = 1;
    const b = field.box;
    if (!b) return;
    const px = b.x * canvas.width;
    let py = b.y * canvas.height;
    const pw = b.w * canvas.width;
    let ph = b.h * canvas.height;
    // A photographed dotted line can come back very thin: give the writing room above the line
    const minH = canvas.height * 0.022;
    if (form.uploaded && ph < minH) { py -= minH - ph; ph = minH; }

    // Number badge so the box matches the numbered answer list (sample forms only; a real
    // form already has its own numbering, and extra badges would clash with it)
    if (form.badges !== false) {
      const r = Math.max(9, Math.min(ph * 0.32, 16 * scale));
      const bx = Math.max(r + 2, px - r - 6);
      ctx.fillStyle = '#b3261e';
      ctx.beginPath(); ctx.arc(bx, py + ph / 2, r, 0, Math.PI * 2); ctx.fill();
      ctx.fillStyle = '#fff';
      ctx.font = `700 ${r * 1.1}px ${FONT}`;
      ctx.textAlign = 'center';
      ctx.textBaseline = 'middle';
      ctx.fillText(String(i + 1), bx, py + ph / 2 + 1);
      ctx.textBaseline = 'alphabetic';
    }

    const value = answers[field.id];
    if (!value) return;
    ctx.globalAlpha = opts.reveal && opts.reveal.id === field.id ? opts.reveal.alpha : 1;
    // A printed placeholder such as DD | MM | YYYY: cover it so the answer reads cleanly
    if (field.erase) { ctx.fillStyle = '#fff'; ctx.fillRect(px - 1, py - 1, pw + 2, ph + 2); }
    // A photographed form often prints hint text inside the box ("First", "City"): cover the inside
    // (not the border) before writing, so the answer does not sit on top of it
    else if (form.uploaded && field.hint && !(field.optionBoxes && field.optionBoxes[value])) {
      const inset = Math.max(2 * scale, Math.min(ph, pw) * 0.12);
      ctx.fillStyle = '#fff';
      ctx.fillRect(px + inset, py + inset, pw - inset * 2, ph - inset * 2);
    }
    ctx.fillStyle = INK;
    const toPx = (bx) => [bx.x * canvas.width, bx.y * canvas.height, bx.w * canvas.width, bx.h * canvas.height];

    // Tick-box answers: tick the printed box for the chosen option
    const tickBox = field.optionBoxes && field.optionBoxes[value];
    if (tickBox) { drawTick(ctx, ...toPx(tickBox)); return; }

    const cells = field.cells || (form.sample ? CELL_COUNT[field.type] : 0);
    const chars = cells ? cellChars(field, field.rows ? value.toUpperCase() : value) : '';

    // Multi-row cell blocks (address): fill row by row
    if (field.rows && cells) {
      const rows = splitForCells(value.toUpperCase(), cells);
      if (rows.length <= field.rows.length) {
        rows.forEach((text, r) => drawCells(ctx, text, ...toPx(field.rows[r]), cells));
        return;
      }
      // Too long for the cells: write it freely across the rows instead of cutting it off
      const first = toPx(field.rows[0]);
      const last = toPx(field.rows[field.rows.length - 1]);
      drawFitted(ctx, value, first[0], first[1], first[2], last[1] + last[3] - first[1], scale);
      return;
    }
    if (cells && chars.length <= cells) drawCells(ctx, chars, px, py, pw, ph, cells);
    // Longer than the printed boxes (an 18-digit account number in 16 boxes): keep one digit per slot, evenly spread
    // across the whole row, instead of squashing it into ordinary text that ignores the dividers.
    else if (cells && chars.length > cells) drawCells(ctx, chars, px, py, pw, ph, chars.length);
    else drawFitted(ctx, displayValue(field, value), px, py, pw, ph, scale);
  });
  ctx.globalAlpha = 1;
  return canvas;
}

export function downloadCanvas(canvas, filename) {
  canvas.toBlob((blob) => {
    const url = URL.createObjectURL(blob);
    const a = document.createElement('a');
    a.href = url;
    a.download = filename;
    document.body.appendChild(a);
    a.click();
    a.remove();
    setTimeout(() => URL.revokeObjectURL(url), 2000);
  }, 'image/png');
}

export async function copyText(text) {
  try {
    await navigator.clipboard.writeText(text);
    return true;
  } catch {
    const ta = document.createElement('textarea');
    ta.value = text;
    document.body.appendChild(ta);
    ta.select();
    let ok = false;
    try { ok = document.execCommand('copy'); } catch { ok = false; }
    ta.remove();
    return ok;
  }
}
