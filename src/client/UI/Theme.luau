--!strict

-- THE Theme (GLOSSARY.md): the single file of colours, fonts and sizes every kit screen draws from
-- (docs/design-system.md). The kit reads these values; screens never see a raw colour, font, size or id.
-- Changing anything here reopens every Locked screen.
--
-- The look is "Gumdrop", the house candy style: glossy flat keycaps (a top-lit face, a cocoa outline, a gloss
-- band and a streak) and cream panels with a hard drop edge, in lemon, tangerine, bubblegum, mint and sky on
-- cream with cocoa ink. Never flat or grey: a disabled key keeps its shape and greys its face.
-- Sizes are design px at kit scale 1 (Scale.Fit: the safe area against Design); the kit scales them.
-- Icon ids are the uploaded house art (assets/source/ui/*/roblox-ids.json, checked by tests/ui-kit.luau).

local function hex(value: string): Color3
	return Color3.fromHex(value)
end

local Ink = hex("4a2a1c") -- cocoa: outlines, text on cream and gold, scrim
local White = hex("ffffff")
local Cream = hex("fff5dc")
local CreamDeep = hex("efd6a4")

local Colour = table.freeze({
	Blue = hex("4cb4ff"), -- sky
	Green = hex("35d6a0"), -- mint: Primary, done, ready
	Red = hex("ff4d5e"), -- danger, close, badges
	Gold = hex("ffd43b"), -- lemon
	Orange = hex("ff8a2b"), -- tangerine
	Pink = hex("ff6fa6"), -- bubblegum
	Cream = Cream,
	CreamDeep = CreamDeep,
	Ink = Ink,
	White = White,
	Danger = hex("c4182c"), -- red text on cream (a requirement not met)
	Scrim = hex("ffb454"), -- the warm wash behind an open menu
})

-- World presentation drawn by client controllers and screens outside the GUI (highlights, beams, placeholder
-- parts): the same one place for colours (scripts/ui-scan.mjs, ui-colour).
local World = table.freeze({
	Checkpoint = hex("78e696"), -- the next checkpoint pad's highlight fill (PlatformerController)
	CheckpointLine = White, -- and its outline
	GuideBeam = hex("ffd640"), -- the tutorial beam to the nearest coin
	PetEye = hex("1a120f"), -- a placeholder pet's eyes (PetController)
})

-- A keycap: a top-lit face (Top fades into Face), a darker Lip, a cocoa Line; white text with a cocoa stroke
-- unless the face is light (then cocoa text, no stroke).
local function key(face: string, lip: string, inkText: boolean?): any
	local base = hex(face)
	return table.freeze({
		Top = base:Lerp(White, 0.35),
		Face = base,
		Lip = hex(lip),
		Line = Ink,
		Text = if inkText then Ink else White,
		Stroke = not inkText,
	})
end
-- A zone (panel, display pill): no gloss, cocoa text.
local function zone(face: Color3, lip: Color3, top: Color3?): any
	return table.freeze({ Top = top, Face = face, Lip = lip, Line = Ink, Text = Ink, Stroke = false })
end

local Plates = table.freeze({
	-- Keycaps (Button variants, HUD keys, the menu band).
	Green = key("35d6a0", "139a6f"),
	Red = key("ff4d5e", "c11f33"),
	Gold = key("ffd43b", "e6a800", true),
	Blue = key("4cb4ff", "1f7fd0"),
	Orange = key("ff8a2b", "d4590a"),
	Pink = key("ff6fa6", "d93d7c"),
	Cream = table.freeze({
		Top = White,
		Face = Cream,
		Lip = CreamDeep,
		Line = Ink,
		Text = Ink,
		Stroke = false,
	}),
	Disabled = table.freeze({
		Top = hex("f3ead7"),
		Face = hex("e3d6bd"),
		Lip = hex("c2b08e"),
		Line = hex("8a6f58"),
		Text = hex("7a5440"),
		Stroke = false,
	}),
	-- Zones.
	Panel = zone(Cream, CreamDeep),
	Display = zone(Cream, CreamDeep, White),
})

local Fredoka = Font.new("rbxasset://fonts/families/FredokaOne.json")

return table.freeze({
	Name = "Gumdrop",
	Colour = Colour,
	World = World,
	Plates = Plates,
	-- Button variants -> plate.
	Variant = table.freeze({
		Primary = "Green",
		Secondary = "Cream",
		Danger = "Red",
		Gold = "Gold",
		Blue = "Blue",
		Orange = "Orange",
		Pink = "Pink",
	}),

	Font = table.freeze({ Body = Fredoka, Display = Fredoka }),
	-- Text roles in design px. Rendered text never goes under Floor px (at the least kit scale).
	Text = table.freeze({ Title = 44, Body = 30, Small = 24, Key = 21, Badge = 20, Floor = 14 }),
	TextStroke = table.freeze({ Body = 2, Title = 3 }),

	-- Plate drawing.
	Look = table.freeze({
		Line = 4, -- the cocoa outline of every plate
		Radius = 24, -- keycap corner
		Depth = 9, -- a zone's lip (panels, display pills); keycaps are flat (no skirt)
		Gloss = 0.84, -- white gloss band transparency
		GlossHeight = 0.42, -- of the face height
		GlossInset = 4,
		Streak = 0.15, -- the short bright dash near the top-left of a keycap
		PressScale = 0.95, -- a pressed key eases to this scale and darkens
		PressShade = 0.35, -- pressed face: lerped this far towards its lip
		DisabledIcon = 0.4, -- a disabled key's icon transparency
	}),

	Space = table.freeze({ XS = 6, S = 12, M = 20, L = 28 }),

	Size = table.freeze({
		-- The least hit box of anything tappable: Tap x the least kit scale (Scale.Range.X) must stay >= 44 px.
		Tap = 64,
		Key = Vector2.new(112, 88), -- a HUD key: its icon over its word (wide enough for "Settings")
		KeyIcon = 46,
		KeyLabel = 24, -- the label strip at the key's foot
		Button = table.freeze({ M = 64, L = 80 }), -- text button heights
		ButtonWidth = table.freeze({ M = 220, L = 320 }),
		ButtonIcon = table.freeze({ M = 40, L = 52 }),
		Badge = 30, -- a corner badge's height
		BadgeMin = 56, -- and its least width
		BadgeOut = 10, -- how far it overhangs the key's corner
		BadgeTilt = 8, -- degrees
		Display = 56, -- a value pill's height
		DisplayWidth = 230,
		DisplayIcon = 68, -- the icon overhanging its left end
		DisplayOut = 16,
		Row = 96, -- a menu row (a key plus room above and under it)
		RowIcon = 56,
	}),

	-- Kit scale: the safe area against the Design viewport, clamped. Phone: safe height under Phone px.
	Scale = table.freeze({ Design = Vector2.new(1600, 900), Range = Vector2.new(0.75, 1.4), Phone = 500 }),

	-- The HUD (main menu).
	Hud = table.freeze({
		Margin = 16, -- kept from the safe-area edges (design px)
		Gap = 10, -- between keys
	}),

	-- Roblox touch controls, in rendered px from the screen's bottom corners (PlayerModule TouchJump and
	-- DynamicThumbstick). Nothing tappable of ours goes there. Small = the shorter screen side is at most SmallSide.
	Touch = table.freeze({
		SmallSide = 500,
		Jump = table.freeze({ Small = Vector2.new(103, 98), Large = Vector2.new(178, 218) }),
		-- The thumbstick's input frame: this share of the screen, from the bottom-left corner.
		Thumb = Vector2.new(0.4, 2 / 3),
	}),

	-- THE menu shell.
	Menu = table.freeze({
		Width = 774, -- never wider (narrower only on a narrower screen)
		Top = 18, -- margin above the panel, inside the safe area
		Bottom = 18,
		Side = 16, -- the least margin at its sides
		Radius = 32,
		Line = 5,
		Drop = 11, -- the hard drop edge under the panel face
		Band = 76, -- the coloured title band inside the panel top
		BandSide = 18,
		Icon = 50,
		Close = 52, -- the red close key's face; its hit box is Size.Tap
		Pad = 20,
		Gap = 12,
		Scrim = 0.35, -- scrim transparency
		Scrollbar = 8,
		Colours = table.freeze({ "Orange", "Pink", "Green", "Blue", "Gold" }), -- a menu's band colour
	}),

	Motion = table.freeze({
		Press = 0.06,
		Release = 0.1,
		Pop = 0.18,
		PopFrom = 0.94,
		Open = 0.2,
		Bump = 1.08, -- a value pill's pop when its value rises
	}),

	Layer = table.freeze({ Hud = 0, Modal = 10, Toast = 20 }),
	ZIndex = table.freeze({ Base = 1, Content = 3, Overlay = 5 }),

	Icon = table.freeze({
		Shop = "rbxassetid://102733044039684", -- shop/icon_cart.png
		Inventory = "rbxassetid://101111661935537", -- social/icon_backpack.png
		Gift = "rbxassetid://93885493960847", -- shop/icon_gift.png
		Code = "rbxassetid://83770733266098", -- social/icon_ticket_code.png
		Settings = "rbxassetid://115523852985536", -- shop/icon_gear.png
		Coin = "rbxassetid://139143238004862", -- shop/icon_coin.png
		Close = "rbxassetid://136174117156079", -- shop/icon_close_x.png
		Check = "rbxassetid://128817449846956", -- shop/icon_check.png
		Lock = "rbxassetid://86236986735847", -- shop/icon_lock.png
		Clock = "rbxassetid://98869165812180", -- shop/icon_clock.png
		Calendar = "rbxassetid://133729320112384", -- shop/icon_calendar.png
		Star = "rbxassetid://137696123722449", -- promo/icon_premium_star.png
	}),
})
