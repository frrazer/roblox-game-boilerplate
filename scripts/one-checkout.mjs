// One checkout (AGENTS.md): `check` fails while the repository has a worktree. .githooks/post-checkout already undoes
// `git worktree add`; this catches the ways around it (--no-checkout, hooks not set up) and forgotten leftovers.
import { spawnSync } from 'node:child_process';

export function extraWorktrees(cwd = process.cwd()) {
  const env = Object.fromEntries(Object.entries(process.env).filter(([key]) => !key.startsWith('GIT_'))); // set by hooks
  const { status, stdout } = spawnSync('git', ['worktree', 'list', '--porcelain'], { cwd, env, encoding: 'utf8' });
  if (status !== 0) return []; // not a Git checkout (a downloaded copy)
  return stdout.split('\n').filter((line) => line.startsWith('worktree ')).map((line) => line.slice(9)).slice(1);
}

export function assertOneCheckout(cwd) {
  const extra = extraWorktrees(cwd);
  if (!extra.length || process.env.ALLOW_WORKTREE === '1') return;
  throw new Error(`One checkout only (AGENTS.md): ${extra.length} worktree(s) to merge, then \`git worktree remove\`:\n  ${extra.join('\n  ')}`);
}
