# Owner validation rounds

A round shows the owner one private page of captures, grouped by screen, devices side by side with the phone first. Under each image: **Oui**, **Non** and a **Commentaire** field. Every answer is saved as it is given; agents read the answers back without the owner copy-pasting anything.

**A yes is what allows a Locked screen.** A screen is approved only when every device capture shown for it in the round is "Oui". Any "Non" rejects it; a missing answer leaves it pending. Only approved screens may become Locked screens (GLOSSARY.md); nothing else counts as owner approval, including a chat message relayed by an agent.

Code: `tools/validation/` (`round.mjs` pure rules and tests, `page.mjs` the page, `cli.mjs` file work). Records: `qa/rounds/<round>/round.json` (what was shown) and `answers.json` (what the owner said). `page.html` is gitignored.

## 1. Build the round

From a `pnpm run studio:test` run (a device scenario's captures take its profile key as device; a scenario without devices is `studio`):

```sh
pnpm run validation:round page --report qa/runs/<run>/report.json --round <round-id> --out <scratchpad>/validation-<round-id>.html
```

Or from captures listed by hand: `--capture <screen>:<device>:<png|jpg|svg>` (repeatable) with `--round`. An SVG (a level Plan from `pnpm run level:prove`) is embedded as is, never downscaled.

Or a spot test with no image: `--ask <screen>:<device>:<question>` (repeatable, may be mixed with captures) makes a text card the owner answers after trying the test game; a literal `\n` in the question is a line break, and the card's sha256 is its text's. A page made only of text cards is headed "Test à faire". The release checklist is a fixed set of text cards built by `release-page` ([release.md](release.md)); round ids starting with `release-` are refused by `page`.

- The screen is the capture name from the file `<scenario>-<profile>-<name>.png` (or a capture object's `screen`/`name`).
- Device order is the `qa/devices.json` profile order (phone first), else phone-like ids first.
- A screen captured twice on the same device is refused.
- Images are embedded as data URIs. One above 1.5 MiB is downscaled (`sips`, longest side 1600 px, JPEG) for the page only; `round.json` keeps the original path and its sha256, which is the file the owner judged. The page refuses to build past 12 MiB of images (the Artifact limit is 16 MB): split the round.
- Round ids use letters, digits, `.`, `_` and `-`. Use a new id per round; reusing one mixes answers.

## 2. Publish (orchestrator only)

Publish the page with the Artifact tool, private, with exactly:

```json
{ "db": {} }
```

as `capabilities`, and an icon such as `check`. Record the returned URL as `artifactUrl` in `round.json`. Send the owner the link; the page is phone-first (one column on a phone, 52 px buttons).

The page writes one document per capture into the collection `answers`, document id `<round>~<screen>~<device>`, body:

```json
{ "round": "...", "screen": "menu", "device": "phone", "answer": "yes" | "no" | null, "comment": "...", "updatedAt": "ISO time" }
```

Tapping the selected answer again clears it (`null`). Without the store (page opened outside claude.ai or signed out) the page says so and saves nothing.

## 3. Read the answers back

With the ArtifactData tool on the round's `artifactUrl`:

- `action: "list"`, `collection: "answers"`, `out_dir: "<scratchpad>/<round-id>"`: one JSON file per document. Or save a `query` result (`where: [["round", "==", "<round-id>"]]`) as one JSON file.
- Then:

```sh
pnpm run validation:round read --round <round-id> --artifact <artifactUrl> --answers <scratchpad>/<round-id>
```

`answers.json` comes only from this read-back of the published page's store (ArtifactData). Agents never write, edit or copy it by hand. The command stamps it with `readBy: "validation:round read"`, the page's `artifactUrl` (from `--artifact`, recorded in `round.json` on the first read; a different URL is refused) and `readAt`; `studio:test lock` (screens and `--theme`) refuses an `answers.json` without that stamp or read from another page.

It prints each screen as `approved`, `rejected` or `pending` with each device's answer and the comments, writes `qa/rounds/<round-id>/answers.json` (normalized answers plus the decision) and ends with `approved: [...]`. Records of other rounds are skipped; documents of this round that the manifest did not show are listed as ignored.

`pnpm run validation:round approved --round <round-id>` prints the approved screens as a JSON array, read from `answers.json`. This is the input the Locked screen rule takes: `pnpm run studio:test lock --round <round-id> [--screen a,b]` (integrator) freezes the approved screens' captures as their references, recomputing the decision from `answers.json` and refusing anything else ([testing.md](testing.md#visual-references-and-locked-screens)). `round.json` records `themeHash`, the Theme the captures were made under; a round from another Theme cannot be locked.

Rejected screens go back to their worker with the owner's comments verbatim. A new capture of a screen needs a new round: approval is tied to the sha256 recorded in `round.json`.
