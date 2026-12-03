// The starter's removable features (tools/features/features.json): what each one owns, how removing it edits the
// shared files, and the static checks a stripped game must still pass. Used by tools/features/cli.mjs
// (`feature:remove`, `feature:removable`) and tools/features/features.test.mjs (part of `pnpm run check`).
import { spawnSync } from 'node:child_process';
import { existsSync, readdirSync, readFileSync, rmdirSync, rmSync, statSync, writeFileSync } from 'node:fs';
import { homedir } from 'node:os';
import { delimiter, dirname, join, resolve } from 'node:path';
import { loadProfiles, parseScenario } from '../../scripts/studio-test.mjs';

export const LIST = 'tools/features/features.json';
// Every file under these roots belongs to exactly one feature or to core.
export const CLAIMED_ROOTS = ['src', 'tests', 'assets/ui', 'assets/world'];
// Marked blocks live in Luau files under these roots.
const MARKED_ROOTS = ['src', 'tests'];
const START = /^\s*-- feature: ([a-z][a-z-]*)\s*$/;
const END = /^\s*-- end feature: ([a-z][a-z-]*)\s*$/;
const BUILD_UI = 'assets/source/ui/shop/build_ui.py';
const SERVER_REGISTRY = 'src/server/Registry.luau';
const CLIENT_REGISTRY = 'src/client/Registry.luau';
const UI_CONTROLLER = 'src/client/Controllers/UIController/init.luau';
const TELEMETRY = 'src/server/Services/TelemetryService.luau';
const RUNNER = 'tests/run.luau';

const read = (root, path) => readFileSync(join(root, path), 'utf8');
const escape = (text) => text.replace(/[.*+?^${}()|[\]\\]/g, '\\$&');

export function loadList(root) {
  return JSON.parse(read(root, LIST));
}

function walk(root, dir, out = []) {
  const full = join(root, dir);
  if (!existsSync(full)) return out;
  for (const name of readdirSync(full).sort()) {
    if (name === '.DS_Store') continue;
    const path = `${dir}/${name}`;
    if (statSync(join(root, path)).isDirectory()) walk(root, path, out);
    else out.push(path);
  }
  return out;
}

const under = (path, claim) => path === claim || path.startsWith(`${claim}/`);

// The features to remove for `names`: each one and, transitively, every feature that requires one of them.
export function closure(list, names) {
  for (const name of names) if (!list.features[name]) throw new Error(`Unknown feature "${name}". Known: ${Object.keys(list.features).join(', ')}`);
  const out = new Set(names);
  let grew = true;
  while (grew) {
    grew = false;
    for (const [name, feature] of Object.entries(list.features)) {
      if (!out.has(name) && feature.requires.some((need) => out.has(need))) {
        out.add(name);
        grew = true;
      }
    }
  }
  return Object.keys(list.features).filter((name) => out.has(name));
}

// Marked blocks per file: { path: [{ feature, start, end }] } (0-based line indexes, inclusive). Throws on a block
// that is unbalanced, nested or names an unknown feature.
export function markers(root, known) {
  const found = {};
  for (const dir of MARKED_ROOTS) {
    for (const path of walk(root, dir).filter((p) => p.endsWith('.luau'))) {
      const lines = read(root, path).split('\n');
      let open = null;
      lines.forEach((line, index) => {
        const start = line.match(START);
        const end = line.match(END);
        if (start) {
          if (open) throw new Error(`${path}:${index + 1}: "-- feature: ${start[1]}" inside the open ${open.feature} block`);
          if (known && !known.includes(start[1])) throw new Error(`${path}:${index + 1}: unknown feature "${start[1]}"`);
          open = { feature: start[1], start: index };
        } else if (end) {
          if (!open || open.feature !== end[1]) throw new Error(`${path}:${index + 1}: "-- end feature: ${end[1]}" without its start`);
          (found[path] ??= []).push({ ...open, end: index });
          open = null;
        }
      });
      if (open) throw new Error(`${path}:${open.start + 1}: the ${open.feature} block never ends`);
    }
  }
  return found;
}

// The text of each marked block of `feature` in one file.
export function blockText(root, path, feature, blocks) {
  const lines = read(root, path).split('\n');
  return (blocks[path] ?? []).filter((b) => b.feature === feature).map((b) => lines.slice(b.start, b.end + 1).join('\n'));
}

// --- Removal plan ----------------------------------------------------------------------------------------------
// { features, files (to delete), edits: { path: newText }, problems: [text] }. Nothing is written.
export function planRemoval(root, names, list = loadList(root)) {
  const features = closure(list, names);
  const removed = new Set(features);
  const problems = [];
  const texts = {};
  const text = (path) => (texts[path] ??= read(root, path));
  const set = (path, value) => {
    texts[path] = value;
  };
  const files = features.flatMap((name) => list.features[name].files).filter((path) => existsSync(join(root, path)));
  for (const name of features) {
    for (const path of list.features[name].files) if (!existsSync(join(root, path))) problems.push(`${name}: listed path ${path} does not exist`);
  }
  const gone = (path) => files.some((file) => under(path, file));

  // 1. Marked blocks in every Luau file that stays.
  const blocks = markers(root, Object.keys(list.features));
  for (const [path, list_] of Object.entries(blocks)) {
    if (gone(path)) continue;
    const drop = list_.filter((b) => removed.has(b.feature));
    if (!drop.length) continue;
    const lines = text(path).split('\n');
    const keep = lines.filter((_, index) => !drop.some((b) => index >= b.start && index <= b.end));
    set(path, keep.join('\n'));
  }

  // Removes the lines matching `pattern` in `path`; `required` lines must match at least once.
  const dropLines = (path, pattern, what, required = true) => {
    if (gone(path) || !existsSync(join(root, path))) return;
    const lines = text(path).split('\n');
    const keep = lines.filter((line) => !pattern.test(line));
    if (keep.length === lines.length) {
      if (required) problems.push(`${what}: no line matching ${pattern} in ${path}`);
      return;
    }
    set(path, keep.join('\n'));
  };

  for (const name of features) {
    const feature = list.features[name];
    // 2. Registry lines (a module registered by FindFirstChild needs none).
    for (const system of feature.systems) {
      const side = system.endsWith('Controller') ? CLIENT_REGISTRY : SERVER_REGISTRY;
      const folder = system.endsWith('Controller') ? 'Controllers' : 'Services';
      const line = new RegExp(`^\\s*require\\(script\\.Parent\\.${folder}\\.${system}\\),\\s*$`);
      if (text(side).split('\n').some((l) => line.test(l))) dropLines(side, line, `${name} system ${system}`);
      else if (!text(side).includes(`FindFirstChild("${system}")`)) problems.push(`${name}: ${system} is not registered in ${side}`);
    }
    // 3. Screens: UIController's module table and the analytics allowlist.
    for (const screen of feature.screens) {
      dropLines(UI_CONTROLLER, new RegExp(`^\\s*${screen} = require\\(script\\.Screens\\.${screen}\\),\\s*$`), `${name} screen ${screen}`);
      const telemetry = text(TELEMETRY);
      const allow = telemetry.match(/local SCREENS = \{[^}]*\}/);
      if (!allow || !new RegExp(`^\\s*"${screen}",\\s*$`, 'm').test(allow[0])) problems.push(`${name}: screen ${screen} missing from SCREENS in ${TELEMETRY}`);
      else set(TELEMETRY, telemetry.replace(allow[0], allow[0].replace(new RegExp(`\\n\\t*"${screen}",[ \\t]*(?=\\n)`), '')));
    }
    // 4. Lune suites in the runner (a fixture another suite requires has no line).
    for (const id of feature.tests) dropLines(RUNNER, new RegExp(`^\\s*assert\\(require\\("\\./${escape(id)}"\\)\\)\\s*$`), `${name} test ${id}`, false);
    // 5. Extra exact edits.
    for (const edit of feature.edits ?? []) {
      if (edit.remove !== undefined) dropLines(edit.file, new RegExp(escape(edit.remove)), `${name} edit`);
      else if (!text(edit.file).includes(edit.find)) problems.push(`${name}: "${edit.find}" not found in ${edit.file}`);
      else set(edit.file, text(edit.file).split(edit.find).join(edit.replace));
    }
  }

  // 6. Component factories whose file goes.
  for (const file of files) {
    const component = file.match(/^src\/(server|client)\/Components\/(\w+)\.luau$/);
    if (!component) continue;
    const owner = component[1] === 'server' ? 'src/server/Services/ComponentService.luau' : 'src/client/Controllers/ComponentController.luau';
    dropLines(owner, new RegExp(`^\\s*require\\(script\\.Parent\\.Parent\\.Components\\.${component[2]}\\),\\s*$`), `component ${component[2]}`);
  }

  // 7. The UI layout builder writes each removed model.
  for (const file of files.filter((path) => /^assets\/(ui|world)\/.+\.model\.json$/.test(path))) {
    if (existsSync(join(root, BUILD_UI))) dropLines(BUILD_UI, new RegExp(`^write\\("${escape(file)}",`), `asset ${file}`, false);
  }

  // 8. QA lists: scenarios and the paths that map to them.
  const scenarios = new Set(features.flatMap((name) => list.features[name].scenarios));
  const core = JSON.parse(text('qa/core-scenarios.json')).ids;
  for (const id of core) if (scenarios.has(id)) problems.push(`core scenario ${id} belongs to a removed feature`);
  const affected = JSON.parse(text('qa/affected.json'));
  const allFiles = CLAIMED_ROOTS.flatMap((dir) => walk(root, dir));
  const globMatches = (pattern, path) => {
    const body = pattern.split('**').map((part) => part.split('*').map(escape).join('[^/]*')).join('.*');
    return new RegExp(`^${body}$`).test(path);
  };
  const map = affected.map
    .map((entry) => ({
      ...entry,
      paths: entry.paths.filter((pattern) => {
        const matches = allFiles.filter((path) => globMatches(pattern, path));
        return matches.length === 0 ? !gone(pattern.replace(/\/\*\*$/, '')) : !matches.every((path) => gone(path));
      }),
      scenarios: entry.scenarios.filter((id) => !scenarios.has(id)),
    }))
    .filter((entry) => entry.paths.length && entry.scenarios.length);
  if (JSON.stringify(map) !== JSON.stringify(affected.map)) set('qa/affected.json', `${JSON.stringify({ ...affected, map }, null, 2)}\n`);
  const budget = JSON.parse(text('qa/perf-budget.json'));
  const kept = Object.fromEntries(Object.entries(budget.scenarios).filter(([id]) => !scenarios.has(id)));
  if (Object.keys(kept).length !== Object.keys(budget.scenarios).length) set('qa/perf-budget.json', `${JSON.stringify({ ...budget, scenarios: kept }, null, 2)}\n`);

  // 9. package.json scripts.
  const scripts = features.flatMap((name) => list.features[name].scripts ?? []);
  if (scripts.length) {
    const pkg = JSON.parse(text('package.json'));
    for (const script of scripts) {
      if (!(script in pkg.scripts)) problems.push(`script ${script} not in package.json`);
      delete pkg.scripts[script];
    }
    set('package.json', `${JSON.stringify(pkg, null, 2)}\n`);
  }

  // 10. The list itself forgets the removed features.
  const next = { ...list, features: Object.fromEntries(Object.entries(list.features).filter(([name]) => !removed.has(name))) };
  set(LIST, `${JSON.stringify(next, null, 2)}\n`);

  const edits = Object.fromEntries(Object.entries(texts).filter(([path, value]) => !gone(path) && value !== read(root, path)));
  return { features, files, edits, problems };
}

// Writes a plan: deletes its files (and folders left empty), writes its edits, formats the edited Luau.
export function applyRemoval(root, plan) {
  for (const path of plan.files) {
    rmSync(join(root, path), { recursive: true, force: true });
    let dir = dirname(join(root, path));
    while (resolve(dir) !== resolve(root) && existsSync(dir) && readdirSync(dir).length === 0) {
      rmdirSync(dir);
      dir = dirname(dir);
    }
  }
  for (const [path, value] of Object.entries(plan.edits)) writeFileSync(join(root, path), value);
  const luau = Object.keys(plan.edits).filter((path) => path.endsWith('.luau'));
  if (luau.length) {
    const env = { ...process.env, PATH: resolve(homedir(), '.rokit/bin') + delimiter + process.env.PATH };
    const result = spawnSync('stylua', luau, { cwd: root, env, encoding: 'utf8' });
    if (result.error || result.status !== 0) throw new Error(`stylua failed: ${result.error?.message ?? result.stderr}`);
  }
}

// --- Static checks ---------------------------------------------------------------------------------------------

// Files no feature or core claims, claimed twice, or listed paths that do not exist.
export function claimProblems(root, list = loadList(root)) {
  const owners = [['core', list.core.files], ...Object.entries(list.features).map(([name, f]) => [name, f.files])];
  const problems = [];
  const claims = owners.flatMap(([owner, paths]) => paths.map((path) => ({ owner, path })));
  for (const { owner, path } of claims) if (!existsSync(join(root, path))) problems.push(`${owner}: ${path} does not exist`);
  for (const a of claims) {
    for (const b of claims) if (a !== b && under(a.path, b.path)) problems.push(`${a.path} (${a.owner}) is also claimed by ${b.owner} (${b.path})`);
  }
  for (const path of CLAIMED_ROOTS.flatMap((dir) => walk(root, dir))) {
    if (!claims.some((claim) => under(path, claim.path))) problems.push(`${path} belongs to no feature and not to core (${LIST})`);
  }
  return problems;
}

// Each listed packet, PlayerData field and GameConfig entry sits in that feature's own block, and each block's
// packets, fields and entries are listed; systems, screens, tests and scenarios match the feature's files.
export function consistencyProblems(root, list = loadList(root)) {
  const problems = [];
  const names = Object.keys(list.features);
  let blocks;
  try {
    blocks = markers(root, names);
  } catch (error) {
    return [error.message];
  }
  const declared = (path, feature, pattern) =>
    blockText(root, path, feature, blocks).flatMap((block) => [...block.matchAll(pattern)].map((m) => m[1]));
  const outside = (path, pattern) => {
    const lines = read(root, path).split('\n');
    return lines.filter((_, i) => !(blocks[path] ?? []).some((b) => i >= b.start && i <= b.end)).flatMap((line) => [...line.matchAll(pattern)].map((m) => m[1]));
  };
  const PACKET = /^\t(\w+) = Packet\(/gm;
  const FIELD = /^\t(\w+): /gm;
  const CONFIG = /^\t(\w+) = /gm;
  for (const [name, feature] of Object.entries(list.features)) {
    for (const need of feature.requires) if (!list.features[need]) problems.push(`${name} requires unknown feature ${need}`);
    if (feature.requires.includes(name)) problems.push(`${name} requires itself`);
    const same = (what, listed, found) => {
      const a = [...new Set(listed)].sort().join(',');
      const b = [...new Set(found)].sort().join(',');
      if (a !== b) problems.push(`${name} ${what}: listed [${a}], found [${b}]`);
    };
    same('packets', feature.packets, declared('src/shared/Packets.luau', name, PACKET));
    same('data', feature.data, declared('src/server/Data/PlayerData.luau', name, FIELD));
    same('GameConfig entries', feature.config.filter((c) => c.startsWith('GameConfig.')).map((c) => c.slice(11)), declared('src/shared/Config/GameConfig.luau', name, CONFIG));
    for (const config of feature.config.filter((c) => !c.startsWith('GameConfig.'))) if (!feature.files.some((f) => under(config, f))) problems.push(`${name} config ${config} is not one of its files`);
    const systemFiles = feature.files
      .map((f) => f.match(/^src\/server\/Services\/(\w+)(?:\.luau|\/init\.luau)?$/)?.[1] ?? f.match(/^src\/client\/Controllers\/(\w+Controller)\.luau$/)?.[1])
      .filter(Boolean)
      .filter((system) => /(Service|Controller)$/.test(system));
    same('systems', feature.systems, systemFiles);
    same('screens', feature.screens, feature.files.map((f) => f.match(/^src\/client\/Controllers\/UIController\/Screens\/(\w+)\.luau$/)?.[1]).filter(Boolean));
    same('tests', feature.tests, feature.files.map((f) => f.match(/^tests\/([\w-]+)\.luau$/)?.[1]).filter(Boolean));
    same('scenarios', feature.scenarios, feature.files.map((f) => f.match(/^tests\/e2e\/([\w-]+)\.luau$/)?.[1]).filter(Boolean));
    if (feature.doc && !feature.files.includes(feature.doc)) problems.push(`${name} doc ${feature.doc} is not one of its files`);
  }
  // Everything outside a block is core's; a core packet or field is never listed by a feature.
  const listed = (key) => Object.values(list.features).flatMap((f) => f[key]);
  for (const packet of outside('src/shared/Packets.luau', PACKET)) if (listed('packets').includes(packet)) problems.push(`packet ${packet} is listed by a feature but sits outside its block`);
  const coreFields = outside('src/server/Data/PlayerData.luau', FIELD);
  for (const field of coreFields) if (listed('data').includes(field)) problems.push(`PlayerData.${field} is listed by a feature but sits outside its block`);
  return problems;
}

// The boot-time dependency check of src/shared/Lifecycle.luau, offline: every system a system calls is in its
// Dependencies or Optional, every dependency is registered before it, and every optional one registered is too.
export function systemProblems(root) {
  const problems = [];
  for (const [registry, folder] of [[SERVER_REGISTRY, 'src/server/Services'], [CLIENT_REGISTRY, 'src/client/Controllers']]) {
    const source = read(root, registry);
    const order = [...source.matchAll(/require\(script\.Parent\.(?:Services|Controllers)\.(\w+)\)/g)].map((m) => m[1]);
    for (const [, name] of source.matchAll(/FindFirstChild\("(\w+)"\)/g)) {
      if (existsSync(join(root, folder, `${name}.luau`)) || existsSync(join(root, folder, name, 'init.luau'))) order.push(name);
    }
    order.forEach((name, index) => {
      const file = [`${folder}/${name}.luau`, `${folder}/${name}/init.luau`].find((path) => existsSync(join(root, path)));
      if (!file) return problems.push(`${registry}: ${name} has no file`);
      const dir = file.endsWith('/init.luau') ? dirname(file) : null;
      const sources = [file, ...(dir ? walk(root, dir).filter((p) => p.endsWith('.luau') && p !== file) : [])];
      if (name === 'ComponentService') sources.push(...walk(root, 'src/server/Components'));
      if (name === 'ComponentController') sources.push(...walk(root, 'src/client/Components'));
      const head = read(root, file);
      const list = (key) => {
        const match = head.match(new RegExp(`\\b${key}\\s*=\\s*\\{([^}]*)\\}`));
        return match ? [...match[1].matchAll(/"(\w+)"/g)].map((m) => m[1]) : [];
      };
      const dependencies = list('Dependencies');
      const optional = list('Optional');
      for (const dependency of dependencies) {
        const at = order.indexOf(dependency);
        if (at === -1) problems.push(`${name} depends on ${dependency}, which is not registered`);
        else if (at > index) problems.push(`${name} depends on ${dependency}, registered after it`);
      }
      for (const other of optional) {
        const at = order.indexOf(other);
        if (at > index) problems.push(`${name} optionally uses ${other}, registered after it`);
      }
      const used = new Set(sources.flatMap((path) => [...read(root, path).matchAll(/(?:services|registry|controllers|Controllers)\.([A-Z]\w*(?:Service|Controller))\b/g)].map((m) => m[1])));
      for (const other of used) {
        if (other !== name && !dependencies.includes(other) && !optional.includes(other)) problems.push(`${name} calls ${other} without listing it in Dependencies or Optional`);
      }
    });
  }
  return problems;
}

// The core scenarios still exist, parse, and name nothing a removed feature owned (static: no Studio).
export function scenarioProblems(root, removedFeatures, list) {
  const problems = [];
  const profiles = loadProfiles(JSON.parse(read(root, 'qa/devices.json')));
  const gone = removedFeatures.map((name) => list.features[name]);
  const words = gone.flatMap((f) => [...f.systems, ...f.packets.map((p) => `Packets.${p}`)]);
  const quoted = gone.flatMap((f) => [...f.screens, ...f.config.filter((c) => !c.startsWith('GameConfig.')).map((c) => c.match(/(\w+)\.luau$/)?.[1])]).filter(Boolean);
  for (const id of JSON.parse(read(root, 'qa/core-scenarios.json')).ids) {
    const path = `tests/e2e/${id}.luau`;
    if (!existsSync(join(root, path))) {
      problems.push(`core scenario ${id} has no file`);
      continue;
    }
    const text = read(root, path);
    try {
      parseScenario(id, text, profiles);
    } catch (error) {
      problems.push(`core scenario ${id} does not parse: ${error.message}`);
    }
    const code = text.split('\n').map((line) => line.replace(/--.*$/, '')).join('\n');
    for (const word of words) if (new RegExp(`\\b${escape(word)}\\b`).test(code)) problems.push(`core scenario ${id} names ${word}, which was removed`);
    for (const name of quoted) if (code.includes(`"${name}"`)) problems.push(`core scenario ${id} names "${name}", which was removed`);
  }
  return problems;
}

// The catalog docs that still describe a removed feature (edited by hand after a removal).
export function docReminders(removedFeatures, list) {
  return removedFeatures.map((name) => `${name}: its sections in docs/features.md and its rows in docs/architecture.md (Example features)${list.features[name].notes ? `; ${list.features[name].notes}` : ''}`);
}
