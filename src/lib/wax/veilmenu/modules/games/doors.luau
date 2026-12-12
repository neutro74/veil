--!nonstrict
-- Doors: warnings when an entity is coming (Rush, Ambush, Seek, Eyes...), everything worth picking up and the
-- next door through walls, Screech gone before it can bite, and loot collected as you walk past it.
local Players = game:GetService("Players")
local RunService = game:GetService("RunService")

local Registry = require("../../core/registry")
local env = require("../../core/env")
local util = require("../../core/util")
local marks = require("./marks")

local PLACES = { 6839171747 }
local GAME = "Doors"
local RED = Color3.fromRGB(255, 90, 100)
local GOLD = Color3.fromRGB(255, 214, 102)
local BLUE = Color3.fromRGB(110, 160, 255)
local WHITE = Color3.fromRGB(236, 236, 241)

-- Entities by the start of their model's name, with what to do.
local ENTITIES = {
	{ "Rush", "Rush is coming. Hide in a closet!" },
	{ "Ambush", "Ambush is coming. Hide, and keep hiding while it passes back and forth!" },
	{ "Seek", "Seek is here. Run!" },
	{ "Eyes", "Eyes are in this room. Don't look at them." },
	{ "Halt", "Halt. Turn back when the screen says so." },
	{ "Figure", "The Figure is here. Crouch and move quietly." },
	{ "A60", "A-60 is coming. Hide!" },
	{ "A-60", "A-60 is coming. Hide!" },
	{ "A120", "A-120 is coming. Hide!" },
	{ "A-120", "A-120 is coming. Hide!" },
	{ "Blitz", "Blitz is coming. Hide!" },
	{ "Lookman", "Lookman. Don't look at it." },
}

-- Things worth picking up: model name -> label.
local ITEMS = {
	KeyObtain = "Key",
	LeverForGate = "Lever",
	LiveHintBook = "Book",
	LiveBreakerPolePickup = "Breaker",
	GoldPile = "Gold",
	Lockpick = "Lockpicks",
	Lockpicks = "Lockpicks",
	Vitamins = "Vitamins",
	Lighter = "Lighter",
	Flashlight = "Flashlight",
	Crucifix = "Crucifix",
	CrucifixWall = "Crucifix",
	SkeletonKey = "Skeleton key",
	Battery = "Battery",
	Batteries = "Batteries",
	Bandage = "Bandage",
	Candle = "Candle",
	Shears = "Shears",
	ElectricalKeyObtain = "Key",
}

local function entityOf(name: string): string?
	for _, entry in ENTITIES do
		if name:sub(1, #entry[1]) == entry[1] then
			return entry[2]
		end
	end
	return nil
end

local alerts = Registry.define({
	name = "Entity Alerts",
	category = "Games",
	game = GAME,
	games = PLACES,
	icon = "bell",
	description = "Warns you the moment Rush, Ambush, Seek, Eyes or another entity shows up, and marks it.",
	settings = {
		{ id = "mark", kind = "toggle", label = "Mark them through walls", default = true },
		{ id = "chat", kind = "toggle", label = "Say it in chat for the team", default = false },
	} :: { any },
	enable = function(self: any, maid: any)
		local function seen(inst: Instance)
			if not inst:IsA("Model") then
				return
			end
			local advice = entityOf(inst.Name)
			if not advice then
				return
			end
			Registry.notify(inst.Name:gsub("Moving$", ""), advice, "bad")
			if self:Get("mark") then
				local m = marks.add(inst, inst.Name:gsub("Moving$", ""), RED, true)
				local gone: RBXScriptConnection
				gone = inst.AncestryChanged:Connect(function(_, parent)
					if not parent then
						gone:Disconnect()
						m.destroy()
					end
				end)
				maid:Give(gone)
				maid:Give(m.destroy)
			end
			if self:Get("chat") then
				pcall(function()
					local tcs = game:GetService("TextChatService")
					local channels = tcs:FindFirstChild("TextChannels")
					local general = channels and channels:FindFirstChild("RBXGeneral")
					if general then
						(general :: any):SendAsync(advice)
					end
				end)
			end
		end
		maid:Give(workspace.ChildAdded:Connect(seen))
		-- Some arrive inside the rooms.
		local rooms = workspace:FindFirstChild("CurrentRooms")
		if rooms then
			maid:Give(rooms.DescendantAdded:Connect(seen))
		end
	end,
})

local esp = Registry.define({
	name = "Doors ESP",
	category = "Games",
	game = GAME,
	games = PLACES,
	icon = "frame-corners",
	description = "Keys, levers, books, gold and items, and the next door, through walls.",
	settings = {
		{ id = "items", kind = "toggle", label = "Items", default = true },
		{ id = "doors", kind = "toggle", label = "The next door", default = true },
		{ id = "closets", kind = "toggle", label = "Places to hide", default = false },
	} :: { any },
	enable = function(self: any, maid: any)
		local rooms = workspace:WaitForChild("CurrentRooms", 10)
		if not rooms then
			Registry.notify("Doors ESP", "Couldn't find the rooms; are you in a run?", "bad")
			return
		end
		marks.watch(maid, rooms, function(inst: Instance): (string?, Color3?)
			if not inst:IsA("Model") then
				return nil
			end
			local label = ITEMS[inst.Name]
			if label and self:Get("items") then
				return label, if label == "Gold" then GOLD elseif label == "Key" or label == "Lever" then BLUE else WHITE
			end
			if inst.Name == "Door" and self:Get("doors") and inst:FindFirstChild("Door") then
				local room = inst:FindFirstAncestorWhichIsA("Model")
				local number = if room then tonumber(room.Name) else nil
				return if number then `Door {number + 1}` else "Door", Color3.fromRGB(110, 224, 150)
			end
			if (inst.Name == "Wardrobe" or inst.Name == "Bed" or inst.Name == "Toolshed") and self:Get("closets") then
				return "Hide", Color3.fromRGB(156, 158, 176)
			end
			return nil
		end, true)
	end,
	changed = function(self: any)
		-- Rebuild the marks with the new choices.
		self:SetEnabled(false)
		self:SetEnabled(true)
	end,
})

-- What the game keeps where (from mspaint, the open-source Doors script).
local function gameData(name: string): any
	local data = game:GetService("ReplicatedStorage"):FindFirstChild("GameData")
	return data and data:FindFirstChild(name)
end
local function remote(name: string): any
	local folder = game:GetService("ReplicatedStorage"):FindFirstChild("RemotesFolder")
	return folder and folder:FindFirstChild(name)
end
local function mainGame(): any
	local gui = util.player:FindFirstChildOfClass("PlayerGui")
	local ui = gui and gui:FindFirstChild("MainUI")
	local init = ui and ui:FindFirstChild("Initiator")
	return init and init:FindFirstChild("Main_Game")
end

local anti = Registry.define({
	name = "Anti Entities",
	category = "Games",
	game = GAME,
	games = PLACES,
	icon = "shield-check",
	description = "Screech, Halt and Eyes can't hurt you; snares and Seek's chandeliers and arms don't touch you.",
	settings = {
		{ id = "screech", kind = "toggle", label = "Screech", default = true },
		{ id = "halt", kind = "toggle", label = "Halt", default = true },
		{ id = "eyes", kind = "toggle", label = "Eyes (look at them safely)", default = true },
		{ id = "snare", kind = "toggle", label = "Snares", default = true },
		{ id = "seek", kind = "toggle", label = "Seek's chandeliers and arms", default = true },
	} :: { any },
	enable = function(self: any, maid: any)
		-- Screech and Halt run from client modules; renamed, the game can't find them to start them.
		local function rename(container: Instance?, name: string, off: boolean)
			if not container then
				return
			end
			local found = container:FindFirstChild(name, true) or container:FindFirstChild("_" .. name, true)
			if found then
				found.Name = if off then "_" .. name else name
			end
		end
		local entities = game:GetService("ReplicatedStorage"):FindFirstChild("ClientModules")
		entities = entities and entities:FindFirstChild("EntityModules")
		local function apply(on: boolean)
			rename(mainGame(), "Screech", on and self:Get("screech"))
			rename(entities, "Shade", on and self:Get("halt"))
		end
		apply(true)
		self.apply = apply
		maid:Give(function()
			apply(false)
		end)
		local touched: { [BasePart]: boolean } = {}
		maid:Give(function()
			for part in touched do
				if part.Parent then
					part.CanTouch = true
				end
			end
		end)
		local function harmless(inst: Instance)
			local name = inst.Name
			local snare = name == "Snare" and self:Get("snare")
			local seek = (name == "ChandelierObstruction" or name == "Seek_Arm") and self:Get("seek")
			if snare or seek then
				for _, part in inst:GetDescendants() do
					if part:IsA("BasePart") then
						touched[part :: BasePart] = true
						(part :: BasePart).CanTouch = false
					end
				end
			end
		end
		local rooms = workspace:FindFirstChild("CurrentRooms")
		if rooms then
			for _, inst in rooms:GetDescendants() do
				harmless(inst)
			end
			maid:Give(rooms.DescendantAdded:Connect(function(inst)
				task.delay(0.2, harmless, inst)
			end))
		end
		-- Eyes hurt you when you look at them; telling the server you're looking away (mspaint's trick) stops it.
		maid:Give(RunService.Heartbeat:Connect(function()
			if self:Get("eyes") and workspace:FindFirstChild("Eyes") then
				local motor = remote("MotorReplication")
				if motor then
					pcall(motor.FireServer, motor, -650)
				end
			end
		end))
	end,
	changed = function(self: any)
		if self.apply then
			self.apply(true)
		end
	end,
})

local helpers = Registry.define({
	name = "Doors Helpers",
	category = "Games",
	game = GAME,
	games = PLACES,
	icon = "door-open-arrow-to-bottom-right",
	description = "Doors open from a distance, the library code is solved for you, Seek can be deleted, and more speed.",
	settings = {
		{ id = "reach", kind = "toggle", label = "Open the next door from anywhere", default = true },
		{ id = "code", kind = "toggle", label = "Tell me the library padlock code", default = true },
		{ id = "seek", kind = "toggle", label = "Delete Seek's chase", default = false, hint = "When Seek's trigger appears, it's set off from where you stand and goes away. Don't open the next door until it says done." },
		{ id = "speed", kind = "slider", label = "Extra speed", default = 3, min = 0, max = 7, step = 1, hint = "Doors' own speed boost, so the game doesn't flag it. Above 3 can get you caught before door 100." },
		{ id = "shake", kind = "toggle", label = "No camera shake", default = true },
	} :: { any },
	enable = function(self: any, maid: any)
		local mainSrc: any = nil
		pcall(function()
			local m = mainGame()
			if m then
				mainSrc = (require :: any)(m)
			end
		end)
		local lastCode = ""
		local function solve(paper: Instance)
			local ui = paper:FindFirstChild("UI")
			local gui = util.player:FindFirstChildOfClass("PlayerGui")
			local hints = gui and gui:FindFirstChild("PermUI") and gui.PermUI:FindFirstChild("Hints")
			if not ui or not hints then
				return
			end
			local slots: { [string]: { any } } = {}
			for _, image in ui:GetChildren() do
				if image:IsA("ImageLabel") and tonumber(image.Name) then
					slots[image.ImageRectOffset.X .. "," .. image.ImageRectOffset.Y] = { tonumber(image.Name), "_" }
				end
			end
			for _, icon in hints:GetChildren() do
				if icon.Name == "Icon" and icon:IsA("ImageLabel") then
					local slot = slots[icon.ImageRectOffset.X .. "," .. icon.ImageRectOffset.Y]
					local label = icon:FindFirstChildOfClass("TextLabel")
					if slot and label then
						slot[2] = label.Text
					end
				end
			end
			local digits = {}
			for _, slot in slots do
				digits[slot[1]] = slot[2]
			end
			local code = table.concat(digits)
			if code ~= "" and code ~= lastCode then
				lastCode = code
				Registry.notify("Library code", code, "good")
			end
		end
		maid:Give(RunService.Heartbeat:Connect(function()
			local character = util.character()
			if not character then
				return
			end
			character:SetAttribute("SpeedBoostBehind", self:Get("speed"))
			if self:Get("reach") then
				local latest = gameData("LatestRoom")
				local rooms = workspace:FindFirstChild("CurrentRooms")
				local room = latest and rooms and rooms:FindFirstChild(tostring(latest.Value))
				local door = room and room:FindFirstChild("Door")
				local open = door and door:FindFirstChild("ClientOpen")
				if open then
					pcall(open.FireServer, open)
				end
			end
			if self:Get("shake") and mainSrc then
				pcall(function()
					mainSrc.csgo = CFrame.new()
				end)
			end
			if self:Get("code") then
				for _, p in Players:GetPlayers() do
					local holder = p.Character
					local paper = holder and holder:FindFirstChildWhichIsA("Tool")
					if paper and paper.Name:match("LibraryHintPaper") then
						pcall(solve, paper)
					end
				end
			end
		end))
		maid:Give(function()
			local character = util.character()
			if character then
				character:SetAttribute("SpeedBoostBehind", 0)
			end
		end)
		-- Seek: its trigger is set off from where you stand.
		local rooms = workspace:FindFirstChild("CurrentRooms")
		local touch = env.get("firetouchinterest")
		if rooms then
			maid:Give(rooms.DescendantAdded:Connect(function(child)
				if child.Name ~= "TriggerEventCollision" or not self:Get("seek") or type(touch) ~= "function" then
					return
				end
				Registry.notify("Seek", "Deleting Seek… don't open the next door yet.", "bad")
				task.spawn(function()
					local root = util.root()
					for _ = 1, 200 do
						if #child:GetChildren() == 0 or not root then
							break
						end
						for _, part in child:GetChildren() do
							pcall(touch, part, root, 1)
							task.wait()
							pcall(touch, part, root, 0)
						end
						task.wait()
					end
					Registry.notify("Seek", "Deleted. You can open the next door.", "good")
				end)
			end))
		end
	end,
})

local loot = Registry.define({
	name = "Auto Loot",
	category = "Games",
	game = GAME,
	games = PLACES,
	icon = "hand-grip",
	description = "Opens drawers and picks up gold and items as you walk past.",
	settings = {
		{ id = "range", kind = "slider", label = "Reach", default = 12, min = 4, max = 20, step = 1, suffix = " studs" },
		{ id = "drawers", kind = "toggle", label = "Open drawers and chests", default = true },
	} :: { any },
	enable = function(self: any, maid: any)
		local fire = env.get("fireproximityprompt")
		local done: { [ProximityPrompt]: number } = setmetatable({}, { __mode = "k" }) :: any
		local elapsed = 0
		maid:Give(RunService.Heartbeat:Connect(function(dt: number)
			elapsed += dt
			if elapsed < 0.25 then
				return
			end
			elapsed = 0
			local root = util.root()
			local rooms = workspace:FindFirstChild("CurrentRooms")
			if not root or not rooms then
				return
			end
			for _, prompt in rooms:GetDescendants() do
				if not prompt:IsA("ProximityPrompt") then
					continue
				end
				local p = prompt :: ProximityPrompt
				if not p.Enabled or (done[p] and os.clock() - done[p] < 2) then
					continue
				end
				local model = p:FindFirstAncestorWhichIsA("Model")
				local name = if model then model.Name else ""
				-- The prompts mspaint auto-interacts with, plus anything holding an item.
				local AURA = { LootPrompt = true, LeverPrompt = true, FusesPrompt = true, ModulePrompt = true, UnlockPrompt = true, ValvePrompt = true, HerbPrompt = true }
				local wanted = ITEMS[name] ~= nil or (AURA[p.Name] and (p.Name ~= "LootPrompt" or self:Get("drawers")))
					or (self:Get("drawers") and (name:find("Drawer") ~= nil or name:find("Chest") ~= nil or name:find("Rolltop") ~= nil))
				if not wanted then
					continue
				end
				local holder = p.Parent
				local at = if holder and holder:IsA("BasePart") then (holder :: BasePart).Position
					elseif holder and holder:IsA("Attachment") then (holder :: Attachment).WorldPosition
					elseif model then model:GetPivot().Position
					else nil
				if at and (at - root.Position).Magnitude <= self:Get("range") then
					done[p] = os.clock()
					if type(fire) == "function" then
						pcall(fire, p)
					else
						pcall(function()
							p:InputHoldBegin()
							task.delay(p.HoldDuration + 0.05, function()
								p:InputHoldEnd()
							end)
						end)
					end
				end
			end
		end))
		local _ = Players
	end,
})

return { alerts, esp, anti, helpers, loot }
