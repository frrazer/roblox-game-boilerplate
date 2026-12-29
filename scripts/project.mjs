import { spawnSync } from 'node:child_process';
import { existsSync, mkdirSync, readdirSync, readFileSync, writeFileSync } from 'node:fs';
import { fileURLToPath } from 'node:url';
import { releaseBlocker } from '../tools/validation/release.mjs';
import { assertOneCheckout } from './one-checkout.mjs';
import { tool, toolchainEnv } from './toolchain.mjs';

process.chdir(fileURLToPath(new URL('../', import.meta.url)));
process.env = toolchainEnv();
// Pinned tools (rojo, stylua, lune...) run by absolute path from the toolchain (scripts/toolchain.mjs).
function run(command, args = []) {
  const result = spawnSync(tool(command), args, { stdio: 'inherit', env: process.env });
  if (result.error) throw new Error(`${command}: ${result.error.message}. See README.md prerequisites.`);
  if (result.status !== 0) throw new Error(`${command} failed (${result.status ?? result.signal})`);
}
function sourcemap() {
  run('rojo', ['sourcemap', 'default.project.json', '--output', 'sourcemap.json']);
}
function build() {
  mkdirSync('build', { recursive: true });
  run('rojo', ['build', 'default.project.json', '--output', 'build/starter.rbxlx']);
}
function typecheck() {
  if (!existsSync('globalTypes.d.luau')) throw new Error('Run pnpm run setup first.');
  sourcemap();
  run('luau-lsp', ['analyze', '--definitions=globalTypes.d.luau', '--sourcemap=sourcemap.json', './src']);
}
// Every Node test file under scripts/ and tools/ (a removed module takes its tests with it).
function nodeTests() {
  return ['scripts', 'tools']
    .filter((dir) => existsSync(dir))
    .flatMap((dir) => readdirSync(dir, { recursive: true }).map((name) => `${dir}/${name}`.replaceAll('\\', '/')))
    .filter((path) => path.endsWith('.test.mjs'))
    .sort();
}
// The UI kit contract (docs/design-system.md, "Contract scan"): every file of src/client.
function uiCheck() {
  run(process.execPath, ['scripts/ui-scan.mjs']);
}
function test() {
  run(process.execPath, ['--test', ...nodeTests()]);
  run('lune', ['run', 'tests/run.luau']);
}
async function publish(target, flags) {
  const places = JSON.parse(readFileSync('places.json', 'utf8'));
  const place = places[target];
  if (!place) throw new Error(`Usage: pnpm run publish <${Object.keys(places).join('|')}>`);
  if (target === 'prod') {
    if (!flags.includes('--confirm-prod')) throw new Error('Publishing to prod requires --confirm-prod.');
    // The owner's 5-point phone checklist on the test build must be all yes (docs/release.md).
    const blocker = releaseBlocker(process.cwd());
    if (blocker) throw new Error(`Release blocked by the owner checklist: ${blocker}. See docs/release.md.`);
  }
  if (!place.universeId || !place.placeId) throw new Error(`Set universeId and placeId for "${target}" in places.json first.`);
  const key = process.env.ROBLOX_API_KEY;
  if (!key) throw new Error('Set ROBLOX_API_KEY (Open Cloud key with universe-places write) in your shell.');
  build();
  const url = `https://apis.roblox.com/universes/v1/${place.universeId}/places/${place.placeId}/versions?versionType=Published`;
  const response = await fetch(url, {
    method: 'POST',
    headers: { 'x-api-key': key, 'Content-Type': 'application/xml' },
    body: readFileSync('build/starter.rbxlx'),
    signal: AbortSignal.timeout(120000),
  });
  const text = await response.text();
  if (!response.ok) throw new Error(`Publish failed: HTTP ${response.status} ${text.slice(0, 300)}`);
  console.log(`Published ${target} place ${place.placeId}, version ${JSON.parse(text).versionNumber}.`);
}
const command = process.argv[2];
try {
  switch (command) {
    case 'setup': {
      run('rokit', ['install']);
      const response = await fetch('https://raw.githubusercontent.com/JohnnyMorganz/luau-lsp/1.69.0/scripts/globalTypes.d.luau', { signal: AbortSignal.timeout(30000) });
      if (!response.ok) throw new Error(`Roblox types download failed: HTTP ${response.status}`);
      writeFileSync('globalTypes.d.luau', await response.text());
      run('wally', ['install']);
      sourcemap();
      for (const folder of ['Packages/', 'ServerPackages/']) run('wally-package-types', ['--sourcemap', 'sourcemap.json', folder]);
      if (existsSync('.git')) run('git', ['config', 'core.hooksPath', '.githooks']);
      break;
    }
    case 'setup:art':
      run('python3', ['-m', 'venv', '.venv']);
      run(process.platform === 'win32' ? '.venv/Scripts/python.exe' : '.venv/bin/python', ['-m', 'pip', 'install', '-r', 'requirements-art.lock']);
      break;
    case 'dev': run('rojo', ['serve', 'default.project.json', '--address', '127.0.0.1']); break;
    case 'build': build(); break;
    case 'publish': await publish(process.argv[3], process.argv.slice(4)); break;
    case 'typecheck': typecheck(); break;
    case 'format': run('stylua', ['src', 'tests']); break;
    case 'test': test(); break;
    case 'ui:check': uiCheck(); break;
    case 'check':
      assertOneCheckout();
      run('stylua', ['--check', 'src', 'tests']);
      uiCheck();
      typecheck();
      test();
      build();
      break;
    case 'doctor':
      for (const name of ['rokit', 'rojo', 'wally', 'stylua', 'luau-lsp', 'lune', 'python3']) {
        let result = { status: 1 };
        try {
          result = spawnSync(tool(name), ['--version'], { encoding: 'utf8' });
        } catch {}
        console.log(`${name}: ${result.status === 0 ? result.stdout.trim() : 'MISSING'}`);
      }
      console.log('Studio MCP must be checked from each agent session; CLI availability does not prove connectivity.');
      console.log('Art tools: run .agents/skills/roblox-skills-setup/scripts/check_setup.py (optional).');
      break;
    default: throw new Error(`Unknown command: ${command}`);
  }
} catch (error) {
  console.error(error.message);
  process.exitCode = 1;
}
