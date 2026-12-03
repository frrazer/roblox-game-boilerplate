// Headless checks of the Studio scenario runner: refusals, sync proof, seat lock, scenario discovery.
// Nothing here talks to Studio: the MCP client is a fake that records every tool call.
import { test } from 'node:test';
import assert from 'node:assert/strict';
import { spawn } from 'node:child_process';
import { mkdtempSync, readFileSync, rmSync } from 'node:fs';
import { tmpdir } from 'node:os';
import { resolve } from 'node:path';
import { compareManifests, diskManifest, fnv } from './qa-sync.mjs';
import { scenarioIds } from './qa-tree.mjs';
import { acquire, release, status } from './studio-seat.mjs';
import { isAssetAuthFlake, parseScenario, preflight, run, selectStudio } from './studio-test.mjs';

const MUTATING = ['start_stop_play', 'execute_luau', 'screen_capture', 'multi_edit', 'save_place', 'user_keyboard_input', 'user_mouse_input', 'character_navigation'];

// A fake StudioMCP: list_roblox_studios returns `studios`; Play state flips on start_stop_play; execute_luau
// answers every step with ok; screen_capture returns a tiny PNG.
function fakeStudio(studios) {
  const fake = { calls: [], playing: false };
  fake.call = async (name, params = {}) => {
    fake.calls.push({ name, params, id: fake.id });
    if (name === 'list_roblox_studios') return { text: JSON.stringify({ studios }), content: [] };
    if (name === 'get_studio_state') return { text: fake.playing ? 'Available DataModels: Client, Server' : 'Available DataModels: Edit', content: [] };
    if (name === 'start_stop_play') {
      fake.playing = params.is_start;
      return { text: 'ok', content: [] };
    }
    if (name === 'execute_luau') {
      const value = /GetLogHistory\(\) do\n\tif entry\.timestamp/.test(params.code) ? [] : 'ok';
      return { text: `@@QA${JSON.stringify({ ok: true, value })}QA@@`, content: [] };
    }
    if (name === 'screen_capture') return { text: '', content: [{ type: 'image', data: Buffer.from([0x89, 0x50, 0x4e, 0x47]).toString('base64') }] };
    throw new Error(`fake: unexpected tool ${name}`);
  };
  return fake;
}
const mutations = (fake) => fake.calls.filter((c) => MUTATING.includes(c.name)).map((c) => c.name);
const disk = { 'ServerScriptService/A': { class: 'Script', hash: 1, length: 3 } };
const syncOk = async () => compareManifests(disk, [['ServerScriptService/A', 'Script', 1, 3]]);
const quiet = () => {};
const starter = { id: 's1', name: 'starter.rbxlx', mode: 'Edit' };
const owners = { id: 'o1', name: 'Steal the Speed - test (placeId: 77877258706943)', mode: 'Play' };
const boot = () => [parseScenario('boot-to-menu', readFileSync('tests/e2e/boot-to-menu.luau', 'utf8'))];

test('studio:test refuses before talking to Studio when none is running or the platform is wrong', () => {
  assert.throws(() => preflight({ platform: 'darwin', mcpExists: true, studioRunning: false }), /No Roblox Studio is running.*never launches Studio/);
  assert.throws(() => preflight({ platform: 'linux', mcpExists: true, studioRunning: true }), /macOS/);
  assert.throws(() => preflight({ platform: 'darwin', mcpExists: false, studioRunning: true }), /Studio MCP not found/);
  assert.doesNotThrow(() => preflight({ platform: 'darwin', mcpExists: true, studioRunning: true }));
});

test('studio:test picks exactly one Studio in Edit and never touches another place', () => {
  assert.throws(() => selectStudio([], undefined), /No connected Studio place/);
  assert.throws(() => selectStudio([owners], undefined), /in Play mode.*never stops a Play it did not start/);
  assert.throws(() => selectStudio([owners, starter], undefined), /2 connected Studio places.*--studio/);
  assert.throws(() => selectStudio([owners], 'starter'), /No connected Studio place matches "starter"/);
  assert.throws(() => selectStudio([{ ...starter, name: '123_AutoRecovery_0.rbxl' }], undefined), /auto-recovery/);
  assert.equal(selectStudio([owners, starter], 'starter').id, 's1');
});

test('with only another game open in Play, the run fails and sends Studio nothing that changes it', async () => {
  const fake = fakeStudio([owners]);
  let synced = false;
  const dir = mkdtempSync(resolve(tmpdir(), 'qa-run-'));
  try {
    const report = await run({ client: fake, scenarios: boot(), dir, allow: [], sync: async () => ((synced = true), syncOk()), log: quiet });
    assert.equal(report.status, 'fail');
    assert.match(report.failure, /in Play mode/);
    assert.equal(synced, false, 'no sync proof against an unselected place');
    assert.deepEqual(mutations(fake), []);
    assert.deepEqual(fake.calls.map((c) => c.name), ['list_roblox_studios']);
  } finally {
    rmSync(dir, { recursive: true, force: true });
  }
});

test('a sync proof mismatch fails the run before Play starts', async () => {
  const fake = fakeStudio([{ ...starter, name: 'another-game.rbxlx' }]);
  const dir = mkdtempSync(resolve(tmpdir(), 'qa-run-'));
  try {
    // Studio holds a different A, lacks B and has an extra C: not the files on disk.
    const sync = async () => compareManifests({ ...disk, 'ReplicatedStorage/B': { class: 'ModuleScript', hash: 2, length: 1 } }, [['ServerScriptService/A', 'Script', 9, 3], ['ServerScriptService/C', 'Script', 4, 4]]);
    const report = await run({ client: fake, scenarios: boot(), dir, allow: [], sync, log: quiet });
    assert.equal(report.status, 'fail');
    assert.equal(report.sync.ok, false);
    assert.match(report.failure, /not running the files on disk.*missing ReplicatedStorage\/B.*extra ServerScriptService\/C.*different ServerScriptService\/A/);
    assert.deepEqual(mutations(fake), []);
    assert.deepEqual(report.scenarios, []);
  } finally {
    rmSync(dir, { recursive: true, force: true });
  }
});

test('a synced starter runs boot-to-menu and writes its capture into the run report', async () => {
  const fake = fakeStudio([owners, starter]);
  const dir = mkdtempSync(resolve(tmpdir(), 'qa-run-'));
  try {
    const report = await run({ client: fake, scenarios: boot(), studioName: 'starter', dir, allow: [], sync: syncOk, log: quiet });
    assert.equal(report.status, 'pass', report.failure ?? report.scenarios[0]?.failure);
    assert.equal(report.studio, 'starter.rbxlx');
    assert.ok(fake.calls.slice(1).every((c) => c.id === 's1'), 'every call after listing targets the selected Studio');
    const [scenario] = report.scenarios;
    assert.deepEqual(scenario.steps.map((s) => `${s.dm} ${s.label}`), ['Server markers', 'Client menu']);
    assert.deepEqual(scenario.captures, [`${dir}/boot-to-menu-menu.png`]);
    assert.match(readFileSync(scenario.captures[0], 'latin1'), /^\x89PNG/);
    assert.equal(fake.playing, false, 'the runner stops the Play it started');
  } finally {
    rmSync(dir, { recursive: true, force: true });
  }
});

test('a scenario that disconnects the player (--@ leaves) gets Play stopped before the next one', async () => {
  const fake = fakeStudio([starter]);
  const dir = mkdtempSync(resolve(tmpdir(), 'qa-run-'));
  try {
    const leaving = parseScenario('analytics-session', readFileSync('tests/e2e/analytics-session.luau', 'utf8'));
    assert.equal(leaving.leaves, true);
    assert.equal(boot()[0].leaves, false);
    const kept = parseScenario('stay', '--@ scenario stay\n--@ step Server still here\ndo\n\treturn 1\nend\n');
    const report = await run({ client: fake, scenarios: [leaving, kept], dir, allow: [], sync: syncOk, log: quiet });
    assert.equal(report.status, 'pass', report.failure ?? report.scenarios.find((s) => s.failure)?.failure);
    const plays = fake.calls.filter((c) => c.name === 'start_stop_play').map((c) => c.params.is_start);
    // leaving: start, then stop after it; stay: start again; end of run: stop.
    assert.deepEqual(plays, [true, false, true, false]);
  } finally {
    rmSync(dir, { recursive: true, force: true });
  }
});

test('the runner never launches Studio or uses the Studio CLI', () => {
  // Code only: the header comment names what is banned.
  const source = readFileSync('scripts/studio-test.mjs', 'utf8').split('\n').filter((line) => !/^\s*\/\//.test(line)).join('\n');
  for (const banned of [/RunScript/, /open\s+-a/, /['"]open['"]/, /MacOS\/RobloxStudio['"]/, /-task\b/]) assert.doesNotMatch(source, banned);
  assert.match(source, /Contents\/MacOS\/StudioMCP'/);
});

test('scenarios are discovered from tests/e2e and parse, and the core list names real ones', () => {
  const ids = scenarioIds();
  assert.ok(ids.includes('boot-to-menu'));
  assert.ok(!ids.includes('_harness'));
  for (const id of ids) {
    const scenario = parseScenario(id, readFileSync(`tests/e2e/${id}.luau`, 'utf8'));
    for (const step of scenario.items.filter((item) => item.kind === 'step')) {
      const body = step.code.join('\n').trim();
      assert.match(body, /^do\n[\s\S]*\nend$/, `${id} ${step.label}: body must be one do ... end block`);
    }
  }
  const boot = parseScenario('boot-to-menu', readFileSync('tests/e2e/boot-to-menu.luau', 'utf8'));
  assert.equal(boot.fresh, true);
  assert.ok(boot.items.some((item) => item.kind === 'capture' && item.name === 'menu'));
  for (const id of JSON.parse(readFileSync('qa/core-scenarios.json', 'utf8')).ids) assert.ok(ids.includes(id), `core scenario ${id} has no file`);
  assert.throws(() => parseScenario('x', '--@ scenario x\n--@ device phone\n'), /unknown directive/);
  assert.throws(() => parseScenario('x', '--@ scenario y\n--@ capture a\n'), /first line/);
  assert.throws(() => parseScenario('x', '--@ scenario x\n--@ step Lobby a\n'), /bad datamodel/);
});

test('the Studio seat refuses a live holder, reclaims a dead one and keeps manual holds', async () => {
  const root = mkdtempSync(resolve(tmpdir(), 'seat-'));
  const child = spawn(process.execPath, ['-e', 'setTimeout(() => {}, 60000)']);
  try {
    assert.equal(acquire({ root, owner: 'a', pid: child.pid }).ok, true);
    assert.equal(acquire({ root, owner: 'a', pid: child.pid }).ok, true, 'the holder may re-acquire');
    const refused = acquire({ root, owner: 'b', pid: process.pid });
    assert.equal(refused.ok, false);
    assert.match(refused.message, /held by a \(pid \d+\).*never steal/);
    assert.equal(release({ root, owner: 'b' }).ok, false, 'only the holder releases');
    child.kill();
    await new Promise((done) => child.once('exit', done));
    const reclaimed = acquire({ root, owner: 'b', pid: process.pid });
    assert.equal(reclaimed.ok, true);
    assert.equal(reclaimed.reclaimed.owner, 'a');
    assert.equal(release({ root, owner: 'b' }).ok, true);
    assert.equal(status({ root }), null);
    assert.equal(acquire({ root, owner: 'manual' }).ok, true);
    assert.equal(acquire({ root, owner: 'c', pid: process.pid, isAlive: () => false }).ok, false, 'a hold without pid never expires');
    assert.equal(release({ root, owner: 'manual' }).ok, true);
  } finally {
    child.kill();
    rmSync(root, { recursive: true, force: true });
  }
});

test('two concurrent acquirers never both get the seat', async () => {
  const root = mkdtempSync(resolve(tmpdir(), 'seat-'));
  const script = `import { acquire } from ${JSON.stringify(resolve('scripts/studio-seat.mjs'))};
const r = acquire({ root: process.argv[1], owner: process.argv[2] }); process.stdout.write(r.ok ? 'won' : 'lost');`;
  try {
    const runs = Array.from({ length: 6 }, (_, i) =>
      new Promise((done) => {
        const p = spawn(process.execPath, ['--input-type=module', '-e', script, root, `agent-${i}`]);
        let out = '';
        p.stdout.on('data', (d) => (out += d));
        p.on('exit', () => done(out));
      }),
    );
    const outcomes = await Promise.all(runs);
    assert.equal(outcomes.filter((o) => o === 'won').length, 1, outcomes.join(','));
  } finally {
    rmSync(root, { recursive: true, force: true });
  }
});

test('the sync proof hashes like Studio and flags missing, extra, duplicate and different scripts', () => {
  assert.equal(fnv(Buffer.from('')), 0x811c9dc5);
  assert.equal(fnv(Buffer.from('a')), 0xe40c292c);
  const sourcemap = { name: 'Game', className: 'DataModel', children: [{ name: 'ServerScriptService', className: 'ServerScriptService', children: [{ name: 'Boot', className: 'Script', filePaths: ['Boot.server.luau'] }] }] };
  const manifest = diskManifest(sourcemap, () => Buffer.from('print(1)\r\n'));
  const want = manifest['ServerScriptService/Boot'];
  assert.deepEqual(want, { class: 'Script', hash: fnv(Buffer.from('print(1)\n')), length: 9 });
  assert.equal(compareManifests(manifest, [['ServerScriptService/Boot', 'Script', want.hash, 9]]).ok, true);
  const bad = compareManifests(manifest, [['ServerScriptService/Boot', 'Script', want.hash, 9], ['ServerScriptService/Boot', 'Script', want.hash, 9], ['ServerScriptService/Old', 'Script', 1, 1]]);
  assert.deepEqual([bad.ok, bad.dupes, bad.extra], [false, ['ServerScriptService/Boot'], ['ServerScriptService/Old']]);
  assert.deepEqual(compareManifests(manifest, []).missing, ['ServerScriptService/Boot']);
});

test('only a pure asset-authorization console failure counts as an infra flake', () => {
  const refused = { message: 'User is not authorized to access Asset 1' };
  assert.equal(isAssetAuthFlake({ status: 'fail', errors: { Server: [refused], Client: [] }, failures: ['1 unexpected Server console error/warning(s): x'] }), true);
  assert.equal(isAssetAuthFlake({ status: 'fail', errors: { Server: [refused, { message: 'boom' }], Client: [] }, failures: ['2 unexpected Server console error/warning(s): x'] }), false);
  assert.equal(isAssetAuthFlake({ status: 'fail', errors: { Server: [refused], Client: [] }, failures: ['Client menu: Hud missing'] }), false);
});
