import assert from 'node:assert/strict';
import { spawnSync } from 'node:child_process';
import { existsSync, mkdtempSync, rmSync } from 'node:fs';
import { tmpdir } from 'node:os';
import { join, resolve } from 'node:path';
import test from 'node:test';
import { assertOneCheckout, extraWorktrees } from './one-checkout.mjs';

test('a worktree is undone as it is created, and check refuses one that got through', () => {
  const dir = mkdtempSync(join(tmpdir(), 'one-checkout-'));
  const repo = join(dir, 'repo');
  // The commit hook runs this test with GIT_* set to the real repository: never let them through.
  const env = Object.fromEntries(Object.entries(process.env).filter(([key]) => !key.startsWith('GIT_') && key !== 'ALLOW_WORKTREE'));
  const git = (args, extra = {}) => spawnSync('git', ['-C', repo, ...args], { env: { ...env, ...extra }, encoding: 'utf8' }).status;
  try {
    spawnSync('git', ['init', '-q', repo], { env });
    git(['config', 'core.hooksPath', resolve('.githooks')]);
    const commit = ['-c', 'user.name=t', '-c', 'user.email=t@example.invalid', 'commit', '-q', '--no-verify', '--allow-empty', '-m', 'x'];
    assert.equal(git(commit), 0);
    assert.equal(git(['switch', '-q', '-c', 'task']), 0, 'branches still work');

    assert.notEqual(git(['worktree', 'add', '-b', 'a', join(dir, 'a')]), 0);
    assert.ok(!existsSync(join(dir, 'a')));
    assert.deepEqual(extraWorktrees(repo), []);
    assertOneCheckout(repo);

    assert.equal(git(['worktree', 'add', '-b', 'b', join(dir, 'b')], { ALLOW_WORKTREE: '1' }), 0, 'the owner can allow one');
    assert.ok(existsSync(join(dir, 'b')));
    if (process.env.ALLOW_WORKTREE !== '1') assert.throws(() => assertOneCheckout(repo), /One checkout only/);
  } finally {
    rmSync(dir, { recursive: true, force: true });
  }
});
