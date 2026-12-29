// `studio:test --affected [ref]`: the core scenarios (qa/core-scenarios.json) plus the scenarios the diff since
// the merge-base with ref touches, mapped through qa/affected.json. Ported from Steal the Speed's affected.mjs.
// Fail safe: when unsure, select more (every scenario), never less. See docs/testing.md.
import { spawnSync } from 'node:child_process';
import { readFileSync } from 'node:fs';
import { scenarioFiles } from './qa-tree.mjs';

// `src/client/UI/**`, `Screens/*.luau`: `**` any depth, `*` one segment. A pattern without a slash matches a
// basename anywhere. Matched against the repo-relative path.
export function globMatches(pattern, path) {
  const escape = (s) => s.replace(/[.+^${}()|[\]\\?]/g, '\\$&');
  const body = pattern.split('**').map((part) => part.split('*').map(escape).join('[^/]*')).join('.*');
  return new RegExp(pattern.includes('/') ? `^${body}$` : `(^|/)${body}$`).test(path);
}

// Files that change what every scenario runs on (kit and Theme, harness, runner, policy, build mapping).
export const ALL_PATTERNS = [
  [/^src\/client\/UI\//, 'shared UI kit or Theme (src/client/UI/**)'],
  [/^tests\/e2e\/_/, 'e2e harness (tests/e2e/_*)'],
  [/^scripts\/(studio-test|studio-seat|qa-[\w-]+)\.mjs$/, 'QA runner'],
  [/^qa\/(console-allow|perf-budget|devices|locks)\.json$/, 'QA policy'],
  [/^(default\.project\.json|package\.json|wally\.toml|wally\.lock|places\.json)$/, 'build mapping'],
  [/^(Packages|ServerPackages|vendor)\//, 'vendored packages'],
];

// Paths the engine never runs: changing them selects nothing beyond the core.
const IGNORED = /^(docs|tickets|assets\/source|tools|\.agents|\.claude|\.github|\.githooks|licenses)\/|^tests\/(?!e2e\/)|^qa\/rounds\/|^qa\/(affected|core-scenarios)\.json$|^scripts\/|^\.gitignore$|\.md$/;

// changed: repo-relative paths. map: qa/affected.json `map` ([{ paths: [glob], scenarios: [id] }]).
// captures: { id: [capture names] }, to map a reference qa/baselines/<screen>-<device>.png to its scenarios.
export function selectAffected({ changed, map, scenarioIds, captures = {}, files = {} }) {
  const known = new Set(scenarioIds);
  const reasons = new Map();
  const add = (id, why) => {
    if (!reasons.has(id)) reasons.set(id, []);
    if (!reasons.get(id).includes(why)) reasons.get(id).push(why);
  };
  const allReasons = [];
  const ignored = [];
  const failSafe = (why) => !allReasons.includes(why) && allReasons.push(why);
  for (const path of changed) {
    const scenario = path.match(/^tests\/e2e\/(?:[^/]+\/)?([^/_][^/]*)\.luau$/);
    if (scenario) {
      if (known.has(scenario[1])) add(scenario[1], `scenario file changed: ${path}`);
      continue;
    }
    const all = ALL_PATTERNS.find(([re]) => re.test(path));
    if (all) {
      failSafe(`${all[1]}: ${path}`);
      continue;
    }
    const baseline = path.match(/^qa\/baselines\/(.+)\.png$/);
    if (baseline) {
      const owners = scenarioIds.filter((id) => (captures[id] ?? []).some((name) => baseline[1].startsWith(`${name}-`)));
      if (owners.length) for (const id of owners) add(id, `reference changed: ${path}`);
      else failSafe(`reference no scenario captures: ${path}`);
      continue;
    }
    if (IGNORED.test(path)) {
      ignored.push(path);
      continue;
    }
    const own = featureScenarios(path, files);
    if (own) {
      for (const id of own) add(id, `${path} (its feature)`);
      continue;
    }
    const entries = map.filter((entry) => entry.paths.some((pattern) => globMatches(pattern, path)));
    const ids = entries.flatMap((entry) => entry.scenarios).filter((id) => known.has(id));
    if (!ids.length) {
      failSafe(`${entries.length ? 'only missing scenarios cover' : 'qa/affected.json maps nothing to'} ${path} (fail safe: every scenario)`);
      continue;
    }
    for (const id of ids) add(id, `${path} (qa/affected.json)`);
  }
  if (allReasons.length) for (const id of scenarioIds) add(id, allReasons[0]);
  return { all: allReasons.length > 0, allReasons, ids: [...reasons.keys()].sort(), reasons: Object.fromEntries(reasons), ignored };
}

// The common base: always part of an --affected selection.
export function coreIds(ids, file = 'qa/core-scenarios.json') {
  const core = JSON.parse(readFileSync(file, 'utf8')).ids;
  const missing = core.filter((id) => !ids.includes(id));
  if (missing.length) throw new Error(`${file} names missing scenarios: ${missing.join(', ')}`);
  return core;
}

export function withCore(touched, core) {
  const reasons = { ...touched.reasons };
  for (const id of core) reasons[id] = [...(reasons[id] ?? []), 'core (qa/core-scenarios.json)'];
  return { ...touched, ids: [...new Set([...core, ...touched.ids])].sort(), reasons };
}

// --- thin git/fs helpers
const git = (...args) => {
  const out = spawnSync('git', args, { encoding: 'utf8' });
  if (out.status !== 0) throw new Error(`git ${args.join(' ')}: ${out.stderr.trim()}`);
  return out.stdout.trim();
};

// Committed, staged, unstaged and untracked changes since the merge-base with ref.
export function changedPaths(ref) {
  const base = git('merge-base', ref, 'HEAD');
  const lines = [...git('diff', '--name-only', '--no-renames', base).split('\n'), ...git('ls-files', '--others', '--exclude-standard').split('\n')];
  return { base, changed: [...new Set(lines.filter(Boolean))].sort() };
}

export function captureMap(ids, files = scenarioFiles()) {
  return Object.fromEntries(ids.map((id) => [id, [...readFileSync(files[id], 'utf8').matchAll(/^--@ capture (\S+)/gm)].map((m) => m[1])]));
}

// A feature's files (its own e2e _harness.luau included) select the scenarios of its folder (tests/e2e/<Feature>/); one without a folder has nothing to see
// on screen and selects the core only.
export function featureScenarios(path, files) {
  const feature = path.match(/^(?:src\/(?:shared|server|client)\/Features|tests\/e2e)\/([^/]+)\//)?.[1];
  return feature && Object.keys(files).filter((id) => files[id].startsWith(`tests/e2e/${feature}/`));
}

export function loadMap(file = 'qa/affected.json') {
  const json = JSON.parse(readFileSync(file, 'utf8'));
  for (const entry of json.map ?? []) if (!Array.isArray(entry.paths) || !Array.isArray(entry.scenarios)) throw new Error(`${file}: every map entry needs paths and scenarios arrays`);
  return json;
}

// The plan the CLI prints and runs; never touches Studio.
export function planAffected(ref, ids) {
  const config = loadMap();
  const target = ref ?? config.base;
  const { base, changed } = changedPaths(target);
  const touched = selectAffected({ changed, map: config.map, scenarioIds: ids, captures: captureMap(ids), files: scenarioFiles() });
  const core = coreIds(ids);
  const selection = withCore(touched, core);
  const lines = [`affected since ${base.slice(0, 9)} (${target}): ${changed.length} changed file(s), ${selection.ids.length}/${ids.length} scenario(s)`];
  if (selection.all) for (const why of selection.allReasons.slice(0, 6)) lines.push(`  ALL: ${why}`);
  else for (const id of selection.ids) lines.push(`  ${id}: ${selection.reasons[id].slice(0, 3).join('; ')}${selection.reasons[id].length > 3 ? '; ...' : ''}`);
  if (!touched.ids.length) lines.push(`  core only (${core.length}): no engine-visible change`);
  lines.push(`  ignored (not engine-visible): ${selection.ignored.length}`);
  return { ...selection, lines };
}
