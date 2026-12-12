--!strict
-- Hitbox Expander: makes other players' limbs bigger, so hits land easier in games that trust the client's
-- hitboxes. Local only; the server still uses its own parts where it checks them itself.
local Players = game:GetService("Players")

local Registry = require("../../core/registry")
local util = require("../../core/util")

local function wanted(part: BasePart, mode: string): boolean
	if part.Name == "HumanoidRootPart" then
		return false
	end
	if mode == "All" then
		return true
	end
	if mode == "Head" then
		return part.Name == "Head"
	end
	return part.Name == "UpperTorso" or part.Name == "LowerTorso" or part.Name == "Torso"
end

return Registry.define({
	name = "Hitbox Expander",
	category = "Combat",
	group = "Aim",
	icon = "frame-corners",
	description = "Makes other players' limbs bigger to hit.",
	settings = {
		{ id = "size", kind = "slider", label = "Scale", default = 2.5, min = 1, max = 10, step = 0.5, suffix = "×" },
		{ id = "part", kind = "choice", label = "Parts", default = "Torso", options = { "Torso", "Head", "All" } },
		{ id = "show", kind = "toggle", label = "Show the hitboxes", default = true },
		{ id = "teammates", kind = "toggle", label = "Include teammates", default = false },
	} :: { any },
	info = function(self: any): string?
		return `{self:Get("size")}× {self:Get("part")}`
	end,
	enable = function(self: any, maid: any)
		local tracked: { [BasePart]: { size: Vector3, transparency: number, collide: boolean } } = {}

		local function restore(part: BasePart)
			local saved = tracked[part]
			if not saved then
				return
			end
			tracked[part] = nil
			if part.Parent then
				part.Size = saved.size
				part.Transparency = saved.transparency
				part.CanCollide = saved.collide
			end
		end

		local function restoreAll()
			local parts = {}
			for part in tracked do
				table.insert(parts, part)
			end
			for _, part in parts do
				restore(part)
			end
		end

		local function expand(character: Model)
			local mode = self:Get("part")
			local scale = self:Get("size")
			local show = self:Get("show")
			for _, child in character:GetChildren() do
				if child:IsA("BasePart") and wanted(child :: BasePart, mode) then
					local part = child :: BasePart
					local saved = tracked[part]
					if not saved then
						saved = { size = part.Size, transparency = part.Transparency, collide = part.CanCollide }
						tracked[part] = saved
					end
					part.Size = saved.size * scale
					part.CanCollide = false
					part.Transparency = if show then 0.55 else saved.transparency
				end
			end
		end

		local function should(target: Player): boolean
			return self:Get("teammates") or not util.teammate(target)
		end

		local function apply()
			restoreAll()
			for _, target in Players:GetPlayers() do
				if target ~= util.player and should(target) and util.alive(target) then
					local character = util.character(target)
					if character then
						expand(character)
					end
				end
			end
		end
		self.apply = apply

		util.eachCharacter(maid, function(target, character, life)
			-- Limbs arrive after the character does: wait for the humanoid, then catch late parts too.
			util.waitHumanoid(character, 5)
			if should(target) then
				expand(character)
			end
			life:Give(character.ChildAdded:Connect(function(child)
				if child:IsA("BasePart") and should(target) and util.alive(target) then
					task.defer(expand, character)
				end
			end))
			life:Give(function()
				local parts = {}
				for part in tracked do
					if part:IsDescendantOf(character) then
						table.insert(parts, part)
					end
				end
				for _, part in parts do
					restore(part)
				end
			end)
		end)

		maid:Give(function()
			restoreAll()
			self.apply = nil
		end)
	end,
	changed = function(self: any, _id: any, _value: any)
		if self.apply then
			self.apply()
		end
	end,
})
