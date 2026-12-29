// Scenario discovery and the content hash of everything a Studio run proves: every Rojo-mapped path plus the
// runner, scenarios, console policy, references, Locked screens and perf budget. `pnpm run studio:test` writes it
// into each report; `pnpm run gate` compares it with the current tree.
import { createHash } from 'node:crypto';
import { existsSync, readdirSync, readFileSync, statSync } from 'node:fs';
import { join } from 'node:path';

// The gate's evidence: the report of the last full studio:test run (partial runs never write it).
export const LAST_RUN = 'qa/last-run.json';

// Include the policy and every runner: changing the judge invalidates evidence.
export const QA_PATHS = ['scripts', 'package.json', 'default.project.json', 'tests/e2e', 'qa/console-allow.json', 'qa/devices.json', 'qa/baselines', 'qa/locks.json', 'qa/perf-budget.json'];

export function mappedPaths(project = JSON.parse(readFileSync('default.project.json', 'utf8'))) {
  const paths = [];
  const walk = (node) => {
    if (!node || typeof node !== 'object') return;
    if (typeof node.$path === 'string') paths.push(node.$path);
    for (const [key, child] of Object.entries(node)) if (!key.startsWith('$')) walk(child);
  };
  walk(project.tree);
  return paths;
}

function files(path, out) {
  if (!existsSync(path)) return;
  if (statSync(path).isDirectory()) {
    for (const name of readdirSync(path).sort()) if (name !== '.DS_Store') files(join(path, name), out);
  } else out.push(path);
}

export function treeHash() {
  const list = [];
  for (const path of [...mappedPaths(), ...QA_PATHS]) files(path, list);
  const hash = createHash('sha256');
  for (const file of [...new Set(list)].sort()) hash.update(file).update('\0').update(readFileSync(file)).update('\0');
  return hash.digest('hex');
}

// Scenario id -> file: the core's tests/e2e/<id>.luau and each feature's tests/e2e/<Feature>/<id>.luau, except helpers
// (leading underscore).
export function scenarioFiles(dir = 'tests/e2e') {
  const out = {};
  for (const path of readdirSync(dir, { recursive: true }).map((name) => name.replaceAll('\\', '/')).sort()) {
    const id = path.split('/').at(-1).slice(0, -5);
    if (!path.endsWith('.luau') || id.startsWith('_')) continue;
    if (out[id]) throw new Error(`Two scenarios are named ${id}: ${out[id]} and ${dir}/${path}`);
    out[id] = `${dir}/${path}`;
  }
  return out;
}
export const scenarioIds = (dir) => Object.keys(scenarioFiles(dir)).sort();
