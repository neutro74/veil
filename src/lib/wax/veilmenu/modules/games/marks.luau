--!strict
-- Markers for the game packs: a label above something through walls, and an outline (a Highlight, of which
-- Roblox draws at most 31, so outlines past that just get the label).
local Theme = require("../../core/theme")
local hud = require("../../ui/hud")
local kit = require("../../ui/kit")

local marks = {}
local outlines = 0

export type Mark = { set: (text: string?, color: Color3?) -> (), destroy: () -> () }

function marks.add(target: Instance, text: string, color: Color3, outline: boolean?): Mark
	local adornee: Instance = target
	local billboard = kit.new("BillboardGui", {
		Name = "VeilMark",
		AlwaysOnTop = true,
		LightInfluence = 0,
		Size = UDim2.fromOffset(160, 34),
		StudsOffsetWorldSpace = Vector3.new(0, 2.5, 0),
		Adornee = adornee,
		MaxDistance = 2000,
		Parent = hud.world,
	})
	local label = kit.new("TextLabel", {
		Size = UDim2.fromScale(1, 0.6),
		Text = text,
		TextSize = 13,
		FontFace = Theme.fonts.bold,
		TextColor3 = color,
		TextStrokeTransparency = 0.35,
		TextXAlignment = Enum.TextXAlignment.Center,
		Parent = billboard,
	})
	local distance = kit.new("TextLabel", {
		Position = UDim2.fromScale(0, 0.6),
		Size = UDim2.fromScale(1, 0.4),
		Text = "",
		TextSize = 10.5,
		FontFace = Theme.fonts.mono,
		TextColor3 = Color3.fromRGB(220, 220, 230),
		TextStrokeTransparency = 0.45,
		TextXAlignment = Enum.TextXAlignment.Center,
		Parent = billboard,
	})
	local highlight: Highlight? = nil
	if outline and outlines < 28 then
		outlines += 1
		local h = Instance.new("Highlight")
		h.Name = "VeilMark"
		h.Adornee = adornee
		h.FillColor = color
		h.FillTransparency = 0.75
		h.OutlineColor = color
		h.OutlineTransparency = 0.1
		h.DepthMode = Enum.HighlightDepthMode.AlwaysOnTop
		h.Parent = hud.world
		highlight = h
	end
	-- Distance, a few times a second.
	local alive = true
	task.spawn(function()
		while alive and billboard.Parent do
			local camera = workspace.CurrentCamera
			local ok, position = pcall(function(): Vector3?
				if target:IsA("Model") then
					return (target :: Model):GetPivot().Position
				elseif target:IsA("BasePart") then
					return (target :: BasePart).Position
				end
				return nil
			end)
			if ok and position and camera then
				distance.Text = `{math.floor((position - camera.CFrame.Position).Magnitude)}m`
			end
			task.wait(0.25)
		end
	end)
	local destroyed = false
	return {
		set = function(newText: string?, newColor: Color3?)
			if newText then
				label.Text = newText
			end
			if newColor then
				label.TextColor3 = newColor
				if highlight then
					highlight.FillColor = newColor
					highlight.OutlineColor = newColor
				end
			end
		end,
		destroy = function()
			if destroyed then
				return
			end
			destroyed = true
			alive = false
			billboard:Destroy()
			if highlight then
				highlight:Destroy()
				outlines -= 1
			end
		end,
	}
end

-- Marks every instance `match` accepts, now and as they appear, until `maid` is cleaned. `describe` gives the
-- label and colour (nil skips it).
function marks.watch(maid: any, root: Instance, match: (Instance) -> (string?, Color3?), outline: boolean?): { [Instance]: Mark }
	local live: { [Instance]: Mark } = {}
	local function consider(inst: Instance)
		if live[inst] then
			return
		end
		local ok, text, color = pcall(match, inst)
		if ok and text then
			local m = marks.add(inst, text, color or Color3.new(1, 1, 1), outline)
			live[inst] = m
			local gone: RBXScriptConnection
			gone = inst.AncestryChanged:Connect(function(_, parent)
				if not parent then
					gone:Disconnect()
					m.destroy()
					live[inst] = nil
				end
			end)
			maid:Give(gone)
		end
	end
	for _, inst in root:GetDescendants() do
		consider(inst)
	end
	maid:Give(root.DescendantAdded:Connect(function(inst)
		task.defer(consider, inst)
	end))
	maid:Give(function()
		for _, m in live do
			m.destroy()
		end
		table.clear(live)
	end)
	return live
end

return marks
