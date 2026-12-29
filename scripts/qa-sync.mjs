// Proof that the connected Studio runs the files on disk: every Rojo-mapped script (from the sourcemap)
// is hashed on disk and read back from Studio, then compared path by path. Used by `pnpm run studio:test`
// before any scenario runs; a mismatch makes the run invalid. The same diff catches a stale Rojo session,
// duplicate modules and scripts left behind in mapped services.
import { createHash } from 'node:crypto';
import { readFileSync } from 'node:fs';

// 32-bit FNV-1a over bytes. Mirrored byte for byte by STUDIO_MANIFEST (Luau) below.
export function fnv(bytes) {
  let h = 0x811c9dc5;
  for (const b of bytes) h = Math.imul(h ^ b, 16777619) >>> 0;
  return h;
}

const lf = (bytes) => Buffer.from(bytes.toString('latin1').replace(/\r\n/g, '\n'), 'latin1');

const SCRIPT = new Set(['Script', 'LocalScript', 'ModuleScript']);

// { "Service/Child/Module": { class, hash, length } } for every mapped script. Scripts Rojo generates from
// non-Lua files (wally.toml) have no comparable source: they are checked for presence and class only.
export function diskManifest(sourcemap, read = (path) => readFileSync(path)) {
  const out = {};
  const walk = (node, path) => {
    if (SCRIPT.has(node.className) && path.length) {
      const file = (node.filePaths ?? []).find((f) => f.endsWith('.luau') || f.endsWith('.lua'));
      // Studio stores sources with LF; vendored packages may ship CRLF (same content).
      const bytes = file ? lf(read(file)) : null;
      out[path.join('/')] = { class: node.className, hash: bytes ? fnv(bytes) : null, length: bytes ? bytes.length : null };
    }
    for (const child of node.children ?? []) walk(child, [...path, child.name]);
  };
  walk(sourcemap, []);
  return out;
}

export const services = (sourcemap) => (sourcemap.children ?? []).map((c) => c.name);

// Luau for the Edit datamodel: lists every LuaSourceContainer under the mapped services as
// [path, class, hash, length]. No yields (execute_luau loses output from yielding code).
export function studioManifestLuau(serviceNames) {
  return `local out = {}
local function fnv(s)
	local h = 0x811c9dc5
	for i = 1, #s do
		h = bit32.bxor(h, string.byte(s, i))
		h = (h * 403 + bit32.lshift(h, 24)) % 4294967296 -- h * 16777619 mod 2^32 without float overflow
	end
	return h
end
for _, name in ${JSON.stringify(serviceNames).replace('[', '{').replace(/]$/, '}')} do
	local service = game:GetService(name)
	for _, d in service:GetDescendants() do
		if d:IsA("LuaSourceContainer") then
			local path, n = {}, d
			while n and n ~= game do
				table.insert(path, 1, n.Name)
				n = n.Parent
			end
			local ok, source = pcall(function() return (d :: any).Source end)
			source = if ok and type(source) == "string" then source else ""
			table.insert(out, { table.concat(path, "/"), d.ClassName, fnv(source), #source })
		end
	end
end
return out`;
}

// Compare disk against Studio rows; ok only when nothing is missing, extra, duplicated or different.
export function compareManifests(disk, rows) {
  const seen = new Map();
  const dupes = [];
  for (const [path, cls, hash, length] of rows) {
    if (seen.has(path)) dupes.push(path);
    else seen.set(path, { class: cls, hash, length });
  }
  const missing = [], mismatched = [], extra = [];
  let unverified = 0;
  for (const [path, want] of Object.entries(disk)) {
    const got = seen.get(path);
    if (!got) missing.push(path);
    else if (got.class !== want.class) mismatched.push(`${path} (class ${got.class}, disk ${want.class})`);
    else if (want.hash === null) unverified++;
    else if (got.hash !== want.hash || got.length !== want.length) mismatched.push(`${path} (${got.length} vs disk ${want.length} bytes)`);
  }
  for (const path of seen.keys()) if (!(path in disk)) extra.push(path);
  const hash = createHash('sha256');
  for (const path of Object.keys(disk).sort()) hash.update(`${path}\0${disk[path].class}\0${disk[path].hash}\0`);
  const ok = !missing.length && !extra.length && !dupes.length && !mismatched.length;
  return { ok, hash: hash.digest('hex'), scripts: Object.keys(disk).length, unverified, missing, extra, dupes: [...new Set(dupes)], mismatched };
}
