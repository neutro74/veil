--!strict
-- Telekinesis: click a loose part to pick it up (and whatever loose is touching it); it floats where your mouse
-- points. Scroll to pull it closer or push it away, click again to throw it where you're looking.
local RunService = game:GetService("RunService")
local UserInputService = game:GetService("UserInputService")

local Registry = require("../../core/registry")
local parts = require("../../core/parts")
local util = require("../../core/util")

return Registry.define({
	name = "Telekinesis",
	category = "Games",
	game = "Natural Disaster Survival",
	games = { 189707 },
	anywhere = true,
	icon = "hand-grip",
	description = "Click a loose part to lift it, scroll to move it nearer or further, click again to throw it.",
	settings = {
		{ id = "grabKey", kind = "key", label = "Hold to grab", default = "None", hint = "None: plain clicks grab and throw. Set a key so normal clicks still work in the game." },
		{ id = "group", kind = "toggle", label = "Take nearby loose parts too", default = true },
		{ id = "power", kind = "slider", label = "Throw power", default = 250, min = 50, max = 1500, step = 50, suffix = " studs/s" },
		{ id = "pull", kind = "slider", label = "Pull", default = 14, min = 4, max = 40, step = 1 },
	} :: { any },
	info = function(self: any): string?
		return if self.holding and self.holding > 0 then tostring(self.holding) else nil
	end,
	enable = function(self: any, maid: any)
		parts.acquire()
		maid:Give(parts.release)
		local held: { BasePart } = {}
		local offsets: { [BasePart]: Vector3 } = {}
		local distance = 25
		local function letGo()
			for _, part in held do
				if part.Parent then
					part.CanCollide = true
				end
			end
			table.clear(held)
			table.clear(offsets)
			self.holding = 0
		end
		maid:Give(letGo)

		local function keyHeld(): boolean
			local key = self:Get("grabKey")
			if key == "None" then
				return true
			end
			local ok, code = pcall(function()
				return (Enum.KeyCode :: any)[key]
			end)
			return ok and code and UserInputService:IsKeyDown(code)
		end

		maid:Give(UserInputService.InputBegan:Connect(function(input: InputObject, processed: boolean)
			if processed or util.typing() then
				return
			end
			if input.UserInputType == Enum.UserInputType.MouseButton1 and keyHeld() then
				if #held > 0 then
					-- Throw.
					local look = util.camera().CFrame.LookVector
					for _, part in held do
						part.AssemblyLinearVelocity = look * self:Get("power")
					end
					letGo()
					return
				end
				local hit = util.mouseHit(1000)
				if not hit or not hit.Instance:IsA("BasePart") then
					return
				end
				local part = hit.Instance :: BasePart
				if not parts.loose(part, 80) then
					Registry.notify("Telekinesis", "That's fixed in place.", "bad")
					return
				end
				distance = (part.Position - util.camera().CFrame.Position).Magnitude
				table.insert(held, part)
				offsets[part] = Vector3.zero
				if self:Get("group") then
					for _, other in parts.scan(part.Position, 8, self) do
						if other ~= part and #held < 25 then
							table.insert(held, other)
							offsets[other] = other.Position - part.Position
						end
					end
				end
				self.holding = #held
			elseif input.UserInputType == Enum.UserInputType.MouseButton2 and #held > 0 then
				letGo()
			end
		end))
		maid:Give(UserInputService.InputChanged:Connect(function(input: InputObject, processed: boolean)
			if input.UserInputType == Enum.UserInputType.MouseWheel and #held > 0 and not processed then
				distance = math.clamp(distance + input.Position.Z * 4, 6, 400)
			end
		end))
		maid:Give(RunService.Heartbeat:Connect(function()
			if #held == 0 then
				return
			end
			local camera = util.camera()
			local mouse = UserInputService:GetMouseLocation()
			local ray = camera:ViewportPointToRay(mouse.X, mouse.Y)
			local goal = ray.Origin + ray.Direction * distance
			for i = #held, 1, -1 do
				local part = held[i]
				if not part.Parent or part.Anchored then
					table.remove(held, i)
					continue
				end
				part.CanCollide = false
				local v = (goal + offsets[part] - part.Position) * self:Get("pull")
				if v.Magnitude > 600 then
					v = v.Unit * 600
				end
				part.AssemblyLinearVelocity = v
				part.AssemblyAngularVelocity = Vector3.zero
			end
			self.holding = #held
		end))
	end,
})
