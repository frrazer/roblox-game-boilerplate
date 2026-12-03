// Headless checks of the release checklist gate (docs/release.md) and of text cards (spot tests).
import { test } from 'node:test';
import assert from 'node:assert/strict';
import { mkdirSync, mkdtempSync, rmSync, writeFileSync } from 'node:fs';
import { tmpdir } from 'node:os';
import { join } from 'node:path';
import { RELEASE_CHECKLIST, releaseBlocker, releaseCaptures, releaseVerdict } from './release.mjs';
import { docId, normalizeAnswers, renderPage } from './round.mjs';

const manifestFor = (round, createdAt, ids = RELEASE_CHECKLIST.map((c) => c.id)) => ({
  round,
  createdAt,
  screens: ids.map((id) => ({ screen: id, captures: [{ device: 'phone', docId: docId(round, id, 'phone') }] })),
});
const answersFor = (manifest, values) =>
  normalizeAnswers(
    manifest.screens.map((s, i) => ({ round: manifest.round, screen: s.screen, device: 'phone', answer: values[i] ?? null })),
    manifest,
  );
const allYes = RELEASE_CHECKLIST.map(() => 'yes');

test('the checklist has five points, each one text card on the phone', () => {
  assert.equal(RELEASE_CHECKLIST.length, 5);
  const cards = releaseCaptures();
  assert.deepEqual(cards.map((c) => c.device), ['phone', 'phone', 'phone', 'phone', 'phone']);
  assert.ok(cards.every((c) => c.text.endsWith('?') && !c.path));
});

test('release is blocked with no release round, a missing point or unread answers', () => {
  assert.match(releaseVerdict([]), /no release checklist round/);
  const short = manifestFor('release-a', '2026-12-01', ['opens', 'touch']);
  assert.match(releaseVerdict([{ manifest: short, answers: answersFor(short, allYes) }]), /does not show checklist point\(s\) loop, smooth, saved/);
  const full = manifestFor('release-b', '2026-12-01');
  assert.match(releaseVerdict([{ manifest: full, answers: null }]), /no answers read back/);
});

test('one no or one missing answer blocks; five yes clear the release', () => {
  const m = manifestFor('release-c', '2026-12-02');
  assert.match(releaseVerdict([{ manifest: m, answers: answersFor(m, ['yes', 'no', 'yes', 'yes', 'yes']) }]), /touch rejected/);
  assert.match(releaseVerdict([{ manifest: m, answers: answersFor(m, ['yes', 'yes', 'yes', 'yes']) }]), /saved pending/);
  assert.equal(releaseVerdict([{ manifest: m, answers: answersFor(m, allYes) }]), null);
});

test('only the latest release round counts, and other rounds are ignored', () => {
  const old = manifestFor('release-old', '2026-12-01T10:00:00Z');
  const fresh = manifestFor('release-new', '2026-12-03T10:00:00Z');
  const screens = manifestFor('plans-sample', '2026-12-04T10:00:00Z');
  const rounds = [
    { manifest: old, answers: answersFor(old, allYes) },
    { manifest: fresh, answers: answersFor(fresh, []) },
    { manifest: screens, answers: answersFor(screens, allYes) },
  ];
  assert.match(releaseVerdict(rounds), /release-new.*opens pending/);
});

test('the gate reads qa/rounds/release-*/ records from disk', () => {
  const root = mkdtempSync(join(tmpdir(), 'release-gate-'));
  try {
    assert.match(releaseBlocker(root), /no release checklist round/);
    const m = manifestFor('release-2026-12-03', '2026-12-03T10:00:00Z');
    const dir = join(root, 'qa/rounds', m.round);
    mkdirSync(dir, { recursive: true });
    writeFileSync(join(dir, 'round.json'), JSON.stringify(m));
    assert.match(releaseBlocker(root), /no answers read back/);
    writeFileSync(join(dir, 'answers.json'), JSON.stringify(answersFor(m, allYes)));
    assert.equal(releaseBlocker(root), null);
  } finally {
    rmSync(root, { recursive: true, force: true });
  }
});

test('a text card renders its question escaped, with no image', () => {
  const groups = [{ screen: 'spot-bridge', captures: [{ device: 'phone', docId: 'r~spot-bridge~phone', text: 'Où : <pont>\nQuestion : ok ?' }] }];
  const html = renderPage({ round: 'r', collection: 'answers', groups, heading: 'Test à faire', hint: 'Réponds.' });
  assert.match(html, /<p class="ask">Où : &lt;pont&gt;\nQuestion : ok \?<\/p>/);
  assert.match(html, /<h1>Test à faire<\/h1>/);
  assert.ok(!html.includes('<img'));
});
