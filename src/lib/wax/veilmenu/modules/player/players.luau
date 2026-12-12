--!strict
-- Everyone in the server: watch them (the eye) or go to them (the arrow), from one list.
local Players = game:GetService("Players")

local Registry = require("../../core/registry")
local util = require("../../core/util")

local function spectate(self: any)
	local camera = util.camera()
	local name = self:Get("target")
	local who = if self:Get("spectate") and name ~= "" then Players:FindFirstChild(name) :: Player? else nil
	local humanoid = if who then util.humanoid(who) else nil
	camera.CameraSubject = humanoid or util.humanoid() or camera.CameraSubject
end

return Registry.define({
	name = "Players",
	category = "Players",
	group = "Server",
	icon = "two-people",
	toggleable = false,
	description = "Everyone in the server. Watch someone, or go to them.",
	settings = {
		{
			id = "target",
			kind = "playerlist",
			label = "Players",
			default = "",
			watch = { "spectate" },
			buttons = ({
				{
					icon = "eye",
					hint = "Watch",
					active = function(self: any, name: string): boolean
						return self:Get("spectate") and self:Get("target") == name
					end,
					run = function(self: any, name: string)
						if self:Get("spectate") and self:Get("target") == name then
							self:Set("spectate", false)
						else
							self:Set("target", name)
							self:Set("spectate", true)
						end
					end,
				},
				{
					icon = "person-teleport",
					hint = "Go to",
					run = function(self: any, name: string)
						local who = Players:FindFirstChild(name) :: Player?
						local root = if who then util.root(who) else nil
						if not root then
							Registry.notify("Players", "They haven't spawned yet.", "bad")
							return
						end
						util.teleport(root.CFrame * CFrame.new(0, 0, 4))
					end,
				},
				{
					icon = "person-rectangle-horizontal-line",
					hint = "Profile",
					run = function(_self: any, name: string)
						local who = Players:FindFirstChild(name) :: Player?
						if who then
							pcall(game:GetService("GuiService").InspectPlayerFromUserId, game:GetService("GuiService"), who.UserId)
						end
					end,
				},
			} :: { any }),
		},
		{ id = "spectate", kind = "hidden", label = "Spectating", default = false },
	} :: { any },
	info = function(self: any)
		return if self:Get("spectate") and self:Get("target") ~= "" then self:Get("target") else nil
	end,
	enable = function(self: any, maid: any)
		-- Never start out watching someone from an old session.
		self.values.spectate = false
		-- The watched player respawning or leaving.
		util.eachCharacter(maid, function(who, _character, _life)
			if self:Get("spectate") and who.Name == self:Get("target") then
				task.wait(0.2)
				spectate(self)
			end
		end)
		maid:Give(Players.PlayerRemoving:Connect(function(who)
			if who.Name == self:Get("target") and self:Get("spectate") then
				self:Set("spectate", false)
				Registry.notify("Players", `{who.DisplayName} left.`)
			end
		end))
		maid:Give(function()
			self.values.spectate = false
			spectate(self)
		end)
	end,
	changed = function(self: any, _id: any, _value: any)
		spectate(self)
	end,
})
