// Platformer module commands, with the pinned toolchain (~/.rokit/bin) on PATH.
//   node tools/platformer/cli.mjs prove [level.luau] [out-dir]   offline jump check + Plans
//   node tools/platformer/cli.mjs removable                      proves the core passes check without the module
import { spawnSync } from 'node:child_process';
import { cpSync, mkdtempSync, readFileSync, rmSync, writeFileSync } from 'node:fs';
import { homedir, tmpdir } from 'node:os';
import { basename, delimiter, join, resolve } from 'node:path';
import { fileURLToPath } from 'node:url';

const root = fileURLToPath(new URL('../../', import.meta.url));
process.chdir(root);
process.env.PATH = resolve(homedir(), '.rokit/bin') + delimiter + process.env.PATH;

// Everything that belongs to the module. Deleting these is the whole removal (docs/features/platformer.md).
const MODULE = [
  'src/shared/Platformer',
  'src/server/Services/PlatformerService',
  'src/client/Controllers/PlatformerController.luau',
  'tools/platformer',
  'tests/platformer.luau',
  'tests/platformer-service.luau',
  'tests/platformer-fixture-impossible.luau',
  'tests/platformer-tester.luau',
  'tests/platformer-rhythm.luau',
  'tests/e2e/stage-play-slow.luau',
  'tests/e2e/stage-play-fast.luau',
  'tests/e2e/stage-play-out-of-reach.luau',
  'tests/e2e/stage-play-frozen-mover.luau',
  'tests/e2e/stage-play-no-effect-pickup.luau',
];
const SKIP = new Set(['.git', 'node_modules', '.venv', 'build', 'work']);

function run(command, args, cwd) {
  const result = spawnSync(command, args, { stdio: 'inherit', cwd, env: process.env });
  if (result.error) throw new Error(`${command}: ${result.error.message}`);
  return result.status ?? 1;
}

const [command, ...args] = process.argv.slice(2).filter((arg) => arg !== '--');
if (command === 'prove') {
  process.exitCode = run('lune', ['run', 'tools/platformer/prove.luau', ...args], root);
} else if (command === 'removable') {
  const copy = mkdtempSync(join(tmpdir(), 'starter-without-platformer-'));
  try {
    cpSync(root, copy, { recursive: true, verbatimSymlinks: true, filter: (source) => !SKIP.has(basename(source)) });
    for (const path of MODULE) rmSync(join(copy, path), { recursive: true, force: true });
    const runner = join(copy, 'tests/run.luau');
    writeFileSync(runner, readFileSync(runner, 'utf8').split('\n').filter((line) => !line.includes('./platformer')).join('\n'));
    console.log(`Running check without the platformer module in ${copy}`);
    const status = run(process.execPath, ['scripts/project.mjs', 'check'], copy);
    console.log(status === 0 ? 'OK the core passes check with the platformer module removed' : 'FAILED: the core depends on the platformer module');
    process.exitCode = status;
  } finally {
    rmSync(copy, { recursive: true, force: true });
  }
} else {
  console.error('Usage: node tools/platformer/cli.mjs <prove [level] [out] | removable>');
  process.exitCode = 1;
}
