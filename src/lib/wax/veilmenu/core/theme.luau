--!strict
-- The menu's look. "Veil" is Veil's own monochrome (src/app.css): dark surfaces, the hairline and the text
-- greys, with white as the accent. The other themes change the surfaces and the accent; switching recolours
-- every open piece of UI in place (Theme.apply), and a rainbow accent can cycle on top of any of them.
local TweenService = game:GetService("TweenService")
local RunService = game:GetService("RunService")

local Signal = require("./signal")

local function rgb(hex: string): Color3
	return Color3.fromHex(hex)
end

export type Palette = {
	name: string,
	bg: string,
	bg2: string,
	surface: string,
	surface2: string,
	raised: string,
	line: string,
	text: string,
	muted: string,
	faint: string,
	accent: string,
	onAccent: string,
}

-- The roles every palette fills (and that Theme.apply recolours).
local ROLES = { "bg", "bg2", "surface", "surface2", "raised", "line", "text", "muted", "faint" }

local VEIL: Palette = {
	name = "Veil",
	bg = "#0c0d12",
	bg2 = "#13141c",
	surface = "#15161e",
	surface2 = "#1c1d27",
	raised = "#242533",
	line = "#e1e4ff",
	text = "#e9e9f1",
	muted = "#9c9eb0",
	faint = "#62647a",
	accent = "#e9e9f1",
	onAccent = "#0c0d14",
}

-- Veil's surfaces with a coloured accent.
local function tinted(name: string, accent: string, onAccent: string?): Palette
	local p = table.clone(VEIL)
	p.name = name
	p.accent = accent
	p.onAccent = onAccent or "#0c0d14"
	return p
end

local Theme = {
	radius = 14,
	radiusMd = 10,
	radiusSm = 8,
	lineAlpha = 0.925, -- rgba(225, 228, 255, 0.075)

	palette = VEIL,
	-- Builder Icons: the icon font Roblox's own UI uses (line icons drawn by name, e.g. "gear").
	iconFont = Font.new("rbxasset://LuaPackages/Packages/_Index/BuilderIcons/BuilderIcons/BuilderIcons.json", Enum.FontWeight.Regular),
	logo = "rbxasset://textures/veil/logo.png",
	-- Fires after a theme or accent change has been applied (controls re-render their "on" colours).
	Changed = Signal.new(),
	-- The rainbow: how fast it cycles (turns per second) for everything drawn in "Rainbow".
	rainbowSpeed = 0.12,
	rainbowAccent = false,
} :: any

Theme.palettes = {
	VEIL,
	{
		name = "Graphite",
		bg = "#101011",
		bg2 = "#161618",
		surface = "#1a1a1d",
		surface2 = "#222226",
		raised = "#2c2c31",
		line = "#ffffff",
		text = "#ededef",
		muted = "#a0a0a8",
		faint = "#66666e",
		accent = "#ededef",
		onAccent = "#101011",
	},
	{
		name = "OLED",
		bg = "#000000",
		bg2 = "#070708",
		surface = "#0c0c0e",
		surface2 = "#141417",
		raised = "#1d1d22",
		line = "#ffffff",
		text = "#f2f2f5",
		muted = "#9a9aa6",
		faint = "#5c5c66",
		accent = "#f2f2f5",
		onAccent = "#000000",
	},
	{
		name = "Midnight",
		bg = "#0a0e1a",
		bg2 = "#0f1424",
		surface = "#121a2c",
		surface2 = "#192238",
		raised = "#222d47",
		line = "#cfdcff",
		text = "#e8eeff",
		muted = "#94a0c0",
		faint = "#5a6585",
		accent = "#86a8ff",
		onAccent = "#0a0e1a",
	},
	{
		name = "Forest",
		bg = "#0b100e",
		bg2 = "#101814",
		surface = "#131c18",
		surface2 = "#1a2620",
		raised = "#23322a",
		line = "#d6ffe9",
		text = "#e6f2ec",
		muted = "#93aa9e",
		faint = "#5a6e64",
		accent = "#6ee7a8",
		onAccent = "#0b100e",
	},
	{
		name = "Wine",
		bg = "#120b0e",
		bg2 = "#1a1015",
		surface = "#1e1318",
		surface2 = "#281a21",
		raised = "#34222b",
		line = "#ffd6e6",
		text = "#f4e8ee",
		muted = "#b098a4",
		faint = "#75606a",
		accent = "#ff7aa8",
		onAccent = "#120b0e",
	},
	tinted("Violet", "#b69cff"),
	tinted("Rose", "#ff8fb1"),
	tinted("Mint", "#7ce8c0"),
	tinted("Amber", "#ffc46b"),
	tinted("Crimson", "#ff6b6b"),
	tinted("Ocean", "#5fd4f0"),
	{
		name = "Paper",
		bg = "#f4f4f6",
		bg2 = "#ebebef",
		surface = "#ffffff",
		surface2 = "#f0f0f4",
		raised = "#e2e2e8",
		line = "#0c0d12",
		text = "#16171d",
		muted = "#5d5f6e",
		faint = "#9597a6",
		accent = "#16171d",
		onAccent = "#ffffff",
	},
} :: { Palette }

function Theme.paletteNames(): { string }
	local names = {}
	for _, p in Theme.palettes do
		table.insert(names, p.name)
	end
	return names
end

-- Sets the role colours from a palette (no UI work).
local function load(p: Palette)
	Theme.palette = p
	for _, role in ROLES do
		Theme[role] = rgb((p :: any)[role])
	end
	Theme.baseAccent = rgb(p.accent)
	Theme.accent = Theme.baseAccent
	Theme.onAccent = rgb(p.onAccent)
	-- Light themes draw their hairline darker.
	Theme.light = p.name == "Paper"
	Theme.lineAlpha = if Theme.light then 0.9 else 0.925
	Theme.good = Theme.text
	Theme.bad = Theme.muted
	Theme.accentName = p.name
end
load(VEIL)

local FAMILY = "rbxasset://fonts/families/BuilderSans.json"
local MONO = "rbxasset://fonts/families/RobotoMono.json"
Theme.fonts = {
	regular = Font.new(FAMILY, Enum.FontWeight.Regular),
	medium = Font.new(FAMILY, Enum.FontWeight.Medium),
	semibold = Font.new(FAMILY, Enum.FontWeight.SemiBold),
	bold = Font.new(FAMILY, Enum.FontWeight.Bold),
	mono = Font.new(MONO, Enum.FontWeight.Medium),
}

-- The rainbow at this moment; `offset` (0..1) spreads several things around the wheel.
function Theme.rainbow(offset: number?, saturation: number?): Color3
	local hue = (os.clock() * Theme.rainbowSpeed + (offset or 0)) % 1
	return Color3.fromHSV(hue, saturation or 0.62, 1)
end

-- Hex for RichText.
function Theme.hex(color: Color3): string
	return "#" .. color:ToHex()
end

--------------------------------------------------------------------------------------------------------------
-- Accent bindings: properties that follow the accent (and the rainbow).

-- instance -> { [property]: true }. Not a weak table (Roblox can collect an Instance's Lua wrapper while the
-- Instance lives on); destroyed UI is dropped when the accent next changes.
local bound: { [Instance]: { [string]: boolean } } = {}

function Theme.bindAccent<T>(instance: T & Instance, prop: string, apply: boolean?): T
	local props = bound[instance]
	if not props then
		props = {}
		bound[instance] = props
	end
	props[prop] = true
	if apply ~= false then
		(instance :: any)[prop] = Theme.accent
	end
	return instance
end

function Theme.unbindAccent(instance: Instance, prop: string)
	local props = bound[instance]
	if props then
		props[prop] = nil
	end
end

local TWEEN = TweenInfo.new(0.42, Enum.EasingStyle.Quint, Enum.EasingDirection.Out)

local function paintAccent(color: Color3, instant: boolean)
	for instance, props in bound do
		if not instance.Parent then
			bound[instance] = nil
		elseif instant then
			for prop in props do
				pcall(function()
					(instance :: any)[prop] = color
				end)
			end
		else
			local goal = {}
			for prop in props do
				goal[prop] = color
			end
			pcall(function()
				TweenService:Create(instance, TWEEN, goal):Play()
			end)
		end
	end
end

--------------------------------------------------------------------------------------------------------------
-- Recolouring: the UI roots (the menu, the HUD) are walked and every colour that was an old role colour becomes
-- the new one. Colours a control works out at runtime (hover, on and off) come from Theme.<role> directly.

local roots: { Instance } = {}
function Theme.root(instance: Instance)
	table.insert(roots, instance)
end

local COLOR_PROPS: { [string]: { string } } = {
	Frame = { "BackgroundColor3" },
	ScrollingFrame = { "BackgroundColor3", "ScrollBarImageColor3" },
	TextLabel = { "BackgroundColor3", "TextColor3" },
	TextButton = { "BackgroundColor3", "TextColor3" },
	TextBox = { "BackgroundColor3", "TextColor3", "PlaceholderColor3" },
	ImageLabel = { "BackgroundColor3" },
	ImageButton = { "BackgroundColor3" },
	UIStroke = { "Color" },
}

local function key(c: Color3): string
	return string.format("%d,%d,%d", math.floor(c.R * 255 + 0.5), math.floor(c.G * 255 + 0.5), math.floor(c.B * 255 + 0.5))
end

function Theme.apply(name: string)
	local nextPalette: Palette? = nil
	for _, p in Theme.palettes do
		if p.name == name then
			nextPalette = p
		end
	end
	if not nextPalette or nextPalette == Theme.palette then
		return
	end
	local before = Theme.palette
	local map: { [string]: Color3 } = {}
	local hexMap: { [string]: string } = {}
	-- Later roles win a collision, so put the most common ones (text, muted) last.
	for _, role in { "line", "raised", "surface2", "surface", "bg2", "bg", "faint", "muted", "text" } do
		local old = rgb((before :: any)[role])
		local new = rgb((nextPalette :: any)[role])
		map[key(old)] = new
		hexMap[string.lower(old:ToHex())] = string.lower(new:ToHex())
	end
	load(nextPalette)
	for i = #roots, 1, -1 do
		local root = roots[i]
		if not root.Parent then
			table.remove(roots, i)
			continue
		end
		local list = root:GetDescendants()
		for _, object in list do
			local props = COLOR_PROPS[object.ClassName]
			if not props or object:GetAttribute("VeilKeepColor") then
				continue
			end
			local goal: { [string]: Color3 } = {}
			for _, prop in props do
				local value = (object :: any)[prop]
				local swap = map[key(value)]
				if swap then
					goal[prop] = swap
				end
			end
			if next(goal) then
				-- Fade between the themes rather than snapping.
				local ok = pcall(function()
					TweenService:Create(object, TWEEN, goal):Play()
				end)
				if not ok then
					for prop, value in goal do
						(object :: any)[prop] = value
					end
				end
			end
			if (object:IsA("TextLabel") or object:IsA("TextButton")) and (object :: any).RichText then
				local text = (object :: any).Text :: string
				local changed = text:gsub("#(%x%x%x%x%x%x)", function(hex: string): string
					local swap = hexMap[string.lower(hex)]
					return "#" .. (swap or hex)
				end)
				;(object :: any).Text = changed
			end
		end
	end
	if not Theme.rainbowAccent then
		paintAccent(Theme.accent, false)
	end
	Theme.Changed:Fire()
end

-- The rainbow accent: the accent cycles; bound UI follows several times a second.
local rainbowConnection: RBXScriptConnection? = nil
function Theme.setRainbowAccent(on: boolean)
	Theme.rainbowAccent = on
	if rainbowConnection then
		rainbowConnection:Disconnect()
		rainbowConnection = nil
	end
	if on then
		local elapsed = 0
		rainbowConnection = RunService.Heartbeat:Connect(function(dt)
			elapsed += dt
			if elapsed < 1 / 20 then
				return
			end
			elapsed = 0
			Theme.accent = Theme.rainbow(0, 0.5)
			paintAccent(Theme.accent, true)
		end)
	else
		Theme.accent = Theme.baseAccent
		paintAccent(Theme.accent, false)
		Theme.Changed:Fire()
	end
end

function Theme.stop()
	if rainbowConnection then
		rainbowConnection:Disconnect()
		rainbowConnection = nil
	end
end

-- Old name, kept for modules written against it.
function Theme.setAccent(name: string)
	Theme.apply(name)
end

return Theme
