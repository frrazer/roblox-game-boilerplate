// Owner validation rounds (docs/validation.md).
//   node tools/validation/cli.mjs page --report qa/runs/<run>/report.json [--round <id>] [--out <page.html>]
//   node tools/validation/cli.mjs page --capture <screen>:<device>:<png|jpg|svg> [--capture ...] --round <id> [--out ...]
//   node tools/validation/cli.mjs page --ask <screen>:<device>:<question> [--ask ...] --round <id>   text card (spot test)
//   node tools/validation/cli.mjs release-page --round release-<id> [--out ...]   the 5-point release checklist
//   node tools/validation/cli.mjs release-status    exits 1 unless the latest release round is all yes
//   node tools/validation/cli.mjs read --round <id> [--artifact <page url>] --answers <ArtifactData result .json | out_dir folder>
//     the only writer of answers.json (stamped readBy, artifactUrl, readAt; `studio:test lock` refuses any other)
//   node tools/validation/cli.mjs approved --round <id>          approved screens as JSON (ticket 06 input)
import { spawnSync } from 'node:child_process';
import { createHash } from 'node:crypto';
import { existsSync, mkdirSync, mkdtempSync, readdirSync, readFileSync, rmSync, statSync, writeFileSync } from 'node:fs';
import { tmpdir } from 'node:os';
import { basename, dirname, extname, join } from 'node:path';
import { fileURLToPath } from 'node:url';
import { releaseBlocker, releaseCaptures, RELEASE_PREFIX } from './release.mjs';
import { ARTIFACT_URL, checkBudget, collectCaptures, decide, deviceOrderFrom, docId, groupCaptures, normalizeAnswers, READ_BY, renderPage } from './round.mjs';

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

const THEME = 'src/client/UI/Theme.luau';
const TYPES = { '.jpg': 'image/jpeg', '.jpeg': 'image/jpeg', '.svg': 'image/svg+xml' };

function embed(path) {
  const raw = readFileSync(path);
  const sha256 = createHash('sha256').update(raw).digest('hex');
  const type = TYPES[extname(path).toLowerCase()] ?? 'image/png';
  // An SVG (a level Plan) is embedded as is: it is small and sips cannot downscale it.
  if (raw.length <= MAX_RAW || type === 'image/svg+xml') return { bytes: raw.length, embeddedBytes: raw.length, resized: false, sha256, src: `data:${type};base64,${raw.toString('base64')}` };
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

// A text card (spot test, release checklist point) has `text` and no `path`; its sha256 is the text's.
function textCard(text) {
  return { bytes: 0, embeddedBytes: 0, resized: false, sha256: createHash('sha256').update(text).digest('hex') };
}

export function buildRound({ captures, round, source, out, heading, hint }) {
  const groups = groupCaptures(captures, deviceOrder());
  for (const group of groups) {
    for (const capture of group.captures) {
      const card = typeof capture.text === 'string' ? textCard(capture.text) : embed(fromRoot(capture.path));
      Object.assign(capture, card, { docId: docId(round, group.screen, capture.device) });
    }
  }
  const all = groups.flatMap((g) => g.captures);
  checkBudget(all.map((c) => ({ label: `${c.screen}/${c.device}`, bytes: c.embeddedBytes })));
  const createdAt = new Date().toISOString();
  const html = renderPage({ round, collection: COLLECTION, groups, createdAt, heading, hint });
  const manifest = {
    round,
    createdAt,
    source,
    collection: COLLECTION,
    capabilities: CAPABILITIES,
    artifactUrl: null,
    // The Theme the captures were made under: `studio:test lock` refuses a round from another Theme.
    themeHash: existsSync(join(root, THEME)) ? createHash('sha256').update(readFileSync(join(root, THEME))).digest('hex') : null,
    screens: groups.map((g) => ({
      screen: g.screen,
      captures: g.captures.map(({ device, path, text, scenario, docId: id, sha256, bytes, embeddedBytes, resized }) => ({ device, path: path ?? null, ...(typeof text === 'string' ? { text } : {}), scenario, docId: id, sha256, bytes, embeddedBytes, resized })),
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

// The page's URL is the round's artifactUrl (round.json); `--artifact` records it on the first read.
export function readRound(round, answersPath, artifact) {
  const manifestPath = join(roundDir(round), 'round.json');
  const manifest = JSON.parse(readFileSync(manifestPath, 'utf8'));
  const artifactUrl = artifact ?? manifest.artifactUrl;
  if (!artifactUrl || !ARTIFACT_URL.test(artifactUrl)) throw new Error(`read needs the published page: --artifact <https://claude.ai/...artifact/...> (round.json has ${manifest.artifactUrl ?? 'no artifactUrl'})`);
  if (manifest.artifactUrl && manifest.artifactUrl !== artifactUrl) throw new Error(`round ${round} was published at ${manifest.artifactUrl}, not ${artifactUrl}`);
  if (!manifest.artifactUrl) {
    manifest.artifactUrl = artifactUrl;
    writeFileSync(manifestPath, `${JSON.stringify(manifest, null, 2)}\n`);
  }
  const normalized = normalizeAnswers(readRecords(fromRoot(answersPath)), manifest);
  const decision = decide(manifest, normalized);
  const result = { ...normalized, round, readBy: READ_BY, artifactUrl, readAt: new Date().toISOString(), decision };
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

// `--ask spot-bridge:phone:Où : ...\nEssaie : ...\nQuestion : ... ?` (a literal \n is a line break).
function parseAsk(spec) {
  const [screen, device, ...rest] = spec.split(':');
  const text = rest.join(':').replaceAll('\\n', '\n').trim();
  if (!screen || !device || !text) throw new Error(`--ask expects <screen>:<device>:<question>, got "${spec}"`);
  return { screen, device, text, scenario: null };
}

function printBuilt(built, round) {
  const count = built.manifest.screens.reduce((n, s) => n + s.captures.length, 0);
  console.log(`round ${round}: ${built.manifest.screens.length} screen(s), ${count} card(s), page ${(built.pageBytes / 1048576).toFixed(2)} MiB`);
  console.log(`page: ${built.page}`);
  console.log(`manifest: ${built.manifestPath}`);
  console.log(`publish with capabilities: ${JSON.stringify(CAPABILITIES)} (collection "${COLLECTION}")`);
}

function main(args) {
  const [command] = args;
  if (command === 'page') {
    const reportPath = option(args, '--report');
    const specs = options(args, '--capture');
    const asks = options(args, '--ask');
    if (!reportPath && !specs.length && !asks.length) throw new Error('page needs --report <report.json>, --capture <screen>:<device>:<png> or --ask <screen>:<device>:<question>');
    const report = reportPath ? JSON.parse(readFileSync(fromRoot(reportPath), 'utf8')) : null;
    const round = sanitize(option(args, '--round') ?? report?.runId ?? new Date().toISOString().replace(/[:.]/g, '-'));
    if (round.startsWith(RELEASE_PREFIX)) throw new Error(`round ids starting with "${RELEASE_PREFIX}" are release checklists: use release-page`);
    const captures = [...asks.map(parseAsk), ...(report ? collectCaptures(report) : specs.map(parseCapture))];
    if (!captures.length) throw new Error(`no captures in ${reportPath}`);
    const heading = captures.every((c) => typeof c.text === 'string') ? 'Test à faire' : undefined;
    const hint = heading ? 'Joue le jeu de test sur ton téléphone, puis réponds Oui ou Non.' : undefined;
    printBuilt(buildRound({ captures, round, source: reportPath ?? 'manual', out: option(args, '--out'), heading, hint }), round);
    return;
  }
  if (command === 'release-page') {
    const round = sanitize(option(args, '--round') ?? '');
    if (!round.startsWith(RELEASE_PREFIX)) throw new Error(`release-page needs --round ${RELEASE_PREFIX}<date>[-v<test version>]`);
    const built = buildRound({
      captures: releaseCaptures(),
      round,
      source: 'release-checklist',
      out: option(args, '--out'),
      heading: 'Avant la sortie',
      hint: '10 minutes sur ton vrai téléphone, sur le jeu de test. La sortie est bloquée tant que les 5 ne sont pas Oui.',
    });
    printBuilt(built, round);
    return;
  }
  if (command === 'release-status') {
    const blocker = releaseBlocker(root);
    if (blocker) {
      console.error(`release blocked: ${blocker}`);
      process.exitCode = 1;
    } else console.log('release checklist: all yes');
    return;
  }
  if (command === 'read') {
    const round = option(args, '--round');
    const answers = option(args, '--answers');
    if (!round || !answers) throw new Error('read needs --round <id> [--artifact <page url>] --answers <file|folder>');
    const result = readRound(round, answers, option(args, '--artifact'));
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
  throw new Error('usage: page | read | approved | release-page | release-status (see tools/validation/cli.mjs header)');
}

if (process.argv[1] === fileURLToPath(import.meta.url)) {
  try {
    main(process.argv.slice(2));
  } catch (error) {
    console.error(error.message);
    process.exitCode = 1;
  }
}
