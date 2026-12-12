--!nonstrict
-- Click Actions: Alt-click a player in the world to fling them, go to them, watch them, track them, copy their
-- name or open their profile.
local Players = game:GetService("Players")
local GuiService = game:GetService("GuiService")
local UserInputService = game:GetService("UserInputService")
local Registry = require("../../core/registry")
local env = require("../../core/env")
local util = require("../../core/util")

return Registry.define({
	name = "Click Actions",
	category = "Players",
	group = "Interact",
	icon = "cursor",
	description = "Alt-click a player to fling, go to, watch or track them, copy their name or see their profile.",
	settings = {
		{ id = "action", kind = "choice", label = "Alt-click does", default = "Fling", options = { "Fling", "Go to", "Watch", "Track", "Copy name", "Profile" } },
	} :: { any },
	enable = function(self: any, maid: any)
		maid:Give(UserInputService.InputBegan:Connect(function(input, processed)
			if processed or input.UserInputType ~= Enum.UserInputType.MouseButton1 or not UserInputService:IsKeyDown(Enum.KeyCode.LeftAlt) then
				return
			end
			local hit = util.mouseHit(3000)
			local model = hit and hit.Instance:FindFirstAncestorOfClass("Model")
			local p = model and Players:GetPlayerFromCharacter(model)
			if not p or p == util.player then
				return
			end
			local action = self:Get("action")
			if action == "Fling" then
				local fling = Registry.byName.Fling
				if fling then
					if not fling.enabled then
						fling:SetEnabled(true)
					end
					if fling.visit then
						fling.visit(p.Name)
					end
				end
			elseif action == "Go to" then
				local them = util.root(p)
				if them then
					util.teleport(them.CFrame * CFrame.new(0, 0, 3))
				end
			elseif action == "Watch" then
				local h = util.humanoid(p)
				if h then
					util.camera().CameraSubject = h
					Registry.notify("Watching", `{p.DisplayName}. Alt-click yourself or the ground to stop.`)
				end
			elseif action == "Track" then
				local tracker = Registry.byName.Tracker
				if tracker then
					tracker:Set("target", p.Name)
					tracker:SetEnabled(true)
				end
			elseif action == "Copy name" then
				local fn = env.get("setclipboard")
				if type(fn) == "function" then
					pcall(fn, p.Name)
					Registry.notify("Copied", p.Name, "good")
				end
			elseif action == "Profile" then
				pcall(GuiService.InspectPlayerFromUserId, GuiService, p.UserId)
			end
		end))
	end,
})
