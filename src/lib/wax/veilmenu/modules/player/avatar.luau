--!strict
-- Avatar: scale your own character up or down through the humanoid's body scales (R15; R6 games may ignore them).
local Registry = require("../../core/registry")
local util = require("../../core/util")

local SCALES = { "BodyDepthScale", "BodyWidthScale", "BodyHeightScale", "HeadScale" }

return Registry.define({
	name = "Avatar",
	category = "Player",
	icon = "person-walking",
	description = "Make your character bigger or smaller.",
	settings = {
		{ id = "size", kind = "slider", label = "Size", default = 1, min = 0.3, max = 4, step = 0.1, suffix = "×" },
		{
			id = "reset",
			kind = "action",
			label = "Reset",
			default = false,
			run = function(self: any)
				self:Set("size", 1)
			end,
		},
	} :: { any },
	info = function(self: any): string?
		return `{self:Get("size")}×`
	end,
	enable = function(self: any, maid: any)
		util.onCharacter(maid, function(character, life)
			local humanoid = util.waitHumanoid(character, 5)
			if not humanoid then
				return
			end
			-- R15 body scales are NumberValues under the Humanoid (not properties of it).
			local values: { [string]: NumberValue } = {}
			for _, name in SCALES do
				local found = humanoid:FindFirstChild(name)
				if found and found:IsA("NumberValue") then
					values[name] = found :: NumberValue
				end
			end
			if not next(values) then
				Registry.notify("Avatar", "This game's characters can't be scaled (R6).", "bad")
				return
			end
			local originals: { [string]: number } = {}
			for name, value in values do
				originals[name] = value.Value
			end
			local writing = false
			local function apply()
				writing = true
				for _, value in values do
					value.Value = self:Get("size")
				end
				writing = false
			end
			apply()
			self.apply = apply
			-- Put it back as soon as the game resets a scale (round changes, respawns).
			for _, value in values do
				life:Give(value.Changed:Connect(function()
					if not writing and math.abs(value.Value - self:Get("size")) > 0.01 then
						task.defer(apply)
					end
				end))
			end
			life:Give(function()
				writing = true
				for name, value in values do
					if value.Parent then
						value.Value = originals[name]
					end
				end
			end)
		end)
		maid:Give(function()
			self.apply = nil
		end)
	end,
	changed = function(self: any, _id: any, _value: any)
		if self.apply then
			self.apply()
		end
	end,
})
