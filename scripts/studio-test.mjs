// Studio scenario runner: `pnpm run studio:test [--only a,b | --affected [ref] [--list]] [--ticket <tickets/...md>]
// [--update-baselines] [--studio <name>]`, the seat CLI `pnpm run studio:test seat <acquire|release|status> --owner
// <name>` and the Locked screen CLI `pnpm run studio:test lock --round <id> [--screen a,b]` (scripts/qa-locks.mjs).
// Every capture is compared with its reference (qa/baselines/<screen>-<device>.png); every budgeted metric with
// qa/perf-budget.json. Only a full run (no --only/--affected/--update-baselines) writes qa/last-run.json, the gate's
// evidence.
// Drives the owner's ALREADY OPEN, logged-in, Rojo-synced Roblox Studio through Studio's own MCP server
// (StudioMCP, stdio). It never launches Studio, never runs the Studio CLI or RunScript: a second Studio process
// logged the owner out and killed a session. It refuses when no Studio is running, when the target is not in Edit
// (it never stops a Play it did not start), and when the sync proof (scripts/qa-sync.mjs) shows Studio is not
// running the files on disk. See .agents/skills/roblox-qa and docs/testing.md.
import { spawn, spawnSync } from 'node:child_process';
import { existsSync, mkdirSync, readdirSync, readFileSync, statSync, unlinkSync, writeFileSync } from 'node:fs';
import { homedir } from 'node:os';
import { dirname, join, resolve } from 'node:path';
import { fileURLToPath } from 'node:url';
import { planAffected } from './affected.mjs';
import { judgeCapture, loadLocks, LOCKED_REFUSAL, lockedCaptures, lockRound, lockState, lockTheme, readTicket, themeHash } from './qa-locks.mjs';
import { compareManifests, diskManifest, services, studioManifestLuau } from './qa-sync.mjs';
import { LAST_RUN, scenarioFiles, treeHash } from './qa-tree.mjs';
import * as seat from './studio-seat.mjs';
import { tool, toolchainEnv } from './toolchain.mjs';

export const MCP = '/Applications/RobloxStudio.app/Contents/MacOS/StudioMCP';
const sleep = (ms) => new Promise((done) => setTimeout(done, ms));

// --- Scenario files. Directives: `--@ scenario <id>` (first line), `--@ fresh` (restart Play first),
// `--@ leaves` (a step disconnects the player, e.g. a Kick: Play is stopped after the scenario so the next starts clean),
// `--@ step <Edit|Server|Client> <label>` (the Luau up to the next directive, run in that datamodel),
// `--@ capture <name>` (screenshot saved into the run), `--@ device <keys>` / `--@ devices all` (run the whole
// scenario once per qa/devices.json profile, phone first). Each step body is a `do ... end` block so the file stays
// valid Luau for StyLua.
export function parseScenario(id, text, profiles = deviceProfiles()) {
  const scenario = { id, fresh: false, leaves: false, devices: [], items: [] };
  let current = null;
  const lines = text.split('\n');
  if (lines[0].trim() !== `--@ scenario ${id}`) throw new Error(`${id}: first line must be "--@ scenario ${id}"`);
  for (const line of lines) {
    const directive = line.match(/^--@ (\w+)\s*(.*)$/);
    if (!directive) {
      if (current) current.code.push(line);
      continue;
    }
    const [, kind, rest] = directive;
    if (kind === 'fresh') scenario.fresh = true;
    else if (kind === 'leaves') scenario.leaves = true;
    else if (kind === 'device' || kind === 'devices') scenario.devices = parseDevices(id, rest, profiles);
    else if (kind === 'capture') {
      if (!/^[\w-]+$/.test(rest.trim())) throw new Error(`${id}: bad capture name "${rest.trim()}"`);
      scenario.items.push({ kind: 'capture', name: rest.trim() });
      current = null;
    } else if (kind === 'step') {
      const [dm, ...label] = rest.trim().split(/\s+/);
      if (!['Edit', 'Server', 'Client'].includes(dm)) throw new Error(`${id}: bad datamodel ${dm}`);
      scenario.items.push((current = { kind: 'step', dm, label: label.join(' ') || dm, code: [] }));
    } else if (kind !== 'scenario') throw new Error(`${id}: unknown directive --@ ${kind}`);
  }
  if (!scenario.items.length) throw new Error(`${id}: no step or capture`);
  scenario.play = scenario.items.some((item) => item.kind === 'capture' || (item.kind === 'step' && item.dm !== 'Edit'));
  return scenario;
}

// A feature's own helpers, tests/e2e/<Feature>/_harness.luau, run before each step of that folder's scenarios.
export function withFeatureHarness(scenario, file) {
  const path = join(dirname(file), '_harness.luau');
  if (dirname(file) === 'tests/e2e' || !existsSync(path)) return scenario;
  const helpers = readFileSync(path, 'utf8');
  for (const item of scenario.items) if (item.kind === 'step') item.code.unshift(helpers);
  return scenario;
}

// --- Device profiles (qa/devices.json), defined once. Order is report order and phone comes first.
export function loadProfiles(json) {
  const profiles = json.profiles ?? [];
  if (profiles[0]?.key !== 'phone') throw new Error('qa/devices.json: phone must be the first profile');
  const keys = new Set();
  for (const p of profiles) {
    if (!/^[a-z0-9-]+$/.test(p.key ?? '') || p.key === 'all') throw new Error(`qa/devices.json: bad profile key "${p.key}"`);
    if (keys.has(p.key)) throw new Error(`qa/devices.json: duplicate profile ${p.key}`);
    keys.add(p.key);
    if (typeof p.touch !== 'boolean') throw new Error(`qa/devices.json: ${p.key} needs touch true|false`);
    if (p.simulator === false) continue;
    if (!['Phone', 'Tablet', 'Desktop', 'Console', 'VR'].includes(p.form)) throw new Error(`qa/devices.json: ${p.key} has bad form ${p.form}`);
    if (!['newest', 'smallest'].includes(p.pick)) throw new Error(`qa/devices.json: ${p.key} pick must be newest or smallest`);
    new RegExp(p.match);
  }
  return profiles.map((p) => ({ orientation: 'LandscapeLeft', notch: false, ...p, simulator: p.simulator !== false }));
}
let cachedProfiles;
export function deviceProfiles() {
  return (cachedProfiles ??= loadProfiles(JSON.parse(readFileSync('qa/devices.json', 'utf8'))));
}

// `phone,pc`, `tablet phone` or `all`: the named profiles, always in qa/devices.json order.
export function parseDevices(id, text, profiles) {
  const names = text.split(/[\s,]+/).filter(Boolean);
  if (!names.length) throw new Error(`${id}: --@ device needs profile keys or "all"`);
  const known = profiles.map((p) => p.key);
  const unknown = names.filter((name) => name !== 'all' && !known.includes(name));
  if (unknown.length) throw new Error(`${id}: unknown device ${unknown.join(', ')} (have: all, ${known.join(', ')})`);
  return profiles.filter((p) => names.includes('all') || names.includes(p.key));
}

// The Studio preset for a simulated profile, from GetDeviceInfoAsync rows ({ id, name, width, height, form }).
const generation = (name) => {
  const number = name.match(/\d+/);
  return number ? Number(number[0]) : /\bX[RS]?\b/.test(name) ? 10 : 0;
};
export function pickDevice(profile, devices) {
  const pattern = new RegExp(profile.match, 'i');
  const matches = devices.filter((d) => d.form === profile.form && pattern.test(d.name));
  if (!matches.length) throw new Error(`device ${profile.key}: no Studio preset is a ${profile.form} matching /${profile.match}/ (have: ${devices.map((d) => d.name).join(', ') || 'none'})`);
  const byName = (a, b) => (a.name < b.name ? -1 : a.name > b.name ? 1 : 0);
  const order =
    profile.pick === 'smallest'
      ? (a, b) => a.width * a.height - b.width * b.height || byName(a, b)
      : (a, b) => generation(b.name) - generation(a.name) || /\bPro\b/.test(b.name) - /\bPro\b/.test(a.name) || byName(a, b);
  return [...matches].sort(order)[0];
}

// One entry per profile that ran, in profile order, with every capture taken on it.
export function deviceSummary(results, profiles = deviceProfiles()) {
  return profiles
    .map((p) => {
      const runs = results.filter((r) => r.device?.profile === p.key);
      if (!runs.length) return null;
      return { profile: p.key, label: p.label, device: runs[0].device.name, captures: runs.flatMap((r) => r.captures) };
    })
    .filter(Boolean);
}

// PNG width/height from the IHDR chunk (0 when the bytes are not a PNG).
export function pngSize(bytes) {
  if (bytes.length < 24 || bytes.toString('latin1', 12, 16) !== 'IHDR') return { width: 0, height: 0 };
  return { width: bytes.readUInt32BE(16), height: bytes.readUInt32BE(20) };
}

// --- Refusals before anything talks to Studio.
export function preflight({ platform = process.platform, mcpExists = existsSync(MCP), studioRunning = studioProcessRunning() } = {}) {
  if (platform !== 'darwin') throw new Error('studio:test needs macOS with Roblox Studio open');
  if (!mcpExists) throw new Error(`Studio MCP not found at ${MCP}; install or update Roblox Studio yourself`);
  if (!studioRunning) throw new Error('No Roblox Studio is running. Open roblox-starter in Studio yourself (build/starter.rbxlx, Rojo connected); the runner never launches Studio.');
}

export function studioProcessRunning() {
  return spawnSync('pgrep', ['-x', 'RobloxStudio'], { stdio: 'ignore' }).status === 0;
}

// The one Studio to drive, from list_roblox_studios rows ({ id, name, mode }). Read-only: throws instead of
// touching any place that is ambiguous, an auto-recovery copy or not in Edit.
export function selectStudio(studios, name) {
  const open = studios.filter((s) => s.name);
  const matches = name ? open.filter((s) => s.name.includes(name)) : open;
  const listed = open.map((s) => `"${s.name}" (${s.mode ?? '?'})`).join(', ') || 'none';
  if (!matches.length) throw new Error(`No connected Studio place${name ? ` matches "${name}"` : ''} (open: ${listed}). Open roblox-starter in Studio with Rojo connected to this checkout; the runner never launches Studio.`);
  if (matches.length > 1) throw new Error(`${matches.length} connected Studio places (${listed}); pick one with --studio <name>.`);
  const target = matches[0];
  if (/AutoRecovery/i.test(target.name)) throw new Error(`"${target.name}" is an auto-recovery copy, not the place. Open the place itself with Rojo connected.`);
  if (target.mode !== 'Edit')
    throw new Error(`"${target.name}" is in ${target.mode ?? 'an unknown'} mode. The runner starts only from Edit and never stops a Play it did not start: if this is the starter, stop Play yourself and rerun.`);
  return target;
}

// --- Minimal MCP stdio client for StudioMCP (the MCP bridge to the running Studio, not Studio itself).
export class StudioClient {
  constructor(command = MCP) {
    this.process = spawn(command, [], { stdio: ['pipe', 'pipe', 'ignore'] });
    this.pending = new Map();
    this.nextId = 0;
    let buffer = '';
    this.process.stdout.on('data', (chunk) => {
      buffer += chunk;
      for (let at; (at = buffer.indexOf('\n')) >= 0; ) {
        const line = buffer.slice(0, at);
        buffer = buffer.slice(at + 1);
        if (!line.trim()) continue;
        const message = JSON.parse(line);
        this.pending.get(message.id)?.(message);
        this.pending.delete(message.id);
      }
    });
  }
  rpc(method, params, timeoutMs = 120000) {
    const id = ++this.nextId;
    return new Promise((done, fail) => {
      const timer = setTimeout(() => fail(new Error(`MCP ${method} timed out`)), timeoutMs);
      this.pending.set(id, (message) => {
        clearTimeout(timer);
        message.error ? fail(new Error(message.error.message)) : done(message.result);
      });
      this.process.stdin.write(JSON.stringify({ jsonrpc: '2.0', id, method, params }) + '\n');
    });
  }
  async init() {
    await this.rpc('initialize', { protocolVersion: '2025-06-18', capabilities: {}, clientInfo: { name: 'studio-test', version: '1' } });
    this.process.stdin.write(JSON.stringify({ jsonrpc: '2.0', method: 'notifications/initialized' }) + '\n');
  }
  async call(name, params = {}, timeoutMs) {
    const result = await this.rpc('tools/call', { name, arguments: this.id ? { studio_id: this.id, ...params } : params }, timeoutMs);
    const text = (result.content ?? []).filter((c) => c.type === 'text').map((c) => c.text).join('\n');
    if (result.isError) throw new Error(`${name}: ${text.slice(0, 2000)}`);
    return { text, content: result.content ?? [] };
  }
  close() {
    this.process.kill();
  }
}

// --- Luau transport. Every step is wrapped with the harness and returns a marked JSON result.
let harnessText;
function wrap(code, device) {
  harnessText ??= readFileSync('tests/e2e/_harness.luau', 'utf8');
  const profile = device ? `H.device = game:GetService("HttpService"):JSONDecode([==[${JSON.stringify(device)}]==])\n` : '';
  return `${harnessText}
${profile}local __ok, __value = pcall(function()
${code}
end)
local HttpService = game:GetService("HttpService")
local okEncode, encoded = pcall(HttpService.JSONEncode, HttpService, { ok = __ok, value = if __ok then __value else nil, error = if __ok then nil else tostring(__value) })
return "@@QA" .. (if okEncode then encoded else HttpService:JSONEncode({ ok = __ok, value = tostring(__value), error = if __ok then nil else tostring(__value) })) .. "QA@@"`;
}
export function decode(text) {
  const match = text.match(/@@QA([\s\S]*)QA@@/);
  if (!match) return { ok: false, error: `no result marker in: ${text.slice(0, 500)}` };
  return JSON.parse(match[1]);
}
async function luau(client, dm, code, device, timeoutMs = 180000) {
  return decode((await client.call('execute_luau', { datamodel_type: dm, code: wrap(code, device) }, timeoutMs)).text);
}

// --- Device Simulator (StudioDeviceSimulatorService, plugin context, Edit only: its setters error in PlayServer).
// The owner's simulator state (active device, orientation, scaling mode: the mode persists forever) is read first
// and restored after the scenario.
const SIM = `local svc = game:GetService("StudioDeviceSimulatorService")\n`;
const DEVICE_LIST = `${SIM}local rows = {}
for _, id in svc:GetDeviceListAsync() do
	local info = svc:GetDeviceInfoAsync(id)
	table.insert(rows, { id = id, name = info.Name, width = info.Width, height = info.Height, form = info.DeviceForm.Name })
end
return { current = svc:GetDeviceAsync(), orientation = svc:GetOrientationAsync().Name, devices = rows }`;
const mobilePreset = (preset) => preset?.form === 'Phone' || preset?.form === 'Tablet';
// Fills `previous` as soon as the owner's state is known, so a failure halfway through still gets it restored.
async function setDevice(client, profile, previous) {
  const listed = await luau(client, 'Edit', DEVICE_LIST);
  if (!listed.ok) throw new Error(`device ${profile.key}: cannot read the Device Simulator: ${listed.error}`);
  previous.device = listed.value.current;
  const original = listed.value.devices.find((device) => device.id === previous.device);
  if (mobilePreset(original)) previous.orientation = listed.value.orientation;
  if (!profile.simulator) {
    const stopped = await luau(client, 'Edit', `${SIM}svc:StopSimulationAsync()\ntask.wait(0.3)\nlocal v = workspace.CurrentCamera.ViewportSize\nreturn { v.X, v.Y }`);
    if (!stopped.ok) throw new Error(`device ${profile.key}: ${stopped.error}`);
    return { profile: profile.key, label: profile.label, name: 'Studio viewport (no simulator)', viewport: stopped.value };
  }
  const preset = pickDevice(profile, listed.value.devices ?? []);
  const orientation = mobilePreset(preset) ? `svc:SetOrientationAsync(Enum.ScreenOrientation.${profile.orientation})\n` : '';
  const applied = await luau(
    client,
    'Edit',
    `${SIM}svc:SetDeviceAsync(${JSON.stringify(preset.id)})
${orientation}task.wait(0.3)
local scaling = svc:GetScalingModeAsync().Name
-- Actual resolution: captures at the device's own pixel size, not a thumbnail scaled into the Studio window.
svc:SetScalingModeAsync(Enum.DeviceSimulatorScalingMode.ActualResolution)
task.wait(0.5)
H.check(svc:GetDeviceAsync() == ${JSON.stringify(preset.id)}, "device not active")
local v = workspace.CurrentCamera.ViewportSize
return { scaling = scaling, viewport = { v.X, v.Y } }`,
  );
  if (!applied.ok) throw new Error(`device ${profile.key} (${preset.name}): ${applied.error}`);
  previous.scaling = applied.value.scaling;
  return { profile: profile.key, label: profile.label, name: preset.name, width: preset.width, height: preset.height, viewport: applied.value.viewport };
}
async function restoreDevice(client, previous) {
  const scaling = previous.scaling ? `if svc:GetDeviceAsync() ~= "default" then svc:SetScalingModeAsync(Enum.DeviceSimulatorScalingMode.${previous.scaling}) end\n` : '';
  const device = previous.device && previous.device !== 'default' ? `svc:SetDeviceAsync(${JSON.stringify(previous.device)})` : 'svc:StopSimulationAsync()';
  const orientation = previous.orientation ? `svc:SetOrientationAsync(Enum.ScreenOrientation.${previous.orientation})\n` : '';
  const done = await luau(client, 'Edit', `${SIM}${scaling}${device}\n${orientation}task.wait(0.3)\nreturn svc:GetDeviceAsync()`);
  if (!done.ok) throw new Error(`device reset: ${done.error}`);
}

// Bulk results go through Studio's log file, not the execute_luau reply (size-capped) and not localhost HTTP
// (the Assistant HTTP allowlist refuses it). Log lines are cut at ~1000 chars, so the JSON is printed in
// 800-char chunks with a unique tag and reassembled from ~/Library/Logs/Roblox/*_last.log.
const LOGS = resolve(homedir(), 'Library/Logs/Roblox');
async function bulk(client, dm, code) {
  const tag = `${Date.now().toString(36)}${Math.random().toString(36).slice(2, 8)}`;
  const reply = await luau(
    client,
    dm,
    `local value = (function()
${code}
end)()
local json = game:GetService("HttpService"):JSONEncode(value)
local n = 0
for i = 1, #json, 800 do
	n += 1
	print("QABULK|${tag}|" .. n .. "|" .. string.sub(json, i, i + 799))
end
print("QABULK|${tag}|END|" .. n .. "|" .. #json)
return n`,
  );
  if (!reply.ok) throw new Error(`bulk ${dm}: ${reply.error}`);
  const since = Date.now() - 3600e3;
  for (let attempt = 0; attempt < 20; attempt++) {
    const chunks = new Map();
    let end = null;
    for (const name of readdirSync(LOGS).filter((n) => n.endsWith('_last.log'))) {
      const file = join(LOGS, name);
      if (statSync(file).mtimeMs < since) continue;
      for (const line of readFileSync(file, 'utf8').split('\n')) {
        const at = line.indexOf(`QABULK|${tag}|`);
        if (at < 0) continue;
        const [, , index, a, b] = line.slice(at).split('|');
        if (index === 'END') end = { count: Number(a), length: Number(b) };
        else chunks.set(Number(index), line.slice(at).split('|').slice(3).join('|'));
      }
    }
    if (end && chunks.size === end.count) {
      const json = Array.from({ length: end.count }, (_, i) => chunks.get(i + 1)).join('');
      if (json.length === end.length) return JSON.parse(json);
    }
    await sleep(500);
  }
  throw new Error(`bulk ${dm}: tag ${tag} never complete in ${LOGS}`);
}

// A solo Play session can disappear before an MCP call returns. Read the uniquely tagged result
// printed by that server's BindToClose callback after stopping Play normally.
async function readDeparture(tag) {
  for (let attempt = 0; attempt < 10; attempt++) {
    for (const name of readdirSync(LOGS).filter((n) => n.endsWith('_last.log'))) {
      const file = join(LOGS, name);
      if (Date.now() - statSync(file).mtimeMs > 60000) continue;
      const marker = '[FLog::CreatorOutput] ' + tag;
      const line = readFileSync(file, 'utf8').split('\n').find((entry) => entry.includes(marker));
      if (line) return JSON.parse(line.slice(line.indexOf(marker) + marker.length));
    }
    await sleep(500);
  }
  throw new Error('server departure result missing from the Studio log');
}

// Sync proof, Studio == disk: hash every Rojo-mapped script on both sides. Read-only in the Edit datamodel.
async function syncCheck(client) {
  const made = spawnSync(tool('rojo'), ['sourcemap', 'default.project.json', '--output', 'sourcemap.json'], { stdio: 'inherit' });
  if (made.status !== 0) throw new Error('rojo sourcemap failed');
  const sourcemap = JSON.parse(readFileSync('sourcemap.json', 'utf8'));
  return compareManifests(diskManifest(sourcemap), await bulk(client, 'Edit', studioManifestLuau(services(sourcemap))));
}

// Console errors/warnings logged since a wall-clock time (LogService entries carry a Unix timestamp), so boot
// errors raised before the step's datamodel existed still count.
const logsSince = (seconds) => `local out = {}
for _, entry in game:GetService("LogService"):GetLogHistory() do
	if entry.timestamp >= ${Math.floor(seconds)} and (entry.messageType == Enum.MessageType.MessageError or entry.messageType == Enum.MessageType.MessageWarning) then
		table.insert(out, { type = entry.messageType.Name, message = string.sub(entry.message, 1, 600) })
	end
end
return out`;

// Which Play datamodels exist. Play is on with both; off with neither (after a Kick the Client can go first).
async function playModels(client) {
  const state = (await client.call('get_studio_state')).text;
  return { client: /\bClient\b/.test(state), server: /\bServer\b/.test(state) };
}
async function inPlayState(client, on) {
  const dm = await playModels(client);
  return on ? dm.client && dm.server : !dm.client && !dm.server;
}
async function setPlay(client, on) {
  if (await inPlayState(client, on)) return;
  try {
    await client.call('start_stop_play', { is_start: on });
  } catch (error) {
    // Studio answers before a slow Play start completes; the poll below waits for it.
    if (!/hasn't finished yet/.test(error.message)) throw error;
  }
  let reached = false;
  for (let i = 0; i < 240 && !reached; i++) {
    reached = await inPlayState(client, on);
    if (!reached) await sleep(500);
  }
  if (!reached) throw new Error(`Play never ${on ? 'started' : 'stopped'}`);
  if (on) {
    const ready = await luau(client, 'Client', `H.waitFor("ClientReady", 90, function() return H.player():GetAttribute("ClientReady") end) return true`);
    if (!ready.ok) throw new Error(`client never became ready: ${ready.error}`);
  }
}

const allowed = (entry, patterns) => patterns.some((pattern) => new RegExp(pattern).test(entry.message));

async function runScenario(client, scenario, context) {
  const started = Date.now();
  const result = { id: scenario.id, status: 'pass', durationMs: 0, steps: [], errors: { Server: [], Client: [] }, captures: [], visual: [], metrics: {} };
  const profile = context.device;
  let previous = null;
  const fail = (message) => {
    result.status = 'fail';
    result.failure ??= message;
    (result.failures ??= []).push(message);
  };
  try {
    // A device is set in Edit with Play stopped (the simulator refuses setters during Play), so it always restarts Play.
    if (profile) {
      await setPlay(client, false);
      previous = {};
      result.device = await setDevice(client, profile, previous);
    }
    const device = result.device && { ...result.device, touch: profile.touch, notch: profile.notch };
    // Leading Edit steps run before Play starts (the Edit datamodel is gone during Play).
    const lead = scenario.items.findIndex((item) => item.kind !== 'step' || item.dm !== 'Edit');
    const first = lead === -1 ? scenario.items.length : lead;
    if (scenario.fresh || first > 0) await setPlay(client, false);
    let since = Date.now() / 1000 - 1;
    for (const [index, item] of scenario.items.entries()) {
      if (index === first && scenario.play) {
        since = Date.now() / 1000 - 1;
        await setPlay(client, true);
      }
      if (item.kind === 'capture') {
        const shot = await client.call('screen_capture', { capture_id: `${scenario.id}-${item.name}`, datamodel_type: 'Client' });
        const image = shot.content.find((c) => c.type === 'image');
        if (!image) {
          fail(`capture ${item.name}: no image returned`);
          continue;
        }
        const path = `${context.dir}/${scenario.id}${profile ? `-${profile.key}` : ''}-${item.name}.png`;
        let bytes = Buffer.from(image.data, 'base64');
        if (bytes[0] === 0xff && bytes[1] === 0xd8) {
          const jpeg = path + '.jpg';
          writeFileSync(jpeg, bytes);
          try {
            const converted = spawnSync('/usr/bin/sips', ['-s', 'format', 'png', jpeg, '--out', path], { encoding: 'utf8' });
            if (converted.status !== 0) throw new Error(`capture ${item.name}: JPEG conversion failed: ${converted.error ?? converted.stderr}`);
            bytes = readFileSync(path);
          } finally {
            unlinkSync(jpeg);
          }
        } else {
          writeFileSync(path, bytes);
        }
        result.captures.push(path);
        if (context.judge) {
          const visual = context.judge({ screen: item.name, device: profile?.key ?? 'studio', bytes, diffPath: `${path.slice(0, -4)}.diff.png` });
          result.visual.push(visual);
          if (visual.fail) fail(visual.fail);
        }
        if (profile?.simulator) {
          // A device shot must be the device's own size (ActualResolution), not a thumbnail of it.
          const size = pngSize(bytes);
          (result.device.shots ??= []).push({ path, ...size });
          if (size.width < result.device.width / 2) fail(`capture ${item.name}: ${size.width} px wide on ${result.device.name} (${result.device.width} px); the simulator is not at actual resolution`);
        }
        continue;
      }
      const stepStarted = Date.now();
      const outcome = await luau(client, item.dm, item.code.join('\n'), device);
      result.steps.push({ dm: item.dm, label: item.label, ok: outcome.ok, ms: Date.now() - stepStarted, value: outcome.value, error: outcome.error });
      if (outcome.value && typeof outcome.value === 'object' && outcome.value.metrics) Object.assign(result.metrics, outcome.value.metrics);
      if (!outcome.ok) {
        fail(`${item.dm} ${item.label}: ${outcome.error}`);
        break;
      }
    }
    if (scenario.play) {
      for (const dm of ['Server', 'Client']) {
        const logs = await luau(client, dm, logsSince(since));
        if (!logs.ok) {
          fail(`${dm} console read: ${logs.error}`);
          continue;
        }
        const entries = (logs.value ?? []).filter((entry) => !allowed(entry, context.allow));
        result.errors[dm] = entries;
        if (entries.length) fail(`${entries.length} unexpected ${dm} console error/warning(s): ${entries[0].message}`);
      }
    }
    const departure = result.steps.at(-1);
    if (scenario.leaves && departure?.value?.departureTag) {
      await setPlay(client, false);
      const outcome = await readDeparture(departure.value.departureTag);
      departure.value = outcome.value;
      departure.ok = outcome.ok;
      if (!outcome.ok) fail(`Server ${departure.label}: ${outcome.value}`);
    }
    for (const message of budgetFailures(result, context.budget?.[scenario.id])) fail(message);
  } catch (error) {
    fail(error.message);
  } finally {
    if (previous?.device) {
      try {
        await setPlay(client, false);
        await restoreDevice(client, previous);
      } catch (error) {
        fail(`device reset: ${error.message}`);
      }
    }
  }
  result.durationMs = Date.now() - started;
  return result;
}

// Budget failures (qa/perf-budget.json `scenarios.<id>`) for a scenario's merged step metrics. A missing optional
// metric is listed in result.unmeasured.
export function budgetFailures(result, budget = {}) {
  const failures = [];
  for (const [metric, limit] of Object.entries(budget)) {
    const value = result.metrics?.[metric];
    if (typeof value !== 'number') {
      if (limit.optional) (result.unmeasured ??= []).push(metric);
      else failures.push(`perf metric ${metric} missing`);
    } else if (limit.max !== undefined && value > limit.max) failures.push(`perf ${metric} ${value} > budget ${limit.max}`);
    else if (limit.min !== undefined && value < limit.min) failures.push(`perf ${metric} ${value} < budget ${limit.min}`);
  }
  return failures;
}

export function loadBudget(json, ids) {
  const scenarios = json.scenarios ?? {};
  for (const [id, metrics] of Object.entries(scenarios)) {
    if (!ids.includes(id)) throw new Error(`qa/perf-budget.json budgets unknown scenario ${id}`);
    for (const [metric, limit] of Object.entries(metrics)) if (limit.max === undefined && limit.min === undefined) throw new Error(`qa/perf-budget.json ${id}.${metric} needs max or min`);
  }
  return scenarios;
}

// Infra flake: Studio's asset delivery intermittently refuses a session's assets. True only when every failure
// of the scenario is a console error and every console entry is that refusal.
const ASSET_AUTH = /User is not authorized to access Asset|Requester does not have permission for Asset/;
export function isAssetAuthFlake(result) {
  if (result.status !== 'fail') return false;
  const entries = [...(result.errors?.Server ?? []), ...(result.errors?.Client ?? [])];
  const failures = result.failures ?? [result.failure];
  return entries.length > 0 && entries.every((entry) => ASSET_AUTH.test(entry.message)) && failures.every((f) => /^\d+ unexpected (Server|Client) console error/.test(f ?? ''));
}

// The run itself, on a connected MCP client. Nothing before the sync proof changes Studio: list (read), select
// (refuses Play / ambiguity), sync proof (read-only Edit Luau). Play is started only after a passing proof, and
// stopped at the end only because the target was in Edit when the run began.
// judge: optional capture judge ({ screen, device, bytes, diffPath } -> visual entry, see qa-locks judgeCapture);
// budget: qa/perf-budget.json `scenarios`.
export async function run({ client, scenarios, studioName, dir, allow, sync = syncCheck, log = console.log, profiles = deviceProfiles(), judge = null, budget = {} }) {
  const report = { status: 'pass', studio: null, sync: null, scenarios: [] };
  let started = false;
  try {
    const target = selectStudio(JSON.parse((await client.call('list_roblox_studios')).text).studios ?? [], studioName);
    client.id = target.id;
    report.studio = target.name;
    log(`studio:test on "${target.name}" (${scenarios.length} scenario${scenarios.length === 1 ? '' : 's'})`);
    report.sync = await sync(client);
    const s = report.sync;
    log(`sync ${s.ok ? 'OK' : 'MISMATCH'}: ${s.scripts} scripts (${s.unverified} presence-only), missing ${s.missing.length}, extra ${s.extra.length}, dupes ${s.dupes.length}, different ${s.mismatched.length}`);
    if (!s.ok) {
      const sample = [...s.missing.map((p) => `missing ${p}`), ...s.extra.map((p) => `extra ${p}`), ...s.dupes.map((p) => `dupe ${p}`), ...s.mismatched.map((p) => `different ${p}`)];
      throw new Error(`Studio is not running the files on disk (open roblox-starter, connect Rojo to this checkout): ${sample.slice(0, 8).join('; ')}`);
    }
    started = true;
    // A scenario with devices runs once per profile, in qa/devices.json order (phone first).
    const runs = scenarios.flatMap((scenario) => (scenario.devices?.length ? scenario.devices.map((device) => ({ scenario, device })) : [{ scenario }]));
    for (const { scenario, device } of runs) {
      const attempt = async () => {
        const outcome = await runScenario(client, scenario, { dir, allow, device, judge, budget });
        // The player is gone: never hand a disconnected session to the next scenario or retry.
        if (scenario.leaves) await setPlay(client, false);
        return outcome;
      };
      let result = await attempt();
      for (let retry = 0; retry < 3 && isAssetAuthFlake(result); retry++) {
        log(`RETRY ${result.id}: asset authorization refused (infra): ${result.failure}`);
        const first = result.retriedAfter ?? result.failure;
        await sleep(5000);
        result = await attempt();
        result.retriedAfter = first;
      }
      if (isAssetAuthFlake(result)) result.classification = 'infra';
      report.scenarios.push(result);
      writeFileSync(`${dir}/report.json`, JSON.stringify({ ...report, status: 'incomplete' }, null, 2));
      const label = result.status === 'pass' ? 'PASS' : result.classification === 'infra' ? 'FAIL(infra)' : 'FAIL';
      log(`${label} ${result.id}${result.device ? `@${result.device.profile} [${result.device.name}]` : ''} (${(result.durationMs / 1000).toFixed(1)} s)${result.failure ? `: ${result.failure}` : ''}${result.captures.length ? ` captures: ${result.captures.join(', ')}` : ''}`);
    }
  } catch (error) {
    report.status = 'fail';
    report.failure = error.message;
  } finally {
    if (started) {
      try {
        await setPlay(client, false);
      } catch (error) {
        report.status = 'fail';
        report.failure ??= `stop Play: ${error.message}`;
      }
    }
  }
  const expected = scenarios.reduce((n, s) => n + (s.devices?.length || 1), 0);
  if (report.scenarios.some((s) => s.status !== 'pass') || report.scenarios.length !== expected) report.status = 'fail';
  report.devices = deviceSummary(report.scenarios, profiles);
  for (const d of report.devices) log(`device ${d.profile} [${d.device}]: ${d.captures.join(', ') || 'no capture'}`);
  return report;
}

function option(args, name) {
  const at = args.indexOf(name);
  if (at < 0) return undefined;
  const value = args[at + 1];
  if (!value || value.startsWith('--')) throw new Error(`${name} needs a value`);
  return value;
}

function seatCli(args) {
  const action = args[0];
  const owner = option(args, '--owner');
  if (action === 'status') return console.log(JSON.stringify(seat.status()));
  if (action === 'acquire' || action === 'release') {
    const result = seat[action]({ owner });
    if (!result.ok) throw new Error(result.message);
    return console.log(`${action} studio seat: ${owner}`);
  }
  throw new Error('Usage: pnpm run studio:test seat <acquire|release|status> --owner <name>');
}

// Options of a scenario run. --affected takes an optional ref (default: qa/affected.json `base`).
export function parseArgs(args) {
  const known = new Set(['--only', '--studio', '--affected', '--list', '--ticket', '--update-baselines']);
  for (const arg of args) if (arg.startsWith('--') && !known.has(arg)) throw new Error(`Unknown option ${arg} (--only a,b | --affected [ref] [--list] | --ticket <tickets/...md> | --update-baselines | --studio <name>)`);
  const at = args.indexOf('--affected');
  const next = at >= 0 ? args[at + 1] : undefined;
  const parsed = {
    only: option(args, '--only')?.split(','),
    affected: at >= 0 ? { ref: next && !next.startsWith('--') ? next : undefined } : null,
    list: args.includes('--list'),
    ticket: option(args, '--ticket'),
    updateBaselines: args.includes('--update-baselines'),
    studio: option(args, '--studio'),
  };
  if (parsed.only && parsed.affected) throw new Error('--affected and --only are exclusive');
  if (parsed.list && !parsed.affected) throw new Error('--list goes with --affected');
  parsed.full = !parsed.only && !parsed.affected && !parsed.updateBaselines;
  return parsed;
}

function lockCli(args) {
  if (args.includes('--theme')) {
    const result = lockTheme({ round: option(args, '--round'), ticket: option(args, '--ticket') });
    console.log(`Theme ${result.themeHash.slice(0, 12)} approved from round ${result.round} (${result.ticket}); commit qa/locks.json with the round`);
    return;
  }
  const round = option(args, '--round');
  if (!round) throw new Error('Usage: pnpm run studio:test lock --round <id> [--screen a,b] | lock --theme --ticket tickets/<t>.md --round <id>');
  const result = lockRound({ round, screens: option(args, '--screen')?.split(',') });
  console.log(`locked from round ${result.round}: ${result.locked.join(', ')} (Theme ${result.themeHash.slice(0, 12)}); commit qa/locks.json and qa/baselines with the round`);
}

async function main(args) {
  process.chdir(fileURLToPath(new URL('../', import.meta.url)));
  process.env = toolchainEnv();
  if (args[0] === 'seat') return seatCli(args.slice(1));
  if (args[0] === 'lock') return lockCli(args.slice(1));
  const opts = parseArgs(args);
  const files = scenarioFiles();
  const ids = Object.keys(files).sort();
  let only = opts.only;
  if (opts.affected) {
    const plan = planAffected(opts.affected.ref, ids);
    console.log(plan.lines.join('\n'));
    only = plan.ids;
    if (opts.list) return; // selection only: never touches Studio
  }
  const unknown = (only ?? []).filter((id) => !ids.includes(id));
  if (unknown.length) throw new Error(`Unknown scenario id(s): ${unknown.join(', ')} (have: ${ids.join(', ')})`);
  const scenarios = ids.filter((id) => !only || only.includes(id)).map((id) => withFeatureHarness(parseScenario(id, readFileSync(files[id], 'utf8')), files[id]));
  const locks = loadLocks();
  if (opts.updateBaselines) {
    const hits = lockedCaptures(scenarios, locks);
    if (hits.length) throw new Error(LOCKED_REFUSAL(hits, locks));
  }
  const ticket = opts.ticket ? readTicket(opts.ticket) : null;
  const state = lockState(locks, themeHash(), ticket);
  if (state.reapproval.length) console.log(`owner re-approval needed: the Theme changed since ${state.reapproval.join(', ')} ${state.reapproval.length === 1 ? 'was' : 'were'} locked; reported, not failed (the gate refuses until a new round is locked)`);
  if (ticket) console.log(`ticket ${ticket.path} reopens: ${ticket.reopens.join(', ') || 'nothing'}`);
  const budget = loadBudget(JSON.parse(readFileSync('qa/perf-budget.json', 'utf8')), ids);
  preflight();
  // STUDIO_SEAT_OWNER: run inside a seat the caller already holds; the caller releases it.
  const callerSeat = process.env.STUDIO_SEAT_OWNER;
  const owner = callerSeat || `studio-test:${process.pid}:${new Date().toISOString()}`;
  if (callerSeat) {
    const holder = seat.status();
    if (holder?.owner !== callerSeat) throw new Error(`STUDIO_SEAT_OWNER=${callerSeat} but the seat is held by ${holder?.owner ?? 'nobody'}`);
  } else {
    const held = seat.acquire({ owner, pid: process.pid });
    if (!held.ok) throw new Error(held.message);
    if (held.reclaimed) console.log(`reclaimed the Studio seat from ${held.reclaimed.owner} (process gone)`);
  }
  const runId = new Date().toISOString().replace(/[:.]/g, '-');
  const dir = `qa/runs/${runId}`;
  mkdirSync(dir, { recursive: true });
  const client = new StudioClient();
  let report;
  try {
    await client.init();
    const judge = (capture) => judgeCapture({ ...capture, locks, state, updateBaselines: opts.updateBaselines });
    report = await run({ client, scenarios, studioName: opts.studio, dir, allow: JSON.parse(readFileSync('qa/console-allow.json', 'utf8')).patterns, judge, budget });
  } catch (error) {
    report = { status: 'fail', failure: error.message, scenarios: [] };
  } finally {
    client.close();
    if (!callerSeat) seat.release({ owner });
  }
  Object.assign(report, { runId, treeHash: treeHash(), full: opts.full, partial: !opts.full, locks: state, finishedAt: new Date().toISOString() });
  writeFileSync(`${dir}/report.json`, JSON.stringify(report, null, 2));
  // Only a full run is gate evidence: a partial run never replaces it.
  if (opts.full) writeFileSync(LAST_RUN, JSON.stringify(report, null, 2));
  if (report.failure) console.error(report.failure);
  const reopened = (report.scenarios ?? []).flatMap((s) => s.visual ?? []).filter((v) => v.status === 'reopened');
  if (reopened.length) console.log(`owner re-approval needed (reopened, changed): ${reopened.map((v) => `${v.screen}@${v.device}`).join(', ')}`);
  console.log(`${report.status.toUpperCase()} run ${runId}: ${dir}/report.json${opts.full ? ` (gate evidence: ${LAST_RUN})` : ` (partial: ${LAST_RUN} left as is)`}`);
  process.exitCode = report.status === 'pass' ? 0 : 1;
}

if (process.argv[1] === fileURLToPath(import.meta.url)) {
  main(process.argv.slice(2)).catch((error) => {
    console.error(error.message);
    process.exitCode = 1;
  });
}
