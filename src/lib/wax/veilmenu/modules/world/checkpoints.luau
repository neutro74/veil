--!strict
-- Checkpoints: on obbies, go to the next checkpoint, the last one, or any number. Checkpoints are the map's
-- spawn locations and parts named like "Checkpoint 12" or "Stage 12", ordered by their number.
local Registry = require("../../core/registry")
local util = require("../../core/util")

local function checkpoints(): { BasePart }
	local list: { { part: BasePart, n: number } } = {}
	for _, inst in workspace:GetDescendants() do
		if inst:IsA("BasePart") then
			local name = inst.Name:lower()
			local parent = if inst.Parent then inst.Parent.Name:lower() else ""
			local n = tonumber(inst.Name:match("(%d+)%s*$") or "") or tonumber(if inst.Parent then inst.Parent.Name:match("(%d+)%s*$") or "" else "")
			local looks = inst:IsA("SpawnLocation") or name:find("checkpoint") or name:find("stage") or parent:find("checkpoint") or parent:find("stage")
			if looks and n then
				table.insert(list, { part = inst :: BasePart, n = n })
			end
		end
	end
	table.sort(list, function(a, b)
		return a.n < b.n
	end)
	local out = {}
	for _, e in list do
		table.insert(out, e.part)
	end
	return out
end

local function nearest(list: { BasePart }): number
	local root = util.root()
	if not root then
		return 0
	end
	local best, bestD = 0, math.huge
	for i, p in list do
		local d = (p.Position - root.Position).Magnitude
		if d < bestD then
			best, bestD = i, d
		end
	end
	return best
end

local function go(part: BasePart?)
	if part then
		util.teleport(part.Position + Vector3.new(0, part.Size.Y / 2 + 3.5, 0))
	end
end

return Registry.define({
	name = "Checkpoints",
	category = "World",
	group = "Map",
	icon = "flag",
	toggleable = false,
	description = "On obbies: jump to the next checkpoint, the last one, or any stage by number.",
	settings = {
		{ id = "stage", kind = "slider", label = "Stage", default = 1, min = 1, max = 300, step = 1 },
		{
			id = "next",
			kind = "action",
			label = "Next",
			icon = "chevron-large-right",
			default = false,
			run = function()
				local list = checkpoints()
				go(list[math.min(nearest(list) + 1, #list)])
			end,
		},
		{
			id = "back",
			kind = "action",
			label = "Back",
			icon = "chevron-large-left",
			default = false,
			run = function()
				local list = checkpoints()
				go(list[math.max(nearest(list) - 1, 1)])
			end,
		},
		{
			id = "last",
			kind = "action",
			label = "The last one",
			icon = "chevron-large-right-to-line",
			default = false,
			run = function()
				local list = checkpoints()
				if #list == 0 then
					Registry.notify("Checkpoints", "This map has no numbered checkpoints.", "bad")
				end
				go(list[#list])
			end,
		},
		{
			id = "goto",
			kind = "action",
			label = "Go to the stage",
			icon = "flag",
			default = false,
			run = function(self: any)
				local list = checkpoints()
				go(list[math.clamp(self:Get("stage"), 1, math.max(#list, 1))])
			end,
		},
	} :: { any },
})
