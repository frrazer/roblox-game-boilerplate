// Starter feature removal (docs/architecture.md, Features), with the pinned toolchain on PATH.
//   node tools/features/cli.mjs remove <name>... [--dry-run]    removes features from this checkout (and their dependents)
//   node tools/features/cli.mjs removable [<name>...|--all] [--keep]  proves each removal in a temporary copy: check
//                                                                 green (--keep leaves a failed copy on disk)
// `--all` proves every feature alone, then all of them at once (the bare core).
import { spawnSync } from 'node:child_process';
import { cpSync, mkdtempSync, rmSync } from 'node:fs';
import { tmpdir } from 'node:os';
import { basename, join, resolve } from 'node:path';
import { fileURLToPath } from 'node:url';
import { toolchainEnv } from '../../scripts/toolchain.mjs';
import { applyRemoval, loadList, mentions, planRemoval } from './features.mjs';

const root = fileURLToPath(new URL('../../', import.meta.url));
process.chdir(root);
process.env = toolchainEnv();
const SKIP = new Set(['.git', 'node_modules', '.venv', 'build', 'work']);

function remove(args) {
  const names = args.filter((arg) => !arg.startsWith('--'));
  if (!names.length) throw new Error('Usage: pnpm run feature:remove <name>... [--dry-run]');
  const list = loadList(root);
  const plan = planRemoval(root, names, list);
  const live = plan.features.flatMap((name) => list[name].liveOnly.map((item) => `${name}: ${item}`));
  console.log(`Removing ${plan.features.join(', ')} (with every feature that requires them):\n  ${plan.paths.join('\n  ')}`);
  if (live.length) console.log(`No longer to prove live:\n  ${live.join('\n  ')}`);
  if (args.includes('--dry-run')) {
    console.log('Dry run: nothing changed. Run again without --dry-run to remove, then pnpm run check.');
    return 0;
  }
  const docs = mentions(root, plan);
  applyRemoval(root, plan);
  console.log(`Removed. Next: pnpm run check, then edit what still describes them:\n  ${docs.join('\n  ')}`);
  console.log('T2 pending: the core scenarios (qa/core-scenarios.json) on a live Studio seat.');
  return 0;
}

// One removal in a temporary copy of the checkout, where `check` (format, UI contract, strict types, Lune and Node
// tests, Rojo build) must be green.
function prove(names, keep) {
  let failed = true;
  const copy = mkdtempSync(join(tmpdir(), `starter-without-${names.length > 1 ? 'features' : names[0]}-`));
  try {
    cpSync(root, copy, { recursive: true, verbatimSymlinks: true, filter: (source) => !SKIP.has(basename(source)) });
    const result = planRemoval(copy, names);
    applyRemoval(copy, result);
    const check = spawnSync(process.execPath, ['scripts/project.mjs', 'check'], { cwd: copy, env: process.env, encoding: 'utf8' });
    const output = `${check.stdout}\n${check.stderr}`;
    if (check.status !== 0) {
      const lines = output.split('\n').filter((line) => /error|fail|✖|not ok|assert/i.test(line) && !/ℹ fail 0|✔/.test(line));
      return { names, features: result.features, ok: false, why: lines.slice(0, 12).join('\n    ') || output.slice(-1500) };
    }
    failed = false;
    return { names, features: result.features, ok: true };
  } finally {
    if (keep && failed) console.log(`    kept: ${copy}`);
    else rmSync(copy, { recursive: true, force: true });
  }
}

function removable(args) {
  const known = Object.keys(loadList(root));
  const all = args.includes('--all');
  const names = args.filter((arg) => !arg.startsWith('--'));
  const runs = all || !names.length ? [...known.map((name) => [name]), known] : [names];
  let failed = 0;
  for (const run of runs) {
    const label = run === known ? 'every feature (bare core)' : run.join(' + ');
    const result = prove(run, args.includes('--keep'));
    const extra = result.features.filter((name) => !run.some((asked) => asked.toLowerCase() === name.toLowerCase()));
    console.log(`${result.ok ? 'OK  ' : 'FAIL'} ${label}${extra.length ? ` (with ${extra.join(', ')})` : ''}${result.ok ? '' : `\n    ${result.why}`}`);
    if (!result.ok) failed += 1;
  }
  console.log(failed ? `${failed} removal(s) failed` : 'Every removal leaves check green (T2 pending: core scenarios live).');
  return failed ? 1 : 0;
}

const [command, ...args] = process.argv.slice(2).filter((arg) => arg !== '--');
try {
  if (command === 'remove') process.exitCode = remove(args);
  else if (command === 'removable') process.exitCode = removable(args);
  else {
    console.error('Usage: node tools/features/cli.mjs <remove <name>... [--dry-run] | removable [<name>...|--all]>');
    process.exitCode = 1;
  }
} catch (error) {
  console.error(error.message);
  process.exitCode = 1;
}
