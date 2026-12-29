--!strict

-- Translates keyed, dynamic text with the LocalizationTable in assets/localization/Strings.csv.
-- Static text needs no key: UIController has the UI kit pass every word through Text, which finds its Source.
-- Format never yields: until the player's translator has loaded (Prepare) it returns the
-- English fallback with {1}, {2}... filled in. Works on the client (AppController prepares the
-- local player) and on the server (NotificationService prepares every player; pass the player).

local Locale = {}
local translators: { [Player]: Translator } = setmetatable({}, { __mode = "k" }) :: any

-- Fills {1}, {2}... with args; unknown indexes stay as they are. Pure, tested in tests/run.luau.
local waiting: { () -> () } = {}

local function fill(text: string, args: { any }): string
	return (
		string.gsub(text, "{(%d+)}", function(index: string)
			local value = args[tonumber(index) :: number]
			return if value ~= nil then tostring(value) else `\{{index}\}`
		end)
	)
end

-- Loads the player's translator in the background. Call once per player.
Locale.Fill = fill

function Locale.Prepare(player: Player)
	local LocalizationService = game:GetService("LocalizationService")
	task.spawn(function()
		local ok, translator =
			pcall(LocalizationService.GetTranslatorForPlayerAsync, LocalizationService, player)
		if ok then
			translators[player] = translator
			for _, callback in waiting do
				callback()
			end
		end
	end)
end

function Locale.Format(player: Player?, key: string, args: { any }, fallback: string): string
	local translator = translators[player or game:GetService("Players").LocalPlayer]
	if translator then
		local ok, text = pcall(translator.FormatByKey, translator, key, args)
		if ok then
			return text
		end
	end
	return fill(fallback, args)
end

-- A static text in the local player's language; as it is until the translator has loaded, or without a translation.
function Locale.Text(text: string): string
	local translator = translators[game:GetService("Players").LocalPlayer]
	if translator and text ~= "" then
		local ok, translated = pcall(translator.Translate, translator, game, text)
		if ok then
			return translated
		end
	end
	return text
end

-- Calls back when a translator has loaded: what is on screen can be said again.
function Locale.OnReady(callback: () -> ())
	table.insert(waiting, callback)
end

-- Capitals, accents included (string.upper only knows a to z).
function Locale.Upper(text: string): string
	return (
		string.gsub(string.upper(text), utf8.charpattern, function(character: string)
			local code = utf8.codepoint(character)
			if code == 0x153 then
				return utf8.char(0x152)
			end
			return if code >= 0xE0
					and code <= 0xFE
					and code ~= 0xF7
				then utf8.char(code - 0x20)
				else character
		end)
	)
end

return Locale
