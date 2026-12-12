--!nonstrict
-- Dead Rails: bonds, money bags, vault codes and monsters through walls, and everything nearby picked up for you
-- (the game's own PickUpTool and C_ActivateObject remotes, as Null-Fire's script uses them).
local Players = game:GetService("Players")
local RunService = game:GetService("RunService")
local Registry = require("../../core/registry")
local util = require("../../core/util")
local marks = require("./marks")

local PLACES = { 116495829188952, 70876832253163 }
local GAME = "Dead Rails"
local GOLD = Color3.fromRGB(255, 214, 102)
local GREEN = Color3.fromRGB(110, 224, 150)
local RED = Color3.fromRGB(255, 90, 100)
local WHITE = Color3.fromRGB(236, 236, 241)

local function items(): Instance?
	return workspace:FindFirstChild("RuntimeItems")
end

local function remote(name: string): any
	return game:GetService("ReplicatedStorage"):FindFirstChild(name, true)
end

local esp = Registry.define({
	name = "Dead Rails ESP",
	category = "Games",
	game = GAME,
	games = PLACES,
	icon = "frame-corners",
	description = "Bonds, money bags (with their value), vault codes, monsters and items through walls.",
	settings = {
		{ id = "bonds", kind = "toggle", label = "Bonds", default = true },
		{ id = "money", kind = "toggle", label = "Money bags", default = true },
		{ id = "vaults", kind = "toggle", label = "Vault codes", default = true },
		{ id = "monsters", kind = "toggle", label = "Monsters", default = true },
		{ id = "items", kind = "toggle", label = "Guns and items", default = false },
	} :: { any },
	enable = function(self: any, maid: any)
		marks.watch(maid, workspace, function(inst: Instance): (string?, Color3?)
			local name = inst.Name
			if name == "Bond" and self:Get("bonds") then
				return "Bond", GOLD
			elseif name == "MoneyBag" and inst:IsA("BasePart") and self:Get("money") then
				local value = inst:FindFirstChildWhichIsA("ValueBase", true) or inst:FindFirstChildWhichIsA("TextLabel", true)
				local amount = if value then (if value:IsA("TextLabel") then value.Text else tostring(value.Value)) else ""
				return if amount ~= "" then `$ {amount}` else "Money", GREEN
			elseif name == "Vault" and inst:FindFirstChild("Combination") and self:Get("vaults") then
				return `Code {tostring((inst :: any).Combination.Value)}`, WHITE
			elseif inst:IsA("Model") and self:Get("monsters") and inst:FindFirstChildOfClass("Humanoid") and not Players:GetPlayerFromCharacter(inst) then
				local parent = inst.Parent and inst.Parent.Name:lower() or ""
				if inst:GetAttribute("DangerScore") or parent:find("enem") then
					return inst.Name, RED
				end
			elseif self:Get("items") and inst.Parent == items() and inst:IsA("Model") and not inst:GetAttribute("BuyPrice") then
				return inst.Name, WHITE
			end
			return nil
		end, false)
	end,
	changed = function(self: any)
		self:SetEnabled(false)
		self:SetEnabled(true)
	end,
})

local collect = Registry.define({
	name = "Auto Collect",
	category = "Games",
	game = GAME,
	games = PLACES,
	icon = "hand-grip",
	description = "Picks up bonds, money bags, guns and supplies near you, from a distance.",
	settings = {
		{ id = "bonds", kind = "toggle", label = "Bonds", default = true },
		{ id = "money", kind = "toggle", label = "Money bags", default = true },
		{ id = "tools", kind = "toggle", label = "Guns and tools", default = true },
		{ id = "other", kind = "toggle", label = "Ammo, bandages and other supplies", default = true },
		{ id = "range", kind = "slider", label = "Within", default = 30, min = 5, max = 60, step = 1, suffix = " studs" },
	} :: { any },
	enable = function(self: any, maid: any)
		local done: { [Instance]: number } = setmetatable({}, { __mode = "k" }) :: any
		local elapsed = 0
		maid:Give(RunService.Heartbeat:Connect(function(dt)
			elapsed += dt
			if elapsed < 0.25 then
				return
			end
			elapsed = 0
			local folder, root = items(), util.root()
			if not folder or not root then
				return
			end
			local pick, activate = remote("PickUpTool"), remote("C_ActivateObject")
			for _, item in folder:GetChildren() do
				if item:GetAttribute("BuyPrice") or (done[item] and os.clock() - done[item] < 1.5) then
					continue
				end
				local ok, at = pcall(function()
					return if item:IsA("Model") then item:GetPivot().Position else (item :: any).Position
				end)
				if not ok or (at - root.Position).Magnitude > self:Get("range") then
					continue
				end
				local isTool = item:FindFirstChildOfClass("Tool") ~= nil or item:GetAttribute("Gun") or item:GetAttribute("Weapon") or item:GetAttribute("Melee") or item:GetAttribute("Tool") or item:GetAttribute("Consumable")
				local isBond = item.Name == "Bond"
				local isMoney = item.Name:find("Money") ~= nil
				local want = (isBond and self:Get("bonds")) or (isMoney and self:Get("money")) or (isTool and self:Get("tools")) or (not isBond and not isMoney and not isTool and self:Get("other") and item:GetAttribute("ActivateText"))
				if want then
					done[item] = os.clock()
					if isTool and pick then
						pcall(pick.FireServer, pick, item)
					elseif activate then
						pcall(activate.FireServer, activate, item)
					end
				end
			end
		end))
	end,
})

return { esp, collect }
