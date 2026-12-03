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
import { budgetFailures, deviceProfiles, deviceSummary, isAssetAuthFlake, loadBudget, loadProfiles, parseArgs, parseDevices, parseScenario, pickDevice, pngSize, preflight, run, selectStudio } from './studio-test.mjs';

const MUTATING = ['start_stop_play', 'execute_luau', 'screen_capture', 'multi_edit', 'save_place', 'user_keyboard_input', 'user_mouse_input', 'character_navigation'];

// Device Simulator presets as GetDeviceInfoAsync rows, a mix of what Studio ships.
const PRESETS = [
  ['iphone_XR', 'iPhone XR', 896, 414, 'Phone'],
  ['iphone_16', 'iPhone 16', 852, 393, 'Phone'],
  ['iphone_17_pro', 'iPhone 17 Pro', 874, 402, 'Phone'],
  ['iphone_17', 'iPhone 17', 874, 402, 'Phone'],
  ['samsung_galaxy_a06', 'Samsung Galaxy A06', 800, 360, 'Phone'],
  ['samsung_galaxy_s25_ultra', 'Samsung Galaxy S25 Ultra', 1440, 646, 'Phone'],
  ['ipad_10th_generation', 'iPad 10th Generation', 1180, 820, 'Tablet'],
  ['ipad_pro_M5_13in', 'iPad Pro M5 (13in)', 1376, 1032, 'Tablet'],
  ['xbox', 'Xbox One', 1920, 1080, 'Console'],
].map(([id, name, width, height, form]) => ({ id, name, width, height, form }));

// A PNG header (signature + IHDR) of the given size: enough for the runner's size check.
function png(width, height) {
  const bytes = Buffer.alloc(33);
  Buffer.from([0x89, 0x50, 0x4e, 0x47, 0x0d, 0x0a, 0x1a, 0x0a]).copy(bytes);
  bytes.writeUInt32BE(13, 8);
  bytes.write('IHDR', 12, 'latin1');
  bytes.writeUInt32BE(width, 16);
  bytes.writeUInt32BE(height, 20);
  return bytes;
}

// A fake StudioMCP: list_roblox_studios returns `studios`; Play state flips on start_stop_play; execute_luau
// answers every step with ok and plays the Device Simulator (owner state: `owner`); screen_capture returns a PNG
// at the active device's size (`thumbnail`: a tiny one).
function fakeStudio(studios, { owner = { device: 'default', orientation: 'LandscapeLeft', scaling: 'FitToWindow' }, thumbnail = false } = {}) {
  const fake = { calls: [], playing: false, sim: { ...owner }, steps: [] };
  fake.call = async (name, params = {}) => {
    fake.calls.push({ name, params, id: fake.id });
    if (name === 'list_roblox_studios') return { text: JSON.stringify({ studios }), content: [] };
    if (name === 'get_studio_state') return { text: fake.playing ? 'Available DataModels: Client, Server' : 'Available DataModels: Edit', content: [] };
    if (name === 'start_stop_play') {
      fake.playing = params.is_start;
      return { text: 'ok', content: [] };
    }
    if (name === 'execute_luau') {
      const code = params.code;
      const reply = (value) => ({ text: `@@QA${JSON.stringify({ ok: true, value })}QA@@`, content: [] });
      if (/StudioDeviceSimulatorService/.test(code) && fake.playing) throw new Error('fake: Device Simulator setters error during Play');
      if (/GetDeviceListAsync/.test(code)) return reply({ current: fake.sim.device, orientation: fake.sim.orientation, devices: PRESETS });
      if (/StudioDeviceSimulatorService/.test(code)) {
        const previous = fake.sim.scaling;
        for (const [, method, arg] of code.matchAll(/svc:(SetDeviceAsync|StopSimulationAsync|SetOrientationAsync|SetScalingModeAsync)\(([^)]*)\)/g)) {
          if (method === 'SetDeviceAsync') fake.sim.device = JSON.parse(arg);
          if (method === 'StopSimulationAsync') fake.sim.device = 'default';
          if (method === 'SetScalingModeAsync') fake.sim.scaling = arg.split('.').at(-1);
          if (method === 'SetOrientationAsync') {
            const form = PRESETS.find((p) => p.id === fake.sim.device)?.form;
            if (!['Phone', 'Tablet'].includes(form)) throw new Error('orientation requires an active mobile device');
            fake.sim.orientation = arg.split('.').at(-1);
          }
        }
        if (code.includes('scaling = scaling')) {
          const preset = PRESETS.find((p) => p.id === fake.sim.device);
          return reply({ scaling: previous, viewport: [preset.width, preset.height] });
        }
        return reply(/return svc:GetDeviceAsync\(\)/.test(code) ? fake.sim.device : [1600, 900]);
      }
      const profile = code.match(/JSONDecode\(\[==\[(.*)\]==\]\)/);
      fake.steps.push({ dm: params.datamodel_type, device: profile ? JSON.parse(profile[1]).profile : null, sim: fake.sim.device });
      return reply(/GetLogHistory\(\) do\n\tif entry\.timestamp/.test(code) ? [] : 'ok');
    }
    if (name === 'screen_capture') {
      const preset = PRESETS.find((p) => p.id === fake.sim.device);
      const bytes = thumbnail ? png(273, 126) : preset ? png(preset.width, preset.height) : png(1600, 900);
      return { text: '', content: [{ type: 'image', data: bytes.toString('base64') }] };
    }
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
    assert.deepEqual(scenario.steps.map((s) => `${s.dm} ${s.label}`), ['Server markers', 'Client menu', 'Client device']);
    assert.deepEqual(scenario.captures, [`${dir}/boot-to-menu-phone-menu.png`]);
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
      // Comment lines around the block are allowed (a feature's `-- end feature: <name>` marker after its last step).
      const lines = step.code.map((line) => line.trimEnd());
      while (lines.length && (lines[0] === '' || /^--/.test(lines[0]))) lines.shift();
      while (lines.length && (lines.at(-1) === '' || /^--/.test(lines.at(-1)))) lines.pop();
      assert.match(lines.join('\n'), /^do\n[\s\S]*\nend$/, `${id} ${step.label}: body must be one do ... end block`);
    }
  }
  const boot = parseScenario('boot-to-menu', readFileSync('tests/e2e/boot-to-menu.luau', 'utf8'));
  assert.equal(boot.fresh, true);
  assert.ok(boot.items.some((item) => item.kind === 'capture' && item.name === 'menu'));
  for (const id of JSON.parse(readFileSync('qa/core-scenarios.json', 'utf8')).ids) assert.ok(ids.includes(id), `core scenario ${id} has no file`);
  assert.throws(() => parseScenario('x', '--@ scenario x\n--@ snapshot a\n'), /unknown directive/);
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

test('the four device profiles are defined once, phone first, and the file rejects a bad order or field', () => {
  const profiles = deviceProfiles();
  assert.deepEqual(profiles.map((p) => p.key), ['phone', 'android', 'tablet', 'pc']);
  assert.deepEqual(profiles.map((p) => p.touch), [true, true, true, false]);
  assert.deepEqual(profiles.filter((p) => p.notch).map((p) => p.key), ['phone']);
  assert.deepEqual(profiles.map((p) => p.simulator), [true, true, true, false]);
  assert.ok(profiles.every((p) => p.orientation === 'LandscapeLeft'));
  const file = JSON.parse(readFileSync('qa/devices.json', 'utf8'));
  assert.throws(() => loadProfiles({ profiles: [...file.profiles].reverse() }), /phone must be the first profile/);
  assert.throws(() => loadProfiles({ profiles: [file.profiles[0], file.profiles[0]] }), /duplicate profile phone/);
  assert.throws(() => loadProfiles({ profiles: [{ ...file.profiles[0], pick: 'cheapest' }] }), /pick must be newest or smallest/);
  assert.throws(() => loadProfiles({ profiles: [{ ...file.profiles[0], touch: undefined }] }), /touch true\|false/);
  assert.throws(() => loadProfiles({ profiles: [file.profiles[0], { key: 'all', touch: false, simulator: false }] }), /bad profile key "all"/);
});

test('any scenario opts into devices with --@ device or --@ devices, always in profile order', () => {
  const profiles = deviceProfiles();
  const keys = (list) => list.map((p) => p.key);
  assert.deepEqual(keys(parseDevices('x', 'all', profiles)), ['phone', 'android', 'tablet', 'pc']);
  assert.deepEqual(keys(parseDevices('x', 'pc, tablet phone', profiles)), ['phone', 'tablet', 'pc']);
  assert.deepEqual(keys(parseDevices('x', 'pc,pc', profiles)), ['pc']);
  assert.throws(() => parseDevices('x', 'phone,watch', profiles), /unknown device watch \(have: all, phone, android, tablet, pc\)/);
  assert.throws(() => parseDevices('x', '', profiles), /needs profile keys/);
  const one = parseScenario('x', '--@ scenario x\n--@ device pc,phone\n--@ capture a\n');
  assert.deepEqual(keys(one.devices), ['phone', 'pc']);
  assert.deepEqual(keys(parseScenario('x', '--@ scenario x\n--@ devices all\n--@ capture a\n').devices), ['phone', 'android', 'tablet', 'pc']);
  assert.deepEqual(parseScenario('x', '--@ scenario x\n--@ capture a\n').devices, []);
  assert.deepEqual(keys(parseScenario('boot-to-menu', readFileSync('tests/e2e/boot-to-menu.luau', 'utf8')).devices), ['phone', 'android', 'tablet', 'pc']);
});

test('each simulated profile resolves to a Studio preset: newest iPhone, smallest Android, newest iPad', () => {
  const [phone, android, tablet] = deviceProfiles();
  assert.equal(pickDevice(phone, PRESETS).name, 'iPhone 17 Pro');
  assert.equal(pickDevice(android, PRESETS).name, 'Samsung Galaxy A06');
  assert.equal(pickDevice(tablet, PRESETS).name, 'iPad 10th Generation');
  // "iPhone XR" sorts after "iPhone 17 Pro" as text; the generation number decides, not the name.
  assert.equal(pickDevice(phone, PRESETS.filter((p) => p.id !== 'iphone_17_pro' && p.id !== 'iphone_17')).name, 'iPhone 16');
  assert.throws(() => pickDevice(tablet, PRESETS.filter((p) => p.form !== 'Tablet')), /no Studio preset is a Tablet matching \/iPad\/ \(have: iPhone XR/);
});

test('a --@ devices all scenario runs once per device, phone first, and the report lists one menu capture per device', async () => {
  const owner = { device: 'iphone_16', orientation: 'Portrait', scaling: 'FitToWindow' };
  const fake = fakeStudio([starter], { owner });
  const dir = mkdtempSync(resolve(tmpdir(), 'qa-run-'));
  try {
    const report = await run({ client: fake, scenarios: boot(), dir, allow: [], sync: syncOk, log: quiet });
    assert.equal(report.status, 'pass', report.failure ?? report.scenarios.find((s) => s.failure)?.failure);
    assert.deepEqual(report.scenarios.map((s) => `${s.id}@${s.device.profile}`), ['boot-to-menu@phone', 'boot-to-menu@android', 'boot-to-menu@tablet', 'boot-to-menu@pc']);
    assert.deepEqual(report.devices, [
      { profile: 'phone', label: 'Recent iPhone (notch, touch)', device: 'iPhone 17 Pro', captures: [`${dir}/boot-to-menu-phone-menu.png`] },
      { profile: 'android', label: 'Small Android (touch)', device: 'Samsung Galaxy A06', captures: [`${dir}/boot-to-menu-android-menu.png`] },
      { profile: 'tablet', label: 'Tablet (touch)', device: 'iPad 10th Generation', captures: [`${dir}/boot-to-menu-tablet-menu.png`] },
      { profile: 'pc', label: 'PC (mouse and keyboard)', device: 'Studio viewport (no simulator)', captures: [`${dir}/boot-to-menu-pc-menu.png`] },
    ]);
    const phone = report.scenarios[0].device;
    assert.deepEqual([phone.width, phone.height, phone.viewport], [874, 402, [874, 402]]);
    assert.deepEqual(phone.shots, [{ path: `${dir}/boot-to-menu-phone-menu.png`, width: 874, height: 402 }]);
    for (const capture of report.devices.flatMap((d) => d.captures)) assert.match(readFileSync(capture, 'latin1'), /^\x89PNG/);
    // Every scenario step ran on its own device and knew its profile (H.device); the simulator never moved during Play.
    const steps = fake.steps.filter((s) => s.device);
    assert.deepEqual([...new Set(steps.map((s) => s.device))], ['phone', 'android', 'tablet', 'pc']);
    assert.ok(steps.filter((s) => s.device !== 'pc').every((s) => s.sim !== 'default'), 'simulated steps run under a device');
    assert.ok(steps.filter((s) => s.device === 'pc').every((s) => s.sim === 'default'), 'pc runs without the simulator');
    // Each device restarts Play, and the owner's simulator state comes back at the end.
    assert.deepEqual(fake.calls.filter((c) => c.name === 'start_stop_play').map((c) => c.params.is_start), [true, false, true, false, true, false, true, false]);
    assert.deepEqual(fake.sim, owner);
    assert.equal(fake.playing, false);
  } finally {
    rmSync(dir, { recursive: true, force: true });
  }
});

test('a non-mobile owner preset is restored without writing its orientation', async () => {
  for (const device of ['default', 'xbox']) {
    const fake = fakeStudio([starter], { owner: { device, orientation: 'LandscapeLeft', scaling: 'FitToWindow' } });
    const dir = mkdtempSync(resolve(tmpdir(), 'qa-run-'));
    try {
      const report = await run({ client: fake, scenarios: boot(), dir, allow: [], sync: syncOk, log: quiet });
      assert.equal(report.status, 'pass', JSON.stringify(report.scenarios.map((s) => s.failures)));
      assert.equal(fake.sim.device, device);
      for (const call of fake.calls.filter((c) => c.params.code?.includes('return svc:GetDeviceAsync()'))) {
        assert.doesNotMatch(call.params.code, /SetOrientationAsync/);
      }
    } finally {
      rmSync(dir, { recursive: true, force: true });
    }
  }
});

test('a device capture smaller than the device (simulator not at actual resolution) fails that device', async () => {
  const fake = fakeStudio([starter], { thumbnail: true });
  const dir = mkdtempSync(resolve(tmpdir(), 'qa-run-'));
  try {
    const scenario = parseScenario('shot', '--@ scenario shot\n--@ device phone,pc\n--@ capture menu\n');
    const report = await run({ client: fake, scenarios: [scenario], dir, allow: [], sync: syncOk, log: quiet });
    assert.equal(report.status, 'fail');
    assert.match(report.scenarios[0].failure, /capture menu: 273 px wide on iPhone 17 Pro \(874 px\); the simulator is not at actual resolution/);
    assert.equal(report.scenarios[1].status, 'pass', 'pc has no simulator size to meet');
    assert.equal(fake.sim.device, 'default');
  } finally {
    rmSync(dir, { recursive: true, force: true });
  }
});

test('device summary keeps profile order whatever order results arrive in, and reads PNG sizes', () => {
  const results = [
    { device: { profile: 'pc', name: 'Studio viewport (no simulator)' }, captures: ['b-pc.png'] },
    { device: { profile: 'phone', name: 'iPhone 17 Pro' }, captures: ['a-phone.png'] },
    { captures: ['no-device.png'] },
    { device: { profile: 'phone', name: 'iPhone 17 Pro' }, captures: ['b-phone.png'] },
  ];
  assert.deepEqual(deviceSummary(results).map((d) => [d.profile, d.captures]), [['phone', ['a-phone.png', 'b-phone.png']], ['pc', ['b-pc.png']]]);
  assert.deepEqual(pngSize(png(874, 402)), { width: 874, height: 402 });
  assert.deepEqual(pngSize(Buffer.from([0x89, 0x50, 0x4e, 0x47])), { width: 0, height: 0 });
});

test('run options: --affected [ref] [--list], --ticket, --update-baselines; only a plain run is full (gate evidence)', () => {
  assert.equal(parseArgs([]).full, true);
  assert.deepEqual(parseArgs(['--affected']).affected, { ref: undefined });
  assert.deepEqual(parseArgs(['--affected', 'main', '--list']).affected, { ref: 'main' });
  assert.equal(parseArgs(['--affected', '--list']).list, true);
  assert.equal(parseArgs(['--affected']).full, false);
  assert.equal(parseArgs(['--only', 'a']).full, false);
  assert.equal(parseArgs(['--update-baselines']).full, false);
  assert.equal(parseArgs(['--ticket', 'tickets/x.md']).ticket, 'tickets/x.md');
  assert.throws(() => parseArgs(['--only', 'a', '--affected']), /exclusive/);
  assert.throws(() => parseArgs(['--list']), /--list goes with --affected/);
  assert.throws(() => parseArgs(['--bogus']), /Unknown option --bogus/);
});

test('perf budgets: max, min and optional metrics per scenario; the budget file names real scenarios', () => {
  const result = { metrics: { clientInstances: 40000, fps: 30 } };
  const budget = { clientInstances: { max: 31000 }, fps: { min: 12 }, triangles: { max: 1, optional: true }, drawCalls: { max: 5 } };
  assert.deepEqual(budgetFailures(result, budget), ['perf clientInstances 40000 > budget 31000', 'perf metric drawCalls missing']);
  assert.deepEqual(result.unmeasured, ['triangles']);
  assert.throws(() => loadBudget({ scenarios: { ghost: {} } }, ['boot-to-menu']), /unknown scenario ghost/);
  assert.throws(() => loadBudget({ scenarios: { 'boot-to-menu': { x: {} } } }, ['boot-to-menu']), /needs max or min/);
  assert.doesNotThrow(() => loadBudget(JSON.parse(readFileSync('qa/perf-budget.json', 'utf8')), scenarioIds()));
});

test('every capture goes through the judge: a Locked screen diff fails that device, metrics meet their budget', async () => {
  const fake = fakeStudio([starter]);
  const dir = mkdtempSync(resolve(tmpdir(), 'qa-run-'));
  try {
    const judged = [];
    const judge = (capture) => {
      judged.push(`${capture.screen}@${capture.device}`);
      return capture.device === 'android' ? { screen: capture.screen, device: capture.device, locked: true, status: 'fail', fail: 'Locked screen menu@android differs' } : { screen: capture.screen, device: capture.device, status: 'pass' };
    };
    const report = await run({ client: fake, scenarios: boot(), dir, allow: [], sync: syncOk, log: quiet, judge, budget: { 'boot-to-menu': { clientInstances: { max: 10 } } } });
    assert.deepEqual(judged, ['menu@phone', 'menu@android', 'menu@tablet', 'menu@pc']);
    assert.equal(report.status, 'fail');
    const byDevice = Object.fromEntries(report.scenarios.map((s) => [s.device.profile, s]));
    assert.match(byDevice.android.failures.join('\n'), /Locked screen menu@android differs/);
    // The fake's steps return no metrics: a non-optional budgeted metric is missing on every device.
    for (const s of report.scenarios) assert.ok(s.failures.includes('perf metric clientInstances missing'), s.device.profile);
  } finally {
    rmSync(dir, { recursive: true, force: true });
  }
});
