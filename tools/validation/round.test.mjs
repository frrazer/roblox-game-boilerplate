// Headless checks of the owner validation round: capture grouping and order, the page size guard,
// answer normalization and the approval rule that lets a screen become a Locked screen.
import { test } from 'node:test';
import assert from 'node:assert/strict';
import { checkBudget, collectCaptures, decide, deviceOrderFrom, docId, groupCaptures, normalizeAnswers, READ_BY, readBackProblem, renderPage } from './round.mjs';

const report = {
  runId: '2026-12-03T10-00-00-000Z',
  scenarios: [
    {
      id: 'boot-to-menu',
      captures: [
        { path: 'qa/runs/r/boot-to-menu-menu-pc.png', device: 'pc', name: 'menu' },
        { path: 'qa/runs/r/boot-to-menu-menu-phone.png', device: 'phone', name: 'menu' },
        { path: 'qa/runs/r/boot-to-menu-menu-tablet.png', device: 'tablet' },
      ],
    },
    { id: 'shop-open', captures: ['qa/runs/r/shop-open-shop.png'] },
  ],
};

// The studio:test shape: one scenario entry per device profile, captures as `<scenario>-<profile>-<name>.png`.
const deviceRun = {
  scenarios: [
    { id: 'boot-to-menu', device: { profile: 'phone', name: 'iPhone 16 Pro' }, captures: ['qa/runs/r/boot-to-menu-phone-menu.png'] },
    { id: 'boot-to-menu', device: { profile: 'pc', name: 'PC' }, captures: ['qa/runs/r/boot-to-menu-pc-menu.png'] },
  ],
};

test('captures carry screen and device from objects, file names or legacy path strings', () => {
  const captures = collectCaptures(report);
  assert.deepEqual(
    captures.map(({ screen, device }) => `${screen}/${device}`),
    ['menu/pc', 'menu/phone', 'menu/tablet', 'shop/studio'],
  );
});

test('a per-device studio:test run gives one screen with each profile as its device', () => {
  const groups = groupCaptures(collectCaptures(deviceRun), ['phone', 'android', 'tablet', 'pc']);
  assert.deepEqual(groups.map((g) => [g.screen, g.captures.map((c) => c.device)]), [['menu', ['phone', 'pc']]]);
});

test('captures group by screen in first-seen order, phone first, then the device order', () => {
  const groups = groupCaptures(collectCaptures(report), ['phone', 'android', 'tablet', 'pc']);
  assert.deepEqual(groups.map((g) => g.screen), ['menu', 'shop']);
  assert.deepEqual(groups[0].captures.map((c) => c.device), ['phone', 'tablet', 'pc']);
});

test('without a device list, phone-like devices still come first', () => {
  const groups = groupCaptures(collectCaptures(report), []);
  assert.equal(groups[0].captures[0].device, 'phone');
});

test('a screen shown twice on the same device is refused', () => {
  const twice = [
    { screen: 'menu', device: 'phone', path: 'a.png' },
    { screen: 'menu', device: 'phone', path: 'b.png' },
  ];
  assert.throws(() => groupCaptures(twice, []), /menu captured twice on phone/);
});

test('device order reads every devices.json shape', () => {
  assert.deepEqual(deviceOrderFrom({ why: '...', profiles: [{ key: 'phone' }, { key: 'android' }, { key: 'pc' }] }), ['phone', 'android', 'pc']);
  assert.deepEqual(deviceOrderFrom(['phone', 'pc']), ['phone', 'pc']);
  assert.deepEqual(deviceOrderFrom([{ id: 'phone' }]), ['phone']);
  assert.deepEqual(deviceOrderFrom(undefined), []);
});

test('doc ids join round, screen and device into one valid store segment', () => {
  assert.equal(docId('2026-12-03-a', 'menu', 'phone'), '2026-12-03-a~menu~phone');
  assert.equal(docId('r 1', 'main/menu', 'i Phone'), 'r-1~main-menu~i-Phone');
  assert.match(docId('r', 's'.repeat(300), 'd'), /^[A-Za-z0-9_\-.~]{1,200}$/);
});

test('the size guard counts base64 growth and names the heaviest images', () => {
  assert.doesNotThrow(() => checkBudget([{ label: 'a', bytes: 3000 }], 4100));
  assert.throws(() => checkBudget([{ label: 'small', bytes: 3000 }, { label: 'big', bytes: 9000 }], 12000), /big/);
});

test('the rendered page embeds every image, escapes names and keeps data out of markup', () => {
  const groups = [{ screen: 'menu<b>', captures: [{ device: 'phone', docId: 'r~menu~phone', src: 'data:image/png;base64,AAAA' }] }];
  const html = renderPage({ round: 'r', collection: 'answers', groups });
  assert.match(html, /<title>Validation r<\/title>/);
  assert.match(html, /data:image\/png;base64,AAAA/);
  assert.ok(!html.includes('menu<b>'));
  assert.match(html, /Oui/);
  assert.match(html, /Non/);
  assert.match(html, /Commentaire/);
  assert.match(html, /claude\?\.use\?\.\('db'\)/);
});

const manifest = {
  round: 'r1',
  collection: 'answers',
  screens: [
    { screen: 'menu', captures: [{ device: 'phone', docId: 'r1~menu~phone' }, { device: 'pc', docId: 'r1~menu~pc' }] },
    { screen: 'shop', captures: [{ device: 'phone', docId: 'r1~shop~phone' }] },
    { screen: 'daily', captures: [{ device: 'phone', docId: 'r1~daily~phone' }] },
  ],
};

test('normalization unwraps store records and keeps only this round', () => {
  const raw = {
    documents: [
      { id: 'r1~menu~phone', version: 2, data: { round: 'r1', screen: 'menu', device: 'phone', answer: 'yes', comment: ' ok ', updatedAt: '2026-12-03T10:00:00Z' } },
      { doc_id: 'r1~menu~pc', data: { answer: 'oui' } },
      { round: 'r0', screen: 'menu', device: 'phone', answer: 'no' },
      { id: 'r1~ghost~phone', data: { round: 'r1', screen: 'ghost', device: 'phone', answer: 'yes' } },
    ],
  };
  const normalized = normalizeAnswers(raw, manifest);
  assert.deepEqual(
    normalized.answers.map((a) => [a.screen, a.device, a.answer, a.comment]),
    [
      ['menu', 'phone', 'yes', 'ok'],
      ['menu', 'pc', 'yes', ''],
    ],
  );
  assert.deepEqual(normalized.unknown, ['r1~ghost~phone']);
});

test('normalization keeps the latest record of a doc and maps loose answer values', () => {
  const raw = [
    { round: 'r1', screen: 'shop', device: 'phone', answer: 'yes', updatedAt: '2026-12-03T10:00:00Z' },
    { round: 'r1', screen: 'shop', device: 'phone', answer: false, updatedAt: '2026-12-03T11:00:00Z' },
    { round: 'r1', screen: 'daily', device: 'phone', answer: 'maybe' },
  ];
  const byScreen = Object.fromEntries(normalizeAnswers(raw, manifest).answers.map((a) => [a.screen, a.answer]));
  assert.deepEqual(byScreen, { shop: 'no', daily: null });
});

test('a screen is approved only when every device capture is yes', () => {
  const answers = normalizeAnswers(
    [
      { round: 'r1', screen: 'menu', device: 'phone', answer: 'yes' },
      { round: 'r1', screen: 'menu', device: 'pc', answer: 'yes' },
      { round: 'r1', screen: 'shop', device: 'phone', answer: 'no', comment: 'bouton coupé' },
    ],
    manifest,
  );
  const decision = decide(manifest, answers);
  assert.deepEqual(decision.approved, ['menu']);
  assert.deepEqual(
    decision.screens.map((s) => [s.screen, s.status]),
    [
      ['menu', 'approved'],
      ['shop', 'rejected'],
      ['daily', 'pending'],
    ],
  );
  assert.deepEqual(decision.screens[1].comments, [{ device: 'phone', comment: 'bouton coupé' }]);
});

test('one missing device keeps a screen pending even when the others are yes', () => {
  const answers = normalizeAnswers([{ round: 'r1', screen: 'menu', device: 'phone', answer: 'yes' }], manifest);
  const menu = decide(manifest, answers).screens[0];
  assert.equal(menu.status, 'pending');
  assert.deepEqual(menu.devices, { phone: 'yes', pc: null });
});

test('answers.json counts only with the read command stamp: readBy, the round page artifactUrl and readAt', () => {
  const page = 'https://claude.ai/code/artifact/0f3c-9a';
  const manifest = { round: 'r1', artifactUrl: page, screens: [] };
  const stamped = { round: 'r1', readBy: READ_BY, artifactUrl: page, readAt: '2026-12-03T10:00:00Z', answers: [] };
  assert.equal(readBackProblem(stamped, manifest), null);
  assert.match(readBackProblem({ ...stamped, readBy: undefined }, manifest), /not written by the read command/);
  assert.match(readBackProblem({ ...stamped, artifactUrl: 'https://example.com/x' }, manifest), /no artifactUrl/);
  assert.match(readBackProblem({ ...stamped, artifactUrl: 'https://claude.ai/artifact/other' }, manifest), /not the round's page/);
  assert.match(readBackProblem({ ...stamped, readAt: 'soon' }, manifest), /no readAt/);
  assert.match(readBackProblem({ ...stamped, round: 'r2' }, manifest), /belongs to round r2/);
  assert.equal(readBackProblem(stamped, { ...manifest, artifactUrl: null }), null, 'the first read records the url');
});
