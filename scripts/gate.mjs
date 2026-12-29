// `pnpm run gate` (integrator only, T3): green only when `check` passes and qa/last-run.json (written by full
// studio:test runs only) is a full green run of the current tree with no Locked screen diff, no busted perf budget
// and no Locked screen waiting for owner re-approval, under the owner-approved Theme (qa/locks.json themeHash). Ported from Steal the Speed's gate.mjs.
import { spawnSync } from 'node:child_process';
import { existsSync, readFileSync } from 'node:fs';
import { fileURLToPath } from 'node:url';
import { lockState, loadLocks, themeHash, themeProblem } from './qa-locks.mjs';
import { LAST_RUN, scenarioIds, treeHash } from './qa-tree.mjs';

// run: the last full report; hash/ids: the current tree; locks/theme: qa/locks.json and the current Theme hash.
export function gateProblems(run, { hash, ids, locks = { screens: {} }, theme = null }) {
  const problems = [];
  // The Theme is frozen even with no Locked screen: qa/locks.json themeHash is the owner-approved one.
  const drift = themeProblem(locks, theme);
  if (drift) problems.push(drift);
  const state = lockState(locks, theme);
  if (state.reapproval.length) problems.push(`owner re-approval needed: the Theme changed since ${state.reapproval.join(', ')} ${state.reapproval.length === 1 ? 'was' : 'were'} locked (validation round, then studio:test lock --round <id>)`);
  if (!run) return [...problems, `no ${LAST_RUN}: run a full pnpm run studio:test (partial runs do not write it)`];
  if (run.status !== 'pass') problems.push(`last run ${run.runId} is ${run.status}${run.failure ? `: ${run.failure}` : ''}`);
  if (!run.full) problems.push(`last run ${run.runId} was partial (--only/--affected/--update-baselines)`);
  if (!run.sync?.ok) problems.push(`last run ${run.runId} has no Studio == disk proof (sync check)`);
  if (run.treeHash !== hash) problems.push(`last run ${run.runId} tested another tree: src, assets, scenarios or qa policy changed since`);
  const scenarios = run.scenarios ?? [];
  // A device scenario has one result per profile: green only when every one passed.
  const ran = new Set(scenarios.filter((s) => s.status === 'pass' && scenarios.every((o) => o.id !== s.id || o.status === 'pass')).map((s) => s.id));
  const infra = new Set(scenarios.filter((s) => s.classification === 'infra').map((s) => s.id));
  const missing = ids.filter((id) => !ran.has(id));
  if (missing.length) problems.push(`scenarios not green in last run: ${missing.map((id) => (infra.has(id) ? `${id} (infra: asset authorization, retried)` : id)).join(', ')}`);
  const visual = scenarios.flatMap((s) => s.visual ?? []);
  const lockedDiffs = visual.filter((v) => v.locked && v.status === 'fail');
  if (lockedDiffs.length) problems.push(`Locked screen diff: ${lockedDiffs.map((v) => `${v.screen}@${v.device}${v.diff ? ` (${v.diff})` : ''}`).join(', ')}`);
  const reopened = visual.filter((v) => v.status === 'reopened');
  if (reopened.length) problems.push(`owner re-approval needed: reopened Locked screen${reopened.length === 1 ? '' : 's'} changed (${reopened.map((v) => `${v.screen}@${v.device}`).join(', ')}); validation round, then studio:test lock --round <id>`);
  const perf = scenarios.flatMap((s) => (s.failures ?? []).filter((f) => /^perf /.test(f)).map((f) => `${s.id}${s.device ? `@${s.device.profile}` : ''}: ${f}`));
  if (perf.length) problems.push(`perf budget busted: ${perf.join('; ')}`);
  const captured = new Set(visual.map((v) => v.screen));
  const unseen = Object.keys(locks.screens ?? {}).filter((screen) => !captured.has(screen));
  if (unseen.length) problems.push(`Locked screen${unseen.length === 1 ? '' : 's'} no scenario captured: ${unseen.join(', ')}`);
  return problems;
}

export function staticCheckProblems(spawn = spawnSync) {
  const result = spawn(process.execPath, ['scripts/project.mjs', 'check'], { stdio: 'inherit' });
  return result.status === 0 ? [] : [`pnpm run check failed (${result.error?.message ?? result.status ?? result.signal})`];
}

if (process.argv[1] === fileURLToPath(import.meta.url)) {
  process.chdir(fileURLToPath(new URL('../', import.meta.url)));
  const staticProblems = staticCheckProblems();
  const run = existsSync(LAST_RUN) ? JSON.parse(readFileSync(LAST_RUN, 'utf8')) : null;
  const problems = [...staticProblems, ...gateProblems(run, { hash: treeHash(), ids: scenarioIds(), locks: loadLocks(), theme: themeHash() })];
  if (problems.length) {
    console.error(`GATE FAILED\n- ${problems.join('\n- ')}`);
    process.exitCode = 1;
  } else console.log(`GATE GREEN: run ${run.runId}, ${run.scenarios.length} scenario runs, tree ${run.treeHash.slice(0, 12)}`);
}
