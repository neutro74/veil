--!strict
-- Collects what a feature sets up (connections, instances, cleanup functions, other maids) and tears it all
-- down in one call, so disabling a module or unloading the menu leaves nothing behind.

export type Maid = {
	Give: <T>(self: Maid, item: T) -> T,
	Clean: (self: Maid) -> (),
}

local Maid = {}

local function release(item: any)
	local kind = typeof(item)
	if kind == "RBXScriptConnection" then
		item:Disconnect()
	elseif kind == "Instance" then
		item:Destroy()
	elseif kind == "function" then
		item()
	elseif kind == "thread" then
		pcall(task.cancel, item)
	elseif kind == "table" then
		if type(item.Clean) == "function" then
			item:Clean()
		elseif type(item.Disconnect) == "function" then
			item:Disconnect()
		elseif type(item.Destroy) == "function" then
			item:Destroy()
		end
	end
end

function Maid.new(): Maid
	local items: { any } = {}
	local maid = {} :: any

	function maid.Give(_self, item)
		table.insert(items, item)
		return item
	end

	function maid.Clean(_self)
		-- Newest first: later things often depend on earlier ones.
		while #items > 0 do
			local item = table.remove(items)
			local ok, err = pcall(release :: any, item)
			if not ok then
				warn("[Veil Menu] cleanup: " .. tostring(err))
			end
		end
	end

	return maid
end

return Maid
