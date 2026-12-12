--!strict
-- Freeze: holds other players in place on your screen. Local; the server may pull them back.
local RunService = game:GetService("RunService")
local Players = game:GetService("Players")

local Registry = require("../../core/registry")
local util = require("../../core/util")

return Registry.define({
	name = "Freeze",
	category = "Player",
	icon = "pause-small",
	description = "Holds another player still, from one list.",
	settings = {
		{
			id = "target",
			kind = "playerlist",
			label = "Players",
			default = "",
			buttons = ({
				{
					icon = "pause-small",
					hint = "Freeze",
					active = function(self: any, name: string): boolean
						return self.frozen ~= nil and self.frozen[name] ~= nil
					end,
					run = function(self: any, name: string)
						if not self.enabled then
							self:SetEnabled(true)
						end
						if self.toggle then
							self.toggle(name)
						end
					end,
				},
			} :: { any }),
		},
		{ id = "anchor", kind = "toggle", label = "Anchor them (harder)", default = false, hint = "May be rejected by the game, and can make their character glitch. The plain hold is softer." },
	} :: { any },
	info = function(self: any): string?
		if self.count and self.count > 0 then
			return tostring(self.count)
		end
		return nil
	end,
	enable = function(self: any, maid: any)
		local frozen: { [string]: any } = {}
		self.frozen = frozen
		self.count = 0

		local function recount()
			local n = 0
			for _ in frozen do
				n += 1
			end
			self.count = n
		end

		local function unfreeze(name: string)
			local entry = frozen[name]
			if not entry then
				return
			end
			frozen[name] = nil
			if entry.anchor and entry.root and entry.root.Parent then
				pcall(function()
					entry.root.Anchored = entry.wasAnchored
				end)
			end
			recount()
		end

		self.toggle = function(name: string)
			if frozen[name] then
				unfreeze(name)
				Registry.notify("Freeze", `{name} unfrozen.`)
				return
			end
			local target = Players:FindFirstChild(name) :: Player?
			local root = if target then util.root(target) else nil
			if not root then
				Registry.notify("Freeze", "They haven't spawned yet.", "bad")
				return
			end
			local anchor = self:Get("anchor")
			frozen[name] = {
				cframe = root.CFrame,
				root = root,
				anchor = anchor,
				wasAnchored = root.Anchored,
			}
			if anchor then
				pcall(function()
					root.Anchored = true
				end)
			end
			recount()
			Registry.notify("Freeze", `Holding {name}.`)
		end

		maid:Give(RunService.Heartbeat:Connect(function()
			local names = {}
			for name in frozen do
				table.insert(names, name)
			end
			for _, name in names do
				local entry = frozen[name]
				local target = Players:FindFirstChild(name) :: Player?
				local root = if target then util.root(target) else nil
				if not target or not root or not entry then
					unfreeze(name)
					continue
				end
				if entry.root ~= root then
					entry.root = root
					if entry.anchor then
						pcall(function()
							root.Anchored = true
						end)
					end
				end
				if not entry.anchor then
					pcall(function()
						root.CFrame = entry.cframe
						root.AssemblyLinearVelocity = Vector3.zero
						root.AssemblyAngularVelocity = Vector3.zero
					end)
				end
			end
		end))

		maid:Give(function()
			local names = {}
			for name in frozen do
				table.insert(names, name)
			end
			for _, name in names do
				unfreeze(name)
			end
			self.frozen = nil
			self.toggle = nil
			self.count = 0
		end)
	end,
})
