// A feature is the set of folders named after it (docs/architecture.md, Features). Deleting them is the removal: the
// game finds features by folder, so no registry, menu or data template names one. tools/features/features.json only
// adds what a folder cannot say: what it requires, the files it owns elsewhere, what only a live game proves.
import { spawnSync } from 'node:child_process';
import { existsSync, readdirSync, readFileSync, rmSync, statSync, writeFileSync } from 'node:fs';
import { basename, join } from 'node:path';

export const LIST = 'tools/features/features.json';
export const ROOTS = ['src/shared/Features', 'src/server/Features', 'src/client/Features', 'tests/Features', 'tests/e2e'];

// The systems that hand the registry to components call what those components call.
const COMPONENTS = { ComponentService: ['src/server/Components'], ComponentController: ['src/client/Components'] };

const read = (root, path) => readFileSync(join(root, path), 'utf8');
export const loadList = (root) => JSON.parse(read(root, LIST)).features;

function walk(root, path) {
  const full = join(root, path);
  if (!existsSync(full)) return [];
  if (!statSync(full).isDirectory()) return [path];
  return readdirSync(full).sort().flatMap((name) => walk(root, `${path}/${name}`));
}
const subfolders = (root, path) => (existsSync(join(root, path)) ? readdirSync(join(root, path), { withFileTypes: true }).filter((d) => d.isDirectory()).map((d) => d.name) : []);

export const folders = (root, name) => ROOTS.map((dir) => `${dir}/${name}`).filter((path) => existsSync(join(root, path)));

// The asked features (any case) and every feature that requires one of them, directly or not.
export function closure(list, names) {
  const gone = new Set(names.map((asked) => {
    const name = Object.keys(list).find((key) => key.toLowerCase() === asked.toLowerCase());
    if (!name) throw new Error(`Unknown feature "${asked}". Known: ${Object.keys(list).join(', ')}`);
    return name;
  }));
  for (let size = -1; size !== gone.size; ) {
    size = gone.size;
    for (const [name, feature] of Object.entries(list)) if (feature.requires.some((need) => gone.has(need))) gone.add(name);
  }
  return [...gone].sort();
}

export function planRemoval(root, names, list = loadList(root)) {
  const features = closure(list, names);
  return { features, paths: features.flatMap((name) => [...folders(root, name), ...(list[name].files ?? [])]) };
}

export function applyRemoval(root, plan) {
  const json = JSON.parse(read(root, LIST));
  const pkg = JSON.parse(read(root, 'package.json'));
  for (const name of plan.features) {
    for (const script of json.features[name].scripts ?? []) delete pkg.scripts[script];
    delete json.features[name];
  }
  for (const path of plan.paths) rmSync(join(root, path), { recursive: true, force: true });
  writeFileSync(join(root, LIST), `${JSON.stringify(json, null, 2)}\n`);
  writeFileSync(join(root, 'package.json'), `${JSON.stringify(pkg, null, 2)}\n`);
}

// --- Static checks (features.test.mjs): what keeps every removal, and every reuse, possible ------------------------

// Folders and list agree, and what the list names exists.
export function listProblems(root, list = loadList(root)) {
  const problems = [];
  for (const dir of ROOTS) {
    for (const name of subfolders(root, dir)) if (!list[name]) problems.push(`${dir}/${name}: no "${name}" entry in ${LIST}`);
  }
  for (const [name, feature] of Object.entries(list)) {
    if (!folders(root, name).length) problems.push(`${name}: listed in ${LIST} but has no folder`);
    for (const path of feature.files ?? []) if (!existsSync(join(root, path))) problems.push(`${name}: ${path} does not exist`);
    for (const need of feature.requires) if (!list[need]) problems.push(`${name} requires unknown feature ${need}`);
  }
  return problems;
}

const stripComments = (text) => text.replace(/--\[(=*)\[[\s\S]*?\]\1\]/g, '').replace(/--.*$/gm, '');

// The core never names a feature; a feature names only itself and what it (transitively) requires.
export function reachProblems(root, list = loadList(root)) {
  const problems = [];
  const allowed = (name, seen = new Set()) => {
    if (!seen.has(name)) {
      seen.add(name);
      (list[name]?.requires ?? []).forEach((need) => allowed(need, seen));
    }
    return seen;
  };
  for (const path of ['src', 'tests'].flatMap((dir) => walk(root, dir)).filter((p) => p.endsWith('.luau'))) {
    const owner = ROOTS.map((dir) => (path.startsWith(`${dir}/`) ? path.slice(dir.length + 1).split('/') : [])).find((parts) => parts.length > 1)?.[0];
    const may = owner ? allowed(owner) : new Set();
    for (const [, name] of stripComments(read(root, path)).matchAll(/\bFeatures[./](\w+)/g)) {
      if (list[name] && !may.has(name)) problems.push(`${path} uses ${name}: ${owner ? `add it to ${owner}.requires in ${LIST}` : 'the core cannot depend on a feature'}`);
    }
  }
  return problems;
}

// Every system a system calls is in its Dependencies or Optional; a dependency is in the core or in a required feature.
// The other files of a feature (commands, pages, products, components) call those too, or what a system of it lists as
// Optional.
export function systemProblems(root, list = loadList(root)) {
  const problems = [];
  const systems = new Map();
  const calls = (path) => [...stripComments(read(root, path)).matchAll(/(?:services|Services|registry|controllers|Controllers)\.([A-Z]\w*(?:Service|Controller))\b/g)].map((m) => m[1]);
  const folderOf = (path) => (path.endsWith('/init.luau') ? path.slice(0, -'/init.luau'.length) : null);
  for (const path of walk(root, 'src').filter((p) => /\/(\w+(?:Service|Controller))(\/init)?\.luau$/.test(p))) {
    const folder = folderOf(path);
    const name = basename(folder ?? path, '.luau');
    const feature = path.match(/\/Features\/(\w+)\//)?.[1] ?? null;
    const head = read(root, path);
    if (!new RegExp(`Name = "${name}"`).test(head)) continue;
    const names = (key) => [...(head.match(new RegExp(`\\b${key}\\s*=\\s*\\{([^}]*)\\}`))?.[1] ?? '').matchAll(/"(\w+)"/g)].map((m) => m[1]);
    systems.set(name, { feature, dependencies: names('Dependencies'), optional: names('Optional'), files: [...(folder ? walk(root, folder) : [path]), ...(COMPONENTS[name] ?? []).flatMap((dir) => walk(root, dir))] });
  }
  for (const [name, { feature, dependencies, optional, files }] of systems) {
    for (const need of dependencies) {
      const target = systems.get(need);
      if (!target) problems.push(`${name} depends on ${need}, which does not exist`);
      else if (target.feature && target.feature !== feature && !closure(list, [target.feature]).includes(feature)) problems.push(`${name} depends on ${need}, of the feature ${target.feature} it does not require`);
    }
    const used = new Set(files.flatMap(calls));
    for (const other of used) {
      if (other !== name && !dependencies.includes(other) && !optional.includes(other)) problems.push(`${name} calls ${other} without listing it in Dependencies or Optional`);
    }
  }
  const owned = new Set([...systems.values()].flatMap(({ files }) => files));
  for (const path of ['src/server/Features', 'src/client/Features'].flatMap((dir) => walk(root, dir)).filter((p) => p.endsWith('.luau') && !owned.has(p))) {
    const feature = path.split('/')[3];
    const optional = [...systems.values()].filter((system) => system.feature === feature).flatMap((system) => system.optional);
    for (const other of calls(path)) {
      const target = systems.get(other);
      if (!target) problems.push(`${path} calls ${other}, which does not exist`);
      else if (target.feature && target.feature !== feature && !optional.includes(other) && !closure(list, [target.feature]).includes(feature)) problems.push(`${path} calls ${other}, of the feature ${target.feature} that ${feature} does not require`);
    }
  }
  return problems;
}

// The files outside the feature folders that still name a removed feature's own files (to edit by hand: docs, skills).
export function mentions(root, plan) {
  const words = plan.features.map((name) => `Features/${name}/`);
  const out = spawnSync('git', ['grep', '-lF', ...words.flatMap((word) => ['-e', word]), '--', 'docs', '.agents', 'README.md', 'AGENTS.md', 'qa'], { cwd: root, encoding: 'utf8' });
  return out.stdout.split('\n').filter(Boolean);
}
