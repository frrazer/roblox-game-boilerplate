// The removal list stays complete and every removal plan applies (`pnpm run check`); tools/features/features.mjs.
// The full proof (each removal in a temporary copy, then `check` there) is `pnpm run feature:removable --all`.
import assert from 'node:assert/strict';
import { mkdirSync, mkdtempSync, readFileSync, rmSync, writeFileSync } from 'node:fs';
import { tmpdir } from 'node:os';
import { dirname, join } from 'node:path';
import { test } from 'node:test';
import { claimProblems, closure, consistencyProblems, loadList, markers, planRemoval, scenarioProblems, systemProblems } from './features.mjs';

const root = process.cwd();
const list = loadList(root);

test('every file under src, tests, assets/ui and assets/world belongs to exactly one feature or core, and listed paths exist', () => {
  assert.deepEqual(claimProblems(root, list), []);
});

test('marked blocks, packets, PlayerData fields, GameConfig entries, systems, screens, tests and scenarios match the list', () => {
  assert.deepEqual(consistencyProblems(root, list), []);
});

test('every system lists the systems it calls, registered before it (Lifecycle, offline)', () => {
  assert.deepEqual(systemProblems(root), []);
});

test('the core scenarios parse and name no removable feature', () => {
  assert.deepEqual(scenarioProblems(root, Object.keys(list.features), list), []);
});

test('each removal plan applies cleanly: every registry, screen, block and QA line it needs is where the list says', () => {
  for (const name of Object.keys(list.features)) {
    const plan = planRemoval(root, [name], list);
    assert.deepEqual(plan.problems, [], name);
    assert.ok(plan.files.length > 0, `${name} deletes nothing`);
    const next = JSON.parse(plan.edits['tools/features/features.json']);
    for (const removed of plan.features) assert.ok(!next.features[removed], `${removed} still listed after its removal`);
  }
  const all = planRemoval(root, Object.keys(list.features), list);
  assert.deepEqual(all.problems, []);
});

test('removing a feature takes every feature that requires it', () => {
  const fake = { features: { a: { requires: [] }, b: { requires: ['a'] }, c: { requires: ['b'] }, d: { requires: [] } } };
  assert.deepEqual(closure(fake, ['a']), ['a', 'b', 'c']);
  assert.deepEqual(closure(fake, ['c']), ['c']);
  assert.throws(() => closure(fake, ['zz']), /Unknown feature "zz"/);
  if (list.features.inventory && list.features.tutorial) assert.ok(closure(list, ['inventory']).includes('tutorial'), 'the tutorial needs the inventory (pets, shop)');
});

test('blocks must be balanced, unnested and name a known feature', () => {
  const dir = mkdtempSync(join(tmpdir(), 'feature-markers-'));
  const write = (path, text) => {
    mkdirSync(dirname(join(dir, path)), { recursive: true });
    writeFileSync(join(dir, path), text);
  };
  try {
    write('src/a.luau', 'x\n\t-- feature: shop\ny\n\t-- end feature: shop\nz\n');
    assert.deepEqual(markers(dir, ['shop'])['src/a.luau'], [{ feature: 'shop', start: 1, end: 3 }]);
    assert.throws(() => markers(dir, ['pets']), /unknown feature "shop"/);
    write('src/b.luau', '-- feature: shop\n-- feature: shop\n-- end feature: shop\n');
    assert.throws(() => markers(dir, ['shop']), /inside the open shop block/);
    write('src/b.luau', '-- feature: shop\n');
    assert.throws(() => markers(dir, ['shop']), /never ends/);
    write('src/b.luau', '-- end feature: shop\n');
    assert.throws(() => markers(dir, ['shop']), /without its start/);
  } finally {
    rmSync(dir, { recursive: true, force: true });
  }
});

test('an unclaimed file fails the list', () => {
  const dir = mkdtempSync(join(tmpdir(), 'feature-claims-'));
  try {
    for (const path of ['src/core.luau', 'src/stray.luau', 'tests/x.luau']) {
      mkdirSync(dirname(join(dir, path)), { recursive: true });
      writeFileSync(join(dir, path), '');
    }
    const fake = { core: { files: ['src/core.luau'] }, features: { x: { files: ['tests/x.luau', 'tests/x.luau/../ghost.luau'] } } };
    const problems = claimProblems(dir, fake);
    assert.ok(problems.some((p) => p.includes('src/stray.luau belongs to no feature')), problems.join('\n'));
    assert.ok(problems.some((p) => p.includes('ghost.luau does not exist')), problems.join('\n'));
  } finally {
    rmSync(dir, { recursive: true, force: true });
  }
});

test('the platformer alias and the feature commands are package scripts', () => {
  const scripts = JSON.parse(readFileSync('package.json', 'utf8')).scripts;
  assert.equal(scripts['feature:remove'], 'node tools/features/cli.mjs remove');
  assert.equal(scripts['feature:removable'], 'node tools/features/cli.mjs removable');
  if (list.features.platformer) assert.equal(scripts['platformer:removable'], 'node tools/features/cli.mjs removable platformer');
});
