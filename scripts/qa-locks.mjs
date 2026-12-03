// The Locked screen rule (GLOSSARY.md, docs/testing.md "Locked screens"). A Locked screen is an owner-approved
// screen whose reference captures, one per device, are frozen in qa/baselines/<screen>-<device>.png and recorded in
// qa/locks.json with the approval round and the Theme hash they were approved under.
// - Only `lock --round <id>` writes a locked reference, from the screens that round approved (every device "yes").
// - `--update-baselines` never touches a locked screen.
// - A diff on a locked screen fails the run unless the run's Ticket (`--ticket tickets/...md`) has a line
//   `Reopens: <screen>[, <screen>]`.
// - A Theme whose hash differs from a locked screen's reopens it and needs owner re-approval (a new round).
// - The Theme itself is frozen, Locked screens or not: qa/locks.json `themeHash` is the owner-approved Theme and
//   `pnpm run gate` fails on any other. Only `lock --theme --ticket <Ticket with "Reopens: Theme"> --round <id>`
//   (a round captured under the new Theme, read back, approving a screen) re-baselines it.
// - answers.json counts only with the read command's stamp (readBy, artifactUrl, readAt): see tools/validation.
import { createHash } from 'node:crypto';
import { existsSync, mkdirSync, readFileSync, writeFileSync } from 'node:fs';
import { dirname, join, relative, resolve, sep } from 'node:path';
import { decide, readBackProblem } from '../tools/validation/round.mjs';
import { compare, referenceBytes } from './qa-visual.mjs';

export const LOCKS = 'qa/locks.json';
export const THEME = 'src/client/UI/Theme.luau';
export const BASELINES = 'qa/baselines';
export const reference = (screen, device) => `${BASELINES}/${screen}-${device}.png`;
const sha256 = (bytes) => createHash('sha256').update(bytes).digest('hex');

export const themeHash = (root = '.') => sha256(readFileSync(join(root, THEME)));
export const THEME_REOPEN = 'Theme';
export const THEME_CHANGED = 'Theme changed: owner re-approval needed (Ticket with Reopens: Theme)';

// The approved Theme against the current one: null when they match, else the gate's failure.
export function themeProblem(locks, currentTheme) {
  if (!locks.themeHash) return `${THEME_CHANGED}; qa/locks.json records no approved themeHash`;
  if (locks.themeHash !== currentTheme) return `${THEME_CHANGED}; approved ${locks.themeHash.slice(0, 12)}, current ${currentTheme.slice(0, 12)}`;
  return null;
}

// A round's manifest and its read-back answers; refuses answers.json that the read command did not write.
function readRound(root, round) {
  const dir = join(root, 'qa/rounds', round);
  if (!existsSync(join(dir, 'round.json'))) throw new Error(`no round ${round} (qa/rounds/${round}/round.json)`);
  if (!existsSync(join(dir, 'answers.json'))) throw new Error(`no answers for round ${round}: run \`pnpm run validation:round read --round ${round} --artifact <page url> --answers <file>\` first`);
  const manifest = JSON.parse(readFileSync(join(dir, 'round.json'), 'utf8'));
  const answers = JSON.parse(readFileSync(join(dir, 'answers.json'), 'utf8'));
  const problem = readBackProblem(answers, manifest);
  if (problem) throw new Error(problem);
  return { manifest, answers, approved: decide(manifest, answers).approved };
}

export function loadLocks(root = '.') {
  const path = join(root, LOCKS);
  const locks = existsSync(path) ? JSON.parse(readFileSync(path, 'utf8')) : {};
  return { screens: {}, pending: {}, ...locks };
}

// `Reopens: menu, shop` lines of an owner Ticket (case-insensitive; backticks and a list bullet allowed).
export function parseReopens(text) {
  const screens = [];
  for (const match of text.matchAll(/^\s*(?:[-*]\s+)?\**Reopens:?\**:?\s*(.+)$/gim)) {
    for (const name of match[1].replaceAll('`', '').split(/[\s,]+/)) if (name) screens.push(name);
  }
  return [...new Set(screens)];
}

// The run's Ticket: a file under tickets/. Its Reopens lines are the only way a locked screen may differ.
export function readTicket(path, root = '.') {
  const full = resolve(root, path);
  const inside = relative(resolve(root, 'tickets'), full);
  if (inside.startsWith('..') || inside.startsWith(sep) || inside === '') throw new Error(`--ticket must name an owner Ticket under tickets/, got ${path}`);
  if (!existsSync(full)) throw new Error(`--ticket ${path}: no such file`);
  return { path: relative(resolve(root), full).split(sep).join('/'), reopens: parseReopens(readFileSync(full, 'utf8')) };
}

// For every locked screen: is it reopened, and why. Theme drift reopens it and needs owner re-approval.
export function lockState(locks, currentTheme, ticket = null) {
  const screens = {};
  const reapproval = [];
  for (const [screen, entry] of Object.entries(locks.screens ?? {})) {
    const why = [];
    if (entry.themeHash !== currentTheme) why.push('theme');
    if (ticket?.reopens.includes(screen)) why.push(`ticket ${ticket.path}`);
    if (why.includes('theme')) reapproval.push(screen);
    screens[screen] = { round: entry.round, reopened: why.length > 0, why };
  }
  return { screens, reapproval, ticket: ticket?.path ?? null, reopens: ticket?.reopens ?? [] };
}

// Selected scenarios that capture a locked screen: --update-baselines refuses them before touching Studio.
export function lockedCaptures(scenarios, locks) {
  const out = [];
  for (const scenario of scenarios) for (const item of scenario.items) if (item.kind === 'capture' && locks.screens?.[item.name]) out.push(`${scenario.id}:${item.name}`);
  return out;
}
export const LOCKED_REFUSAL = (hits, locks) =>
  `--update-baselines cannot re-record a Locked screen (${hits.join(', ')}; locked from round ${[...new Set(hits.map((h) => locks.screens[h.split(':')[1]].round))].join(', ')}). ` +
  'Its references change only on an owner Ticket that reopens it ("Reopens: <screen>"), then a validation round the owner approves, then `pnpm run studio:test lock --round <id>`. Run --update-baselines with --only on scenarios that do not capture it.';

// One capture against its reference. Returns the report entry; `fail` is the run failure message, if any.
export function judgeCapture({ root = '.', screen, device, bytes, locks, state, updateBaselines = false, diffPath }) {
  const path = reference(screen, device);
  const full = join(root, path);
  const locked = locks.screens?.[screen];
  const writeDiff = (result) => {
    if (result.diff && diffPath) writeFileSync(diffPath, result.diff);
    return result.diff && diffPath ? diffPath : null;
  };
  if (locked) {
    const s = state.screens[screen];
    const entry = locked.devices?.[device];
    const base = { screen, device, reference: path, locked: true, round: locked.round };
    if (updateBaselines) return { ...base, status: 'fail', fail: `--update-baselines cannot re-record Locked screen ${screen} (round ${locked.round})` };
    if (!entry || !existsSync(full)) {
      if (s.reopened) return { ...base, status: 'reopened', reason: `no ${device} reference`, reopenedBy: s.why };
      return { ...base, status: 'fail', fail: `Locked screen ${screen} has no owner-approved ${device} reference (${path}); a new device needs an owner Ticket that reopens it and a validation round` };
    }
    const result = compare(bytes, readFileSync(full));
    const out = { ...base, status: result.status, ratio: result.ratio, reason: result.reason, diff: writeDiff(result) };
    if (result.status === 'pass') return out;
    if (s.reopened) return { ...out, status: 'reopened', reopenedBy: s.why };
    return { ...out, fail: `Locked screen ${screen}@${device} differs from its owner-approved reference (round ${locked.round}, ${result.reason ?? `ratio ${result.ratio}`}, diff ${out.diff}). Only an owner Ticket with "Reopens: ${screen}" passed as --ticket lets it change.` };
  }
  const base = { screen, device, reference: path, locked: false };
  if (updateBaselines) {
    mkdirSync(dirname(full), { recursive: true });
    writeFileSync(full, referenceBytes(bytes));
    return { ...base, status: 'updated' };
  }
  if (!existsSync(full)) return { ...base, status: 'no-baseline' };
  const result = compare(bytes, readFileSync(full));
  const out = { ...base, status: result.status, ratio: result.ratio, reason: result.reason, diff: writeDiff(result) };
  if (result.status !== 'pass') out.fail = `visual ${screen}@${device}: ${result.reason ?? `ratio ${result.ratio}`} against ${path} (diff ${out.diff}); report "baseline pending owner review: <capture>"`;
  return out;
}

// `lock --round <id> [--screen a,b]`: freeze the screens that round approved. Refuses a screen the owner did not
// approve (every device "yes", recomputed from answers.json), a round made under another Theme, and a capture
// whose bytes are not the ones the owner judged (sha256 in round.json).
export function lockRound({ root = '.', round, screens: wanted, now = new Date().toISOString() }) {
  const { manifest, approved } = readRound(root, round);
  const screens = wanted?.length ? wanted : approved;
  const refused = screens.filter((s) => !approved.includes(s));
  if (refused.length) throw new Error(`round ${round} did not approve ${refused.join(', ')} (approved: ${JSON.stringify(approved)}): only a screen the owner approved on every device can be locked`);
  if (!screens.length) throw new Error(`round ${round} approved no screen: nothing to lock`);
  const theme = themeHash(root);
  if (manifest.themeHash !== theme) throw new Error(`round ${round} was captured under ${manifest.themeHash ? `another Theme (${manifest.themeHash.slice(0, 12)})` : 'an unknown Theme (no themeHash in round.json)'}, current ${theme.slice(0, 12)}: capture and approve a new round`);
  const locks = loadLocks(root);
  for (const screen of screens) {
    const { captures } = manifest.screens.find((s) => s.screen === screen);
    const devices = {};
    for (const capture of captures) {
      if (!capture.path || !/\.png$/i.test(capture.path)) throw new Error(`${screen}@${capture.device}: only PNG captures can be locked (${capture.path ?? 'text card'})`);
      const file = resolve(root, capture.path);
      if (!existsSync(file)) throw new Error(`${screen}@${capture.device}: the judged capture ${capture.path} is gone; capture and approve a new round`);
      const bytes = readFileSync(file);
      if (sha256(bytes) !== capture.sha256) throw new Error(`${screen}@${capture.device}: ${capture.path} is not the file the owner judged (sha256 differs)`);
      const path = reference(screen, capture.device);
      mkdirSync(dirname(join(root, path)), { recursive: true });
      writeFileSync(join(root, path), referenceBytes(bytes));
      devices[capture.device] = { reference: path, sha256: capture.sha256 };
    }
    locks.screens[screen] = { round, lockedAt: now, themeHash: theme, devices };
    delete locks.pending[screen];
  }
  writeFileSync(join(root, LOCKS), `${JSON.stringify(locks, null, 2)}\n`);
  return { round, locked: screens, themeHash: theme };
}

// `lock --theme --ticket tickets/<t>.md --round <id>`: the owner re-approved a changed Theme. Needs an owner
// Ticket with "Reopens: Theme" and a read-back round captured under the current Theme that approved at least one
// screen; then records the current hash as the approved one. The only writer of qa/locks.json themeHash.
export function lockTheme({ root = '.', round, ticket, now = new Date().toISOString() }) {
  if (!ticket) throw new Error('lock --theme needs --ticket tickets/<file>.md with a "Reopens: Theme" line');
  const read = readTicket(ticket, root);
  if (!read.reopens.includes(THEME_REOPEN)) throw new Error(`${read.path} does not reopen the Theme: it needs a line "Reopens: ${THEME_REOPEN}"`);
  if (!round) throw new Error('lock --theme needs --round <id>: the validation round where the owner approved the new Theme');
  const { manifest, approved } = readRound(root, round);
  const theme = themeHash(root);
  if (manifest.themeHash !== theme) throw new Error(`round ${round} was captured under ${manifest.themeHash ? `another Theme (${manifest.themeHash.slice(0, 12)})` : 'an unknown Theme'}, current ${theme.slice(0, 12)}: capture and approve a new round`);
  if (!approved.length) throw new Error(`round ${round} approved no screen: the owner has not approved the new Theme`);
  const locks = loadLocks(root);
  locks.themeHash = theme;
  locks.themeApproval = { round, ticket: read.path, approved, at: now };
  writeFileSync(join(root, LOCKS), `${JSON.stringify(locks, null, 2)}\n`);
  return { round, ticket: read.path, themeHash: theme };
}
