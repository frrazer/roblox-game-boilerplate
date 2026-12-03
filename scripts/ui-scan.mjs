// UI kit contract scanner (docs/design-system.md, "Contract scan"), ported from Steal the Speed's ui-scan.
// Token based, deliberately no evaluator: dynamic requires and computed GUI construction fail closed.
// `node scripts/ui-scan.mjs` scans the whole tree; `--kit` scans only the kit and the screens built on it (files that
// require the facade). `pnpm run check` runs `--kit` (`pnpm run ui:check`): a screen enters the scan when it adopts
// the kit; there is no allowlist. The ui-colour rule (no constant colour outside Theme) is enforced on every client
// file, kit scope or not. The whole-tree output lists what the older screens still have to fix.
import { existsSync, readdirSync, readFileSync, statSync } from 'node:fs';
import { resolve } from 'node:path';
import { fileURLToPath } from 'node:url';

export const RULES = ['ui-construction', 'ui-internals', 'ui-layer-graph', 'ui-values', 'ui-metrics', 'ui-theme', 'ui-motion', 'ui-colour'];
// Enforced on every client file, in the kit scope or not: a constant colour lives in Theme (UI.Theme.World for
// highlights, beams and parts), never in a controller or screen.
export const EVERYWHERE = new Set(['ui-colour']);
export const KIT = 'src/client/UI/';
const THEME = `${KIT}Theme.luau`;
const number = (value) => Number(value.replaceAll('_', ''));

export function filesUnder(path) {
  if (!existsSync(path)) return [];
  if (!statSync(path).isDirectory()) return [path];
  return readdirSync(path).sort().flatMap((name) => filesUnder(`${path}/${name}`));
}

export function tokenize(source) {
  return lex(source).tokens;
}
function lex(source, stopAtBrace = false) {
  const tokens = [];
  let i = 0;
  let line = 1;
  let braces = 0;
  const advance = (end) => {
    line += (source.slice(i, end).match(/\n/g) ?? []).length;
    i = end;
  };
  const longEnd = (start) => {
    const open = source.slice(start).match(/^\[(=*)\[/);
    if (!open) return null;
    const close = `]${open[1]}]`;
    const end = source.indexOf(close, start + open[0].length);
    return { end: end < 0 ? source.length : end + close.length, value: source.slice(start + open[0].length, end < 0 ? source.length : end) };
  };
  while (i < source.length) {
    if (stopAtBrace && source[i] === '}' && braces === 0) break;
    if (/\s/.test(source[i])) { advance(i + 1); continue; }
    if (source.startsWith('--', i)) {
      const long = longEnd(i + 2);
      const newline = source.indexOf('\n', i);
      advance(long?.end ?? (newline < 0 ? source.length : newline));
      continue;
    }
    if (source[i] === '`') {
      // Interpolated string: literal chunks, and the tokens of every {expression}.
      advance(i + 1);
      let chunkStart = i;
      let chunkLine = line;
      const chunk = () => tokens.push({ kind: 'interpolation', value: source.slice(chunkStart, i), line: chunkLine });
      while (i < source.length && source[i] !== '`') {
        if (source[i] === '\\') { advance(Math.min(i + 2, source.length)); continue; }
        if (source[i] === '{') {
          chunk();
          advance(i + 1);
          const baseLine = line;
          const expression = lex(source.slice(i), true);
          for (const token of expression.tokens) tokens.push({ ...token, line: token.line + baseLine - 1 });
          advance(Math.min(i + expression.end + 1, source.length));
          chunkStart = i;
          chunkLine = line;
        } else advance(i + 1);
      }
      chunk();
      advance(Math.min(i + 1, source.length));
      continue;
    }
    const atLine = line;
    const long = longEnd(i);
    let kind = 'symbol';
    let value;
    if (long) { kind = 'string'; value = long.value; advance(long.end); }
    else if ('"\''.includes(source[i])) {
      const quote = source[i];
      let end = i + 1;
      value = '';
      while (end < source.length && source[end] !== quote) {
        if (source[end] === '\\') { value += source[end + 1] ?? ''; end += 2; } else value += source[end++];
      }
      kind = 'string';
      advance(Math.min(end + 1, source.length));
    } else {
      const match = source.slice(i).match(/^[A-Za-z_][\w]*|^(?:0[xX][\da-fA-F_]+|0[bB][01_]+|(?:\d[\d_]*(?:\.[\d_]*)?|\.\d[\d_]*)(?:[eE][+-]?[\d_]+)?)|^(?:==|~=|<=|>=|::|\.\.|\+=|-=|\*=|\/=|\/\/)/);
      value = match?.[0] ?? source[i];
      if (/^[A-Za-z_]/.test(value)) kind = 'identifier';
      else if (/^(\d|\.\d)/.test(value)) kind = 'number';
      advance(i + value.length);
    }
    if (kind === 'symbol' && value === '{') braces++;
    if (kind === 'symbol' && value === '}') braces--;
    tokens.push({ kind, value, line: atLine });
  }
  return { tokens, end: i };
}

function reporter(path) {
  const findings = [];
  const seen = new Set();
  return {
    findings,
    add(rule, token, message) {
      const line = token?.line ?? 1;
      if (seen.has(`${rule}:${line}`)) return;
      seen.add(`${rule}:${line}`);
      findings.push({ path, line, rule, message });
    },
  };
}

// Rojo node path of every mapped file; init.luau represents its folder.
export function rojoIndex(project, paths) {
  const byFile = new Map();
  const byNode = new Map();
  function walk(spec, node) {
    if (!spec || typeof spec !== 'object') return;
    if (spec.$path) {
      const base = spec.$path.replace(/\/$/, '');
      for (const file of paths.filter((p) => p === base || p.startsWith(`${base}/`))) {
        let tail = file === base ? '' : file.slice(base.length + 1);
        tail = tail.replace(/(?:^|\/)init(?:\.client|\.server)?\.luau?$/, '').replace(/(?:\.client|\.server)?\.luau?$/, '').replace(/\.model\.json$/, '');
        const name = [node, tail].filter(Boolean).join('/');
        byFile.set(file, name);
        byNode.set(name, file);
      }
    }
    for (const [key, child] of Object.entries(spec)) if (!key.startsWith('$')) walk(child, [node, key].filter(Boolean).join('/'));
  }
  walk(project.tree, '');
  return { byFile, byNode };
}

function callArgs(tokens, open) {
  if (tokens[open]?.value !== '(') return null;
  let depth = 0;
  let start = open + 1;
  const args = [];
  for (let i = open; i < tokens.length; i++) {
    const v = tokens[i].value;
    if (tokens[i].kind === 'symbol' && ['(', '{', '['].includes(v)) depth++;
    if (tokens[i].kind === 'symbol' && [')', '}', ']'].includes(v)) depth--;
    if (!depth) { args.push(tokens.slice(start, i)); return { args, end: i + 1 }; }
    if (depth === 1 && v === ',') { args.push(tokens.slice(start, i)); start = i + 1; }
  }
  return null;
}

// A static reference (`script.Parent.X`, `game:GetService("Y")`, `x:WaitForChild("Z")`) through local aliases.
function reference(tokens, start, aliases) {
  const first = tokens[start];
  if (!first) return null;
  if (first.kind === 'string') return { value: `literal:${first.value}`, end: start + 1 };
  let value = aliases.get(first.value) ?? first.value;
  let i = start + 1;
  while (i < tokens.length) {
    if (tokens[i].value === '.' && tokens[i + 1]?.kind === 'identifier') {
      const member = tokens[i + 1].value;
      value = member === 'Parent' && value.startsWith('@') ? value.slice(0, value.lastIndexOf('/')) : `${value}/${member}`;
      i += 2;
    } else if (tokens[i].value === ':' && tokens[i + 2]?.value === '(') {
      const method = tokens[i + 1].value;
      const call = callArgs(tokens, i + 2);
      if (!call || call.args[0]?.length !== 1 || call.args[0][0]?.kind !== 'string') break;
      const name = call.args[0][0].value;
      if (value === 'game' && method === 'GetService') value = `@/${name}`;
      else if (['WaitForChild', 'FindFirstChild'].includes(method)) value += `/${name}`;
      else break;
      i = call.end;
    } else break;
  }
  return { value, end: i };
}

const guiClass = (name) => /^(?:ScreenGui|SurfaceGui|BillboardGui|Frame|ScrollingFrame|CanvasGroup|TextLabel|TextButton|TextBox|ImageLabel|ImageButton|ViewportFrame|VideoFrame|UI\w+)$/.test(name);
const STYLE = new Set(['TextSize', 'Font', 'FontFace', 'TextColor3', 'TextStrokeColor3', 'TextStrokeTransparency', 'BackgroundColor3', 'BackgroundTransparency', 'ImageColor3', 'ImageTransparency', 'Image', 'ZIndex', 'DisplayOrder', 'BorderColor3', 'BorderSizePixel']);
const METRICS = new Set(['TextSize', 'ZIndex', 'DisplayOrder', 'Thickness', 'Padding', 'Width', 'Height', 'Gap', 'Radius', 'ScrollBarThickness']);
const inKit = (path) => path.startsWith(KIT);
// The kit's layers (docs/design-system.md): a module imports only lower layers (or its own, acyclic).
export function layer(path) {
  if (!inKit(path)) return null;
  const tail = path.slice(KIT.length);
  if (tail === 'init.luau') return 4;
  if (/^(Theme|Types)\.luau$/.test(tail)) return 0;
  if (/^(Primitives|Motion|Scale|Layout)\.luau$/.test(tail)) return 1;
  if (tail.startsWith('Components/')) return 2;
  if (tail.startsWith('Shell/')) return 3;
  return -1;
}

export function scanLuau(path, source, index) {
  const tokens = tokenize(source);
  const report = reporter(path);
  const add = (rule, token, why) => report.add(rule, token, why);
  const imports = [];
  const aliases = new Map([['script', `@/${index.byFile.get(path) ?? path}`]]);
  const resolveModule = (ref) => (ref?.startsWith('@/') ? index.byNode.get(ref.slice(2)) : null);
  for (let i = 0; i < tokens.length; i++) {
    const t = tokens[i];
    const v = t.value;
    const ref = reference(tokens, i, aliases);
    // Local aliases, including required modules (`local Theme = require(...)`).
    let equals = i + 1;
    if (tokens[i - 1]?.value === 'local' && tokens[equals]?.value === ':') {
      while (equals < tokens.length && tokens[equals].line === t.line && tokens[equals].value !== '=') equals++;
    }
    if (t.kind === 'identifier' && tokens[equals]?.value === '=' && !['.', ':'].includes(tokens[i - 1]?.value)) {
      const rhs = reference(tokens, equals + 1, aliases);
      if (rhs) {
        if (rhs.value === 'require' && tokens[rhs.end]?.value === '(') {
          const arg = reference(tokens, rhs.end + 1, aliases);
          if (arg && tokens[arg.end]?.value === ')') aliases.set(v, arg.value);
        } else if (['(', ':', '{'].includes(tokens[rhs.end]?.value) || tokens[rhs.end]?.kind === 'string') aliases.delete(v);
        else aliases.set(v, rhs.value);
      }
    }
    if (!ref) continue;
    const symbol = ref.value;
    if (symbol === 'require' && tokens[ref.end]?.value === '(' && tokens[i - 1]?.value !== '.') {
      const call = callArgs(tokens, ref.end);
      const arg = reference(tokens, ref.end + 1, aliases);
      const target = call && arg?.end === call.end - 1 ? resolveModule(arg.value) : null;
      if (!target) add(inKit(path) ? 'ui-layer-graph' : 'ui-internals', t, 'unresolved or dynamic require; use a static Rojo module path');
      else {
        imports.push({ target, token: t });
        if (!inKit(path) && inKit(target) && !['init.luau', 'Types.luau'].includes(target.slice(KIT.length))) add('ui-internals', t, `only the UI facade and UI/Types are public: ${target}`);
        if (inKit(path)) {
          const from = layer(path);
          const to = layer(target);
          const vendor = /^(Packages|vendor)\//.test(target);
          if (from < 0 || (to !== null ? to < 0 || to > from : !vendor)) add('ui-layer-graph', t, `invalid layer edge: ${path} -> ${target}`);
        }
      }
    }
    if (symbol === 'Instance/new' && path !== `${KIT}Primitives.luau`) {
      const arg = callArgs(tokens, ref.end)?.args[0];
      const literal = arg?.length === 1 && arg[0].kind === 'string';
      if (literal ? guiClass(arg[0].value) : inKit(path)) add('ui-construction', t, 'GUI construction belongs in UI/Primitives');
    }
    if (v === 'Clone' && tokens[i - 1]?.value === ':' && inKit(path)) add('ui-construction', t, 'the kit builds GUI through Primitives, never by cloning');
    const write = tokens[i + 1]?.value === '=' && tokens[i - 1]?.value === '.';
    if (!inKit(path) && write && STYLE.has(v)) add('ui-values', t, `GUI style ${v} belongs in the kit`);
    if (!inKit(path) && /^UDim2?\/(new|fromOffset|fromScale)$/.test(symbol)) add('ui-values', t, 'layout construction belongs in the kit');
    // A constant colour (every argument a literal) outside the kit; colours computed from data pass.
    if (!inKit(path) && path.startsWith('src/client/') && /^(Color3\/(new|fromRGB|fromHex|fromHSV)|BrickColor\/(new|palette))$/.test(symbol) && tokens[i - 1]?.value !== '.') {
      const args = callArgs(tokens, ref.end)?.args ?? [];
      const literal = (arg) => arg.length > 0 && arg.every((n) => ['number', 'string'].includes(n.kind) || (n.kind === 'symbol' && n.value === '-'));
      if (args.every((arg) => arg.length === 0 || literal(arg))) add('ui-colour', t, 'constant colours belong in Theme (UI.Theme.World or Colour)');
    }
    if (inKit(path) && path !== THEME) {
      if (/^Color3\/(new|fromRGB|fromHex|fromHSV)$/.test(symbol) || /^Font\/(new|fromEnum|fromName|fromId)$|^Enum\/Font\//.test(symbol) || (['string', 'interpolation'].includes(t.kind) && /rbxasset(?:id)?:\/\/|^#?[\da-fA-F]{6}$/.test(v))) add('ui-values', t, 'colour, font and asset constants belong in Theme');
      if (symbol === 'TweenInfo/new' && callArgs(tokens, ref.end)?.args[0]?.some((n) => n.kind === 'number' && number(n.value) !== 0)) add('ui-values', t, 'motion timings belong in Theme');
      if (write && METRICS.has(v) && tokens[i + 2]?.kind === 'number' && number(tokens[i + 2].value) > 1) add('ui-values', t, 'sizes belong in Theme');
    }
    if (write && v === 'TextScaled' && tokens[i + 2]?.value !== 'false') add('ui-metrics', t, 'TextScaled is forbidden; use Theme text sizes');
    if (inKit(path) && /\/(Components|Shell)\//.test(path) && /^UDim2?\/(new|fromOffset)$/.test(symbol)) {
      const args = callArgs(tokens, ref.end)?.args ?? [];
      const offsets = symbol === 'UDim2/new' ? [args[1], args[3]] : symbol === 'UDim/new' ? [args[1]] : args;
      if (offsets.some((a) => a?.some((n) => n.kind === 'number' && number(n.value) !== 0))) add('ui-metrics', t, 'pixel sizes come from Theme, never a literal');
    }
    if (inKit(path) && /^(Themes|ThemeOrder|DefaultTheme|SetTheme)$/.test(v)) add('ui-theme', t, 'one Theme, no theme selection');
    if (inKit(path) && path !== `${KIT}Motion.luau` && /(?:^|\/)TweenService$/.test(symbol) && tokens[ref.end]?.value === ':' && tokens[ref.end + 1]?.value === 'Create') add('ui-motion', t, 'GUI tweens belong in UI/Motion');
  }
  if (path === THEME && !tokens.some((t, k) => t.value === 'Name' && tokens[k + 1]?.value === '=')) add('ui-theme', tokens[0], 'Theme must name its one look');
  return { findings: report.findings, imports };
}

// sources: { path: text } for every file the project maps (needed to resolve requires).
export function scanSources(sources, project) {
  const index = rojoIndex(project, Object.keys(sources));
  const findings = [];
  const graph = new Map();
  for (const [path, source] of Object.entries(sources).sort(([a], [b]) => a.localeCompare(b))) {
    if (!/^src\/.*\.luau$/.test(path)) continue;
    const result = scanLuau(path, String(source), index);
    findings.push(...result.findings);
    graph.set(path, result);
  }
  const reaches = (from, to, visited = new Set()) => {
    if (from === to) return true;
    if (visited.has(from)) return false;
    visited.add(from);
    return (graph.get(from)?.imports ?? []).some((edge) => reaches(edge.target, to, visited));
  };
  for (const [path, result] of graph) {
    for (const edge of result.imports) {
      if (inKit(path) && reaches(edge.target, path)) findings.push({ path, line: edge.token.line, rule: 'ui-layer-graph', message: `import cycle through ${edge.target}` });
    }
  }
  // The kit's scope: the kit itself and every file that requires its facade (a screen built on it).
  const facade = `${KIT}init.luau`;
  const kitScope = new Set([...graph].filter(([path, result]) => inKit(path) || result.imports.some((edge) => edge.target === facade)).map(([path]) => path));
  return { findings: findings.sort((a, b) => a.path.localeCompare(b.path) || a.line - b.line), kitScope };
}

// Every file the Rojo project maps (so requires of Packages and vendor resolve); only src/**.luau is read.
export function scanTree(root = '.') {
  const project = JSON.parse(readFileSync(`${root}/default.project.json`, 'utf8'));
  const roots = new Set();
  const collect = (node) => {
    if (!node || typeof node !== 'object') return;
    if (node.$path) roots.add(node.$path.replace(/\/$/, ''));
    Object.values(node).forEach(collect);
  };
  collect(project.tree);
  const sources = {};
  for (const base of roots) {
    for (const path of filesUnder(`${root}/${base}`)) {
      const relative = path.slice(root.length + 1);
      sources[relative] = /^src\/.*\.luau$/.test(relative) ? readFileSync(path, 'utf8') : '';
    }
  }
  return scanSources(sources, project);
}

if (process.argv[1] && resolve(process.argv[1]) === fileURLToPath(import.meta.url)) {
  const { findings, kitScope } = scanTree('.');
  const shown = process.argv.includes('--kit') ? findings.filter((f) => kitScope.has(f.path) || EVERYWHERE.has(f.rule)) : findings;
  if (shown.length) {
    console.error(shown.map((f) => `${f.path}:${f.line}:${f.rule}: ${f.message}`).join('\n'));
    process.exitCode = 1;
  } else console.log('UI contract green.');
}
