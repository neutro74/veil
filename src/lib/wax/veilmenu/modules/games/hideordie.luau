--!nonstrict
-- Hide or Die: as the seeker, cut down every hider near you (or all of them) with the knife's own slash remote;
-- pull every coin to you; and claim spins and join matches automatically. From Null-Fire's script.
local Players = game:GetService("Players")
local RunService = game:GetService("RunService")
local Registry = require("../../core/registry")
local util = require("../../core/util")

local PLACES = { 18799085098 }
local GAME = "Hide or Die"

local function network(path: { string }): any
	local node: any = game:GetService("ReplicatedStorage"):FindFirstChild("Network")
	for _, name in path do
		node = node and node:FindFirstChild(name)
	end
	return node
end

local function amSeeker(): boolean
	return util.player.Team ~= nil and util.player.Team.Name == "Seeker"
end

local function slash(target: Player, jump: boolean): boolean
	local character = target.Character
	local humanoid = character and character:FindFirstChildOfClass("Humanoid")
	if not character or not humanoid or humanoid.Health <= 0 or (target.Team and target.Team.Name == "Seeker") then
		return false
	end
	local backpack = util.player:FindFirstChildOfClass("Backpack")
	local mine: any = util.character()
	local knife = (mine and mine:FindFirstChild("Secondary")) or (backpack and backpack:FindFirstChild("Secondary"))
	if knife and knife.Parent == backpack then
		knife.Parent = mine
	end
	local remote = network({ "knife", "slash" })
	if not remote or not knife then
		return false
	end
	if jump then
		util.teleport(character:GetPivot(), true)
	end
	pcall(remote.FireServer, remote, workspace:GetServerTimeNow(), knife, character:GetPivot(), humanoid)
	return true
end

local seeker = Registry.define({
	name = "Seeker",
	category = "Games",
	game = GAME,
	games = PLACES,
	icon = "sword",
	description = "As the seeker: cut down hiders near you, or all of them at once.",
	settings = {
		{ id = "aura", kind = "toggle", label = "Kill aura", default = true },
		{ id = "range", kind = "slider", label = "Aura range", default = 25, min = 5, max = 200, step = 5, suffix = " studs" },
		{
			id = "all",
			kind = "action",
			label = "Kill every hider",
			icon = "sword",
			default = false,
			run = function()
				if not amSeeker() then
					Registry.notify(GAME, "You're not the seeker.", "bad")
					return
				end
				task.spawn(function()
					for _, p in Players:GetPlayers() do
						if p ~= util.player then
							slash(p, true)
							task.wait(0.1)
						end
					end
				end)
			end,
		},
	} :: { any },
	enable = function(self: any, maid: any)
		local last = 0
		maid:Give(RunService.Heartbeat:Connect(function()
			if not self:Get("aura") or not amSeeker() or os.clock() - last < 0.15 then
				return
			end
			last = os.clock()
			local root = util.root()
			for _, p in Players:GetPlayers() do
				local them = util.root(p)
				if p ~= util.player and root and them and (them.Position - root.Position).Magnitude <= self:Get("range") then
					slash(p, false)
				end
			end
		end))
	end,
})

local farm = Registry.define({
	name = "Coins & Spins",
	category = "Games",
	game = GAME,
	games = PLACES,
	icon = "circle-dollar-sign",
	description = "Every coin on the map comes to you; spins are claimed and matches joined automatically.",
	settings = {
		{ id = "coins", kind = "toggle", label = "Pull every coin to me", default = true },
		{ id = "spins", kind = "toggle", label = "Claim spins", default = true },
		{ id = "join", kind = "toggle", label = "Join every match", default = true },
	} :: { any },
	enable = function(self: any, maid: any)
		local spinAt, joinAt = 0, 0
		maid:Give(RunService.Heartbeat:Connect(function()
			local root = util.root()
			local trash = workspace:FindFirstChild("Trash")
			local coins = trash and trash:FindFirstChild("Coins")
			if self:Get("coins") and coins and root then
				for _, coin in coins:GetChildren() do
					if coin:IsA("Model") then
						pcall(function()
							coin:PivotTo(root.CFrame + Vector3.new(math.random(-10, 10) / 10, 0, math.random(-10, 10) / 10))
						end)
					end
				end
			end
			if self:Get("spins") and os.clock() - spinAt > 10 then
				spinAt = os.clock()
				local spin = network({ "rewards", "claim_spin" })
				if spin then
					task.spawn(pcall, spin.InvokeServer, spin)
				end
			end
			if self:Get("join") and os.clock() - joinAt > 5 then
				joinAt = os.clock()
				local join = network({ "match", "WantsToJoinMatch" })
				if join then
					pcall(join.FireServer, join)
				end
			end
		end))
	end,
})

return { seeker, farm }
