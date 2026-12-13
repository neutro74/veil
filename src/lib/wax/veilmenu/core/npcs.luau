--!strict
-- Every Humanoid in the world that isn't a player's, kept as the world changes. Scanning workspace for them
-- each frame (NPC aim, mob aura, NPC ESP) froze big maps; one scan and then DescendantAdded is all it needs.
local Players = game:GetService("Players")

local npcs = {}

local users = 0
local found: { [Humanoid]: boolean } = {}
local connections: { RBXScriptConnection } = {}

local function consider(object: Instance)
	if object:IsA("Humanoid") then
		found[object :: any] = true
	end
end

-- Starts tracking (once for everyone) and returns the call that stops this user's share of it.
function npcs.use(): () -> ()
	users += 1
	if users == 1 then
		for _, object in workspace:GetDescendants() do
			consider(object)
		end
		table.insert(connections, workspace.DescendantAdded:Connect(consider))
		table.insert(connections, workspace.DescendantRemoving:Connect(function(object)
			if found[object :: any] then
				found[object :: any] = nil
			end
		end))
	end
	local released = false
	return function()
		if released then
			return
		end
		released = true
		users -= 1
		if users == 0 then
			for _, c in connections do
				c:Disconnect()
			end
			table.clear(connections)
			table.clear(found)
		end
	end
end

-- Each NPC's model and humanoid (players' characters left out). Call npcs.use() first.
function npcs.each(fn: (Model, Humanoid) -> ())
	for humanoid in found do
		local model = humanoid.Parent
		if not model or not humanoid:IsDescendantOf(workspace) then
			found[humanoid] = nil
		elseif model:IsA("Model") and not Players:GetPlayerFromCharacter(model :: any) then
			fn(model :: any, humanoid)
		end
	end
end

-- The same as a list of humanoids.
function npcs.humanoids(): { Humanoid }
	local out: { Humanoid } = {}
	npcs.each(function(_, humanoid)
		table.insert(out, humanoid)
	end)
	return out
end

return npcs
