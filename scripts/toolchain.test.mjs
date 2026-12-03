// The pinned toolchain helper (scripts/toolchain.mjs): absolute tool paths, one PATH prepend, and no other Node
// command spawning a pinned tool by its bare name or prepending ~/.rokit/bin itself.
import assert from 'node:assert/strict';
import { mkdtempSync, readdirSync, readFileSync, rmSync, writeFileSync } from 'node:fs';
import { tmpdir } from 'node:os';
import { delimiter, join } from 'node:path';
import test from 'node:test';
import { PINNED, tool, toolchainEnv } from './toolchain.mjs';

test('a pinned tool resolves to its absolute path; other commands are unchanged; a missing one fails', () => {
  const dir = mkdtempSync(join(tmpdir(), 'toolchain-'));
  try {
    const name = process.platform === 'win32' ? 'stylua.exe' : 'stylua';
    writeFileSync(join(dir, name), '');
    assert.equal(tool('stylua', dir), join(dir, name));
    assert.equal(tool('git', dir), 'git');
    assert.throws(() => tool('rojo', dir), /not installed/);
  } finally {
    rmSync(dir, { recursive: true, force: true });
  }
});

test('toolchainEnv puts the toolchain first on PATH, once', () => {
  const env = toolchainEnv({ PATH: '/usr/bin' }, '/pinned');
  assert.equal(env.PATH, `/pinned${delimiter}/usr/bin`);
  assert.equal(toolchainEnv(env, '/pinned').PATH, env.PATH);
});

test('no Node command spawns a pinned tool by bare name or prepends the toolchain itself', () => {
  const files = ['scripts', 'tools']
    .flatMap((dir) => readdirSync(dir, { recursive: true }).map((name) => `${dir}/${name}`.replaceAll('\\', '/')))
    .filter((path) => path.endsWith('.mjs') && !path.endsWith('.test.mjs') && path !== 'scripts/toolchain.mjs');
  const bare = new RegExp(`\\bspawn(?:Sync)?\\(\\s*'(${[...PINNED].join('|')})'`);
  const problems = [];
  for (const path of files) {
    const source = readFileSync(path, 'utf8');
    if (bare.test(source)) problems.push(`${path}: bare pinned tool spawn (use tool() from scripts/toolchain.mjs)`);
    if (source.includes(".rokit/bin'") || source.includes("'.rokit'")) problems.push(`${path}: own toolchain PATH (use toolchainEnv())`);
  }
  assert.deepEqual(problems, []);
});
