// `pnpm run gate`: the last full run must be green on the current tree, with no Locked screen diff, no busted perf
// budget and no Locked screen waiting for owner re-approval.
import assert from 'node:assert/strict';
import { test } from 'node:test';
import { gateProblems } from './gate.mjs';

const ids = ['boot-to-menu', 'shop'];
const theme = 't1';
const locks = { themeHash: theme, screens: { menu: { round: 'r-1', themeHash: theme, devices: {} } } };
const green = () => ({
  runId: 'R',
  status: 'pass',
  full: true,
  sync: { ok: true },
  treeHash: 'H',
  scenarios: [
    { id: 'boot-to-menu', status: 'pass', device: { profile: 'phone' }, visual: [{ screen: 'menu', device: 'phone', locked: true, status: 'pass' }] },
    { id: 'boot-to-menu', status: 'pass', device: { profile: 'pc' }, visual: [{ screen: 'menu', device: 'pc', locked: true, status: 'pass' }] },
    { id: 'shop', status: 'pass', visual: [] },
  ],
});
const gate = (run, extra = {}) => gateProblems(run, { hash: 'H', ids, locks, theme, ...extra });

test('a full green run of this tree passes', () => {
  assert.deepEqual(gate(green()), []);
});

test('no evidence, a partial run, another tree or no sync proof fail', () => {
  assert.match(gate(null)[0], /no qa\/last-run\.json/);
  assert.match(gate({ ...green(), full: false }).join(), /partial/);
  assert.match(gate(green(), { hash: 'other' }).join(), /another tree/);
  assert.match(gate({ ...green(), sync: { ok: false } }).join(), /Studio == disk/);
});

test('a failed scenario fails the gate, even on one device only', () => {
  const run = green();
  run.status = 'fail';
  run.scenarios[1].status = 'fail';
  const problems = gate(run);
  assert.match(problems.join('\n'), /scenarios not green in last run: boot-to-menu/);
});

test('a Locked screen diff fails the gate', () => {
  const run = green();
  run.status = 'fail';
  run.scenarios[0].visual[0] = { screen: 'menu', device: 'phone', locked: true, status: 'fail', diff: 'qa/runs/R/x.diff.png' };
  run.scenarios[0].status = 'fail';
  assert.match(gate(run).join('\n'), /Locked screen diff: menu@phone \(qa\/runs\/R\/x\.diff\.png\)/);
});

test('a reopened Locked screen that changed, or a Theme change, needs owner re-approval', () => {
  const run = green();
  run.scenarios[0].visual[0] = { screen: 'menu', device: 'phone', locked: true, status: 'reopened' };
  assert.match(gate(run).join('\n'), /owner re-approval needed: reopened Locked screen changed \(menu@phone\)/);
  assert.match(gate(green(), { theme: 't2' }).join('\n'), /owner re-approval needed: the Theme changed since menu was locked/);
});

test('the Theme is frozen without any Locked screen: a hash other than the approved one fails the gate', () => {
  const bare = { themeHash: theme, screens: {} };
  assert.deepEqual(gate(green(), { locks: bare }).filter((p) => /Theme/.test(p)), []);
  const changed = gate(green(), { locks: bare, theme: 't2' });
  assert.ok(changed.some((p) => p.startsWith('Theme changed: owner re-approval needed (Ticket with Reopens: Theme)')), changed.join('\n'));
  const none = gate(green(), { locks: { screens: {} } });
  assert.ok(none.some((p) => /Theme changed: .*no approved themeHash/.test(p)), none.join('\n'));
});

test('a busted perf budget fails the gate', () => {
  const run = green();
  run.status = 'fail';
  run.scenarios[2] = { id: 'shop', status: 'fail', failures: ['perf clientInstances 40000 > budget 31000'] };
  assert.match(gate(run).join('\n'), /perf budget busted: shop: perf clientInstances 40000 > budget 31000/);
});

test('a Locked screen no scenario captured fails the gate', () => {
  const run = green();
  for (const s of run.scenarios) s.visual = [];
  assert.match(gate(run).join('\n'), /no scenario captured: menu/);
});
