--!strict

-- THE Theme (GLOSSARY.md): the single file of colours, fonts and sizes every kit screen draws from
-- (docs/design-system.md). The kit reads these values; screens never see a raw colour, font, size or id.
-- Changing anything here reopens every Locked screen.
--
-- The look is "Gumdrop": flat, sharp and loud. Heavy white capitals with an ink outline and a hard shadow; plates that lean;
-- big objects bursting out of cards coloured by rarity; one bright blue room between two dark bars. Green is the main
-- action, gold is the current tab, a white frame is the selected card, red is close, news and deals. A game is reskinned by
-- the images of Art and Icon and the hex values of Colour and Tone.
-- Sizes are design px at kit scale 1 (Scale.Fit: the safe area against Design); the kit scales them.
-- Icon ids are the uploaded house art (assets/source/ui/*/roblox-ids.json, checked by tests/ui-kit.luau).

local function hex(value: string): Color3
	return Color3.fromHex(value)
end

local Colour = table.freeze({
	Ink = hex("05070f"), -- the outline and the shadow of words, the header's bar
	White = hex("ffffff"),
	Mist = hex("8fd0ff"), -- secondary text
	Muted = hex("a9c4f5"), -- text on a key that is off, a resting tab, a placeholder
	Gold = hex("ffd21f"), -- a reward's amount; the tutorial arrow
	Room = hex("0843c6"), -- behind the room's art
	Foot = hex("061c55"), -- the footer's bar
	Done = hex("646f99"), -- tints what is over or not owned
	DoneStrip = hex("2b3249"),
	Pressed = hex("d0d6e4"), -- tints a key held down
})

-- The plates (assets/source/ui/plates, drawn by its build.py). Slice: what stretches, in the image's pixels. A leaning
-- plate has a Width, its image's: its ends keep theirs and its whole height stretches (Primitives.Dress). Lip: the share of its height, at the foot, that is edge and shadow, so what stands
-- on it is centred on its face.
local function art(id: string, slice: Rect?, lip: number?): any
	return table.freeze({
		Image = id,
		Slice = slice,
		Width = if slice and slice.Min.Y == 0 then 160 else nil,
		Lip = lip or 0,
	})
end
local Key = Rect.new(40, 0, 120, 136)
local Flat = Rect.new(40, 0, 120, 128)
local Art = table.freeze({
	Room = art("rbxassetid://93007882536592"), -- plates/room.png
	Green = art("rbxassetid://77322066905633", Key, 0.13), -- plates/key_green.png
	Blue = art("rbxassetid://121633024142822", Key, 0.13), -- plates/key_blue.png
	Gold = art("rbxassetid://89316245735628", Key, 0.13), -- plates/key_gold.png
	Red = art("rbxassetid://113514884233004", Key, 0.13), -- plates/key_red.png
	Grey = art("rbxassetid://104279838023091", Key, 0.13), -- plates/key_slate.png
	Off = art("rbxassetid://72544319459821", Flat), -- plates/key_off.png
	Tab = art("rbxassetid://121049844943504", Rect.new(20, 0, 120, 128)), -- plates/tab_off.png
	TabOn = art("rbxassetid://79309388499915", Rect.new(20, 0, 120, 128), 0.14), -- plates/tab_on.png
	Corner = art("rbxassetid://71624588753977", Flat, 0.16), -- plates/corner.png
	Row = art("rbxassetid://74127412506504", Flat), -- plates/row.png
	RowOn = art("rbxassetid://100663455161240", Flat), -- plates/row_on.png
	Tile = art("rbxassetid://126801215259404", Rect.new(40, 0, 70, 128)), -- plates/tile.png
	Pill = art("rbxassetid://119048712696286", Rect.new(20, 0, 120, 128)), -- plates/pill.png
	Toast = art("rbxassetid://73494044591339", Key, 0.13), -- plates/toast.png
	Frame = art("rbxassetid://124026978642202", Rect.new(40, 40, 152, 140)), -- plates/frame.png
	FrameOn = art("rbxassetid://126086405478002", Rect.new(40, 40, 152, 140)), -- plates/frame_on.png
	Track = art("rbxassetid://113343087918051", Rect.new(30, 0, 130, 48)), -- plates/track.png
	Fill = art("rbxassetid://125032007701423", Rect.new(30, 0, 130, 48)), -- plates/fill.png
	Flag = art("rbxassetid://114481500332260", Rect.new(24, 0, 120, 72)), -- plates/flag.png
	Timer = art("rbxassetid://97234668761705", Rect.new(24, 0, 120, 72)), -- plates/timer.png
	Seal = art("rbxassetid://131911448523558"), -- plates/seal.png
	Dot = art("rbxassetid://112161660783879"), -- plates/dot.png
	Common = art("rbxassetid://87200474434346"), -- plates/back_common.png
	Rare = art("rbxassetid://74424227575789"), -- plates/back_rare.png
	Epic = art("rbxassetid://103746731308204"), -- plates/back_epic.png
	Legendary = art("rbxassetid://83193717507630"), -- plates/back_legendary.png
	Deal = art("rbxassetid://130012579256664"), -- plates/back_deal.png
})

-- What a card's colour says: how rare or how generous the thing is. Its backdrop, and the bands over and under it.
local function tone(backdrop: any, strip: string): any
	return table.freeze({ Art = backdrop, Strip = hex(strip) })
end
local Tone = table.freeze({
	Common = tone(Art.Common, "04917e"),
	Rare = tone(Art.Rare, "0d58d8"),
	Epic = tone(Art.Epic, "6410c0"),
	Legendary = tone(Art.Legendary, "f07f00"),
	Deal = tone(Art.Deal, "d81f17"),
})

-- World presentation drawn by client controllers and screens outside the GUI (highlights, beams, placeholder
-- parts): the same one place for colours (scripts/ui-scan.mjs, ui-colour).
local World = table.freeze({
	Checkpoint = hex("78e696"), -- the next checkpoint pad's highlight fill (PlatformerController)
	CheckpointLine = Colour.White, -- and its outline
	GuideBeam = Colour.Gold, -- the tutorial beam to the nearest coin
	PetEye = hex("1a120f"), -- a placeholder pet's eyes (Features/Pets/Body)
	PetMuzzle = hex("fff8e9"), -- and its muzzle
})

-- A painted plate and the colour of the words on it (always outlined in Ink).
local function plate(face: any, text: Color3?): any
	return table.freeze({ Art = face, Text = text or Colour.White })
end

local Plates = table.freeze({
	Action = plate(Art.Green),
	Quiet = plate(Art.Blue),
	Selected = plate(Art.Gold),
	Close = plate(Art.Corner),
	Disabled = plate(Art.Grey, Colour.Muted),
	Off = plate(Art.Off, Colour.Muted), -- the options not chosen, a text field
	Tab = plate(Art.Tab, Colour.Muted),
	TabOn = plate(Art.TabOn),
	Card = plate(Art.Row),
	Ready = plate(Art.RowOn),
	Tile = plate(Art.Tile),
	Pill = plate(Art.Pill), -- a value
	Toast = plate(Art.Toast),
	Refused = plate(Art.Red),
	Flag = plate(Art.Flag),
})

-- Capitals only, whatever the case of the text.
local Heavy = Font.new("rbxasset://fonts/families/LuckiestGuy.json")

return table.freeze({
	Name = "Gumdrop",
	Colour = Colour,
	World = World,
	Tone = Tone,
	Art = Art,
	Plates = Plates,
	-- Button variants -> plate.
	Variant = table.freeze({
		Primary = "Action",
		Secondary = "Quiet",
		Plain = "Quiet",
		Selected = "Selected",
		Off = "Off",
		Danger = "Close",
	}),

	-- What a notification says: the colour of its block (a plate) and its icon.
	Notice = table.freeze({
		Info = table.freeze({ Plate = "Quiet", Icon = "Bell" }),
		Good = table.freeze({ Plate = "Quiet", Icon = "Check" }),
		Reward = table.freeze({ Plate = "Action", Icon = "Coins" }),
		Win = table.freeze({ Plate = "Selected", Icon = "Trophy" }),
		Bad = table.freeze({ Plate = "Refused", Icon = "Close" }),
	}),

	Font = table.freeze({ Body = Heavy, Display = Heavy }),
	-- Text roles in design px. Head: the page's big card, the main action. Key: a word on a HUD key, a tab or a card.
	-- Rendered text never goes under Floor px (at the least kit scale).
	Text = table.freeze({ Title = 50, Head = 36, Body = 28, Key = 24, Small = 20, Floor = 14 }),

	Look = table.freeze({
		Slice = 1 / 2, -- the plates are drawn at twice their size: design px per image px
		-- Words: their outline and how far their hard shadow drops, as shares of the text size, and how far they are moved
		-- down (this font rides high in its line).
		TextLine = 0.085,
		TextDrop = 0.17,
		TextNudge = 0.16,
		Frame = 4, -- a card's frame: at the sides
		FrameFoot = 8, -- and at the foot, with its shadow
		Bulge = 1.14, -- how much an object outgrows its card
		Burst = 1.16, -- and an icon the block of its notification
		Shadow = 0.6, -- under art, transparency
		ShadowDrop = 5,
		PointerLine = 6, -- the outline of the tutorial arrow
		PressScale = 0.96, -- a pressed key eases to this scale and darkens
		Dim = 0.45, -- the icon of a key that is off
	}),

	Space = table.freeze({ XS = 6, S = 12, M = 20 }),

	Size = table.freeze({
		-- The least hit box of anything tappable: Tap x the least kit scale (Scale.Range.X) must stay >= 44 px.
		Tap = 64,
		Key = Vector2.new(112, 92), -- a HUD key: its icon over its word (wide enough for "Settings")
		KeyIcon = 66,
		KeyLabel = 24, -- the label strip at the key's foot
		-- Widths of the text buttons, all Tap tall: S a square sign, M in a row, L the footer's main action.
		Button = table.freeze({ S = 64, M = 164, L = 236 }),
		ButtonIcon = 52,
		CloseIcon = 40,
		Dot = 26, -- the red dot that marks news
		Display = 48, -- a value pill's height
		DisplayWidth = 184,
		DisplayIcon = 56, -- hangs over the pill's left end
		Guide = 60, -- the tutorial card's height
		Pointer = 56, -- its arrow
		Toast = Vector2.new(440, 52), -- the widest a toast or the tutorial card gets, and a toast's height
		NoticeBlock = 56, -- the width of the block that holds their icon
		RowIcon = 112, -- the widest a row's icon block gets
		RowValue = 160, -- a row's trailing value ("+40", "Done")
		Bar = 32, -- a progress bar's height
		BarInset = 3,
		-- The bands of a card, its name over the object and its price under it: small, big, and the page's hero.
		CardName = 30,
		CardNames = 52, -- a name on two lines
		BigName = 34,
		HeroName = 46,
		CardText = 34,
		BigText = 42,
		HeroText = 54,
		Big = 220, -- from this height a card is a big one
		Lock = 34, -- a card's corner mark: a lock, or any other
		Mark = 46,
		Done = 84, -- the check over something done
		Seal = Vector2.new(66, 90), -- a discount: on a card, on the hero
		Flag = Vector2.new(96, 36), -- the least a flag gets; it grows by the letter, languages differ
		Letter = 11, -- about how wide a Small letter is
		FlagLift = 26, -- how far a flag stands over its card
		Timer = 32, -- how far a deal's countdown stands over its card
		TimerWidth = 124,
	}),

	-- Kit scale: the safe area against the Design viewport, clamped. Phone: safe height under Phone px.
	Scale = table.freeze({ Design = Vector2.new(1280, 720), Range = Vector2.new(0.75, 1.5), Phone = 500 }),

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

	-- THE menu window: the whole screen, its content inside the device's safe area.
	Menu = table.freeze({
		Band = 72, -- the header's keys, level with Roblox's own top-left buttons
		Strip = 34, -- its bar: they hang over it
		Side = 16, -- kept from the safe area's sides
		Bottom = 14,
		Gap = 10,
		Rail = 216, -- the column of tabs on the left
		Tab = 70, -- a tab's height, at most
		TabTip = 16, -- how far the selected one points at the page
		Pager = 96, -- "1 / 3" between its two keys
		-- Cards per page: as large as they fit, never smaller than Card (Small for a collection), at least Fill of them.
		Card = Vector2.new(150, 200),
		Beside = Vector2.new(130, 200), -- the same next to the page's big card
		Small = Vector2.new(126, 126),
		Whole = Vector2.new(84, 126), -- for a set that must show on one page (a calendar)
		Fill = 4,
		Tall = 2.1, -- a card's height, at most, over its width
		Hero = 0.34, -- the share of the width the page's big card takes
		HeroTall = 1.6, -- and its height, at most, over its width
		-- Rows per page: at least Least tall (Dense for a list), at most Most.
		Row = table.freeze({ Least = 76, Dense = 60, Most = 128 }),
	}),

	Motion = table.freeze({
		Press = 0.06,
		Release = 0.1,
		Pop = 0.18,
		PopFrom = 0.94,
		Open = 0.2,
		Drop = 0.28, -- a notification coming down
		IconFrom = 0.4, -- and its icon growing out of the block
		Bump = 1.08, -- a value pill's pop when its value rises
	}),

	Layer = table.freeze({ Hud = 0, Modal = 10, Toast = 20 }),
	ZIndex = table.freeze({ Base = 1, Content = 3, Overlay = 5 }),

	Icon = table.freeze({
		Shop = "rbxassetid://82186151802666", -- icons/cart.png
		Inventory = "rbxassetid://101589079751693", -- icons/backpack.png
		Gift = "rbxassetid://138832401246481", -- icons/gift.png
		Code = "rbxassetid://85722850247266", -- icons/ticket.png
		Settings = "rbxassetid://81880482625439", -- icons/gear.png
		Coin = "rbxassetid://133031571773926", -- icons/coin.png
		Close = "rbxassetid://92969260540302", -- plates/close.png
		Bell = "rbxassetid://97748588236625", -- plates/bell.png
		Check = "rbxassetid://74446814511131", -- icons/check.png
		Lock = "rbxassetid://85155563801449", -- icons/lock.png
		Clock = "rbxassetid://121763907588180", -- icons/clock.png
		Calendar = "rbxassetid://95570101924171", -- icons/calendar.png
		Star = "rbxassetid://88778803214092", -- icons/star.png
		Hat = "rbxassetid://119191149866081", -- icons/hat.png
		Coins = "rbxassetid://128563981730771", -- icons/coins_medium.png
		CoinsSmall = "rbxassetid://123010262605388", -- icons/coins_small.png
		CoinsBag = "rbxassetid://124729422007866", -- icons/coins_bag.png
		Chest = "rbxassetid://77562054657915", -- icons/chest.png
		Heart = "rbxassetid://74185841379910", -- icons/heart.png
		Invite = "rbxassetid://121533851653955", -- icons/invite.png
		Group = "rbxassetid://117961808308801", -- icons/group.png
		Trophy = "rbxassetid://90650249479821", -- icons/trophy.png
		Gold = "rbxassetid://111641801270306", -- icons/medal_gold.png
		Silver = "rbxassetid://103646063687271", -- icons/medal_silver.png
		Bronze = "rbxassetid://87581393872143", -- icons/medal_bronze.png
		Music = "rbxassetid://134910489460614", -- icons/music.png
		Speaker = "rbxassetid://80848938344250", -- icons/speaker.png
		CoinsPair = "rbxassetid://79880520502843", -- icons/coins_pair.png
		Equipped = "rbxassetid://109969682865083", -- icons/equipped.png
		Plus = "rbxassetid://104025850596134", -- plates/plus.png
		Minus = "rbxassetid://137735542123670", -- plates/minus.png
		Strike = "rbxassetid://130873742066174", -- plates/strike.png
		Paw = "rbxassetid://116696657904404", -- icons/paw.png
		Monitor = "rbxassetid://133651025266707", -- icons/monitor.png
		Motion = "rbxassetid://106192840728616", -- icons/motion.png
		Joystick = "rbxassetid://125266426689303", -- icons/joystick.png
	}),
})
