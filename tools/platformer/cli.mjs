// Platformer module commands, with the pinned toolchain (scripts/toolchain.mjs).
//   node tools/platformer/cli.mjs prove [level.luau] [out-dir]   offline jump check + Plans
import { spawnSync } from 'node:child_process';
import { fileURLToPath } from 'node:url';
import { tool, toolchainEnv } from '../../scripts/toolchain.mjs';

const root = fileURLToPath(new URL('../../', import.meta.url));
process.chdir(root);
process.env = toolchainEnv();

function run(command, args, cwd) {
  const result = spawnSync(tool(command), args, { stdio: 'inherit', cwd, env: process.env });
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
