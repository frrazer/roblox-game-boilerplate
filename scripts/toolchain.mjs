// The pinned toolchain (rokit.toml, installed by Rokit in ~/.rokit/bin). Every Node command runs these tools by
// absolute path, so a Homebrew rojo or stylua of another version on PATH never shadows them, and hands its children
// toolchainEnv() so a nested call (a Lune test running `lune`) resolves the same binaries.
import { existsSync } from 'node:fs';
import { homedir } from 'node:os';
import { delimiter, join } from 'node:path';

export const TOOLCHAIN = join(homedir(), '.rokit', 'bin');
export const PINNED = new Set(['rokit', 'rojo', 'wally', 'stylua', 'wally-package-types', 'luau-lsp', 'lune']);

// The absolute path of a pinned tool; any other command name is returned unchanged.
export function tool(name, dir = TOOLCHAIN) {
  if (!PINNED.has(name)) return name;
  const path = join(dir, process.platform === 'win32' ? `${name}.exe` : name);
  if (!existsSync(path)) throw new Error(`${name} is not installed in ${dir}: run \`pnpm run setup\` (rokit install).`);
  return path;
}

// An environment with the toolchain first on PATH.
export function toolchainEnv(env = process.env, dir = TOOLCHAIN) {
  const path = env.PATH ?? '';
  return path.split(delimiter)[0] === dir ? { ...env } : { ...env, PATH: dir + delimiter + path };
}
