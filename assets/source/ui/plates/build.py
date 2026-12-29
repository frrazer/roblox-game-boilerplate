"""Draws the menu kit's plates (Theme.Art) as vectors and renders them with a headless Chromium.

    .venv/bin/python assets/source/ui/plates/build.py <chromium or chrome-headless-shell binary>

One design px (docs/design-system.md) is 2 image px. A slanted plate is a three-slice: its ends keep their width and the
whole height stretches, so a slant stays straight at any size. Every shape is flat: a face, a light edge on top, a
dark lip at the foot, one ink outline and one hard shadow. Original drawings; writes manifest.json.
"""
import json
import subprocess
import sys
import tempfile
from math import cos, pi, sin
from pathlib import Path

ROOT = Path(__file__).resolve().parent
INK = "#05070f"
MANIFEST = []


def poly(points, fill, extra=""):
    return f'<polygon points="{" ".join(f"{x:.2f},{y:.2f}" for x, y in points)}" fill="{fill}" {extra}/>'


def rounded(points, fill, radius):
    """A polygon with soft corners: a stroke of its own colour, on the shape shrunk by the radius."""
    return poly(points, fill, f'stroke="{fill}" stroke-width="{2 * radius}" stroke-linejoin="round"')


def slab(left, top, right, bottom, lean, lean_left=None, inset=0.0):
    """A plate leaning right: its top is `lean` further right than its foot, on each side. Inset moves every edge in."""
    lean_left = lean if lean_left is None else lean_left
    top, bottom, left, right = top + inset, bottom - inset, left + inset, right - inset
    return [(left + lean_left, top), (right, top), (right - lean, bottom), (left, bottom)]


def save(name, width, height, body, purpose, rect=None):
    MANIFEST.append(dict(file=f"{name}.png", width=width, height=height, purpose=purpose, sliceCenter=rect,
                         generator="build.py", body=body))


def key(name, face, light, dark, purpose):
    w, h, lean = 160, 136, 12
    body = rounded(slab(0, 14, w, h, lean, inset=5), INK, 5)  # the hard shadow
    body += rounded(slab(0, 0, w, h - 8, lean, inset=5), INK, 5)
    body += rounded(slab(6, 6, w - 6, h - 14, lean - 1, inset=3), dark, 3)
    body += rounded(slab(7, 6, w - 6, h - 28, lean - 2, inset=3), light, 3)
    body += rounded(slab(7, 15, w - 7, h - 28, lean - 3, inset=3), face, 3)
    # A clipped light corner, the one accent.
    body += poly([(w - 30, 6), (w - 9, 6), (w - 11.6, 30)], light)
    save(name, w, h, body, purpose, [40, 0, 120, h])


def draw():
    key("key_green", "#1fce1b", "#7dff4a", "#0f8f1b", "The main action, an option that is on")
    key("key_blue", "#2477ff", "#5cb2ff", "#0f49c9", "A secondary key")
    key("key_gold", "#ffc20e", "#fff06b", "#d98200", "The key put forward")
    key("key_red", "#f0343c", "#ff8073", "#a81237", "Close, a no")
    key("key_slate", "#4a5470", "#6d7999", "#2b3249", "A key that is off")

    w, h = 160, 128
    save("key_off", w, h, rounded(slab(0, 0, w, h, 11, inset=6), "#0a1c4a", 6), "An option not chosen, a text field",
         [40, 0, 120, h])
    # Tabs come out of the screen's left edge: no left side.
    body = poly([(0, 0), (w - 2, 0), (w - 16, h), (0, h)], "#0a2f8f")
    save("tab_off", w, h, body, "A resting tab", [20, 0, 120, h])
    body = poly([(0, 6), (w - 2, 6), (w - 17, h), (0, h)], INK) + poly([(0, 0), (w, 0), (w - 15, h - 8), (0, h - 8)], INK)
    body += poly([(0, 6), (w - 7, 6), (w - 19, h - 14), (0, h - 14)], "#e08a00")
    body += poly([(0, 6), (w - 7, 6), (w - 18, h - 24), (0, h - 24)], "#fff06b")
    body += poly([(0, 14), (w - 8, 14), (w - 18, h - 24), (0, h - 24)], "#ffc20e")
    save("tab_on", w, h, body, "The selected tab", [20, 0, 120, h])

    save("row", w, h, poly(slab(0, 0, w, h, 12), "#06236f"), "A row", [40, 0, 120, h])
    body = poly(slab(0, 0, w, h, 12), "#ffc20e") + poly(slab(8, 6, w - 8, h - 6, 11), "#0b3a9e")
    save("row_on", w, h, body, "A row with something to claim", [40, 0, 120, h])
    body = poly(slab(0, 0, w, h, 12), "#1e8dff") + poly([(w - 54, 0), (w, 0), (w - 12, h), (w - 84, h)], "#3ea4ff")
    save("tile", w, h, body, "The icon block of a row", [40, 0, 70, h])
    save("pill", w, h, poly(slab(0, 0, w, h, 14, 0), INK), "A value on black", [20, 0, 120, h])
    key("toast", "#0b3bb0", "#2f7bff", "#061c55", "A notification")
    bell = lambda grow, fill: (f'<g fill="{fill}" stroke="{fill}" stroke-width="{grow}" stroke-linejoin="round" stroke-linecap="round">'
                               '<circle cx="128" cy="40" r="14"/><circle cx="128" cy="204" r="20"/>'
                               '<path d="M128 44 C84 44 70 82 68 122 C66 156 54 168 42 184 L214 184 C202 168 190 156 188 122 C186 82 172 44 128 44Z"/></g>')
    body = f'<g transform="rotate(12 128 128)"><g transform="translate(0 8)">{bell(36, INK)}</g>{bell(36, INK)}{bell(8, "#e08a00")}'
    body += '<path d="M128 44 C84 44 70 82 68 122 C66 156 54 168 42 184 L166 184 C160 150 164 90 128 44Z" fill="#ffc20e"/>'
    body += '<path d="M108 66 C92 80 88 104 86 134" stroke="#fff6b0" stroke-width="16" stroke-linecap="round" fill="none"/></g>'
    save("bell", 256, 256, body, "News")
    # The close key fills the screen's top right corner.
    body = poly([(12, 0), (w, 0), (w, h), (0, h)], INK)
    body += poly([(18, 0), (w, 0), (w, h - 10), (7, h - 10)], "#a81237") + poly([(18, 0), (w, 0), (w, h - 24), (9, h - 24)], "#f0343c")
    body += poly([(18, 0), (w, 0), (w, 10), (17, 10)], "#ff6b62")
    save("corner", w, h, body, "The close key, in the screen's corner", [40, 0, 120, h])

    for name, line in (("frame", INK), ("frame_on", "#ffffff")):
        n = 192
        hole = '<mask id="m"><rect width="192" height="192" fill="#fff"/><rect x="8" y="8" width="176" height="168" fill="#000"/></mask>'
        body = f'<rect y="8" width="{n}" height="{n - 8}" fill="{INK}" opacity=".45" mask="url(#m)"/>'
        body += f'<rect width="{n}" height="{n - 8}" rx="3" fill="{INK}" mask="url(#m)"/>'
        if name == "frame_on":
            body += f'<g mask="url(#m)"><rect width="{n}" height="{n - 8}" rx="3" fill="{line}"/></g>'
            body += f'<rect x="12" y="12" width="168" height="160" fill="none" stroke="{INK}" stroke-width="8"/>'
        save(name, n, n, hole + body, "A card's frame" + (", selected" if name == "frame_on" else ""), [40, 40, 152, 140])

    w, h = 160, 48
    save("track", w, h, poly(slab(0, 0, w, h, 8), INK) + poly(slab(6, 5, w - 6, h - 5, 6), "#26123f"), "A progress bar", [30, 0, 130, h])
    save("fill", w, h, poly(slab(0, 0, w, h, 6), "#1fce1b") + poly([(6, 0), (26, 0), (20, h), (0, h)], "#a8ff7a")
         + poly([(0, h - 10), (w - 5, h - 10), (w - 6, h), (0, h)], "#0f9f1b"), "What is done of it", [30, 0, 130, h])

    w, h = 160, 72
    body = poly([(6, 0), (w, 0), (w - 16, 36), (w - 4, h), (0, h)], INK)
    body += poly([(10, 5), (w - 9, 5), (w - 22, 36), (w - 11, h - 5), (6, h - 5)], "#b8143a")
    body += poly([(10, 5), (w - 9, 5), (w - 22, 36), (w - 19, h - 15), (7, h - 15)], "#f7373f")
    save("flag", w, h, body, "A flag: a deal, today", [24, 0, 120, h])
    save("timer", w, h, poly([(6, 0), (w, 0), (w, h), (0, h)], INK), "A countdown", [24, 0, 120, h])

    def seal(radius, dy, fill, width):
        points = [(100 + cos(pi * i / 12) * radius * (1 if i % 2 else .84), 98 + dy + sin(pi * i / 12) * radius * (1 if i % 2 else .84))
                  for i in range(24)]
        return poly(points, fill, f'stroke="{fill}" stroke-width="{width}" stroke-linejoin="round"')
    save("seal", 200, 200, seal(86, 6, INK, 14) + seal(86, 0, INK, 14) + seal(80, 1, "#a81237", 8) + seal(79, -4, "#f7373f", 8),
         "A discount")
    dot = "".join(f'<circle cx="32" cy="{y}" r="{r}" fill="{c}"/>' for y, r, c in ((32, 32, INK), (32, 26, "#a81237"), (30, 24, "#ff3b40")))
    save("dot", 64, 64, dot, "There is news")

    # The white signs of the keys: an ink outline, a grey foot.
    def bar(length, thick, turn):
        return f'<rect x="{128 - length / 2}" y="{128 - thick / 2}" width="{length}" height="{thick}" transform="rotate({turn} 128 128)"/>'
    for name, turns, length in (("close", (45, -45), 220), ("plus", (0, 90), 190), ("minus", (0,), 190)):
        body = "".join(f'<g fill="{c}" stroke="{c}" stroke-width="{w}" stroke-linejoin="round" transform="translate(0 {y})">'
                       + "".join(bar(length - 30, 44, turn) for turn in turns) + "</g>"
                       for c, w, y in ((INK, 40, 0), (INK, 40, 12), ("#c6d4ee", 8, 4), ("#ffffff", 8, -5)))
        save(name, 256, 256, body, f"The {name} sign")
    save("strike", 256, 64, poly([(4, 40), (250, 4), (252, 24), (6, 60)], INK) + poly([(10, 43), (246, 9), (247, 20), (11, 54)], "#ff3b40"),
         "Strikes an old price out")

    # Backdrops: one light behind the object, crisp beams, nothing else.
    for name, light, deep, beam in (("common", "#3df0c0", "#04a08c", "#5dffd6"), ("rare", "#38c6ff", "#0a6ff0", "#6bdcff"),
                                    ("epic", "#d95cff", "#7a14d8", "#ec93ff"), ("legendary", "#ffe23a", "#ff9d00", "#fff27d"),
                                    ("deal", "#ff8a3a", "#ee2a1e", "#ffab5e")):
        w, h, beams = 512, 640, ""
        for i in range(7):
            a = 2 * pi * i / 7 + .32
            beams += poly([(256, 320), (256 + cos(a) * 700, 320 + sin(a) * 700), (256 + cos(a + .34) * 700, 320 + sin(a + .34) * 700)],
                          beam, 'opacity=".3"')
        body = f'<radialGradient id="g" gradientUnits="userSpaceOnUse" cx="256" cy="320" r="400"><stop offset=".1" stop-color="{light}"/><stop offset="1" stop-color="{deep}"/></radialGradient>'
        body += f'<rect width="{w}" height="{h}" fill="url(#g)"/>{beams}'
        save(f"back_{name}", w, h, body, f"Behind a {name} card's object")

    w, h = 1920, 1080
    body = '<radialGradient id="g" gradientUnits="userSpaceOnUse" cx="960" cy="520" r="1080"><stop offset="0" stop-color="#1273ff"/><stop offset="1" stop-color="#0843c6"/></radialGradient>'
    body += f'<rect width="{w}" height="{h}" fill="url(#g)"/>'
    for row in range(-1, 6):
        for column in range(-1, 8):
            x, y = column * 290 + (row % 2) * 145 + 60, row * 215 + 90
            star = [(x + cos(pi * i / 5 - pi / 2 + .2) * (62 if i % 2 == 0 else 34), y + sin(pi * i / 5 - pi / 2 + .2) * (62 if i % 2 == 0 else 34)) for i in range(10)]
            body += poly(star, "#2f8dff", 'opacity=".26" stroke="#2f8dff" stroke-width="22" stroke-linejoin="round"')
    save("room", w, h, body.replace('opacity=".26"', 'style="opacity:.26"'), "Behind a menu")


def render(browser):
    """Each plate is drawn at 4x on its own page, then brought down, so edges are clean at any slice scale."""
    from PIL import Image
    with tempfile.TemporaryDirectory() as folder:
        for item in MANIFEST:
            w, h, times = item["width"], item["height"], 1 if item["width"] > 1000 else 4
            page, shot = Path(folder, "p.html"), Path(folder, "p.png")
            page.write_text(f'<style>*{{margin:0}}</style><svg xmlns="http://www.w3.org/2000/svg" width="{w}" height="{h}" '
                            f'viewBox="0 0 {w} {h}" style="display:block">{item.pop("body")}</svg>')
            subprocess.run([browser, "--headless", "--disable-gpu", "--hide-scrollbars", f"--force-device-scale-factor={times}",
                            "--default-background-color=00000000", f"--window-size={max(w, 500)},{h}", f"--screenshot={shot}",
                            page.as_uri()], check=True, capture_output=True)
            image = Image.open(shot).convert("RGBA").crop((0, 0, w * times, h * times))
            image.resize((w, h), Image.Resampling.BOX).save(ROOT / item["file"])


if __name__ == "__main__":
    draw()
    only = sys.argv[2:]
    if only:
        MANIFEST[:] = [item for item in MANIFEST if item["file"][:-4] in only]
    render(sys.argv[1])
    if not only:
        (ROOT / "manifest.json").write_text(json.dumps(MANIFEST, indent=2) + "\n")
