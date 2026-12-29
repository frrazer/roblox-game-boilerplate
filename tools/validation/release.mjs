// Release checklist (docs/release.md): five yes/no points the owner answers after a 10-minute session on a
// real phone on the test build. Prod publishing is blocked until the latest release round is all yes.
// Pure part here; `releaseBlocker(root)` reads qa/rounds for scripts/project.mjs.
import { existsSync, readdirSync, readFileSync } from 'node:fs';
import { join } from 'node:path';
import { decide } from './round.mjs';

export const RELEASE_PREFIX = 'release-';
export const RELEASE_DEVICE = 'phone';
// Ids are stable (they key the answers); the questions are what the owner reads, in the owner's language.
export const RELEASE_CHECKLIST = [
  { id: 'opens', question: 'Le jeu de test s’ouvre sur ton téléphone jusqu’au menu en moins de 20 secondes, sans écran noir ni message d’erreur ?' },
  { id: 'touch', question: 'Chaque bouton et le joystick répondent du premier coup, et rien n’est caché sous l’encoche ou les commandes tactiles ?' },
  { id: 'loop', question: 'Tu as joué 10 minutes (partie, boutique, récompenses) sans blocage ni moment où tu ne savais pas quoi faire ?' },
  { id: 'smooth', question: 'Le jeu est resté fluide pendant les 10 minutes (pas de saccade, pas de chauffe anormale du téléphone) ?' },
  { id: 'saved', question: 'Après avoir quitté puis relancé le jeu, ta progression (pièces, niveau, achats de test) était toujours là ?' },
];

// The checklist as text cards for buildRound: one screen per point, answered on the phone.
export function releaseCaptures(checklist = RELEASE_CHECKLIST) {
  return checklist.map(({ id, question }) => ({ screen: id, device: RELEASE_DEVICE, text: question, scenario: null }));
}

// `rounds`: [{manifest, answers}] for every release round (answers = the saved answers.json or null).
// Returns null when the latest release round shows every checklist point and each one is yes, else the reason.
export function releaseVerdict(rounds, checklist = RELEASE_CHECKLIST) {
  const release = rounds.filter((r) => r.manifest?.round?.startsWith(RELEASE_PREFIX));
  if (!release.length) return `no release checklist round yet (pnpm run validation:round release-page --round ${RELEASE_PREFIX}<date>)`;
  const latest = [...release].sort((a, b) => String(a.manifest.createdAt).localeCompare(String(b.manifest.createdAt))).at(-1);
  const id = latest.manifest.round;
  const shown = latest.manifest.screens.map((s) => s.screen);
  const missing = checklist.map((c) => c.id).filter((c) => !shown.includes(c));
  if (missing.length) return `release round ${id} does not show checklist point(s) ${missing.join(', ')}`;
  if (!latest.answers) return `release round ${id} has no answers read back yet (validation:round read --round ${id} --answers ...)`;
  const decision = decide(latest.manifest, latest.answers);
  const notYes = decision.screens.filter((s) => checklist.some((c) => c.id === s.screen) && s.status !== 'approved');
  if (notYes.length) return `release round ${id}: checklist not all yes (${notYes.map((s) => `${s.screen} ${s.status}`).join(', ')})`;
  return null;
}

// Reads every qa/rounds/release-*/ record under `root`; no network.
export function releaseBlocker(root) {
  const dir = join(root, 'qa/rounds');
  const rounds = existsSync(dir)
    ? readdirSync(dir)
        .filter((name) => name.startsWith(RELEASE_PREFIX) && existsSync(join(dir, name, 'round.json')))
        .map((name) => {
          const answersPath = join(dir, name, 'answers.json');
          return {
            manifest: JSON.parse(readFileSync(join(dir, name, 'round.json'), 'utf8')),
            answers: existsSync(answersPath) ? JSON.parse(readFileSync(answersPath, 'utf8')) : null,
          };
        })
    : [];
  return releaseVerdict(rounds);
}
