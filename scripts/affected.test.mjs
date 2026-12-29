// `studio:test --affected`: changed files -> scenario ids through qa/affected.json, fail safe towards more.
import assert from 'node:assert/strict';
import { test } from 'node:test';
import { coreIds, globMatches, loadMap, selectAffected, withCore } from './affected.mjs';
import { scenarioIds } from './qa-tree.mjs';

const map = [
  { paths: ['src/client/Controllers/UIController/Screens/Shop.luau', 'src/server/Services/ShopService/**'], scenarios: ['shop'] },
  { paths: ['src/server/Services/PlatformerService/**'], scenarios: ['stage-play-fast', 'stage-play-slow'] },
  { paths: ['src/server/Services/SettingsService.luau'], scenarios: ['settings'] },
];
const ids = ['boot-to-menu', 'shop', 'stage-play-fast', 'stage-play-slow'];
const pick = (changed, captures) => selectAffected({ changed, map, scenarioIds: ids, captures });

test('globs: ** any depth, * one segment, a bare name matches a basename', () => {
  assert.ok(globMatches('src/server/Services/ShopService/**', 'src/server/Services/ShopService/Purchasing.luau'));
  assert.ok(globMatches('src/**/Shop.luau', 'src/client/Controllers/UIController/Screens/Shop.luau'));
  assert.ok(globMatches('Screens/*.luau', 'Screens/Hud.luau'));
  assert.ok(!globMatches('Screens/*.luau', 'Screens/Sub/Hud.luau'));
  assert.ok(globMatches('Shop.luau', 'src/client/Shop.luau'));
  assert.ok(!globMatches('src/client/Shop.luau', 'src/client/ShopExtra.luau'));
});

test('a mapped file selects its scenarios only', () => {
  const out = pick(['src/server/Services/ShopService/init.luau']);
  assert.equal(out.all, false);
  assert.deepEqual(out.ids, ['shop']);
  assert.deepEqual(pick(['src/server/Services/PlatformerService/Course.luau']).ids, ['stage-play-fast', 'stage-play-slow']);
});

test('a feature file selects the scenarios of its feature folder, or the core only when it has none', () => {
  const files = { shop: 'tests/e2e/Shop/shop.luau', 'boot-to-menu': 'tests/e2e/boot-to-menu.luau' };
  const out = (path) => selectAffected({ changed: [path], map: [], scenarioIds: ids, files });
  assert.deepEqual(out('src/client/Features/Shop/Page.luau').ids, ['shop']);
  assert.deepEqual(out('src/server/Features/Errors/ErrorReportService/init.luau').ids, []);
  assert.equal(out('src/server/Features/Errors/ErrorReportService/init.luau').all, false);
  assert.deepEqual(out('tests/e2e/Shop/_harness.luau').ids, ['shop']);
});

test('a changed scenario file selects that id; a helper file selects everything', () => {
  assert.deepEqual(pick(['tests/e2e/Shop/shop.luau']).ids, ['shop']);
  assert.equal(pick(['tests/e2e/_harness.luau']).all, true);
});

test('kit, Theme, runner, QA policy and build mapping select everything', () => {
  for (const path of ['src/client/UI/Theme.luau', 'src/client/UI/Components/Button.luau', 'scripts/studio-test.mjs', 'scripts/qa-locks.mjs', 'qa/locks.json', 'qa/perf-budget.json', 'default.project.json', 'Packages/Trove.lua']) {
    const out = pick([path]);
    assert.equal(out.all, true, path);
    assert.deepEqual(out.ids, ids);
  }
});

test('docs, tickets, tools, Lune tests, assets/source and the gate select nothing', () => {
  const out = pick(['docs/testing.md', 'tickets/x/issues/06.md', 'tools/validation/cli.mjs', 'tests/ui-kit.luau', 'assets/source/ui/shop/build_ui.py', 'scripts/gate.mjs', 'qa/affected.json', 'qa/rounds/r/round.json', 'README.md', '.gitignore']);
  assert.deepEqual(out.ids, []);
  assert.equal(out.all, false);
  assert.equal(out.ignored.length, 10);
});

test('an unmapped src file, or one whose scenarios do not exist yet, selects everything and says so', () => {
  const unmapped = pick(['src/server/Services/MysteryService.luau']);
  assert.equal(unmapped.all, true);
  assert.match(unmapped.allReasons[0], /maps nothing to src\/server\/Services\/MysteryService\.luau/);
  const missing = pick(['src/server/Services/SettingsService.luau']);
  assert.equal(missing.all, true);
  assert.match(missing.allReasons[0], /only missing scenarios cover/);
});

test('a reference image selects the scenarios capturing that screen', () => {
  assert.deepEqual(pick(['qa/baselines/menu-phone.png'], { 'boot-to-menu': ['menu'] }).ids, ['boot-to-menu']);
  assert.equal(pick(['qa/baselines/ghost-pc.png'], {}).all, true);
});

test('the core scenarios are always added, with their reason', () => {
  const out = withCore(pick(['docs/x.md']), ['boot-to-menu']);
  assert.deepEqual(out.ids, ['boot-to-menu']);
  assert.deepEqual(out.reasons['boot-to-menu'], ['core (qa/core-scenarios.json)']);
});

test('the real map and core list are well formed and name real scenarios or announced ones', () => {
  const real = scenarioIds();
  assert.deepEqual(coreIds(real), ['boot-to-menu', 'menus']);
  const config = loadMap();
  assert.equal(typeof config.base, 'string');
  for (const entry of config.map) for (const pattern of entry.paths) assert.ok(!pattern.startsWith('/'), pattern);
});
