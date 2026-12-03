// Owner validation round, pure part: which captures a round shows, in what order, how answers come back
// and which screens they approve. No file or network access here (cli.mjs does the IO).
export { renderPage } from './page.mjs';

// The Artifact page limit is 16 MB; images get 12 MiB of it, the rest is markup and headroom.
export const IMAGE_BUDGET = 12 * 1024 * 1024;
// Phone-like ids rank first when qa/devices.json gives no order.
const FALLBACK_ORDER = ['iphone', 'phone', 'android', 'tablet', 'pc', 'desktop', 'studio'];

const basename = (path) => path.replaceAll('\\', '/').split('/').pop().replace(/\.[^.]+$/, '');

// Flattens a studio:test report into {screen, device, path, scenario}. studio:test runs a device scenario once
// per profile (`scenario.device.profile`) and names its captures `<scenario>-<profile>-<name>.png`; a scenario
// without a device is the plain Studio window ("studio"). A capture may also be an object {path, device?,
// screen?, name?}; without a screen or name, the screen comes from the file name.
export function collectCaptures(report) {
  return (report.scenarios ?? []).flatMap((scenario) =>
    (scenario.captures ?? []).map((entry) => {
      const capture = typeof entry === 'string' ? { path: entry } : entry;
      const device = capture.device ?? scenario.device?.profile ?? 'studio';
      let screen = capture.screen ?? capture.name;
      if (!screen) {
        screen = basename(capture.path);
        if (screen.startsWith(`${scenario.id}-`)) screen = screen.slice(scenario.id.length + 1);
        if (device !== 'studio' && screen.startsWith(`${device}-`)) screen = screen.slice(device.length + 1);
        else if (device !== 'studio' && screen.endsWith(`-${device}`)) screen = screen.slice(0, -device.length - 1);
      }
      return { screen, device, path: capture.path, scenario: scenario.id };
    }),
  );
}

// qa/devices.json is {profiles: [{key, ...}]} (phone first); a bare list of keys or of {key|id} also works.
export function deviceOrderFrom(json) {
  if (!json) return [];
  const list = Array.isArray(json) ? json : (json.profiles ?? json.devices ?? []);
  return list.map((entry) => (typeof entry === 'string' ? entry : (entry.key ?? entry.id))).filter(Boolean);
}

function rank(device, order) {
  const index = order.indexOf(device);
  if (index !== -1) return index;
  const fallback = FALLBACK_ORDER.findIndex((id) => device.toLowerCase().includes(id));
  return order.length + (fallback === -1 ? FALLBACK_ORDER.length : fallback);
}

// Screens in first-seen order; inside a screen, devices by `order` (phone first).
export function groupCaptures(captures, order = []) {
  const groups = new Map();
  for (const capture of captures) {
    const group = groups.get(capture.screen) ?? { screen: capture.screen, captures: [] };
    if (group.captures.some((c) => c.device === capture.device)) {
      throw new Error(`screen ${capture.screen} captured twice on ${capture.device}: ${capture.path}`);
    }
    group.captures.push(capture);
    groups.set(capture.screen, group);
  }
  for (const group of groups.values()) group.captures.sort((a, b) => rank(a.device, order) - rank(b.device, order));
  return [...groups.values()];
}

const segment = (value) => String(value).replace(/[^A-Za-z0-9_.-]+/g, '-');

// One store document per round, screen and device: `<round>~<screen>~<device>` (a single path segment).
export function docId(round, screen, device) {
  return [round, screen, device].map(segment).join('~').slice(0, 200);
}

// Throws when the embedded images would not fit the page; `bytes` is each image's raw size.
export function checkBudget(images, budget = IMAGE_BUDGET) {
  const encoded = (bytes) => Math.ceil(bytes / 3) * 4 + 32;
  const total = images.reduce((sum, image) => sum + encoded(image.bytes), 0);
  if (total <= budget) return total;
  const heaviest = [...images].sort((a, b) => b.bytes - a.bytes).slice(0, 3).map((i) => `${i.label} (${Math.round(i.bytes / 1024)} KiB)`);
  throw new Error(`round images take ${(total / 1048576).toFixed(1)} MiB embedded, over ${(budget / 1048576).toFixed(1)} MiB; heaviest: ${heaviest.join(', ')}. Split the round.`);
}

const ANSWERS = { yes: 'yes', oui: 'yes', true: 'yes', no: 'no', non: 'no', false: 'no' };

// Store records as ArtifactData returns them (a list result, a bare array, or files saved with out_dir),
// each either the body itself or wrapped as {id|doc_id, data|fields}. Keeps the latest record per document
// of this round's manifest; documents the manifest does not show are listed in `unknown`.
export function normalizeAnswers(raw, manifest) {
  const records = Array.isArray(raw) ? raw : (raw.documents ?? raw.docs ?? raw.results ?? raw.items ?? []);
  const shown = new Map(manifest.screens.flatMap((s) => s.captures.map((c) => [c.docId, { screen: s.screen, device: c.device }])));
  const latest = new Map();
  const unknown = new Set();
  for (const record of records) {
    const body = record.data ?? record.fields ?? record;
    const id = body.round && body.screen && body.device ? docId(body.round, body.screen, body.device) : (record.id ?? record.doc_id);
    if (!id || !id.startsWith(`${segment(manifest.round)}~`)) continue;
    const place = shown.get(id);
    if (!place) {
      unknown.add(id);
      continue;
    }
    const answer = {
      docId: id,
      screen: place.screen,
      device: place.device,
      answer: ANSWERS[String(body.answer).toLowerCase()] ?? null,
      comment: typeof body.comment === 'string' ? body.comment.trim() : '',
      updatedAt: typeof body.updatedAt === 'string' ? body.updatedAt : null,
    };
    const previous = latest.get(id);
    if (!previous || (answer.updatedAt ?? '') >= (previous.updatedAt ?? '')) latest.set(id, answer);
  }
  const order = [...shown.keys()];
  const answers = [...latest.values()].sort((a, b) => order.indexOf(a.docId) - order.indexOf(b.docId));
  return { round: manifest.round, answers, unknown: [...unknown].sort() };
}

// answers.json comes only from `validation:round read`, which reads the published page's store back (ArtifactData)
// and stamps it with READ_BY, the page's artifactUrl and readAt. Agents never write it by hand: `studio:test lock`
// refuses one without that stamp. Returns the problem, or null when the read-back metadata is in order.
export const READ_BY = 'validation:round read';
export const ARTIFACT_URL = /^https:\/\/claude\.ai\/(?:code\/)?artifact\/[A-Za-z0-9-]+$/;
export function readBackProblem(answers, manifest) {
  const how = `run \`pnpm run validation:round read --round ${manifest.round} --artifact <page url> --answers <ArtifactData read>\`; answers.json is never written by hand`;
  if (!answers || answers.readBy !== READ_BY) return `answers.json of round ${manifest.round} was not written by the read command (no readBy "${READ_BY}"): ${how}`;
  if (typeof answers.artifactUrl !== 'string' || !ARTIFACT_URL.test(answers.artifactUrl)) return `answers.json of round ${manifest.round} has no artifactUrl of the published page: ${how}`;
  if (manifest.artifactUrl && manifest.artifactUrl !== answers.artifactUrl) return `answers.json of round ${manifest.round} was read from ${answers.artifactUrl}, not the round's page ${manifest.artifactUrl}: ${how}`;
  if (typeof answers.readAt !== 'string' || Number.isNaN(Date.parse(answers.readAt))) return `answers.json of round ${manifest.round} has no readAt: ${how}`;
  if (answers.round !== manifest.round) return `answers.json belongs to round ${answers.round}, not ${manifest.round}: ${how}`;
  return null;
}

// Approval rule: a screen is approved only when every device capture shown for it is "yes" (that is what
// lets it become a Locked screen); any "no" rejects it; anything else leaves it pending.
export function decide(manifest, normalized) {
  const byDoc = new Map(normalized.answers.map((a) => [a.docId, a]));
  const screens = manifest.screens.map(({ screen, captures }) => {
    const devices = {};
    const comments = [];
    for (const capture of captures) {
      const answer = byDoc.get(capture.docId);
      devices[capture.device] = answer?.answer ?? null;
      if (answer?.comment) comments.push({ device: capture.device, comment: answer.comment });
    }
    const values = Object.values(devices);
    const status = values.includes('no') ? 'rejected' : values.length && values.every((v) => v === 'yes') ? 'approved' : 'pending';
    return { screen, status, devices, comments };
  });
  return { round: manifest.round, approved: screens.filter((s) => s.status === 'approved').map((s) => s.screen), screens };
}
