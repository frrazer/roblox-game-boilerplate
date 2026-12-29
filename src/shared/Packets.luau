--!strict

local Packet = require(script.Parent.Packet)

-- The core's packets. A feature's live in its own shared Packets module (src/shared/Features/<Name>/Packets.luau).
local Packets = {
	Ping = Packet("Ping"):Response(Packet.NumberF64):RateLimit(5, 1),
	-- Analytics only: the name of a screen UIController opened (TelemetryService drops unknown names).
	-- Several screens open together at boot, hence the burst.
	ScreenOpened = Packet("ScreenOpened", Packet.String):RateLimit(10, 2),
	-- A text and its kind (Theme.Notice). Server to client only; the limit only bounds clients that fire it anyway.
	Notify = Packet("Notify", Packet.String, Packet.String):RateLimit(1, 1),
}

return Packets
