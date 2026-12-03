// Platformer module commands, with the pinned toolchain (~/.rokit/bin) on PATH.
//   node tools/platformer/cli.mjs prove [level.luau] [out-dir]   offline jump check + Plans
// The module's removal (`pnpm run platformer:removable`) is the generic feature tool: tools/features/features.json
// lists its paths and `node tools/features/cli.mjs removable platformer` proves the core passes check without it.
import { spawnSync } from 'node:child_process';
import { homedir } from 'node:os';
import { delimiter, resolve } from 'node:path';
import { fileURLToPath } from 'node:url';

const root = fileURLToPath(new URL('../../', import.meta.url));
process.chdir(root);
process.env.PATH = resolve(homedir(), '.rokit/bin') + delimiter + process.env.PATH;

function run(command, args, cwd) {
  const result = spawnSync(command, args, { stdio: 'inherit', cwd, env: process.env });
  if (result.error) throw new Error(`${command}: ${result.error.message}`);
  return result.status ?? 1;
}

const [command, ...args] = process.argv.slice(2).filter((arg) => arg !== '--');
if (command === 'prove') {
  process.exitCode = run('lune', ['run', 'tools/platformer/prove.luau', ...args], root);
} else {
  console.error('Usage: node tools/platformer/cli.mjs prove [level] [out]');
  process.exitCode = 1;
}
