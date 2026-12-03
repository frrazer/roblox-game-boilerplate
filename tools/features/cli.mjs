// Starter feature removal (tools/features/features.json, docs/features.md), with the pinned toolchain on PATH.
//   node tools/features/cli.mjs remove <name>... [--dry-run]    strips features from this checkout (and their dependents)
//   node tools/features/cli.mjs removable [<name>...|--all] [--keep]  proves each removal in a temporary copy: check
//                                                                 green, core scenarios parse and name nothing removed
//                                                                 (--keep leaves a failed copy on disk to inspect)
// `--all` proves every feature alone, then all of them at once (the bare core).
import { spawnSync } from 'node:child_process';
import { cpSync, mkdtempSync, rmSync } from 'node:fs';
import { homedir, tmpdir } from 'node:os';
import { basename, delimiter, join, resolve } from 'node:path';
import { fileURLToPath } from 'node:url';
import { applyRemoval, docReminders, loadList, planRemoval, scenarioProblems } from './features.mjs';

const root = fileURLToPath(new URL('../../', import.meta.url));
process.chdir(root);
process.env.PATH = resolve(homedir(), '.rokit/bin') + delimiter + process.env.PATH;
const SKIP = new Set(['.git', 'node_modules', '.venv', 'build', 'work']);

function describe(plan, list) {
  const asked = plan.asked;
  const extra = plan.features.filter((name) => !asked.includes(name));
  console.log(`Removing ${plan.features.join(', ')}${extra.length ? ` (${extra.join(', ')} require${extra.length === 1 ? 's' : ''} what is removed)` : ''}`);
  console.log(`Delete (${plan.files.length}):`);
  for (const path of plan.files) console.log(`  ${path}`);
  console.log(`Edit (${Object.keys(plan.edits).length}):`);
  for (const path of Object.keys(plan.edits)) console.log(`  ${path}`);
  const live = plan.features.flatMap((name) => list.features[name].liveOnly.map((item) => `${name}: ${item}`));
  if (live.length) console.log(`No longer to prove live:\n${live.map((line) => `  ${line}`).join('\n')}`);
}

function plan(dir, names) {
  const list = loadList(dir);
  const result = planRemoval(dir, names, list);
  return { ...result, asked: names, list };
}

function remove(args) {
  const dry = args.includes('--dry-run');
  const names = args.filter((arg) => !arg.startsWith('--'));
  if (!names.length) throw new Error('Usage: pnpm run feature:remove <name>... [--dry-run]');
  const result = plan(root, names);
  describe(result, result.list);
  if (result.problems.length) throw new Error(`The removal list is stale, nothing changed:\n  ${result.problems.join('\n  ')}`);
  if (dry) {
    console.log('Dry run: nothing changed. Run again without --dry-run to remove, then pnpm run check.');
    return 0;
  }
  applyRemoval(root, result);
  const scenarios = scenarioProblems(root, result.features, result.list);
  for (const problem of scenarios) console.error(`core scenarios: ${problem}`);
  console.log(`Removed. Next: pnpm run check, then edit by hand:\n  ${docReminders(result.features, result.list).join('\n  ')}`);
  console.log(`T2 pending: the core scenarios (qa/core-scenarios.json) on a live Studio seat.`);
  return scenarios.length ? 1 : 0;
}

// One removal in a temporary copy of the checkout: the plan applies cleanly, the core scenarios pass the static
// check and `check` (format, UI contract, strict types, Lune and Node tests, Rojo build) is green.
function prove(names, keep) {
  let failed = true;
  const copy = mkdtempSync(join(tmpdir(), `starter-without-${names.length > 1 ? 'features' : names[0]}-`));
  try {
    cpSync(root, copy, { recursive: true, verbatimSymlinks: true, filter: (source) => !SKIP.has(basename(source)) });
    const result = plan(copy, names);
    if (result.problems.length) return { names, features: result.features, ok: false, why: result.problems.join('; ') };
    applyRemoval(copy, result);
    const scenarios = scenarioProblems(copy, result.features, result.list);
    if (scenarios.length) return { names, features: result.features, ok: false, why: scenarios.join('; ') };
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
  const list = loadList(root);
  const all = args.includes('--all');
  const names = args.filter((arg) => !arg.startsWith('--'));
  const runs = all || !names.length ? [...Object.keys(list.features).map((name) => [name]), Object.keys(list.features)] : [names];
  let failed = 0;
  for (const run of runs) {
    const label = run.length === Object.keys(list.features).length && run.length > 1 ? 'every feature (bare core)' : run.join(' + ');
    const result = prove(run, args.includes('--keep'));
    const extra = result.features.filter((name) => !run.includes(name));
    console.log(`${result.ok ? 'OK  ' : 'FAIL'} ${label}${extra.length ? ` (with ${extra.join(', ')})` : ''}${result.ok ? '' : `\n    ${result.why}`}`);
    if (!result.ok) failed += 1;
  }
  console.log(failed ? `${failed} removal(s) failed` : 'Every removal leaves check green and the core scenarios clean (T2 pending: core scenarios live).');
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
