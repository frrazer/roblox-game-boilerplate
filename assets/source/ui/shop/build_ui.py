"""Build the ScreenGui models (empty kit menus, Rewards, Tutorial) and the world leaderboard from the uploaded art kits.

    .venv/bin/python assets/source/ui/shop/build_ui.py   (run from the repository root)

Inputs: manifest.json (sizes, 9-slice rects) and roblox-ids.json (uploaded asset ids) in this folder and in ../promo.
Outputs: assets/ui/*.model.json, src/shared/Config/UiImages.luau and src/first/LoadingImages.luau.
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


def scaled(width=None, height=None):
    """UIScale the UIController fits to the screen (DeviceScale.luau). With a design size the
    element shrinks until it fits; without, it follows a 960x540 reference."""
    d = node("DeviceScale", "UIScale", {"Scale": 1})
    if width:
        d["attributes"] = {"DesignWidth": width, "DesignHeight": height}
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


def image(name, file, pos, size, anchor=(0, 0), z=2, cls="ImageLabel", slice_scale=None, extra=None, children=None):
    p = {"AnchorPoint": list(anchor), "Position": pos, "Size": size, "BackgroundTransparency": 1, "Image": img(file), "ZIndex": z}
    rect = SLICE.get(file)
    if rect and slice_scale:
        p.update({"ScaleType": "Slice", "SliceCenter": {"Rect": [[rect[0], rect[1]], [rect[2], rect[3]]]}, "SliceScale": slice_scale})
    else:
        p["ScaleType"] = "Fit"
    if cls == "ImageButton":
        p["AutoButtonColor"] = False
    if extra:
        p.update(extra)
    return node(name, cls, p, children)


def button(name, file, label, pos, size, anchor=(0, 0), z=6, max_size=24, order=None):
    extra = {"LayoutOrder": order} if order is not None else None
    kids = [text("Label", label, u(0, 8, 0, 6), u(1, -16, 1, -14), max_size=max_size, z=z + 1)]
    return image(name, file, pos, size, anchor=anchor, z=z, cls="ImageButton", slice_scale=0.5, extra=extra, children=kids)


# Menus built at runtime on the kit Shell (Screens/<Name>.luau, docs/design-system.md): each model is only the
# ScreenGui UIController waits for.
def empty_menu():
    return {"ClassName": "ScreenGui", "Properties": {"ResetOnSpawn": False, "Enabled": False, "IgnoreGuiInset": False,
                                                    "ZIndexBehavior": "Sibling"}}


shop = empty_menu()
settings = empty_menu()
daily = empty_menu()
quests = empty_menu()
inventory = empty_menu()
leaderboard_menu = empty_menu()

# Hud -------------------------------------------------------------------------
# The main menu is built at runtime from the src/client/UI kit (Screens/Hud.luau, docs/design-system.md); the
# model is only the ScreenGui UIController waits for.
hud = {"ClassName": "ScreenGui", "Properties": {"ResetOnSpawn": False, "IgnoreGuiInset": False, "ZIndexBehavior": "Sibling"}}


# Modals ----------------------------------------------------------------------
def modal(title, width, height, children):
    """Cream panel with a title ribbon and a close button; content goes in Panel."""
    return {"ClassName": "ScreenGui",
            "Properties": {"ResetOnSpawn": False, "Enabled": False, "IgnoreGuiInset": True, "DisplayOrder": 10,
                           "ZIndexBehavior": "Sibling"},
            "Children": [
                node("Dim", "Frame", {"Size": u(1, 0, 1, 0), "BackgroundColor3": [0, 0, 0], "BackgroundTransparency": 0.45,
                                      "Active": True, "ZIndex": 0}),
                image("Panel", "panel.png", u(0.5, 0, 0.5, 20), u(0, width, 0, height), anchor=(0.5, 0.5), z=1, slice_scale=0.4,
                      children=[
                          scaled(width + 40, height + 70),
                          image("Ribbon", "title_ribbon.png", u(0.5, 0, 0, -44), u(0, 340, 0, 85), anchor=(0.5, 0), z=4,
                                children=[text("Title", title, u(0.5, 0, 0.42, 0), u(0.62, 0, 0.5, 0), anchor=(0.5, 0.5),
                                               max_size=34, z=5)]),
                          image("Close", "close_button.png", u(1, 14, 0, -14), u(0, 54, 0, 54), anchor=(1, 0), z=6,
                                cls="ImageButton"),
                      ] + children),
            ]}


# Toasts are built at runtime on the kit (Screens/Notifications.luau with UI.Toasts); the model is only the
# always-on ScreenGui UIController waits for.
notifications = {"ClassName": "ScreenGui", "Properties": {"ResetOnSpawn": False, "IgnoreGuiInset": False,
                                                         "ZIndexBehavior": "Sibling"}}

# Rewards: promo code box, then one row per community reward.
def reward_row(name, label, icon_file, button_name, button_label, order, info=False):
    kids = [
        image("Icon", icon_file, u(0, 20, 0.5, 0), u(0, 50, 0, 50), anchor=(0, 0.5), z=3),
        text("Label", label, u(0, 82, 0, 12 if info else 0), u(1, -238, 0, 30 if info else 76), color=INK, stroke=False,
             align="Left", max_size=24, z=3, extra=None if info else {"Size": u(1, -238, 1, 0)}),
        button(button_name, "button_green.png", button_label, u(1, -16, 0.5, 0), u(0, 136, 0, 50), anchor=(1, 0.5), z=4,
               max_size=22),
    ]
    if info:
        kids.append(text("Info", "", u(0, 82, 0, 42), u(1, -238, 0, 22), color=[0.25, 0.5, 0.15], stroke=False, align="Left",
                         max_size=18, z=3))
    return image(name, "row_plate.png", u(0, 0, 0, 0), u(1, 0, 0, 76), z=2, slice_scale=0.5, children=kids,
                 extra={"LayoutOrder": order})


rewards = modal("REWARDS", 560, 526, [
    image("CodeRow", "input_plate.png", u(0, 28, 0, 62), u(1, -200, 0, 60), z=2, slice_scale=0.5, children=[
        image("Icon", "icon_ticket_code.png", u(0, 22, 0.5, 0), u(0, 40, 0, 40), anchor=(0, 0.5), z=3),
        node("CodeBox", "TextBox", {"Position": u(0, 74, 0, 10), "Size": u(1, -94, 1, -20), "BackgroundTransparency": 1,
                                    "Text": "", "PlaceholderText": "Enter a code", "PlaceholderColor3": [0.55, 0.42, 0.32],
                                    "TextColor3": INK, "FontFace": FRED, "TextScaled": True, "ClearTextOnFocus": False,
                                    "TextXAlignment": "Left", "ZIndex": 3}, [maxtext(24)]),
    ]),
    button("Redeem", "button_yellow.png", "Redeem", u(1, -28, 0, 62), u(0, 150, 0, 60), anchor=(1, 0), z=4, max_size=24),
    # Rows stack, so a hidden row (no group configured) leaves no gap.
    node("Rows", "Frame", {"Position": u(0, 28, 0, 146), "Size": u(1, -56, 1, -166), "BackgroundTransparency": 1, "ZIndex": 2}, [
        node("Layout", "UIListLayout", {"Padding": {"UDim": [0, 10]}, "SortOrder": "LayoutOrder"}),
        reward_row("GroupRow", "Join our group", "icon_group.png", "Claim", "Claim", 1),
        reward_row("InviteRow", "Invite friends", "icon_invite.png", "Invite", "Invite", 2, info=True),
        reward_row("FavoriteRow", "Favorite the game", "icon_heart.png", "Favorite", "Favorite", 3),
        reward_row("PremiumRow", "Premium: +10% coins", "icon_premium_star.png", "Premium", "Get", 4),
    ]),
])

# Starter quests: a checklist top-left; Screens/Tutorial.luau clones one row per Config/Tutorial quest
# and sizes the panel, and moves the arrow next to the Hud button of the current quest.
quest_row = node("RowTemplate", "Frame", {"Size": u(1, 0, 0, 44), "BackgroundTransparency": 1, "Visible": False}, [
    image("Highlight", "row_plate.png", u(0, 0, 0, 0), u(1, 0, 1, 0), z=2, slice_scale=0.4, extra={"Visible": False}),
    image("Icon", "icon_coin.png", u(0, 10, 0.5, 0), u(0, 32, 0, 32), anchor=(0, 0.5), z=3),
    text("Label", "Quest", u(0, 50, 0, 8), u(1, -120, 1, -16), color=INK, stroke=False, align="Left", max_size=22, z=3),
    image("CoinIcon", "icon_coin.png", u(1, -66, 0.5, 0), u(0, 22, 0, 22), anchor=(0, 0.5), z=3),
    text("Reward", "+10", u(1, -42, 0, 10), u(0, 36, 1, -20), color=[0.75, 0.4, 0.02], stroke=False, align="Left",
         max_size=20, z=3),
    image("Done", "icon_equipped.png", u(1, -10, 0.5, 0), u(0, 28, 0, 28), anchor=(1, 0.5), z=3, extra={"Visible": False}),
])
tutorial = {"ClassName": "ScreenGui", "Properties": {"ResetOnSpawn": False, "IgnoreGuiInset": False, "DisplayOrder": 5,
                                                     "ZIndexBehavior": "Sibling"}, "Children": [
    image("Quests", "panel.png", u(0, 12, 0, 60), u(0, 350, 0, 310), z=1, slice_scale=0.25, extra={"Visible": False},
          children=[
        scaled(),
        text("Title", "STARTER QUESTS", u(0, 26, 0, 22), u(1, -110, 0, 26), color=INK, stroke=False, align="Left",
             max_size=24, z=3),
        text("Progress", "0/5", u(1, -26, 0, 22), u(0, 70, 0, 26), anchor=(1, 0), color=[0.25, 0.5, 0.15], stroke=False,
             align="Right", max_size=22, z=3),
        node("List", "Frame", {"Position": u(0, 18, 0, 58), "Size": u(1, -36, 1, -76), "BackgroundTransparency": 1,
                               "ZIndex": 2}, [
            node("Layout", "UIListLayout", {"Padding": {"UDim": [0, 2]}, "SortOrder": "LayoutOrder"}),
        ]),
        node("Templates", "Folder", {}, [quest_row]),
    ]),
    image("Arrow", "arrow_pointer.png", u(0, 0, 0, 0), u(0, 64, 0, 64), anchor=(1, 0.5), z=3,
          extra={"Visible": False, "Rotation": -90}),
]}


# World leaderboard: a standing board near the spawn; Components/Leaderboard.luau fills it.
def board_row():
    return image("RowTemplate", "row_rank.png", u(0, 0, 0, 0), u(1, 0, 0, 48), z=3, slice_scale=0.4,
                 extra={"Visible": False}, children=[
        image("Medal", "medal_gold.png", u(0, 8, 0.5, 0), u(0, 42, 0, 42), anchor=(0, 0.5), z=4),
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


write("assets/ui/Shop.model.json", shop)
write("assets/ui/Hud.model.json", hud)
write("assets/ui/Settings.model.json", settings)
write("assets/ui/DailyReward.model.json", daily)
write("assets/ui/Quests.model.json", quests)
write("assets/ui/Notifications.model.json", notifications)
write("assets/ui/Leaderboard.model.json", leaderboard_menu)
write("assets/ui/Inventory.model.json", inventory)
write("assets/ui/Rewards.model.json", rewards)
write("assets/ui/Tutorial.model.json", tutorial)
write("assets/world/Leaderboard.model.json", leaderboard)

names = {
    "ButtonGreen": "button_green.png", "ButtonGrey": "button_grey.png",
    "MedalGold": "medal_gold.png", "MedalSilver": "medal_silver.png", "MedalBronze": "medal_bronze.png",
}
lines = ["--!strict", "", "-- Generated by assets/source/ui/shop/build_ui.py from roblox-ids.json. Do not edit by hand.",
         "-- Images screens swap at runtime (Rewards buttons, leaderboard medals).", "return table.freeze({"]
lines += [f'\t{key} = "{IDS[file]}",' for key, file in names.items()]
lines += ["})", ""]
(ROOT / "src/shared/Config/UiImages.luau").write_text("\n".join(lines))

# ReplicatedFirst runs before ReplicatedStorage replicates, so the loading screen gets its own copy.
loading = {"Background": "loading_bg.png", "Track": "progress_track.png", "Fill": "progress_fill.png"}
lines = ["--!strict", "", "-- Generated by assets/source/ui/shop/build_ui.py from roblox-ids.json. Do not edit by hand.",
         "-- Loading screen art; the bars are 9-slice with this SliceCenter.", "return table.freeze({"]
lines += [f'\t{key} = "{IDS[file]}",' for key, file in loading.items()]
lines += [f'\tBarSlice = Rect.new({", ".join(map(str, SLICE["progress_track.png"]))}),', "})", ""]
(ROOT / "src/first/LoadingImages.luau").write_text("\n".join(lines))
print("built every ScreenGui, the world leaderboard, UiImages and LoadingImages")
