// Worktree cleanup (AGENTS.md, Worktrees). Runs by itself whenever a worktree is created or a branch is merged or pulled
// (.githooks/post-checkout, post-merge), or by hand: pnpm run worktrees:clean [--dry-run]
// Removed: a worktree untouched for a day once its commit is in the default branch, for a week otherwise. Kept, always:
// the main checkout, the current one, a locked one, one with uncommitted or untracked files, a commit no branch holds.
// Branches stay, so committed work is never lost; Git-ignored files (drafts, captures) go with the folder.
import { spawnSync } from 'node:child_process';
import { realpathSync, statSync } from 'node:fs';
import { join } from 'node:path';
import { fileURLToPath } from 'node:url';

const DAY = 24 * 60 * 60 * 1000;
export const MERGED_DAYS = 1;
export const IDLE_DAYS = 7;

// Hooks set GIT_DIR and friends to the repository they run for: drop them, every call names its folder.
const env = Object.fromEntries(Object.entries(process.env).filter(([key]) => !key.startsWith('GIT_')));
function git(cwd, ...args) {
  const { status, stdout } = spawnSync('git', ['--no-optional-locks', '-C', cwd, ...args], { env, encoding: 'utf8' });
  return status === 0 ? stdout.trim() : null;
}

function lastTouched(path) {
  const dir = git(path, 'rev-parse', '--absolute-git-dir');
  const times = ['index', 'HEAD', 'logs/HEAD'].map((name) => statSync(join(dir, name), { throwIfNoEntry: false })?.mtimeMs ?? 0);
  return Math.max(...times);
}

// Returns [{ path, remove, why }] for every worktree but the main checkout and the current one.
export function review(cwd, now = Date.now()) {
  const list = git(cwd, 'worktree', 'list', '--porcelain');
  if (!list) return [];
  const [main, ...others] = list.split('\n\n').map((block) => ({
    path: block.match(/^worktree (.*)$/m)[1],
    locked: /^locked/m.test(block),
    prunable: /^prunable/m.test(block),
  }));
  const current = realpathSync(git(cwd, 'rev-parse', '--show-toplevel') ?? cwd);
  const base = ['origin/HEAD', 'origin/master', 'master', 'main'].find((ref) => git(main.path, 'rev-parse', '-q', '--verify', ref));
  return others.filter(({ path, prunable }) => !prunable && realpathSync(path) !== current).map(({ path, locked }) => {
    const keep = (why) => ({ path, remove: false, why });
    if (locked) return keep('locked');
    if (git(path, 'status', '--porcelain') !== '') return keep('uncommitted work');
    if (!git(path, 'for-each-ref', '--contains', 'HEAD', '--count=1', 'refs/heads', 'refs/remotes')) return keep('commit on no branch');
    const merged = base !== undefined && git(path, 'merge-base', '--is-ancestor', 'HEAD', base) !== null;
    const days = (now - lastTouched(path)) / DAY;
    const limit = merged ? MERGED_DAYS : IDLE_DAYS;
    const why = `${merged ? 'merged' : 'not merged'}, idle ${days.toFixed(1)} of ${limit} days`;
    return { path, remove: days >= limit, why };
  });
}

export function clean(cwd, { dryRun = false, now } = {}) {
  const entries = review(cwd, now);
  for (const entry of entries.filter(({ remove }) => remove)) {
    // Never --force: git checks again and refuses modified or untracked files.
    if (!dryRun && git(cwd, 'worktree', 'remove', entry.path) === null) Object.assign(entry, { remove: false, why: 'git refused' });
  }
  if (!dryRun) git(cwd, 'worktree', 'prune');
  return entries;
}

if (process.argv[1] && realpathSync(process.argv[1]) === realpathSync(fileURLToPath(import.meta.url))) {
  const dryRun = process.argv.includes('--dry-run');
  const quiet = process.argv.includes('--quiet');
  for (const { path, remove, why } of clean(process.cwd(), { dryRun })) {
    if (remove || !quiet) console.log(`${remove ? (dryRun ? 'would remove' : 'removed') : 'kept'} ${path} (${why})`);
  }
}
