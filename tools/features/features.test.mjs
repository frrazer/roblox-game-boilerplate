// The feature folders, their dependencies and the removal list agree (`pnpm run check`). The full proof (each removal in
// a temporary copy, then `check` there) is `pnpm run feature:removable --all`.
import assert from 'node:assert/strict';
import { mkdirSync, mkdtempSync, rmSync, writeFileSync } from 'node:fs';
import { tmpdir } from 'node:os';
import { join } from 'node:path';
import { test } from 'node:test';
import { closure, listProblems, loadList, reachProblems, systemProblems } from './features.mjs';

const root = process.cwd();
const list = loadList(root);

test('every feature folder is listed, and everything listed exists', () => {
  assert.deepEqual(listProblems(root, list), []);
});

test('the core names no feature, and a feature names only what it requires', () => {
  assert.deepEqual(reachProblems(root, list), []);
});

test('every system lists the systems it calls, all of the core or of a required feature', () => {
  assert.deepEqual(systemProblems(root, list), []);
});

test('a command that calls the system of a feature its own does not require is a problem', () => {
  const copy = mkdtempSync(join(tmpdir(), 'features-'));
  const write = (feature, file, text) => {
    mkdirSync(join(copy, 'src/server/Features', feature), { recursive: true });
    writeFileSync(join(copy, 'src/server/Features', feature, file), text);
  };
  write('A', 'AService.luau', 'local AService = { Name = "AService" }');
  write('B', 'Commands.luau', 'services.AService:Give(player)');
  const problems = (requires) => systemProblems(copy, { A: { requires: [] }, B: { requires } });
  assert.equal(problems([]).length, 1);
  assert.deepEqual(problems(['A']), []);
  rmSync(copy, { recursive: true });
});

test('removing a feature takes every feature that requires it', () => {
  const fake = { A: { requires: [] }, B: { requires: ['A'] }, C: { requires: ['B'] }, D: { requires: [] } };
  assert.deepEqual(closure(fake, ['a']), ['A', 'B', 'C']);
  assert.deepEqual(closure(fake, ['C']), ['C']);
  assert.throws(() => closure(fake, ['zz']), /Unknown feature "zz"/);
});
