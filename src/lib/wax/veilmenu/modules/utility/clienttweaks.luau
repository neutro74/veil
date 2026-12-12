--!nonstrict
-- Client Tweaks: small fixes for annoyances: no purchase prompts, no ad billboards, no "gameplay paused" box,
-- usernames instead of display names, a volume knob, and an AFK mode that stops drawing the world.
local CoreGui = game:GetService("CoreGui")
local Players = game:GetService("Players")
local RunService = game:GetService("RunService")
local Registry = require("../../core/registry")
local util = require("../../core/util")

return Registry.define({
	name = "Client Tweaks",
	category = "Utility",
	group = "Client",
	icon = "two-sliders-horizontal",
	persist = true,
	description = "No purchase prompts or ad boards, usernames over display names, volume, and an AFK mode.",
	settings = {
		{ id = "prompts", kind = "toggle", label = "Block purchase prompts", default = true },
		{ id = "ads", kind = "toggle", label = "Remove ad billboards", default = true },
		{ id = "paused", kind = "toggle", label = "Hide the \"gameplay paused\" box", default = true },
		{ id = "usernames", kind = "toggle", label = "Show usernames, not display names", default = false },
		{ id = "volume", kind = "slider", label = "Game volume", default = 100, min = 0, max = 100, step = 5, suffix = "%" },
		{ id = "afk", kind = "toggle", label = "AFK mode: stop drawing the world", default = false, hint = "Saves battery and heat while you leave a game running. The menu and HUD still show." },
	} :: { any },
	enable = function(self: any, maid: any)
		local settings: any = nil
		pcall(function()
			settings = UserSettings():GetService("UserGameSettings")
		end)
		local volume = if settings then settings.MasterVolume else 1
		maid:Give(function()
			pcall(function()
				CoreGui.PurchasePrompt.Enabled = true
			end)
			pcall(RunService.Set3dRenderingEnabled, RunService, true)
			if settings then
				pcall(function()
					settings.MasterVolume = volume
				end)
			end
		end)
		local names: { [Humanoid]: string } = {}
		maid:Give(function()
			for h, n in names do
				if h.Parent then
					h.DisplayName = n
				end
			end
		end)
		local elapsed = 0
		maid:Give(RunService.Heartbeat:Connect(function(dt)
			elapsed += dt
			if elapsed < 0.5 then
				return
			end
			elapsed = 0
			pcall(function()
				CoreGui.PurchasePrompt.Enabled = not self:Get("prompts")
			end)
			pcall(RunService.Set3dRenderingEnabled, RunService, not self:Get("afk"))
			if settings then
				pcall(function()
					settings.MasterVolume = self:Get("volume") / 100
				end)
			end
			if self:Get("paused") then
				pcall(function()
					local robloxGui = CoreGui:FindFirstChild("RobloxGui")
					local paused = robloxGui and robloxGui:FindFirstChild("CoreScripts/NetworkPause")
					if paused then
						paused:Destroy()
					end
				end)
			end
			for _, p in Players:GetPlayers() do
				local h = util.humanoid(p)
				if h then
					if self:Get("usernames") then
						if names[h] == nil then
							names[h] = h.DisplayName
						end
						h.DisplayName = p.Name
					elseif names[h] then
						h.DisplayName = names[h]
						names[h] = nil
					end
				end
			end
		end))
		local function ad(inst: Instance)
			if self:Get("ads") and (inst:IsA("AdPortal") or inst:IsA("AdGui") or inst.Name:lower():find("adportal") or inst.Name:lower():find("billboardad")) then
				task.defer(function()
					pcall(function()
						inst:Destroy()
					end)
				end)
			end
		end
		for _, inst in workspace:GetDescendants() do
			pcall(ad, inst)
		end
		maid:Give(workspace.DescendantAdded:Connect(function(inst)
			pcall(ad, inst)
		end))
	end,
})
