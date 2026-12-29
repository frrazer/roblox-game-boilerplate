// The Studio seat: one agent drives the owner's Studio at a time. A machine-wide lease file, shared by every
// checkout on this Mac (the Studio is shared, not the repo). `pnpm run studio:test` takes a lease tied to its pid,
// reclaimable once that process is gone; an agent's manual hold (`pnpm run studio:test seat acquire --owner <name>`)
// has no pid and never expires: explicit release or handoff only. Never delete another owner's lease.
import { mkdirSync, readFileSync, rmSync, statSync, unlinkSync, writeFileSync } from 'node:fs';
import { homedir } from 'node:os';
import { join, resolve } from 'node:path';

export const defaultRoot = () => process.env.STUDIO_SEAT_ROOT || resolve(homedir(), '.cache/roblox-studio-seat');

export function alive(pid) {
  try {
    process.kill(pid, 0);
    return true;
  } catch (error) {
    return error.code === 'EPERM'; // exists, owned by another user
  }
}

const GUARD_STALE_MS = 10000;
const sleepSync = (ms) => Atomics.wait(new Int32Array(new SharedArrayBuffer(4)), 0, 0, ms);

// mkdir is atomic: the guard serialises read-check-write between concurrent callers.
function guarded(root, fn) {
  mkdirSync(root, { recursive: true });
  const guard = join(root, 'studio.guard');
  for (let waited = 0; ; waited += 20) {
    try {
      mkdirSync(guard);
      break;
    } catch (error) {
      if (error.code !== 'EEXIST') throw error;
      try {
        if (Date.now() - statSync(guard).mtimeMs > GUARD_STALE_MS) rmSync(guard, { recursive: true, force: true });
      } catch {}
      if (waited > 5000) throw new Error(`Studio seat guard ${guard} stuck`);
      sleepSync(20);
    }
  }
  try {
    return fn(join(root, 'studio.owner.json'));
  } finally {
    rmSync(guard, { recursive: true, force: true });
  }
}

function holder(file) {
  try {
    return JSON.parse(readFileSync(file, 'utf8'));
  } catch (error) {
    if (error.code === 'ENOENT') return null;
    throw error;
  }
}

// A pid lease is stale once its process is gone; a lease without pid is an explicit hold and never stale.
export const isStale = (lease, isAlive = alive) => typeof lease.pid === 'number' && !isAlive(lease.pid);

function describe(lease) {
  const age = Math.round((Date.now() - (lease.acquiredAt ?? Date.now())) / 1000);
  return `${lease.owner}${lease.pid ? ` (pid ${lease.pid})` : ''}, held ${Math.floor(age / 60)} min ${age % 60} s`;
}

// { ok, lease, reclaimed? } or { ok: false, holder, message }.
export function acquire({ owner, pid, root = defaultRoot(), isAlive = alive }) {
  if (!owner) throw new Error('seat: --owner is required');
  return guarded(root, (file) => {
    const current = holder(file);
    let reclaimed = null;
    if (current && current.owner !== owner) {
      if (!isStale(current, isAlive)) return { ok: false, holder: current, message: `Studio seat held by ${describe(current)}; wait for it or arrange an explicit handoff, never steal it` };
      reclaimed = current;
    }
    if (current && current.owner === owner) return { ok: true, lease: current };
    const lease = { owner, acquiredAt: Date.now(), ...(pid ? { pid } : {}) };
    writeFileSync(file, JSON.stringify(lease) + '\n');
    return { ok: true, lease, reclaimed };
  });
}

export function release({ owner, root = defaultRoot() }) {
  if (!owner) throw new Error('seat: --owner is required');
  return guarded(root, (file) => {
    const current = holder(file);
    if (!current) return { ok: true };
    if (current.owner !== owner) return { ok: false, holder: current, message: `Studio seat held by ${describe(current)}, not ${owner}; not released` };
    unlinkSync(file);
    return { ok: true };
  });
}

export function status({ root = defaultRoot() } = {}) {
  return guarded(root, holder);
}
