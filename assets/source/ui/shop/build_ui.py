"""Build the world leaderboard and the loading screen's image ids from the uploaded art kits. Every other GUI is built
at runtime by the UI kit (src/client/UI, docs/design-system.md).

    .venv/bin/python assets/source/ui/shop/build_ui.py   (run from the repository root)

Inputs: manifest.json (sizes, 9-slice rects) and roblox-ids.json (uploaded asset ids) in this folder and in ../promo.
Outputs: assets/world/Leaderboard.model.json and src/first/LoadingImages.luau.
Edit layout here and rerun; do not hand-edit the generated files.
"""
import json
import pathlib

HERE = pathlib.Path(__file__).resolve().parent
ROOT = HERE.parents[3]
KITS = [HERE, HERE.parent / "promo", HERE.parent / "social"]
IDS = {k: v for kit in KITS for k, v in json.loads((kit / "roblox-ids.json").read_text()).items()}
SLICE = {e["file"]: e["sliceCenter"] for kit in KITS for e in json.loads((kit / "manifest.json").read_text())}

FRED = {"Font": {"family": "rbxasset://fonts/families/FredokaOne.json", "weight": "Regular", "style": "Normal"}}
BROWN = [0.29, 0.13, 0.05]
INK = [0.38, 0.19, 0.08]


def img(file):
    return IDS[file]


def u(xs, xo, ys, yo):
    return {"UDim2": [[xs, xo], [ys, yo]]}


def node(name, cls, props=None, children=None):
    d = {"Name": name, "ClassName": cls, "Properties": props or {}}
    if children:
        d["Children"] = children
    return d


def maxtext(n):
    return node("MaxText", "UITextSizeConstraint", {"MaxTextSize": n})


def text(name, value, pos, size, color=(1, 1, 1), stroke=True, align="Center", anchor=(0, 0), max_size=28, z=5, extra=None):
    p = {"AnchorPoint": list(anchor), "Position": pos, "Size": size, "BackgroundTransparency": 1, "Text": value,
         "TextColor3": list(color), "TextScaled": True, "FontFace": FRED, "TextXAlignment": align, "ZIndex": z,
         "TextStrokeTransparency": 0 if stroke else 1, "TextStrokeColor3": BROWN}
    if extra:
        p.update(extra)
    return node(name, "TextLabel", p, [maxtext(max_size)])


def image(name, file, pos, size, anchor=(0, 0), z=2, slice_scale=None, extra=None, children=None):
    p = {"AnchorPoint": list(anchor), "Position": pos, "Size": size, "BackgroundTransparency": 1, "Image": img(file), "ZIndex": z}
    rect = SLICE.get(file)
    if rect and slice_scale:
        p.update({"ScaleType": "Slice", "SliceCenter": {"Rect": [[rect[0], rect[1]], [rect[2], rect[3]]]}, "SliceScale": slice_scale})
    else:
        p["ScaleType"] = "Fit"
    if extra:
        p.update(extra)
    return node(name, "ImageLabel", p, children)


# World leaderboard: a standing board near the spawn; Features/Leaderboard/Components/Board.luau fills it.
def board_row():
    return image("RowTemplate", "row_rank.png", u(0, 0, 0, 0), u(1, 0, 0, 48), z=3, slice_scale=0.4,
                 extra={"Visible": False}, children=[
        # One per top rank; the board shows the row's own and hides the others.
        *[image(f"Medal{rank}", f"medal_{metal}.png", u(0, 8, 0.5, 0), u(0, 42, 0, 42), anchor=(0, 0.5), z=4)
          for rank, metal in enumerate(["gold", "silver", "bronze"], 1)],
        text("Rank", "4", u(0, 8, 0, 6), u(0, 42, 1, -12), color=INK, stroke=False, max_size=28, z=4),
        text("PlayerName", "Player", u(0, 60, 0, 8), u(0.62, -60, 1, -16), color=INK, stroke=False, align="Left",
             max_size=28, z=4),
        image("CoinIcon", "icon_coin.png", u(1, -118, 0.5, 0), u(0, 32, 0, 32), anchor=(0, 0.5), z=4),
        text("Value", "0", u(1, -82, 0, 8), u(0, 74, 1, -16), color=[0.75, 0.4, 0.02], stroke=False, align="Left",
             max_size=28, z=4),
    ])


# 14 x 20.5 studs at 36 px/stud = 504 x 738 px: a header and ten 48 px rows.
leaderboard = {"ClassName": "Model", "Children": [{
    "Name": "Board", "ClassName": "Part",
    "Properties": {"Anchored": True, "CanCollide": True, "Size": [14, 20.5, 0.6], "Color": [0.45, 0.27, 0.13],
                   "Material": "Wood", "Tags": ["Leaderboard"],
                   "CFrame": {"CFrame": {"position": [-22, 10.25, -22],
                                         "orientation": [[-0.7071, 0, -0.7071], [0, 1, 0], [0.7071, 0, -0.7071]]}}},
    "Children": [{"Name": "Display", "ClassName": "SurfaceGui",
                  "Properties": {"Face": "Front", "SizingMode": "PixelsPerStud", "PixelsPerStud": 36, "LightInfluence": 0,
                                 "ZIndexBehavior": "Sibling"},
                  "Children": [image("Board", "leaderboard_board.png", u(0, 0, 0, 0), u(1, 0, 1, 0), z=1, slice_scale=0.6,
                                     children=[
        image("Trophy", "icon_trophy.png", u(0.5, 0, 0, 18), u(0, 86, 0, 86), anchor=(0.5, 0), z=3),
        text("Title", "TOP PLAYERS", u(0.5, 0, 0, 108), u(0.8, 0, 0, 52), anchor=(0.5, 0), color=INK, stroke=False,
             max_size=48, z=3),
        node("List", "Frame", {"Position": u(0, 34, 0, 170), "Size": u(1, -68, 1, -200), "BackgroundTransparency": 1,
                               "ZIndex": 2}, [
            node("Layout", "UIListLayout", {"Padding": {"UDim": [0, 4]}, "SortOrder": "LayoutOrder"}),
            board_row(),
        ]),
    ])]}],
}]}


def write(path, data):
    (ROOT / path).write_text(json.dumps(data, indent=2, ensure_ascii=False) + "\n")


write("assets/world/Leaderboard.model.json", leaderboard)

# ReplicatedFirst runs before ReplicatedStorage replicates, so the loading screen gets its own copy.
loading = {"Background": "loading_bg.png", "Track": "progress_track.png", "Fill": "progress_fill.png"}
lines = ["--!strict", "", "-- Generated by assets/source/ui/shop/build_ui.py from roblox-ids.json. Do not edit by hand.",
         "-- Loading screen art; the bars are 9-slice with this SliceCenter.", "return table.freeze({"]
lines += [f'\t{key} = "{IDS[file]}",' for key, file in loading.items()]
lines += [f'\tBarSlice = Rect.new({", ".join(map(str, SLICE["progress_track.png"]))}),', "})", ""]
(ROOT / "src/first/LoadingImages.luau").write_text("\n".join(lines))
print("built the world leaderboard and LoadingImages")
