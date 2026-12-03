// Owner validation rounds (docs/validation.md).
//   node tools/validation/cli.mjs page --report qa/runs/<run>/report.json [--round <id>] [--out <page.html>]
//   node tools/validation/cli.mjs page --capture <screen>:<device>:<png> [--capture ...] --round <id> [--out ...]
//   node tools/validation/cli.mjs read --round <id> --answers <ArtifactData result .json | out_dir folder>
//   node tools/validation/cli.mjs approved --round <id>          approved screens as JSON (ticket 06 input)
import { spawnSync } from 'node:child_process';
import { createHash } from 'node:crypto';
import { existsSync, mkdirSync, mkdtempSync, readdirSync, readFileSync, rmSync, statSync, writeFileSync } from 'node:fs';
import { tmpdir } from 'node:os';
import { basename, dirname, extname, join } from 'node:path';
import { fileURLToPath } from 'node:url';
import { checkBudget, collectCaptures, decide, deviceOrderFrom, docId, groupCaptures, normalizeAnswers, renderPage } from './round.mjs';

export const COLLECTION = 'answers';
// What to pass as `capabilities` when publishing the page with the Artifact tool.
export const CAPABILITIES = { db: {} };
// Captures above this size are downscaled (longest side 1600 px, JPEG) before embedding.
const MAX_RAW = 1.5 * 1024 * 1024;
const root = fileURLToPath(new URL('../../', import.meta.url));
const roundDir = (round) => join(root, 'qa/rounds', round);

const option = (args, name) => {
  const index = args.indexOf(name);
  return index === -1 ? undefined : args[index + 1];
};
const options = (args, name) => args.flatMap((arg, i) => (arg === name ? [args[i + 1]] : []));
const sanitize = (id) => id.replace(/[^A-Za-z0-9_.-]+/g, '-');
const fromRoot = (path) => (path.startsWith('/') ? path : join(root, path));

function embed(path) {
  const raw = readFileSync(path);
  const sha256 = createHash('sha256').update(raw).digest('hex');
  const type = extname(path).toLowerCase() === '.jpg' || extname(path).toLowerCase() === '.jpeg' ? 'image/jpeg' : 'image/png';
  if (raw.length <= MAX_RAW) return { bytes: raw.length, embeddedBytes: raw.length, resized: false, sha256, src: `data:${type};base64,${raw.toString('base64')}` };
  const dir = mkdtempSync(join(tmpdir(), 'validation-'));
  try {
    const out = join(dir, 'shot.jpg');
    const result = spawnSync('sips', ['-Z', '1600', '-s', 'format', 'jpeg', '-s', 'formatOptions', '82', path, '--out', out], { encoding: 'utf8' });
    if (result.status !== 0 || !existsSync(out)) throw new Error(`cannot downscale ${path} (sips ${result.error?.message ?? result.stderr.trim()}); shrink it by hand`);
    const small = readFileSync(out);
    return { bytes: raw.length, embeddedBytes: small.length, resized: true, sha256, src: `data:image/jpeg;base64,${small.toString('base64')}` };
  } finally {
    rmSync(dir, { recursive: true, force: true });
  }
}

function deviceOrder() {
  const path = join(root, 'qa/devices.json');
  return existsSync(path) ? deviceOrderFrom(JSON.parse(readFileSync(path, 'utf8'))) : [];
}

export function buildRound({ captures, round, source, out }) {
  const groups = groupCaptures(captures, deviceOrder());
  for (const group of groups) {
    for (const capture of group.captures) Object.assign(capture, embed(fromRoot(capture.path)), { docId: docId(round, group.screen, capture.device) });
  }
  const all = groups.flatMap((g) => g.captures);
  checkBudget(all.map((c) => ({ label: `${c.screen}/${c.device}`, bytes: c.embeddedBytes })));
  const createdAt = new Date().toISOString();
  const html = renderPage({ round, collection: COLLECTION, groups, createdAt });
  const manifest = {
    round,
    createdAt,
    source,
    collection: COLLECTION,
    capabilities: CAPABILITIES,
    artifactUrl: null,
    screens: groups.map((g) => ({
      screen: g.screen,
      captures: g.captures.map(({ device, path, scenario, docId: id, sha256, bytes, embeddedBytes, resized }) => ({ device, path, scenario, docId: id, sha256, bytes, embeddedBytes, resized })),
    })),
  };
  const dir = roundDir(round);
  mkdirSync(dir, { recursive: true });
  const page = out ? fromRoot(out) : join(dir, 'page.html');
  mkdirSync(dirname(page), { recursive: true });
  writeFileSync(page, html);
  writeFileSync(join(dir, 'round.json'), `${JSON.stringify(manifest, null, 2)}\n`);
  return { manifest, page, manifestPath: join(dir, 'round.json'), pageBytes: Buffer.byteLength(html) };
}

// An ArtifactData read: one JSON file (its result), or the folder its `out_dir` wrote (one file per document).
function readRecords(path) {
  if (!statSync(path).isDirectory()) return JSON.parse(readFileSync(path, 'utf8'));
  return readdirSync(path, { recursive: true })
    .filter((name) => name.endsWith('.json'))
    .sort()
    .flatMap((name) => {
      const parsed = JSON.parse(readFileSync(join(path, name), 'utf8'));
      if (Array.isArray(parsed) || parsed.documents || parsed.docs) return [].concat(parsed.documents ?? parsed.docs ?? parsed);
      return [{ id: basename(name, '.json'), ...parsed }];
    });
}

export function readRound(round, answersPath) {
  const manifest = JSON.parse(readFileSync(join(roundDir(round), 'round.json'), 'utf8'));
  const normalized = normalizeAnswers(readRecords(fromRoot(answersPath)), manifest);
  const decision = decide(manifest, normalized);
  const result = { round, readAt: new Date().toISOString(), ...normalized, decision };
  writeFileSync(join(roundDir(round), 'answers.json'), `${JSON.stringify(result, null, 2)}\n`);
  return result;
}

// Screens the owner approved in a round (every device "yes"), from its saved answers.json.
export function approvedScreens(round) {
  const path = join(roundDir(round), 'answers.json');
  if (!existsSync(path)) throw new Error(`no answers for round ${round}: run \`read --round ${round} --answers <file>\` first`);
  return JSON.parse(readFileSync(path, 'utf8')).decision.approved;
}

function parseCapture(spec) {
  const [screen, device, ...rest] = spec.split(':');
  if (!screen || !device || !rest.length) throw new Error(`--capture expects <screen>:<device>:<png>, got "${spec}"`);
  return { screen, device, path: rest.join(':'), scenario: null };
}

function main(args) {
  const [command] = args;
  if (command === 'page') {
    const reportPath = option(args, '--report');
    const specs = options(args, '--capture');
    if (!reportPath && !specs.length) throw new Error('page needs --report <report.json> or --capture <screen>:<device>:<png>');
    const report = reportPath ? JSON.parse(readFileSync(fromRoot(reportPath), 'utf8')) : null;
    const round = sanitize(option(args, '--round') ?? report?.runId ?? new Date().toISOString().replace(/[:.]/g, '-'));
    const captures = report ? collectCaptures(report) : specs.map(parseCapture);
    if (!captures.length) throw new Error(`no captures in ${reportPath}`);
    const built = buildRound({ captures, round, source: reportPath ?? 'manual', out: option(args, '--out') });
    console.log(`round ${round}: ${built.manifest.screens.length} screen(s), ${captures.length} capture(s), page ${(built.pageBytes / 1048576).toFixed(2)} MiB`);
    console.log(`page: ${built.page}`);
    console.log(`manifest: ${built.manifestPath}`);
    console.log(`publish with capabilities: ${JSON.stringify(CAPABILITIES)} (collection "${COLLECTION}")`);
    return;
  }
  if (command === 'read') {
    const round = option(args, '--round');
    const answers = option(args, '--answers');
    if (!round || !answers) throw new Error('read needs --round <id> --answers <file|folder>');
    const result = readRound(round, answers);
    for (const s of result.decision.screens) console.log(`${s.status.padEnd(8)} ${s.screen}  ${Object.entries(s.devices).map(([d, a]) => `${d}=${a ?? '-'}`).join(' ')}${s.comments.length ? `  "${s.comments.map((c) => `${c.device}: ${c.comment}`).join(' | ')}"` : ''}`);
    if (result.unknown.length) console.log(`ignored (not in this round): ${result.unknown.join(', ')}`);
    console.log(`approved: ${JSON.stringify(result.decision.approved)}`);
    return;
  }
  if (command === 'approved') {
    const round = option(args, '--round');
    if (!round) throw new Error('approved needs --round <id>');
    console.log(JSON.stringify(approvedScreens(round)));
    return;
  }
  throw new Error('usage: page | read | approved (see tools/validation/cli.mjs header)');
}

if (process.argv[1] === fileURLToPath(import.meta.url)) {
  try {
    main(process.argv.slice(2));
  } catch (error) {
    console.error(error.message);
    process.exitCode = 1;
  }
}
