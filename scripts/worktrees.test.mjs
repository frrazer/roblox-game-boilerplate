import assert from 'node:assert/strict';
import { spawnSync } from 'node:child_process';
import { existsSync, mkdtempSync, realpathSync, rmSync, writeFileSync } from 'node:fs';
import { tmpdir } from 'node:os';
import { basename, join } from 'node:path';
import test from 'node:test';
import { clean } from './worktrees.mjs';

const DAY = 24 * 60 * 60 * 1000;

test('forgotten worktrees go, anything holding unsaved work stays', () => {
  const dir = realpathSync(mkdtempSync(join(tmpdir(), 'worktrees-')));
  const env = Object.fromEntries(Object.entries(process.env).filter(([key]) => !key.startsWith('GIT_')));
  const git = (at, ...args) => {
    const result = spawnSync('git', ['-C', join(dir, at), '-c', 'user.name=t', '-c', 'user.email=t@example.invalid', ...args], { env, encoding: 'utf8' });
    assert.equal(result.status, 0, result.stderr);
  };
  const commit = (at) => git(at, 'commit', '-q', '--allow-empty', '-m', at);
  const removed = (days, dryRun = false) =>
    clean(join(dir, 'repo'), { dryRun, now: Date.now() + days * DAY }).filter((entry) => entry.remove).map((entry) => basename(entry.path)).sort();
  try {
    spawnSync('git', ['init', '-q', '-b', 'master', join(dir, 'repo')], { env });
    commit('repo');
    for (const name of ['merged', 'open', 'dirty', 'locked', 'detached']) git('repo', 'worktree', 'add', '-q', '-b', name, join(dir, name));
    commit('open');
    writeFileSync(join(dir, 'dirty', 'draft.txt'), 'unsaved');
    git('repo', 'worktree', 'lock', join(dir, 'locked'));
    git('detached', 'switch', '-q', '--detach');
    commit('detached');

    assert.deepEqual(removed(0), [], 'a worktree in use today stays');
    assert.deepEqual(removed(2, true), ['merged']);
    assert.ok(existsSync(join(dir, 'merged')), 'a dry run removes nothing');
    assert.deepEqual(removed(2), ['merged']);
    assert.deepEqual(removed(8), ['open']);
    for (const name of ['merged', 'open']) assert.ok(!existsSync(join(dir, name)));
    for (const name of ['repo', 'dirty', 'locked', 'detached']) assert.ok(existsSync(join(dir, name)), `${name} stays`);
    git('repo', 'rev-parse', '--verify', 'open'); // its branch, so its commits, stay
  } finally {
    rmSync(dir, { recursive: true, force: true });
  }
});
