--!strict
-- Triggerbot: fires the moment the crosshair is on another player. Works on its own or alongside the aimbot.
local RunService = game:GetService("RunService")
local UserInputService = game:GetService("UserInputService")
local Players = game:GetService("Players")

local Registry = require("../../core/registry")
local env = require("../../core/env")
local util = require("../../core/util")
local hud = require("../../ui/hud")

local function down(key: string): boolean
	if key == "" or key == "None" then
		return false
	end
	local ok, code = pcall(function()
		return (Enum.KeyCode :: any)[key]
	end)
	return ok and code ~= nil and UserInputService:IsKeyDown(code)
end

local function click(): boolean
	local button = env.get("mouse1click")
	if type(button) == "function" then
		local ok = pcall(button)
		if ok then
			return true
		end
	end
	local press, release = env.get("mouse1press"), env.get("mouse1release")
	if type(press) == "function" and type(release) == "function" then
		pcall(press)
		pcall(release)
		return true
	end
	return false
end

return Registry.define({
	name = "Triggerbot",
	category = "Combat",
	group = "Aim",
	icon = "mouse-button-left",
	description = "Fires when the crosshair is over another player.",
	settings = {
		{ id = "inputHeader", kind = "header", label = "Input", default = false },
		{ id = "key", kind = "key", label = "Fire key", default = "T", hint = "Set it to None to fire whenever the module is on." },
		{ id = "mode", kind = "choice", label = "Activation", default = "Hold", options = { "Hold", "Toggle" } },
		{ id = "fire", kind = "choice", label = "Fire with", default = "Tool", options = { "Tool", "Mouse" } },
		{ id = "targetHeader", kind = "header", label = "Target", default = false },
		{ id = "aim", kind = "choice", label = "Aim from", default = "Screen centre", options = { "Screen centre", "Mouse" } },
		{ id = "range", kind = "slider", label = "Range", default = 750, min = 25, max = 5000, step = 25, suffix = " studs" },
		{ id = "teammates", kind = "toggle", label = "Target teammates", default = false },
		{ id = "rate", kind = "slider", label = "Shots", default = 12, min = 1, max = 30, step = 1, suffix = " per second" },
	} :: { any },
	enable = function(self: any, maid: any)
		local holding = false
		local toggled = false
		local last = 0

		local function active(): boolean
			if util.typing() then
				return false
			end
			local key = self:Get("key")
			if key == "" or key == "None" then
				return true
			end
			if self:Get("mode") == "Toggle" then
				return toggled
			end
			return holding or down(key)
		end

		local function shoot()
			if self:Get("fire") == "Mouse" then
				click()
				return
			end
			local character = util.character()
			local tool = if character then character:FindFirstChildOfClass("Tool") else nil
			if tool then
				pcall(function()
					(tool :: Tool):Activate()
				end)
			else
				click()
			end
		end

		-- The first player part under the aim point, if any.
		local function under(): Player?
			local camera = util.camera()
			local view = camera.ViewportSize
			local point = if self:Get("aim") == "Mouse" then UserInputService:GetMouseLocation() else view / 2
			local ray = camera:ViewportPointToRay(point.X, point.Y)
			local params = RaycastParams.new()
			params.FilterType = Enum.RaycastFilterType.Exclude
			local ignore: { Instance } = {}
			local mine = util.character()
			if mine then
				table.insert(ignore, mine)
			end
			if hud.world then
				table.insert(ignore, hud.world)
			end
			params.FilterDescendantsInstances = ignore
			local hit = workspace:Raycast(ray.Origin, ray.Direction * self:Get("range"), params)
			if not hit then
				return nil
			end
			local model = hit.Instance:FindFirstAncestorOfClass("Model")
			if not model then
				return nil
			end
			local target = Players:GetPlayerFromCharacter(model)
			return target
		end

		maid:Give(RunService.RenderStepped:Connect(function()
			if not active() then
				return
			end
			local target = under()
			if not target or target == util.player or not util.alive(target) then
				return
			end
			if not self:Get("teammates") and util.teammate(target) then
				return
			end
			-- While the crosshair is on a part the ray already proved sight; only the rate limits the shots.
			local now = os.clock()
			if now - last < 1 / self:Get("rate") then
				return
			end
			last = now
			shoot()
		end))

		maid:Give(UserInputService.InputBegan:Connect(function(input: InputObject)
			if input.UserInputType ~= Enum.UserInputType.Keyboard or util.typing() then
				return
			end
			if self:Get("key") ~= "None" and input.KeyCode.Name == self:Get("key") then
				holding = true
				if self:Get("mode") == "Toggle" then
					toggled = not toggled
				end
			end
		end))
		maid:Give(UserInputService.InputEnded:Connect(function(input: InputObject)
			if input.UserInputType ~= Enum.UserInputType.Keyboard then
				return
			end
			if input.KeyCode.Name == self:Get("key") then
				holding = false
			end
		end))
		maid:Give(function()
			holding = false
			toggled = false
		end)
	end,
})
