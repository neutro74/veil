--!strict
-- Click to Walk: click somewhere and your character finds its own way there, around walls and up ramps.
local PathfindingService = game:GetService("PathfindingService")
local UserInputService = game:GetService("UserInputService")

local Registry = require("../../core/registry")
local util = require("../../core/util")
local hud = require("../../ui/hud")

return Registry.define({
	name = "Click to Walk",
	category = "Movement",
	group = "Getting around",
	icon = "cursor",
	description = "Click somewhere and walk there on your own, finding the way around walls.",
	settings = {
		{ id = "modifier", kind = "choice", label = "Hold", default = "Alt", options = { "Alt", "Ctrl", "Nothing" } },
		{ id = "show", kind = "toggle", label = "Show the path", default = true },
	} :: { any },
	enable = function(self: any, maid: any)
		local serial = 0
		local dots: { Instance } = {}
		local function clear()
			for _, d in dots do
				d:Destroy()
			end
			table.clear(dots)
		end
		maid:Give(clear)
		maid:Give(function()
			serial += 1
		end)
		maid:Give(UserInputService.InputBegan:Connect(function(input: InputObject, processed: boolean)
			if processed or input.UserInputType ~= Enum.UserInputType.MouseButton1 then
				return
			end
			local mod = self:Get("modifier")
			if mod == "Alt" and not UserInputService:IsKeyDown(Enum.KeyCode.LeftAlt) then
				return
			elseif mod == "Ctrl" and not UserInputService:IsKeyDown(Enum.KeyCode.LeftControl) then
				return
			end
			local hit = util.mouseHit()
			local root, humanoid = util.root(), util.humanoid()
			if not hit or not root or not humanoid then
				return
			end
			serial += 1
			local mine = serial
			task.spawn(function()
				local path = PathfindingService:CreatePath({ AgentCanJump = true, AgentCanClimb = true })
				local ok = pcall(function()
					path:ComputeAsync(root.Position, hit.Position)
				end)
				if not ok or path.Status ~= Enum.PathStatus.Success then
					Registry.notify("Click to Walk", "No way there.", "bad")
					return
				end
				clear()
				local points = path:GetWaypoints()
				if self:Get("show") then
					for _, p in points do
						local dot = Instance.new("SphereHandleAdornment")
						dot.Adornee = workspace.Terrain
						dot.CFrame = CFrame.new(p.Position + Vector3.new(0, 0.3, 0))
						dot.Radius = 0.25
						dot.Color3 = Color3.fromRGB(236, 236, 241)
						dot.Transparency = 0.3
						dot.AlwaysOnTop = true
						dot.Parent = hud.world
						table.insert(dots, dot)
					end
				end
				for i, p in points do
					if mine ~= serial or not humanoid.Parent then
						return
					end
					if p.Action == Enum.PathWaypointAction.Jump then
						humanoid.Jump = true
					end
					humanoid:MoveTo(p.Position)
					local reached = humanoid.MoveToFinished:Wait()
					local dot = dots[i]
					if dot then
						dot:Destroy()
					end
					if not reached then
						break
					end
				end
				if mine == serial then
					clear()
				end
			end)
		end))
	end,
})
