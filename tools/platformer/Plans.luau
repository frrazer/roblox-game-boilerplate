--!strict
-- Plans: overview, top and side views of a course, drawn as SVG straight from its level data and the
-- jump report, so the picture cannot drift from what the Greybox builds (GLOSSARY.md, Plan).
-- Every jump is annotated with its measured edge-to-edge gap; the side view draws the real trajectory.
local fs = require("@lune/fs")
local Config = require("../../src/shared/Features/Platformer/Config")
local Reach = require("../../src/shared/Features/Platformer/Reach")

type Platform = Reach.Platform
type Level = Reach.Level
type Report = Reach.Report
type Jump = Reach.Jump
type Entry = { Platform: Platform, Stage: number, Role: string }

local Plans = {}

local COLOURS = {
	Background = "#f6f5f1",
	Panel = "#ffffff",
	Grid = "#e6e3da",
	GridMajor = "#c9c5b8",
	Ink = "#23262b",
	Dim = "#6b6f78",
	Platform = "#9aa3b0",
	Checkpoint = "#3fa66b",
	Finish = "#d9a228",
	Hazard = "#d2493f",
	Jump = "#2f6fd6",
	Tight = "#e08a1e",
	Impossible = "#d2312b",
	Walk = "#8a8f98",
}

local function esc(text: string): string
	return (
		string.gsub(text, '[&<>"]', { ["&"] = "&amp;", ["<"] = "&lt;", [">"] = "&gt;", ['"'] = "&quot;" })
	)
end

local function f(n: number): string
	return string.format("%.1f", n)
end

local function signed(n: number): string
	return if n >= 0 then `+{f(n)}` else f(n)
end

local function text(x: number, y: number, content: string, size: number, fill: string, extra: string?): string
	return string.format(
		'<text x="%.1f" y="%.1f" font-size="%d" fill="%s" %s>%s</text>',
		x,
		y,
		size,
		fill,
		extra or "",
		esc(content)
	)
end

-- Text with a background-coloured halo, readable over lines and boxes.
local function label(x: number, y: number, content: string, size: number, fill: string): string
	return text(
		x,
		y,
		content,
		size,
		fill,
		`text-anchor="middle" font-weight="600" stroke="{COLOURS.Background}" stroke-width="3" paint-order="stroke"`
	)
end

local function document(width: number, height: number, title: string, subtitle: string, body: string): string
	return table.concat({
		string.format(
			'<svg xmlns="http://www.w3.org/2000/svg" width="%d" height="%d" viewBox="0 0 %d %d" font-family="Helvetica, Arial, sans-serif">',
			width,
			height,
			width,
			height
		),
		`<rect width="100%" height="100%" fill="{COLOURS.Background}"/>`,
		text(24, 34, title, 20, COLOURS.Ink, 'font-weight="700"'),
		text(24, 56, subtitle, 12, COLOURS.Dim),
		body,
		"</svg>\n",
	}, "\n")
end

local function entries(level: Level): { Entry }
	local list: { Entry } = {}
	for stageIndex, stage in level.Stages do
		for index, platform in stage.Platforms do
			local role = "Platform"
			if index == 1 then
				role = "Checkpoint"
			elseif stageIndex == #level.Stages and index == #stage.Platforms then
				role = "Finish"
			end
			table.insert(list, { Platform = platform, Stage = stageIndex, Role = role })
		end
	end
	return list
end

-- Static hazards and every moving part's swept path (where it can kill).
local function hazards(level: Level): { Platform }
	local list = {}
	for _, stage in level.Stages do
		for _, hazard in stage.Hazards or {} do
			table.insert(list, hazard)
		end
		for _, mover in stage.Movers or {} do
			local swept = Reach.Swept(mover)
			swept.Name = `{mover.Name} (moving)`
			table.insert(list, swept)
		end
	end
	return list
end

local function verdictColour(verdict: string): string
	return (COLOURS :: any)[verdict] or COLOURS.Jump
end

local function legend(x: number, y: number): string
	local items = {
		{ COLOURS.Checkpoint, "stage start (checkpoint)" },
		{ COLOURS.Finish, "finish" },
		{ COLOURS.Platform, "platform" },
		{ COLOURS.Hazard, "hazard (kills)" },
		{ COLOURS.Jump, "jump (comfortable)" },
		{ COLOURS.Tight, "tight jump" },
		{ COLOURS.Impossible, "impossible" },
	}
	local parts = {}
	for index, item in items do
		local ix = x + (index - 1) * 168
		table.insert(
			parts,
			string.format(
				'<rect x="%.1f" y="%.1f" width="14" height="14" rx="2" fill="%s"/>',
				ix,
				y - 11,
				item[1]
			)
		)
		table.insert(parts, text(ix + 20, y, item[2], 12, COLOURS.Ink))
	end
	return table.concat(parts, "\n")
end

local function summary(level: Level, report: Report): string
	local movement = Config.Movement
	local counts = { Walk = 0, Jump = 0, Tight = 0, Impossible = 0 }
	local tightest, ratio = nil :: Jump?, 0
	for _, jump in report.Jumps do
		counts[jump.Verdict] += 1
		if jump.Verdict ~= "Walk" and jump.Range and jump.Gap / jump.Range > ratio then
			tightest, ratio = jump, jump.Gap / jump.Range
		end
	end
	local line = string.format(
		"%d stages, %d steps: %d jumps, %d tight, %d impossible, %d walks. Character: gravity %.1f, JumpPower %d, WalkSpeed %d (apex %.2f, flat range %.2f studs).",
		#level.Stages,
		#report.Jumps,
		counts.Jump,
		counts.Tight,
		counts.Impossible,
		counts.Walk,
		movement.Gravity,
		movement.JumpPower,
		movement.WalkSpeed,
		Reach.Apex(movement),
		Reach.Range(movement, 0) :: number
	)
	if tightest then
		line ..= string.format(
			" Tightest: %s -> %s, %.0f%% of range.",
			tightest.From,
			tightest.To,
			ratio * 100
		)
	end
	return line
end

-- Overview: three-quarter view of every box from the -X -Z side, looking down, with the route and the
-- stage starts. Hazards are drawn last: they sit on top of their platform.
local YAW, PITCH = math.rad(Config.Plans.Yaw), math.rad(Config.Plans.Pitch)
local function overview(level: Level, report: Report): string
	local boxes: { { Platform: Platform, Colour: string, Label: string? } } = {}
	for _, entry in entries(level) do
		local colour = (COLOURS :: any)[entry.Role]
		local name = if entry.Role == "Checkpoint"
			then `Stage {entry.Stage}`
			elseif entry.Role == "Finish" then "Finish"
			else nil
		table.insert(boxes, { Platform = entry.Platform, Colour = colour, Label = name })
	end
	for _, hazard in hazards(level) do
		table.insert(boxes, { Platform = hazard, Colour = COLOURS.Hazard, Label = nil, Hazard = true } :: any)
	end
	-- Screen right runs mostly along +Z and the course recedes as it goes; nearer the camera (toward -X,
	-- -Z) is lower on screen.
	local function closeness(x: number, z: number): number
		return -x * math.cos(YAW) - z * math.sin(YAW)
	end
	local function project(x: number, y: number, z: number): (number, number)
		return x * math.sin(YAW) + z * math.cos(YAW), closeness(x, z) * math.sin(PITCH) - y * math.cos(PITCH)
	end
	local minX, minY, maxX, maxY = math.huge, math.huge, -math.huge, -math.huge
	for _, box in boxes do
		local p, s = box.Platform.Position, box.Platform.Size
		for _, dx in { -1, 1 } do
			for _, dy in { -1, 1 } do
				for _, dz in { -1, 1 } do
					local sx, sy = project(p[1] + dx * s[1] / 2, p[2] + dy * s[2] / 2, p[3] + dz * s[3] / 2)
					minX, maxX = math.min(minX, sx), math.max(maxX, sx)
					minY, maxY = math.min(minY, sy), math.max(maxY, sy)
				end
			end
		end
	end
	local scale = math.clamp(1300 / math.max(maxX - minX, 1), 2, 20)
	local margin, header = 60, 100
	local width = math.max(math.ceil((maxX - minX) * scale + margin * 2), 1200)
	local height = math.ceil((maxY - minY) * scale + margin * 2 + header)
	local offsetX = (width - (maxX - minX) * scale) / 2
	local function px(x: number, y: number, z: number): string
		local sx, sy = project(x, y, z)
		return string.format(
			"%.1f,%.1f",
			offsetX + (sx - minX) * scale,
			header + margin + (sy - minY) * scale
		)
	end
	local function shade(hex: string, factor: number): string
		local r, g, b =
			tonumber(string.sub(hex, 2, 3), 16),
			tonumber(string.sub(hex, 4, 5), 16),
			tonumber(string.sub(hex, 6, 7), 16)
		return string.format(
			"#%02x%02x%02x",
			(r :: number) * factor // 1,
			(g :: number) * factor // 1,
			(b :: number) * factor // 1
		)
	end
	table.sort(boxes, function(a: any, b: any)
		if (a.Hazard == true) ~= (b.Hazard == true) then
			return b.Hazard == true
		end
		local pa, pb = a.Platform.Position, b.Platform.Position
		local ca, cb = closeness(pa[1], pa[3]), closeness(pb[1], pb[3])
		if ca ~= cb then
			return ca < cb
		end
		return pa[2] < pb[2]
	end)
	local body = { legend(24, 84) }
	local labels = {}
	for _, box in boxes do
		local p, s = box.Platform.Position, box.Platform.Size
		local x0, x1 = p[1] - s[1] / 2, p[1] + s[1] / 2
		local y0, y1 = p[2] - s[2] / 2, p[2] + s[2] / 2
		local z0, z1 = p[3] - s[3] / 2, p[3] + s[3] / 2
		local faces = {
			{ { x0, y1, z0 }, { x1, y1, z0 }, { x1, y1, z1 }, { x0, y1, z1 }, factor = 1 },
			{ { x0, y0, z0 }, { x0, y1, z0 }, { x0, y1, z1 }, { x0, y0, z1 }, factor = 0.8 },
			{ { x0, y0, z0 }, { x1, y0, z0 }, { x1, y1, z0 }, { x0, y1, z0 }, factor = 0.65 },
		}
		for _, face in faces do
			local points = {}
			for index = 1, 4 do
				local c = face[index]
				table.insert(points, px(c[1], c[2], c[3]))
			end
			table.insert(
				body,
				string.format(
					'<polygon points="%s" fill="%s" stroke="%s" stroke-width="0.8"/>',
					table.concat(points, " "),
					shade(box.Colour, face.factor),
					shade(box.Colour, 0.5)
				)
			)
		end
		if box.Label then
			local sx, sy = project(p[1], y1, p[3])
			table.insert(
				labels,
				label(
					offsetX + (sx - minX) * scale,
					header + margin + (sy - minY) * scale - 14,
					box.Label,
					13,
					COLOURS.Ink
				)
			)
		end
	end
	for _, jump in report.Jumps do
		if jump.Verdict ~= "Walk" then
			local a, b = jump.Takeoff, jump.Landing
			table.insert(
				body,
				string.format(
					'<polyline points="%s %s" fill="none" stroke="%s" stroke-width="2" stroke-dasharray="5 3"/>',
					px(a[1], a[2] + 0.1, a[3]),
					px(b[1], b[2] + 0.1, b[3]),
					verdictColour(jump.Verdict)
				)
			)
		end
	end
	table.move(labels, 1, #labels, #body + 1, body)
	return document(width, height, `{level.Name}: overview`, summary(level, report), table.concat(body, "\n"))
end

-- Top view: true-scale plan with a 4-stud grid; the longer horizontal axis runs left to right.
local function top(level: Level, report: Report): string
	local list = entries(level)
	local danger = hazards(level)
	local minX, maxX, minZ, maxZ = math.huge, -math.huge, math.huge, -math.huge
	local all = table.clone(danger)
	for _, entry in list do
		table.insert(all, entry.Platform)
	end
	for _, platform in all do
		minX = math.min(minX, platform.Position[1] - platform.Size[1] / 2)
		maxX = math.max(maxX, platform.Position[1] + platform.Size[1] / 2)
		minZ = math.min(minZ, platform.Position[3] - platform.Size[3] / 2)
		maxZ = math.max(maxZ, platform.Position[3] + platform.Size[3] / 2)
	end
	local alongZ = maxZ - minZ >= maxX - minX
	local minU, maxU = if alongZ then minZ else minX, if alongZ then maxZ else maxX
	local minV, maxV = if alongZ then minX else minZ, if alongZ then maxX else maxZ
	minU, maxU, minV, maxV = minU - 4, maxU + 4, minV - 6, maxV + 6
	local scale = math.clamp(2400 / (maxU - minU), 3, 24)
	local margin, header = 50, 100
	local width = math.max(math.ceil((maxU - minU) * scale + margin * 2), 1200)
	local height = math.ceil((maxV - minV) * scale + margin * 2 + header)
	local function uv(x: number, z: number): (number, number)
		local u, v = if alongZ then z else x, if alongZ then x else z
		return margin + (u - minU) * scale, header + margin + (v - minV) * scale
	end
	local body = { legend(24, 84) }
	local axisU, axisV = if alongZ then "Z" else "X", if alongZ then "X" else "Z"
	for u = math.ceil(minU / 4) * 4, maxU, 4 do
		local x = margin + (u - minU) * scale
		local major = u % 20 == 0
		table.insert(
			body,
			string.format(
				'<line x1="%.1f" y1="%d" x2="%.1f" y2="%d" stroke="%s"/>',
				x,
				header + margin,
				x,
				height - margin,
				if major then COLOURS.GridMajor else COLOURS.Grid
			)
		)
		if major then
			table.insert(
				body,
				text(x, height - margin + 16, `{axisU} {u}`, 11, COLOURS.Dim, 'text-anchor="middle"')
			)
		end
	end
	for v = math.ceil(minV / 4) * 4, maxV, 4 do
		local y = header + margin + (v - minV) * scale
		local major = v % 20 == 0
		table.insert(
			body,
			string.format(
				'<line x1="%d" y1="%.1f" x2="%d" y2="%.1f" stroke="%s"/>',
				margin,
				y,
				width - margin,
				y,
				if major then COLOURS.GridMajor else COLOURS.Grid
			)
		)
		if major then
			table.insert(body, text(margin - 6, y + 4, `{axisV} {v}`, 11, COLOURS.Dim, 'text-anchor="end"'))
		end
	end
	local function rect(platform: Platform, colour: string, opacity: number)
		local p, s = platform.Position, platform.Size
		local ax, ay = uv(p[1] - s[1] / 2, p[3] - s[3] / 2)
		local bx, by = uv(p[1] + s[1] / 2, p[3] + s[3] / 2)
		table.insert(
			body,
			string.format(
				'<rect x="%.1f" y="%.1f" width="%.1f" height="%.1f" rx="1.5" fill="%s" fill-opacity="%.2f" stroke="#3d424a" stroke-width="1"/>',
				math.min(ax, bx),
				math.min(ay, by),
				math.abs(bx - ax),
				math.abs(by - ay),
				colour,
				opacity
			)
		)
	end
	local names = {}
	for _, entry in list do
		rect(entry.Platform, (COLOURS :: any)[entry.Role], 0.9)
		local p, s = entry.Platform.Position, entry.Platform.Size
		local cx, cy = uv(p[1], p[3])
		local name = if entry.Role == "Checkpoint" then `S{entry.Stage} start` else entry.Platform.Name
		table.insert(names, text(cx, cy + 4, name, 10, COLOURS.Ink, 'text-anchor="middle"'))
		table.insert(
			names,
			text(cx, cy + 16, `top {f(p[2] + s[2] / 2)}`, 9, COLOURS.Dim, 'text-anchor="middle"')
		)
	end
	for _, hazard in danger do
		rect(hazard, COLOURS.Hazard, 0.85)
	end
	table.move(names, 1, #names, #body + 1, body)
	for index, jump in report.Jumps do
		if jump.Verdict ~= "Walk" then
			local ax, ay = uv(jump.Takeoff[1], jump.Takeoff[3])
			local bx, by = uv(jump.Landing[1], jump.Landing[3])
			local colour = verdictColour(jump.Verdict)
			table.insert(
				body,
				string.format(
					'<line x1="%.1f" y1="%.1f" x2="%.1f" y2="%.1f" stroke="%s" stroke-width="3"/>',
					ax,
					ay,
					bx,
					by,
					colour
				)
			)
			table.insert(
				body,
				string.format(
					'<circle cx="%.1f" cy="%.1f" r="3" fill="%s"/><circle cx="%.1f" cy="%.1f" r="3" fill="%s"/>',
					ax,
					ay,
					colour,
					bx,
					by,
					colour
				)
			)
			local dx, dy = bx - ax, by - ay
			local length = math.max(math.sqrt(dx * dx + dy * dy), 1e-6)
			local nx, ny = -dy / length, dx / length
			if ny > 0 then
				nx, ny = -nx, -ny
			end
			-- Alternate sides of the line so neighbouring labels do not collide.
			local side = if index % 2 == 0 then 1 else -1
			local lx, ly = (ax + bx) / 2 + nx * 22 * side, (ay + by) / 2 + ny * 22 * side
			table.insert(body, label(lx, ly, `gap {f(jump.Gap)}`, 12, colour))
			table.insert(body, label(lx, ly + 13, `rise {signed(jump.Rise)}`, 10, COLOURS.Dim))
		end
	end
	return document(
		width,
		height,
		`{level.Name}: top view`,
		`True scale, grid 4 studs. Each jump: measured edge-to-edge gap and rise. {summary(level, report)}`,
		table.concat(body, "\n")
	)
end

local function flat(a: { number }, b: { number }): number
	return math.sqrt((a[1] - b[1]) ^ 2 + (a[3] - b[3]) ^ 2)
end

-- Side view: the route unrolled at true scale (horizontal = distance travelled), with each jump's real
-- trajectory to where it lands, so the margin past the landing edge is visible.
local function side(level: Level, report: Report): string
	local movement = Config.Movement
	local list = entries(level)
	local spans: { { Start: number, Finish: number, Top: number, Bottom: number, Entry: Entry } } = {}
	local cursor = 0
	for index, entry in list do
		local platform = entry.Platform
		local into, out = report.Jumps[index - 1], report.Jumps[index]
		local enter = if into then into.Landing else platform.Position
		local leave = if out then out.Takeoff else platform.Position
		local length = math.max(flat(enter, leave), 2)
		if not into or not out then
			length = math.max(length, math.min(platform.Size[1], platform.Size[3]) / 2)
		end
		local surface = platform.Position[2] + platform.Size[2] / 2
		table.insert(
			spans,
			{
				Start = cursor,
				Finish = cursor + length,
				Top = surface,
				Bottom = surface - platform.Size[2],
				Entry = entry,
			}
		)
		cursor += length + (if out then out.Gap else 0)
	end
	local apex = Reach.Apex(movement)
	local minY, maxY = math.huge, -math.huge
	for _, span in spans do
		minY, maxY = math.min(minY, span.Bottom), math.max(maxY, span.Top + apex)
	end
	minY, maxY = math.floor(minY) - 2, math.ceil(maxY) + 8
	local scale = math.clamp(1500 / math.max(cursor, 1), 3, 24)
	local margin, header = 60, 100
	local width = math.max(math.ceil(cursor * scale + margin * 2), 1200)
	local height = math.ceil((maxY - minY) * scale + margin * 2 + header)
	local function pt(u: number, y: number): (number, number)
		return margin + u * scale, header + margin + (maxY - y) * scale
	end
	local body = { legend(24, 84) }
	for y = math.ceil(minY / 2) * 2, maxY, 2 do
		local _, sy = pt(0, y)
		table.insert(
			body,
			string.format(
				'<line x1="%d" y1="%.1f" x2="%d" y2="%.1f" stroke="%s"/>',
				margin,
				sy,
				width - margin,
				sy,
				if y % 10 == 0 then COLOURS.GridMajor else COLOURS.Grid
			)
		)
		table.insert(body, text(margin - 6, sy + 4, `Y {y}`, 10, COLOURS.Dim, 'text-anchor="end"'))
	end
	for index, span in spans do
		local x0, y0 = pt(span.Start, span.Top)
		local x1, y1 = pt(span.Finish, span.Bottom)
		local entry = span.Entry
		if entry.Role == "Checkpoint" then
			local _, topY = pt(0, maxY)
			table.insert(
				body,
				string.format(
					'<line x1="%.1f" y1="%.1f" x2="%.1f" y2="%.1f" stroke="%s" stroke-dasharray="6 4"/>',
					x0,
					topY,
					x0,
					y1 + 30,
					COLOURS.Checkpoint
				)
			)
			table.insert(
				body,
				text(x0 + 4, topY + 14, `Stage {entry.Stage}`, 13, COLOURS.Checkpoint, 'font-weight="700"')
			)
		end
		table.insert(
			body,
			string.format(
				'<rect x="%.1f" y="%.1f" width="%.1f" height="%.1f" fill="%s" stroke="#3d424a"/>',
				x0,
				y0,
				x1 - x0,
				math.max(y1 - y0, 2),
				(COLOURS :: any)[entry.Role]
			)
		)
		table.insert(
			body,
			text(
				(x0 + x1) / 2,
				y1 + 14 + (index % 2) * 12,
				entry.Platform.Name,
				10,
				COLOURS.Ink,
				'text-anchor="middle"'
			)
		)
		-- Hazards sitting on this platform.
		for _, hazard in hazards(level) do
			local p, s = entry.Platform.Position, entry.Platform.Size
			local h = hazard.Position
			if math.abs(h[1] - p[1]) <= s[1] / 2 and math.abs(h[3] - p[3]) <= s[3] / 2 then
				table.insert(
					body,
					string.format(
						'<rect x="%.1f" y="%.1f" width="%.1f" height="4" fill="%s"/>',
						x0,
						y0 - 4,
						x1 - x0,
						COLOURS.Hazard
					)
				)
				table.insert(body, label((x0 + x1) / 2, y0 - 8, `hazard {hazard.Name}`, 10, COLOURS.Hazard))
			end
		end
	end
	for index, jump in report.Jumps do
		if jump.Verdict ~= "Walk" then
			local from, to = spans[index], spans[index + 1]
			local colour = verdictColour(jump.Verdict)
			local points = {}
			local peakX, peakY = pt(from.Finish + jump.Gap / 2, from.Top + 1)
			if jump.Range then
				local v0, g, speed = movement.JumpPower, movement.Gravity, movement.WalkSpeed
				local landingTime = jump.Range / speed
				for step = 0, 24 do
					local t = landingTime * step / 24
					local sx, sy = pt(from.Finish + speed * t, from.Top + v0 * t - g * t * t / 2)
					table.insert(points, string.format("%.1f,%.1f", sx, sy))
				end
				peakX, peakY = pt(from.Finish + speed * v0 / g, from.Top + apex)
				local landX, landY = pt(from.Finish + jump.Range, to.Top)
				table.insert(
					body,
					string.format('<circle cx="%.1f" cy="%.1f" r="3" fill="%s"/>', landX, landY, colour)
				)
			else
				local ax, ay = pt(from.Finish, from.Top)
				local bx, by = pt(to.Start, to.Top)
				points = { string.format("%.1f,%.1f", ax, ay), string.format("%.1f,%.1f", bx, by) }
			end
			table.insert(
				body,
				string.format(
					'<polyline points="%s" fill="none" stroke="%s" stroke-width="2" stroke-dasharray="4 3"/>',
					table.concat(points, " "),
					colour
				)
			)
			local row = (index % 2) * 26
			table.insert(body, label(peakX, peakY - 10 - row, `{f(jump.Gap)}`, 12, colour))
			table.insert(body, label(peakX, peakY + 2 - row, `{signed(jump.Rise)}`, 9, COLOURS.Dim))
		end
	end
	return document(
		width,
		height,
		`{level.Name}: side view (route unrolled)`,
		`True scale. Horizontal is distance travelled along the route; each arc is the real jump at WalkSpeed, landing at the dot. Labels: gap (studs) and rise.`,
		table.concat(body, "\n")
	)
end

-- Writes overview.svg, top.svg and side.svg into `out` and returns their paths.
function Plans.Write(level: Level, report: Report, out: string): { string }
	fs.writeDir(out)
	local files = {}
	for _, view in { { "overview", overview }, { "top", top }, { "side", side } } do
		local path = `{out}/{view[1]}.svg`
		fs.writeFile(path, (view[2] :: any)(level, report))
		table.insert(files, path)
	end
	return files
end

return Plans
