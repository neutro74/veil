--!strict
-- Motion, after Veil's: quick Quint ease-outs (--ease), a slower glide for panels, and a soft overshoot for
-- small pops. "Reduced motion" (Menu settings) makes every tween near-instant.
local TweenService = game:GetService("TweenService")

local anim = {
	reduced = false,
}

local function info(seconds: number, style: EnumEasingStyle?): TweenInfo
	return TweenInfo.new(if anim.reduced then 0.04 else seconds, style or Enum.EasingStyle.Quint, Enum.EasingDirection.Out)
end

anim.fast = function()
	return info(0.14)
end
anim.ease = function()
	return info(0.24)
end
anim.slow = function()
	return info(0.42)
end
anim.instant = function()
	return TweenInfo.new(0)
end
anim.spring = function()
	return info(0.42, Enum.EasingStyle.Back)
end

-- Fading a whole tree: each object's resting transparencies are remembered the first time it fades, then
-- fade(true) tweens back to them and fade(false) to fully clear. Style changes made with anim.to / anim.set
-- update the remembered values, so a window that fades back in shows its current state, not an old one.
-- They're kept as attributes on the objects: a weak table keyed by Instance loses entries whenever Roblox
-- collects an Instance's Lua wrapper (any label no script holds on to), and those labels then came back
-- invisible.
local PREFIX = "VeilRest_"

local function note(object: Instance, props: { [string]: any })
	for prop, value in props do
		if type(value) == "number" and object:GetAttribute(PREFIX .. prop) ~= nil then
			object:SetAttribute(PREFIX .. prop, value)
		end
	end
end
-- Tweens `props` on `object` (ease by default) and returns the tween.
function anim.to(object: Instance, props: { [string]: any }, tweenInfo: TweenInfo?): Tween
	note(object, props)
	local tween = TweenService:Create(object, tweenInfo or anim.ease(), props)
	tween:Play()
	return tween
end

-- Sets properties at once (and records them as the resting look).
function anim.set(object: Instance, props: { [string]: any })
	note(object, props)
	for prop, value in props do
		(object :: any)[prop] = value
	end
end

local FADE_PROPS: { [string]: { string } } = {
	Frame = { "BackgroundTransparency" },
	ScrollingFrame = { "BackgroundTransparency", "ScrollBarImageTransparency" },
	TextLabel = { "BackgroundTransparency", "TextTransparency" },
	TextButton = { "BackgroundTransparency", "TextTransparency" },
	TextBox = { "BackgroundTransparency", "TextTransparency" },
	ImageLabel = { "BackgroundTransparency", "ImageTransparency" },
	ImageButton = { "BackgroundTransparency", "ImageTransparency" },
	UIStroke = { "Transparency" },
}

local function remember(object: Instance): { [string]: number }?
	local props = FADE_PROPS[object.ClassName]
	if not props then
		return nil
	end
	local saved: { [string]: number } = {}
	for _, prop in props do
		local value = object:GetAttribute(PREFIX .. prop)
		if type(value) ~= "number" then
			value = (object :: any)[prop]
			object:SetAttribute(PREFIX .. prop, value)
		end
		saved[prop] = value :: number
	end
	return saved
end

-- Forget a tree's resting values (after the UI changed what "visible" means for it).
function anim.forget(root: Instance)
	local objects = root:GetDescendants()
	table.insert(objects, root)
	for _, object in objects do
		local props = FADE_PROPS[object.ClassName]
		if props then
			for _, prop in props do
				object:SetAttribute(PREFIX .. prop, nil)
			end
		end
	end
end

-- Records the current look as the resting look for a tree.
function anim.capture(root: Instance)
	anim.forget(root)
	remember(root)
	for _, object in root:GetDescendants() do
		remember(object)
	end
end

function anim.fade(root: Instance, visible: boolean, tweenInfo: TweenInfo?)
	local objects = root:GetDescendants()
	table.insert(objects, root)
	for _, object in objects do
		local saved = remember(object)
		if saved then
			local goal = {}
			for prop, value in saved do
				goal[prop] = if visible then value else 1
			end
			TweenService:Create(object, tweenInfo or anim.ease(), goal):Play()
		end
	end
end

-- What a person can actually see in a tree: hidden branches are skipped, and inside a scrolling list only the
-- children that sit in its view. Fading a whole window object by object meant thousands of tweens (every
-- page and every row, seen or not) each time it opened or closed; this keeps it to what's on screen.
local function overlaps(a: GuiObject, b: GuiObject): boolean
	local ap, as_ = a.AbsolutePosition, a.AbsoluteSize
	local bp, bs = b.AbsolutePosition, b.AbsoluteSize
	return ap.X < bp.X + bs.X and ap.X + as_.X > bp.X and ap.Y < bp.Y + bs.Y and ap.Y + as_.Y > bp.Y
end
function anim.visible(root: Instance): { Instance }
	local out: { Instance } = {}
	local function walk(object: Instance, scroller: GuiObject?)
		if object:IsA("GuiObject") then
			local gui = object :: any
			if not gui.Visible then
				return
			end
			if scroller and not overlaps(gui, scroller) then
				return
			end
		end
		table.insert(out, object)
		local inner = if object:IsA("ScrollingFrame") then object :: GuiObject else nil
		for _, child in object:GetChildren() do
			walk(child, inner)
		end
	end
	walk(root, nil)
	return out
end

-- The same as fade / hide, for a list from anim.visible.
function anim.fadeList(objects: { Instance }, visible: boolean, tweenInfo: TweenInfo?)
	local ti = tweenInfo or anim.ease()
	for _, object in objects do
		local saved = remember(object)
		if saved then
			local goal = {}
			for prop, value in saved do
				goal[prop] = if visible then value else 1
			end
			TweenService:Create(object, ti, goal):Play()
		end
	end
end
function anim.hideList(objects: { Instance })
	for _, object in objects do
		local saved = remember(object)
		if saved then
			for prop in saved do
				(object :: any)[prop] = 1
			end
		end
	end
end
-- Puts a list back to its resting look at once (after it faded out of a window that is now hidden).
function anim.restoreList(objects: { Instance })
	for _, object in objects do
		local saved = remember(object)
		if saved then
			for prop, value in saved do
				(object :: any)[prop] = value
			end
		end
	end
end

-- Sets a tree fully transparent at once (before a fadeIn).
function anim.hide(root: Instance)
	local objects = root:GetDescendants()
	table.insert(objects, root)
	for _, object in objects do
		local saved = remember(object)
		if saved then
			for prop in saved do
				(object :: any)[prop] = 1
			end
		end
	end
end

return anim
