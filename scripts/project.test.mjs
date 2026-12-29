import { test } from 'node:test';
import assert from 'node:assert/strict';
import { spawnSync } from 'node:child_process';
import { readFileSync, readdirSync, existsSync, realpathSync, statSync } from 'node:fs';
import { resolve } from 'node:path';
import { releaseBlocker } from '../tools/validation/release.mjs';

test('unknown commands fail rather than silently succeeding', () => {
  const result = spawnSync(process.execPath, ['scripts/project.mjs', 'invalid'], { encoding: 'utf8' });
  assert.equal(result.status, 1);
  assert.match(result.stderr, /Unknown command/);
});
test('Claude and Codex discover the same local skill pack', () => {
  assert.equal(realpathSync('.claude/skills'), realpathSync('.agents/skills'));
  for (const name of readdirSync('.agents/skills')) {
    const text = readFileSync(`.agents/skills/${name}/SKILL.md`, 'utf8');
    assert.match(text, new RegExp(`^---\\r?\\nname: ${name}\\r?\\n`));
    assert.match(text, /\ndescription: .+/);
  }
});
// A wrong path only fails in Studio, where it stops the whole boot: `ReplicatedStorage.<path>` must exist on disk.
test('every ReplicatedStorage path written in src exists', () => {
  const mapped = Object.keys(JSON.parse(readFileSync('default.project.json', 'utf8')).tree.ReplicatedStorage);
  const exists = (parts) => ['', '.luau', '.model.json'].some((end) => existsSync(`src/shared/${parts.join('/')}${end}`));
  const wrong = [];
  for (const name of readdirSync('src', { recursive: true }).filter((file) => file.endsWith('.luau'))) {
    const source = readFileSync(`src/${name}`, 'utf8').replace(/--.*$/gm, '');
    for (const [path] of source.matchAll(/\bReplicatedStorage(\.[A-Z]\w*)+/g)) {
      const parts = path.split('.').slice(1);
      if (!mapped.includes(parts[0]) && !exists(parts)) wrong.push(`${name}: ${path}`);
    }
  }
  assert.deepEqual(wrong, []);
});
test('every Rojo source path exists', () => {
  const project = JSON.parse(readFileSync('default.project.json', 'utf8'));
  function walk(value) {
    if (!value || typeof value !== 'object') return;
    if (value.$path) assert.ok(existsSync(resolve(value.$path)), value.$path);
    Object.values(value).forEach(walk);
  }
  walk(project.tree);
});
test('publish refuses before any network call when misconfigured', () => {
  const run = (...args) => spawnSync(process.execPath, ['scripts/project.mjs', 'publish', ...args], { encoding: 'utf8', env: { ...process.env, ROBLOX_API_KEY: '' } });
  assert.match(run().stderr, /Usage/);
  assert.match(run('staging').stderr, /Usage/);
  const places = JSON.parse(readFileSync('places.json', 'utf8'));
  const blocker = releaseBlocker(process.cwd());
  for (const target of Object.keys(places)) {
    const ready = places[target].universeId && places[target].placeId;
    const result = run(target);
    assert.equal(result.status, 1);
    assert.match(result.stderr, target === 'prod' ? /confirm-prod/ : ready ? /ROBLOX_API_KEY/ : /places\.json/);
  }
  // Prod with --confirm-prod still stops on the owner's release checklist before places, key or network.
  const prod = run('prod', '--confirm-prod');
  assert.equal(prod.status, 1);
  assert.match(prod.stderr, blocker ? /Release blocked by the owner checklist/ : places.prod.universeId && places.prod.placeId ? /ROBLOX_API_KEY/ : /places\.json/);
});
test('world models place parts with CFrame, because Rojo ignores a Vector3 Position', () => {
  function walk(node, file) {
    const position = node.Properties?.Position;
    assert.ok(!Array.isArray(position), `${file}: ${node.Name ?? node.ClassName} uses Position; use "CFrame": { "CFrame": { "position": [...], "orientation": [...] } }`);
    (node.Children ?? []).forEach((child) => walk(child, file));
  }
  for (const name of readdirSync('assets/world').filter((f) => f.endsWith('.model.json'))) {
    walk(JSON.parse(readFileSync(`assets/world/${name}`, 'utf8')), name);
  }
});
test('models write attributes with the lowercase key Rojo reads', () => {
  // Rojo silently drops a capitalised "Attributes" key in .model.json files.
  function walk(node, file) {
    assert.ok(!('Attributes' in node), `${file}: ${node.Name ?? node.ClassName} uses "Attributes"; Rojo only reads "attributes"`);
    (node.Children ?? []).forEach((child) => walk(child, file));
  }
  for (const name of readdirSync('assets/world').filter((f) => f.endsWith('.model.json'))) {
    walk(JSON.parse(readFileSync(`assets/world/${name}`, 'utf8')), name);
  }
});
test('every UI image id comes from an art kit id map', () => {
  const known = new Set();
  for (const kit of readdirSync('assets/source/ui', { withFileTypes: true }).filter((d) => d.isDirectory())) {
    const map = `assets/source/ui/${kit.name}/roblox-ids.json`;
    if (existsSync(map)) Object.values(JSON.parse(readFileSync(map, 'utf8'))).forEach((id) => known.add(id));
  }
  const files = [
    'src/client/UI/Theme.luau', 'src/first/LoadingImages.luau',
    // Gone with its feature when a game drops it.
    ...['assets/world/Leaderboard.model.json'].filter((file) => existsSync(file)),
  ];
  for (const file of files) {
    for (const id of readFileSync(file, 'utf8').match(/rbxassetid:\/\/\d+/g) ?? []) {
      assert.ok(known.has(id), `${file} uses ${id}, which no assets/source/ui/*/roblox-ids.json records`);
    }
  }
});
test('the pre-commit hook runs the full check', () => {
  assert.ok(statSync('.githooks/pre-commit').mode & 0o111, 'pre-commit must be executable');
  assert.match(readFileSync('.githooks/pre-commit', 'utf8'), /scripts\/project\.mjs check/);
});
test('check runs the UI contract scan, and a kit violation fails it', () => {
  const source = readFileSync('scripts/project.mjs', 'utf8');
  const check = source.slice(source.indexOf("case 'check':"), source.indexOf('break;', source.indexOf("case 'check':")));
  assert.match(check, /uiCheck\(\)/);
  assert.match(source, /'scripts\/ui-scan\.mjs'/);
  const scan = spawnSync(process.execPath, ['scripts/ui-scan.mjs'], { encoding: 'utf8' });
  assert.equal(scan.status, 0, scan.stderr);
});
