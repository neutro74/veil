--!strict
-- Veil's look, from Veil's own design tokens (src/app.css): dark surfaces, the hairline, and the text greys.
-- Veil is monochrome: the "accent" is Veil's text white, and colour appears only where it means something
-- (health, a colour you picked for ESP).
local TweenService = game:GetService("TweenService")

local Signal = require("./signal")

local function rgb(hex: string): Color3
	return Color3.fromHex(hex)
end

local Theme = {
	bg = rgb("#0c0d12"),
	bg2 = rgb("#13141c"),
	surface = rgb("#15161e"),
	surface2 = rgb("#1c1d27"),
	raised = rgb("#242533"),
	line = rgb("#e1e4ff"),
	lineAlpha = 0.925, -- rgba(225, 228, 255, 0.075)
	text = rgb("#e9e9f1"),
	muted = rgb("#9c9eb0"),
	faint = rgb("#62647a"),
	accent = rgb("#e9e9f1"),
	onAccent = rgb("#0c0d14"),
	good = rgb("#e9e9f1"),
	bad = rgb("#9c9eb0"),

	radius = 14,
	radiusMd = 10,
	radiusSm = 8,

	accentName = "Veil",
	-- Builder Icons: the icon font Roblox's own UI uses (line icons drawn by name, e.g. "gear").
	iconFont = Font.new("rbxasset://LuaPackages/Packages/_Index/BuilderIcons/BuilderIcons/BuilderIcons.json", Enum.FontWeight.Regular),
	logo = "rbxasset://textures/veil/logo.png",
	Changed = Signal.new(),
}

Theme.accents = {
	{ name = "Veil", color = rgb("#e9e9f1") },
}

local FAMILY = "rbxasset://fonts/families/BuilderSans.json"
local MONO = "rbxasset://fonts/families/RobotoMono.json"
Theme.fonts = {
	regular = Font.new(FAMILY, Enum.FontWeight.Regular),
	medium = Font.new(FAMILY, Enum.FontWeight.Medium),
	semibold = Font.new(FAMILY, Enum.FontWeight.SemiBold),
	bold = Font.new(FAMILY, Enum.FontWeight.Bold),
	mono = Font.new(MONO, Enum.FontWeight.Medium),
}

-- Properties that follow the accent: instance -> { [property]: true }. Not a weak table (Roblox can collect an
-- Instance's Lua wrapper while the Instance lives on); destroyed UI is dropped when the accent next changes.
local bound: { [Instance]: { [string]: boolean } } = {}

-- Follows the accent from now on. With `apply`, also sets it now (new UI); without, the caller tweens to it
-- (setting it here first made switches and cards jump to the colour, then animate: a visible flash).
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

-- Re-colours everything bound to the accent: tweened, or at once (the rainbow ticks several times a second).
function Theme.setAccentColor(color: Color3, instant: boolean?)
	Theme.accent = color
	for instance, props in bound do
		if not instance.Parent then
			bound[instance] = nil
		elseif instance.Parent then
			if instant then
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
	if not instant then
		Theme.Changed:Fire()
	end
end

function Theme.setAccent(name: string)
	local color: Color3? = nil
	for _, preset in Theme.accents do
		if preset.name == name then
			color = preset.color
		end
	end
	if not color or name == Theme.accentName then
		return
	end
	Theme.accentName = name
	Theme.setAccentColor(color)
end

return Theme
