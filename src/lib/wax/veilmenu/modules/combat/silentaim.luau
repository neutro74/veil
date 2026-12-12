--!strict
-- Silent Aim: guns that shoot where your mouse points hit the player nearest your crosshair instead, without the
-- camera moving. It answers the game's questions about the mouse (Mouse.Hit, Mouse.Target) and its raycasts
-- from the camera with that player. Needs hookmetamethod; works in games whose guns ask the mouse.
local Registry = require("../../core/registry")
local env = require("../../core/env")
local util = require("../../core/util")
local hud = require("../../ui/hud")
local kit = require("../../ui/kit")
local controls = require("../../ui/controls")
local targeting = require("./targeting")

local RunService = game:GetService("RunService")

return Registry.define({
	name = "Silent Aim",
	category = "Combat",
	group = "Aim",
	icon = "circle-line-target-cursor",
	description = "Shots go to the player nearest your crosshair without moving your camera.",
	settings = {
		{ id = "part", kind = "choice", label = "Hit", default = "Head", options = { "Head", "Body" } },
		{ id = "fov", kind = "slider", label = "Field of view", default = 160, min = 20, max = 600, step = 10, suffix = " px" },
		{ id = "chance", kind = "slider", label = "Hit chance", default = 100, min = 10, max = 100, step = 5, suffix = "%" },
		{ id = "teammates", kind = "toggle", label = "Target teammates", default = false },
		{ id = "show", kind = "toggle", label = "Show the circle", default = true },
		{ id = "color", kind = "color", label = "Circle colour", default = "White" },
	} :: { any },
	info = function(self: any): string?
		return self.current
	end,
	enable = function(self: any, maid: any)
		local hook = env.get("hookmetamethod")
		if type(hook) ~= "function" then
			error("this executor has no hookmetamethod")
		end
		local target: BasePart? = nil
		local layer = maid:Give(hud.layer("SilentAim", 4))
		local ring = kit.new("Frame", { AnchorPoint = Vector2.new(0.5, 0.5), Position = UDim2.fromScale(0.5, 0.5), BackgroundTransparency = 1, Parent = layer }, { kit.round(), kit.stroke(0.3, Color3.new(1, 1, 1), 1) })
		maid:Give(RunService.RenderStepped:Connect(function()
			local fov = self:Get("fov")
			ring.Visible = self:Get("show")
			ring.Size = UDim2.fromOffset(fov * 2, fov * 2)
			local stroke = ring:FindFirstChildOfClass("UIStroke")
			if stroke then
				stroke.Color = controls.color(self:Get("color"))
			end
			local p = targeting.aimed(fov, 3000, self:Get("teammates"))
			target = if p and math.random(1, 100) <= self:Get("chance") then targeting.part(p, if self:Get("part") == "Head" then "Head" else "Body") else nil
			self.current = if p then p.DisplayName else nil
		end))
		local active = true
		maid:Give(function()
			active = false
			self.current = nil
		end)
		local mouse = util.player:GetMouse()
		local oldIndex: any
		oldIndex = hook(game, "__index", function(object: any, key: any): any
			-- (No checkcaller: on WaX it says every call is the executor's. The menu itself never reads Mouse.Hit.)
			if active and target and object == mouse then
				if key == "Hit" then
					return CFrame.new(target.Position)
				elseif key == "Target" then
					return target
				elseif key == "UnitRay" then
					local origin = util.camera().CFrame.Position
					return Ray.new(origin, (target.Position - origin).Unit)
				end
			end
			return oldIndex(object, key)
		end)
		maid:Give(function()
			pcall(hook, game, "__index", oldIndex)
		end)
	end,
})
