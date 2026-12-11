--!strict
-- Notifications: cards that slide in at the bottom right, with a bar that runs down until they leave.
local Theme = require("../core/theme")
local kit = require("./kit")
local anim = require("./anim")
local hud = require("./hud")

local Notify = {
	enabled = true,
	duration = 3,
}

local WIDTH = 272
local GAP = 8
local stack: { any } = {}
local holder: Frame? = nil

local function layout()
	local y = 0
	for i = #stack, 1, -1 do
		local item = stack[i]
		if not item.leaving then
			anim.to(item.frame, { Position = UDim2.new(1, 0, 1, -y) }, anim.slow())
			y += item.height + GAP
		end
	end
end

local function remove(item: any)
	if item.leaving then
		return
	end
	item.leaving = true
	anim.fade(item.frame, false, anim.fast())
	anim.to(item.frame, { Position = item.frame.Position + UDim2.fromOffset(WIDTH + 30, 0) }, anim.ease())
	task.delay(0.26, function()
		local index = table.find(stack, item)
		if index then
			table.remove(stack, index)
		end
		item.frame:Destroy()
	end)
	layout()
end

-- kind: "good" | "bad" | nil (accent).
function Notify.push(title: string, text: string?, kind: string?, duration: number?)
	if not Notify.enabled or not hud.screen then
		return
	end
	if not holder or not holder.Parent then
		holder = kit.new("Frame", {
			Name = "Notifications",
			BackgroundTransparency = 1,
			AnchorPoint = Vector2.new(1, 1),
			Position = UDim2.new(1, -16, 1, -16),
			Size = UDim2.fromOffset(WIDTH, 400),
			Parent = hud.screen,
		})
	end
	local seconds = duration or Notify.duration
	local hasText = text ~= nil and text ~= ""
	local height = if hasText then 58 else 40
	local glyph = if kind == "good" then "check-small" elseif kind == "bad" then "x" else "bell"

	local frame = kit.new("Frame", {
		Name = "Notification",
		AnchorPoint = Vector2.new(1, 1),
		Position = UDim2.new(1, WIDTH + 30, 1, 0),
		Size = UDim2.fromOffset(WIDTH, height),
		BackgroundColor3 = Theme.surface,
		ClipsDescendants = true,
		Parent = holder,
	}, { kit.corner(Theme.radiusMd), kit.stroke() })
	local icon = kit.icon(frame, glyph, 16, if kind == "bad" then Theme.muted else Theme.text)
	icon.Position = UDim2.fromOffset(10, if hasText then 11 else 12)
	kit.new("TextLabel", {
		Name = "Title",
		Position = UDim2.fromOffset(30, if hasText then 9 else 0),
		Size = UDim2.new(1, -42, 0, if hasText then 20 else height),
		Text = title,
		TextSize = 13.5,
		FontFace = Theme.fonts.semibold,
		TextTruncate = Enum.TextTruncate.AtEnd,
		Parent = frame,
	})
	if hasText then
		kit.new("TextLabel", {
			Name = "Text",
			Position = UDim2.fromOffset(30, 28),
			Size = UDim2.new(1, -42, 0, 18),
			Text = text,
			TextSize = 12,
			TextColor3 = Theme.muted,
			FontFace = Theme.fonts.regular,
			TextTruncate = Enum.TextTruncate.AtEnd,
			Parent = frame,
		})
	end
	local bar = kit.new("Frame", {
		Name = "Time",
		AnchorPoint = Vector2.new(0, 1),
		Position = UDim2.new(0, 0, 1, 0),
		Size = UDim2.new(1, 0, 0, 2),
		BackgroundColor3 = Theme.text,
		BackgroundTransparency = 0.6,
		Parent = frame,
	})

	local item = { frame = frame, height = height, leaving = false }
	table.insert(stack, item)
	-- Old ones leave when too many pile up.
	local live = 0
	for i = #stack, 1, -1 do
		if not stack[i].leaving then
			live += 1
			if live > 4 then
				remove(stack[i])
			end
		end
	end
	layout()
	anim.to(bar, { Size = UDim2.new(0, 0, 0, 2) }, TweenInfo.new(seconds, Enum.EasingStyle.Linear))
	task.delay(seconds, function()
		remove(item)
	end)
end

function Notify.clear()
	for _, item in stack do
		item.frame:Destroy()
	end
	table.clear(stack)
	holder = nil
end

return Notify
