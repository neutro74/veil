--!strict
-- Around your own character: a soft outline, a force-field shell, or a glow that lights the ground around you.
local RunService = game:GetService("RunService")
local TweenService = game:GetService("TweenService")

local Registry = require("../../core/registry")
local util = require("../../core/util")
local hud = require("../../ui/hud")
local controls = require("../../ui/controls")

return Registry.define({
	name = "Aura",
	category = "Visuals",
	group = "You",
	icon = "circle-dashed-person",
	persist = true,
	description = "An outline, a force field or a glow around you. Only you see it.",
	settings = {
		{ id = "style", kind = "choice", label = "Style", default = "Outline", options = { "Outline", "Force field", "Glow" } },
		{ id = "color", kind = "color", label = "Colour", default = "White" },
		{ id = "pulse", kind = "toggle", label = "Pulse", default = true },
		{ id = "strength", kind = "slider", label = "Strength", default = 50, min = 10, max = 100, step = 5, suffix = "%" },
	} :: { any },
	info = function(self: any)
		return self:Get("style")
	end,
	enable = function(self: any, maid: any)
		local style = self:Get("style")
		util.onCharacter(maid, function(character, life)
			local root = util.waitRoot(character)
			if not root then
				return
			end
			local highlight = life:Give(Instance.new("Highlight"))
			highlight.Adornee = character
			highlight.DepthMode = Enum.HighlightDepthMode.Occluded
			highlight.Parent = hud.world
			local light: PointLight? = nil
			local shells: { { part: BasePart, shell: BasePart } } = {}
			if style == "Glow" then
				local l = life:Give(Instance.new("PointLight"))
				l.Range = 14
				l.Shadows = false
				l.Parent = root
				light = l
			elseif style == "Force field" then
				local folder = life:Give(Instance.new("Folder"))
				folder.Name = "VeilAura"
				folder.Parent = workspace
				for _, part in character:GetChildren() do
					if part:IsA("BasePart") and part.Name ~= "HumanoidRootPart" and (part :: BasePart).Transparency < 1 then
						local p = part :: BasePart
						local archivable = p.Archivable
						p.Archivable = true
						local ok, copy = pcall(function()
							return p:Clone()
						end)
						p.Archivable = archivable
						if ok and copy then
							local shell = copy :: BasePart
							for _, child in shell:GetChildren() do
								if not child:IsA("DataModelMesh") then
									child:Destroy()
								end
							end
							if shell:IsA("MeshPart") then
								(shell :: MeshPart).TextureID = ""
							end
							shell.Size *= 1.08
							shell.Anchored = true
							shell.CanCollide = false
							shell.CanQuery = false
							shell.CanTouch = false
							shell.CastShadow = false
							shell.Material = Enum.Material.ForceField
							shell.Parent = folder
							table.insert(shells, { part = p, shell = shell })
						end
					end
				end
				local parts: { BasePart } = {}
				local frames: { CFrame } = {}
				life:Give(RunService.RenderStepped:Connect(function()
					table.clear(parts)
					table.clear(frames)
					for _, pair in shells do
						if pair.part.Parent then
							table.insert(parts, pair.shell)
							table.insert(frames, pair.part.CFrame)
						end
					end
					workspace:BulkMoveTo(parts, frames, Enum.BulkMoveMode.FireCFrameChanged)
				end))
			end

			local pulse: Tween? = nil
			local function apply()
				local color = controls.color(self:Get("color"))
				local strength = self:Get("strength") / 100
				highlight.OutlineColor = color
				highlight.FillColor = color
				highlight.FillTransparency = if style == "Glow" then 1 - strength * 0.5 else 1
				highlight.OutlineTransparency = if style == "Force field" then 0.6 else 1 - strength
				if light then
					light.Color = color
					light.Brightness = 1 + strength * 3
				end
				for _, pair in shells do
					pair.shell.Color = color
					pair.shell.Transparency = 1 - strength
				end
				if pulse then
					pulse:Cancel()
					pulse = nil
				end
				if self:Get("pulse") then
					local t = TweenService:Create(highlight, TweenInfo.new(1.1, Enum.EasingStyle.Sine, Enum.EasingDirection.InOut, -1, true), { OutlineTransparency = 0.85 })
					t:Play()
					pulse = t
				end
			end
			apply()
			self.apply = apply
			life:Give(function()
				if pulse then
					pulse:Cancel()
				end
			end)
		end)
	end,
	changed = function(self: any, id: any, _value: any)
		if id == "style" then
			task.defer(function()
				if self.enabled then
					self:SetEnabled(false, true)
					self:SetEnabled(true, true)
				end
			end)
		elseif self.apply then
			self.apply()
		end
	end,
})
