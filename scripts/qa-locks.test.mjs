// The Locked screen rule and the visual diff it stands on, headless: PNG codec, references, lock from an approved
// round, refusals, Ticket reopening and Theme drift. Everything runs in a temporary root.
import assert from 'node:assert/strict';
import { createHash } from 'node:crypto';
import { existsSync, mkdirSync, mkdtempSync, readFileSync, rmSync, writeFileSync } from 'node:fs';
import { tmpdir } from 'node:os';
import { join } from 'node:path';
import test from 'node:test';
import { judgeCapture, loadLocks, lockedCaptures, LOCKED_REFUSAL, lockRound, lockState, lockTheme, parseReopens, readTicket, THEME_CHANGED, themeHash, themeProblem } from './qa-locks.mjs';
import { READ_BY } from '../tools/validation/round.mjs';
import { compare, decodePng, encodePng, reduce, referenceBytes, WIDTH } from './qa-visual.mjs';
import { parseScenario } from './studio-test.mjs';

const sha = (bytes) => createHash('sha256').update(bytes).digest('hex');
// A width x height RGB image filled by fill(x, y) -> [r, g, b].
function image(width, height, fill = () => [250, 230, 200]) {
  const rgb = new Uint8Array(width * height * 3);
  for (let y = 0; y < height; y++) for (let x = 0; x < width; x++) rgb.set(fill(x, y), (y * width + x) * 3);
  return { width, height, rgb };
}
const shot = (fill) => encodePng(image(960, 540, fill));
// A block of `share` of the width painted cocoa: share 0.1 changes 10% of the pixels.
const block = (share) => (x) => (x < 960 * share ? [74, 42, 28] : [250, 230, 200]);

function sandbox() {
  const root = mkdtempSync(join(tmpdir(), 'qa-locks-'));
  mkdirSync(join(root, 'src/client/UI'), { recursive: true });
  writeFileSync(join(root, 'src/client/UI/Theme.luau'), 'return { Name = "Gumdrop" }\n');
  mkdirSync(join(root, 'tickets'), { recursive: true });
  return root;
}
const PAGE = 'https://claude.ai/artifact/0123abcd-page';
// A round of `screens` (each on phone and pc) whose answers are `answer(screen, device)`, read back as the read
// command writes it (readBy, artifactUrl, readAt) unless `stamp` is false.
function round(root, id, screens, answer, { theme = themeHash(root), stamp = true } = {}) {
  const dir = join(root, 'qa/rounds', id);
  mkdirSync(join(root, 'qa/runs/r1'), { recursive: true });
  mkdirSync(dir, { recursive: true });
  const manifest = { round: id, themeHash: theme, artifactUrl: PAGE, screens: [] };
  const answers = [];
  for (const screen of screens) {
    const captures = [];
    for (const device of ['phone', 'pc']) {
      const path = `qa/runs/r1/boot-to-menu-${device}-${screen}.png`;
      const bytes = shot();
      writeFileSync(join(root, path), bytes);
      const docId = `${id}~${screen}~${device}`;
      captures.push({ device, path, docId, sha256: sha(bytes) });
      answers.push({ docId, screen, device, answer: answer(screen, device), comment: '' });
    }
    manifest.screens.push({ screen, captures });
  }
  writeFileSync(join(dir, 'round.json'), JSON.stringify(manifest));
  // A hand-edited decision must not count: lock recomputes it from the answers.
  const readBack = stamp ? { readBy: READ_BY, artifactUrl: PAGE, readAt: '2026-12-03T10:00:00.000Z' } : {};
  writeFileSync(join(dir, 'answers.json'), JSON.stringify({ round: id, ...readBack, answers, decision: { approved: screens } }));
}

test('PNG codec round-trips, reduces to the reference width and decodes RGBA and palette-free files', () => {
  const original = image(7, 3, (x, y) => [x * 30, y * 80, 200]);
  assert.deepEqual(decodePng(encodePng(original)), original);
  const small = reduce(image(960, 540));
  assert.equal(small.width, WIDTH);
  assert.equal(small.height, 270);
  assert.throws(() => decodePng(Buffer.from('nope')), /not a PNG/);
});

test('a capture equal to its reference passes, a 10% change fails with a diff, another size fails', () => {
  const ref = referenceBytes(shot());
  assert.equal(compare(shot(), ref).status, 'pass');
  assert.equal(compare(shot(block(0.02)), ref).status, 'pass', 'antialiasing-sized noise is under the 3% ratio');
  const changed = compare(shot(block(0.1)), ref);
  assert.equal(changed.status, 'fail');
  assert.ok(changed.ratio > 0.09 && changed.ratio < 0.11);
  assert.ok(decodePng(changed.diff).width === WIDTH);
  assert.match(compare(encodePng(image(960, 720)), ref).reason, /size/);
});

test('Reopens lines of a Ticket name the screens it reopens; a ticket must live under tickets/', () => {
  assert.deepEqual(parseReopens('# 12: New shop\n\nReopens: `shop`, menu\n- **Reopens:** daily\nNo reopen here'), ['shop', 'menu', 'daily']);
  assert.deepEqual(parseReopens('Nothing to reopen'), []);
  const root = sandbox();
  try {
    writeFileSync(join(root, 'tickets/12-shop.md'), 'Reopens: shop\n');
    assert.deepEqual(readTicket('tickets/12-shop.md', root), { path: 'tickets/12-shop.md', reopens: ['shop'] });
    writeFileSync(join(root, 'notes.md'), 'Reopens: menu\n');
    assert.throws(() => readTicket('notes.md', root), /owner Ticket under tickets\//);
    assert.throws(() => readTicket('tickets/../notes.md', root), /owner Ticket under tickets\//);
    assert.throws(() => readTicket('tickets/missing.md', root), /no such file/);
  } finally {
    rmSync(root, { recursive: true, force: true });
  }
});

test('lock freezes only screens the owner approved on every device, under the current Theme', () => {
  const root = sandbox();
  try {
    round(root, 'r-1', ['menu', 'shop'], (screen, device) => (screen === 'shop' && device === 'pc' ? 'no' : 'yes'));
    assert.throws(() => lockRound({ root, round: 'r-1', screens: ['shop'] }), /did not approve shop.*approved: \["menu"\]/);
    assert.throws(() => lockRound({ root, round: 'r-0' }), /no round r-0/);
    const result = lockRound({ root, round: 'r-1', now: 'T' });
    assert.deepEqual(result.locked, ['menu']);
    const locks = loadLocks(root);
    assert.deepEqual(Object.keys(locks.screens), ['menu']);
    assert.equal(locks.screens.menu.themeHash, themeHash(root));
    assert.deepEqual(Object.keys(locks.screens.menu.devices), ['phone', 'pc']);
    assert.ok(existsSync(join(root, 'qa/baselines/menu-phone.png')));
    assert.equal(decodePng(readFileSync(join(root, 'qa/baselines/menu-pc.png'))).width, WIDTH);
  } finally {
    rmSync(root, { recursive: true, force: true });
  }
});

test('lock refuses a round with no approval, from another Theme, or whose capture is not the judged file', () => {
  const root = sandbox();
  try {
    round(root, 'pending', ['menu'], () => null);
    assert.throws(() => lockRound({ root, round: 'pending' }), /approved no screen/);
    round(root, 'old-theme', ['menu'], () => 'yes', { theme: 'f'.repeat(64) });
    assert.throws(() => lockRound({ root, round: 'old-theme' }), /another Theme/);
    round(root, 'no-theme', ['menu'], () => 'yes', { theme: null });
    assert.throws(() => lockRound({ root, round: 'no-theme' }), /unknown Theme/);
    round(root, 'swapped', ['menu'], () => 'yes');
    writeFileSync(join(root, 'qa/runs/r1/boot-to-menu-pc-menu.png'), shot(block(0.5)));
    assert.throws(() => lockRound({ root, round: 'swapped' }), /not the file the owner judged/);
    assert.equal(existsSync(join(root, 'qa/locks.json')), false, 'nothing locked by a refused round');
  } finally {
    rmSync(root, { recursive: true, force: true });
  }
});

test('lock refuses an answers.json the read command did not write (no read-back metadata)', () => {
  const root = sandbox();
  try {
    round(root, 'by-hand', ['menu'], () => 'yes', { stamp: false });
    assert.throws(() => lockRound({ root, round: 'by-hand' }), /not written by the read command.*validation:round read.*never written by hand/);
    round(root, 'no-url', ['menu'], () => 'yes');
    const path = join(root, 'qa/rounds/no-url/answers.json');
    const saved = JSON.parse(readFileSync(path, 'utf8'));
    writeFileSync(path, JSON.stringify({ ...saved, artifactUrl: undefined }));
    assert.throws(() => lockRound({ root, round: 'no-url' }), /no artifactUrl/);
    writeFileSync(path, JSON.stringify({ ...saved, artifactUrl: 'https://claude.ai/artifact/other-page' }));
    assert.throws(() => lockRound({ root, round: 'no-url' }), /not the round's page/);
    writeFileSync(path, JSON.stringify({ ...saved, readAt: undefined }));
    assert.throws(() => lockRound({ root, round: 'no-url' }), /no readAt/);
    assert.equal(existsSync(join(root, 'qa/locks.json')), false, 'nothing locked');
  } finally {
    rmSync(root, { recursive: true, force: true });
  }
});

test('the Theme is frozen: only an owner Ticket reopening it plus an approved round re-baselines its hash', () => {
  const root = sandbox();
  try {
    const before = themeHash(root);
    mkdirSync(join(root, 'qa'), { recursive: true });
    writeFileSync(join(root, 'qa/locks.json'), JSON.stringify({ themeHash: before, screens: {} }));
    assert.equal(themeProblem(loadLocks(root), before), null);
    writeFileSync(join(root, 'src/client/UI/Theme.luau'), 'return { Name = "Gumdrop", Ink = 2 }\n');
    const now = themeHash(root);
    assert.ok(themeProblem(loadLocks(root), now).startsWith(THEME_CHANGED));
    assert.match(themeProblem({ screens: {} }, now), /no approved themeHash/);
    writeFileSync(join(root, 'tickets/20-colours.md'), 'Reopens: menu\n');
    writeFileSync(join(root, 'tickets/21-theme.md'), '# New colours\n\nReopens: Theme\n');
    round(root, 'theme-new', ['menu'], () => 'yes');
    assert.throws(() => lockTheme({ root, round: 'theme-new' }), /needs --ticket/);
    assert.throws(() => lockTheme({ root, round: 'theme-new', ticket: 'tickets/20-colours.md' }), /does not reopen the Theme/);
    assert.throws(() => lockTheme({ root, ticket: 'tickets/21-theme.md' }), /needs --round/);
    round(root, 'theme-old', ['menu'], () => 'yes', { theme: before });
    assert.throws(() => lockTheme({ root, round: 'theme-old', ticket: 'tickets/21-theme.md' }), /another Theme/);
    round(root, 'theme-no', ['menu'], () => 'no');
    assert.throws(() => lockTheme({ root, round: 'theme-no', ticket: 'tickets/21-theme.md' }), /approved no screen/);
    round(root, 'theme-hand', ['menu'], () => 'yes', { stamp: false });
    assert.throws(() => lockTheme({ root, round: 'theme-hand', ticket: 'tickets/21-theme.md' }), /not written by the read command/);
    assert.equal(loadLocks(root).themeHash, before, 'refusals leave the approved hash');
    const result = lockTheme({ root, round: 'theme-new', ticket: 'tickets/21-theme.md', now: 'T' });
    assert.equal(result.themeHash, now);
    const locks = loadLocks(root);
    assert.equal(locks.themeHash, now);
    assert.deepEqual(locks.themeApproval, { round: 'theme-new', ticket: 'tickets/21-theme.md', approved: ['menu'], at: 'T' });
    assert.equal(themeProblem(locks, now), null);
  } finally {
    rmSync(root, { recursive: true, force: true });
  }
});

test('a locked screen: same picture passes, a diff fails naming the Ticket needed, a Reopens Ticket lets it through', () => {
  const root = sandbox();
  try {
    round(root, 'r-1', ['menu'], () => 'yes');
    lockRound({ root, round: 'r-1' });
    const locks = loadLocks(root);
    const theme = themeHash(root);
    const judge = (bytes, state, device = 'phone') => judgeCapture({ root, screen: 'menu', device, bytes, locks, state, diffPath: join(root, 'menu.diff.png') });
    assert.equal(judge(shot(), lockState(locks, theme)).status, 'pass');
    const failed = judge(shot(block(0.2)), lockState(locks, theme));
    assert.equal(failed.status, 'fail');
    assert.match(failed.fail, /Locked screen menu@phone differs from its owner-approved reference \(round r-1.*"Reopens: menu" passed as --ticket/);
    assert.ok(existsSync(join(root, 'menu.diff.png')));
    const other = { path: 'tickets/9.md', reopens: ['shop'] };
    assert.equal(judge(shot(block(0.2)), lockState(locks, theme, other)).status, 'fail', 'a Ticket reopening another screen does not count');
    const reopened = judge(shot(block(0.2)), lockState(locks, theme, { path: 'tickets/12.md', reopens: ['menu'] }));
    assert.equal(reopened.status, 'reopened');
    assert.equal(reopened.fail, undefined);
    assert.match(judge(shot(), lockState(locks, theme), 'tablet').fail, /no owner-approved tablet reference/);
  } finally {
    rmSync(root, { recursive: true, force: true });
  }
});

test('a Theme change reopens every Locked screen and asks for owner re-approval', () => {
  const root = sandbox();
  try {
    round(root, 'r-1', ['menu', 'shop'], () => 'yes');
    lockRound({ root, round: 'r-1' });
    writeFileSync(join(root, 'src/client/UI/Theme.luau'), 'return { Name = "Gumdrop", Ink = 1 }\n');
    const locks = loadLocks(root);
    const state = lockState(locks, themeHash(root));
    assert.deepEqual(state.reapproval, ['menu', 'shop']);
    assert.ok(state.screens.menu.reopened && state.screens.shop.reopened);
    assert.equal(judgeCapture({ root, screen: 'shop', device: 'pc', bytes: shot(block(0.3)), locks, state }).status, 'reopened');
    // A new round under the new Theme re-locks it.
    round(root, 'r-2', ['menu', 'shop'], () => 'yes');
    lockRound({ root, round: 'r-2' });
    assert.deepEqual(lockState(loadLocks(root), themeHash(root)).reapproval, []);
  } finally {
    rmSync(root, { recursive: true, force: true });
  }
});

test('--update-baselines never re-records a locked screen and records the others', () => {
  const root = sandbox();
  try {
    round(root, 'r-1', ['menu'], () => 'yes');
    lockRound({ root, round: 'r-1' });
    const locks = loadLocks(root);
    const boot = parseScenario('boot-to-menu', '--@ scenario boot-to-menu\n--@ capture menu\n--@ capture finish\n', []);
    const hits = lockedCaptures([boot], locks);
    assert.deepEqual(hits, ['boot-to-menu:menu']);
    assert.match(LOCKED_REFUSAL(hits, locks), /cannot re-record a Locked screen \(boot-to-menu:menu; locked from round r-1\).*Reopens: <screen>.*lock --round/);
    const state = lockState(locks, themeHash(root));
    const before = readFileSync(join(root, 'qa/baselines/menu-phone.png'));
    assert.equal(judgeCapture({ root, screen: 'menu', device: 'phone', bytes: shot(block(0.5)), locks, state, updateBaselines: true }).status, 'fail');
    assert.ok(readFileSync(join(root, 'qa/baselines/menu-phone.png')).equals(before), 'locked reference untouched');
    assert.equal(judgeCapture({ root, screen: 'finish', device: 'studio', bytes: shot(), locks, state, updateBaselines: true }).status, 'updated');
    assert.equal(judgeCapture({ root, screen: 'finish', device: 'studio', bytes: shot(), locks, state }).status, 'pass');
    assert.match(judgeCapture({ root, screen: 'finish', device: 'studio', bytes: shot(block(0.4)), locks, state }).fail, /baseline pending owner review/);
    assert.equal(judgeCapture({ root, screen: 'other', device: 'studio', bytes: shot(), locks, state }).status, 'no-baseline');
  } finally {
    rmSync(root, { recursive: true, force: true });
  }
});

test('the real locks file: no screen is locked without a round, the main menu waits for owner approval', () => {
  const locks = loadLocks('.');
  for (const [screen, entry] of Object.entries(locks.screens)) {
    assert.ok(entry.round && existsSync(`qa/rounds/${entry.round}/answers.json`), `${screen} names its approval round`);
    for (const device of Object.values(entry.devices)) assert.ok(existsSync(device.reference), `${screen}: ${device.reference}`);
  }
  if (!locks.screens.menu) assert.match(locks.pending.menu, /no owner approval/);
  assert.equal(themeProblem(locks, themeHash('.')), null, 'qa/locks.json themeHash is the current, approved Theme');
});
