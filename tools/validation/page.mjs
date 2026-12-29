// The owner validation page: one self-contained HTML file (images as data URIs) published as a private
// claude.ai Artifact with the `db` capability. Each Oui / Non / Commentaire is one store document in
// `collection`, id `<round>~<screen>~<device>`, body {round, screen, device, answer, comment, updatedAt}.
// A card shows a capture (`src`) or, for a spot test or a release checklist point, a question (`text`).
const DEVICE_LABELS = { phone: 'Téléphone', iphone: 'iPhone', android: 'Android', tablet: 'Tablette', pc: 'PC', desktop: 'PC', studio: 'Studio', overview: 'Vue d’ensemble', top: 'Vue de dessus', side: 'Vue de côté', fiche: 'Fiche', concept: 'Concept' };

const esc = (value) => String(value).replace(/[&<>"']/g, (c) => ({ '&': '&amp;', '<': '&lt;', '>': '&gt;', '"': '&quot;', "'": '&#39;' })[c]);
const label = (device) => DEVICE_LABELS[device] ?? device;

const STYLE = `
/* Layout: one column of screens; inside a screen, device captures side by side, phone first, wrapping to one column on a phone. */
:root {
  --bg: #fff8fb; --surface: #ffffff; --fg: #2b1830; --muted: #7a6280; --line: #f0dbe8;
  --accent: #e8467c; --accent-soft: #ffe1ec; --yes: #138a5b; --yes-soft: #d9f5e8; --no: #c8283b; --no-soft: #fde0e4;
  --wait: #8a6a00; --wait-soft: #fff1c2;
  --display: "Baloo 2", "Arial Rounded MT Bold", system-ui, sans-serif;
  --body: Inter, system-ui, -apple-system, "Segoe UI", sans-serif;
}
@media (prefers-color-scheme: dark) { :root:not([data-theme="light"]) {
  --bg: #1b1220; --surface: #261a2d; --fg: #f7eaf3; --muted: #b9a2bf; --line: #3b2a44;
  --accent: #ff6f9f; --accent-soft: #4a2238; --yes: #4fd69c; --yes-soft: #163b2c; --no: #ff7385; --no-soft: #4a1c25;
  --wait: #f2c94c; --wait-soft: #3d3313; color-scheme: dark;
} }
:root[data-theme="dark"] {
  --bg: #1b1220; --surface: #261a2d; --fg: #f7eaf3; --muted: #b9a2bf; --line: #3b2a44;
  --accent: #ff6f9f; --accent-soft: #4a2238; --yes: #4fd69c; --yes-soft: #163b2c; --no: #ff7385; --no-soft: #4a1c25;
  --wait: #f2c94c; --wait-soft: #3d3313; color-scheme: dark;
}
body { background: var(--bg); color: var(--fg); font-family: var(--body); font-size: 16px; line-height: 1.45; }
main { max-width: 1200px; margin: 0 auto; padding-block: 20px 48px; padding-left: max(16px, env(safe-area-inset-left, 0px)); padding-right: max(16px, env(safe-area-inset-right, 0px)); display: grid; gap: 28px; }
header { display: grid; gap: 4px; }
h1, h2 { font-family: var(--display); line-height: 1.1; margin: 0; text-wrap: balance; }
h1 { font-size: 1.75rem; }
h2 { font-size: 1.35rem; }
.meta { color: var(--muted); font-size: 0.9rem; font-variant-numeric: tabular-nums; }
.notice { background: var(--wait-soft); color: var(--fg); border-radius: 12px; padding: 10px 14px; font-size: 0.95rem; }
section { display: grid; gap: 12px; }
.screen-head { display: flex; flex-wrap: wrap; align-items: center; gap: 8px 12px; }
.chip { font-size: 0.8rem; font-weight: 600; letter-spacing: 0.03em; text-transform: uppercase; padding: 3px 10px; border-radius: 999px; background: var(--wait-soft); color: var(--wait); }
.chip[data-status="approved"] { background: var(--yes-soft); color: var(--yes); }
.chip[data-status="rejected"] { background: var(--no-soft); color: var(--no); }
.grid { display: grid; grid-template-columns: repeat(auto-fit, minmax(min(100%, 280px), 1fr)); gap: 14px; }
.card { background: var(--surface); border: 1px solid var(--line); border-radius: 16px; padding: 12px; display: grid; gap: 10px; min-width: 0; align-content: start; }
.card.zoom { grid-column: 1 / -1; }
.card[data-answer="yes"] { border-color: var(--yes); }
.card[data-answer="no"] { border-color: var(--no); }
.device { display: flex; justify-content: space-between; gap: 8px; font-weight: 600; }
.saved { color: var(--muted); font-weight: 400; font-size: 0.85rem; }
.shot { display: block; padding: 0; border: 0; background: none; cursor: zoom-in; border-radius: 10px; overflow: hidden; }
.shot img { display: block; width: 100%; height: auto; max-width: 100%; background: var(--line); }
.ask { margin: 0; white-space: pre-line; font-size: 1.05rem; }
.card.zoom .shot { cursor: zoom-out; }
.answers { display: grid; grid-template-columns: 1fr 1fr; gap: 10px; }
.answers button { min-height: 52px; border-radius: 14px; border: 2px solid var(--line); background: var(--surface); color: var(--fg); font: 700 1.1rem var(--display); cursor: pointer; }
.answers button[data-answer="yes"][aria-pressed="true"] { background: var(--yes); border-color: var(--yes); color: var(--surface); }
.answers button[data-answer="no"][aria-pressed="true"] { background: var(--no); border-color: var(--no); color: var(--surface); }
label { font-size: 0.85rem; color: var(--muted); }
textarea { width: 100%; box-sizing: border-box; min-height: 64px; resize: vertical; border-radius: 12px; border: 1px solid var(--line); background: var(--bg); color: var(--fg); font: inherit; padding: 10px; }
button:focus-visible, textarea:focus-visible { outline: 3px solid var(--accent); outline-offset: 2px; }
@media (prefers-reduced-motion: no-preference) { .answers button { transition: background-color 120ms ease, border-color 120ms ease; } }
`;

// Runs in the viewer. Answers render from the store (live), clicks before the store answers are kept and
// sent once it does; one write at a time per document.
const SCRIPT = `
const DATA = JSON.parse(document.getElementById('round-data').textContent);
const state = new Map();
for (const group of DATA.groups) for (const c of group.captures) state.set(c.docId, { screen: group.screen, device: c.device, answer: null, comment: '', dirty: false, writing: false });
const notice = document.getElementById('notice');
let db;
const timers = new Map();

function card(id) { return document.querySelector('.card[data-doc="' + CSS.escape(id) + '"]'); }
function setSaved(id, text) { const el = card(id)?.querySelector('.saved'); if (el) el.textContent = text; }
function paint(id) {
  const s = state.get(id); const el = card(id); if (!el) return;
  el.dataset.answer = s.answer ?? '';
  for (const b of el.querySelectorAll('.answers button')) b.setAttribute('aria-pressed', String(b.dataset.answer === s.answer));
  const area = el.querySelector('textarea');
  if (document.activeElement !== area && !s.dirty) area.value = s.comment;
}
function summary() {
  let done = 0;
  for (const s of state.values()) if (s.answer) done++;
  document.getElementById('count').textContent = done + ' / ' + state.size + ' réponses';
  for (const section of document.querySelectorAll('section[data-screen]')) {
    const values = [...section.querySelectorAll('.card')].map((el) => state.get(el.dataset.doc).answer);
    const status = values.includes('no') ? 'rejected' : values.every((v) => v === 'yes') ? 'approved' : 'pending';
    const chip = section.querySelector('.chip');
    chip.dataset.status = status;
    chip.textContent = { approved: 'Validé', rejected: 'Refusé', pending: 'En attente' }[status];
  }
}
async function save(id) {
  const s = state.get(id);
  s.dirty = true;
  if (!db || s.writing) return;
  s.writing = true;
  while (s.dirty) {
    s.dirty = false;
    setSaved(id, 'Envoi…');
    try {
      await db.collection(DATA.collection).doc(id).set({ round: DATA.round, screen: s.screen, device: s.device, answer: s.answer, comment: s.comment, updatedAt: new Date().toISOString() });
      setSaved(id, 'Enregistré');
    } catch (error) {
      setSaved(id, 'Échec : ' + (error?.code ?? 'erreur') + '. Réessayez.');
      break;
    }
  }
  s.writing = false;
}
document.addEventListener('click', (event) => {
  const shot = event.target.closest('.shot');
  if (shot) { shot.closest('.card').classList.toggle('zoom'); return; }
  const button = event.target.closest('.answers button');
  if (!button) return;
  const id = button.closest('.card').dataset.doc;
  const s = state.get(id);
  s.answer = s.answer === button.dataset.answer ? null : button.dataset.answer;
  paint(id); summary(); save(id);
});
document.addEventListener('input', (event) => {
  if (event.target.tagName !== 'TEXTAREA') return;
  const id = event.target.closest('.card').dataset.doc;
  state.get(id).comment = event.target.value;
  state.get(id).dirty = true;
  clearTimeout(timers.get(id));
  timers.set(id, setTimeout(() => save(id), 800));
});
document.addEventListener('focusout', (event) => {
  if (event.target.tagName !== 'TEXTAREA') return;
  const id = event.target.closest('.card').dataset.doc;
  if (timers.has(id)) { clearTimeout(timers.get(id)); timers.delete(id); if (state.get(id).dirty) save(id); }
});
(async () => {
  db = await window.claude?.use?.('db').catch(() => null);
  if (!db) { notice.textContent = 'Enregistrement indisponible ici : ouvrez cette page sur claude.ai, connecté.'; notice.hidden = false; return; }
  for (const [id, s] of state) if (s.dirty) save(id);
  const slow = setTimeout(() => { notice.textContent = 'Connexion lente : les réponses déjà données ne sont pas encore affichées.'; notice.hidden = false; }, 10000);
  db.collection(DATA.collection).where('round', '==', DATA.round).onSnapshot((snap) => {
    if (!snap.metadata.fromCache) { clearTimeout(slow); notice.hidden = true; }
    for (const doc of snap.docs) {
      const s = state.get(doc.id); const body = doc.data();
      if (!s || !body || s.dirty || s.writing) continue;
      s.answer = body.answer === 'yes' || body.answer === 'no' ? body.answer : null;
      s.comment = typeof body.comment === 'string' ? body.comment : '';
      paint(doc.id);
      setSaved(doc.id, 'Enregistré');
    }
    summary();
  }, (error) => { clearTimeout(slow); notice.textContent = 'Lecture impossible (' + error.code + ') : rechargez la page.'; notice.hidden = false; });
})();
summary();
`;

function renderCard(group, capture) {
  const body =
    typeof capture.text === 'string'
      ? `<p class="ask">${esc(capture.text)}</p>`
      : `<button type="button" class="shot" aria-label="Agrandir ${esc(group.screen)} sur ${esc(label(capture.device))}"><img src="${capture.src}" alt="${esc(group.screen)} sur ${esc(label(capture.device))}" loading="lazy"></button>`;
  return `<article class="card" data-doc="${esc(capture.docId)}" data-answer="">
<div class="device"><span>${esc(label(capture.device))}</span><span class="saved" aria-live="polite"></span></div>
${body}
<div class="answers" role="group" aria-label="Réponse"><button type="button" data-answer="yes" aria-pressed="false">Oui</button><button type="button" data-answer="no" aria-pressed="false">Non</button></div>
<label for="c-${esc(capture.docId)}">Commentaire</label>
<textarea id="c-${esc(capture.docId)}" rows="2"></textarea>
</article>`;
}

// `groups`: [{screen, captures: [{device, docId, src | text}]}], phone first; `src` is the data URI.
// `heading`/`hint` default to a screen round; release and spot-test rounds pass their own.
export function renderPage({ round, collection, groups, createdAt = '', heading = 'Validation des écrans', hint = 'Oui sur chaque appareil = écran validé et figé.' }) {
  const data = { round, collection, groups: groups.map((g) => ({ screen: g.screen, captures: g.captures.map((c) => ({ device: c.device, docId: c.docId })) })) };
  const total = groups.reduce((n, g) => n + g.captures.length, 0);
  const sections = groups
    .map((g) => `<section data-screen="${esc(g.screen)}"><div class="screen-head"><h2>${esc(g.screen)}</h2><span class="chip" data-status="pending">En attente</span></div>
<div class="grid">${g.captures.map((c) => renderCard(g, c)).join('\n')}</div></section>`)
    .join('\n');
  return `<meta charset="utf-8">
<title>Validation ${esc(round)}</title>
<meta name="claude:viewport-fit-sides" content="cover">
<link rel="preconnect" href="https://fonts.googleapis.com">
<link rel="stylesheet" href="https://fonts.googleapis.com/css2?family=Baloo+2:wght@600;700&family=Inter:wght@400;600&display=swap">
<style>${STYLE}</style>
<main>
<header><h1>${esc(heading)}</h1><div class="meta">Tour ${esc(round)}${createdAt ? ` · ${esc(createdAt.slice(0, 10))}` : ''} · <span id="count">0 / ${total} réponses</span></div>
<p class="meta">${esc(hint)}</p></header>
<div class="notice" id="notice" hidden></div>
${sections}
</main>
<script type="application/json" id="round-data">${JSON.stringify(data).replaceAll('<', '\\u003c')}</script>
<script>${SCRIPT}</script>
`;
}
