--!strict
-- A trail behind you, only on your screen: a ribbon, a stream of particles, or afterimages of your body.
local RunService = game:GetService("RunService")
local TweenService = game:GetService("TweenService")

local Registry = require("../../core/registry")
local util = require("../../core/util")
local controls = require("../../ui/controls")

local function ghostOf(part: BasePart): BasePart?
	if part.Transparency >= 1 or part.Name == "HumanoidRootPart" then
		return nil
	end
	local archivable = part.Archivable
	part.Archivable = true
	local ok, copy = pcall(function()
		return part:Clone()
	end)
	part.Archivable = archivable
	if not ok or not copy then
		return nil
	end
	local ghost = copy :: BasePart
	for _, child in ghost:GetChildren() do
		if not child:IsA("DataModelMesh") then
			child:Destroy()
		end
	end
	if ghost:IsA("MeshPart") then
		(ghost :: MeshPart).TextureID = ""
	end
	ghost.Anchored = true
	ghost.CanCollide = false
	ghost.CanQuery = false
	ghost.CanTouch = false
	ghost.CastShadow = false
	ghost.Material = Enum.Material.ForceField
	return ghost
end

return Registry.define({
	name = "Trail",
	category = "Visuals",
	group = "You",
	icon = "arrow-curved-path-right",
	persist = true,
	description = "A trail behind you: a ribbon, particles, or afterimages. Only you see it.",
	settings = {
		{ id = "style", kind = "choice", label = "Style", default = "Ribbon", options = { "Ribbon", "Particles", "Afterimage" } },
		{ id = "color", kind = "color", label = "Colour", default = "White" },
		{ id = "length", kind = "slider", label = "Length", default = 0.6, min = 0.1, max = 3, step = 0.1, suffix = " s" },
		{ id = "width", kind = "slider", label = "Width", default = 2, min = 0.5, max = 5, step = 0.5, suffix = " studs" },
		{ id = "glow", kind = "toggle", label = "Glow", default = true },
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
			if style == "Ribbon" then
				local top = life:Give(Instance.new("Attachment"))
				local bottom = life:Give(Instance.new("Attachment"))
				top.Parent, bottom.Parent = root, root
				local trail = life:Give(Instance.new("Trail"))
				trail.Attachment0, trail.Attachment1 = top, bottom
				trail.FaceCamera = true
				trail.MinLength = 0.05
				trail.Parent = root
				local function apply()
					local color = controls.color(self:Get("color"))
					local half = self:Get("width") / 2
					top.Position = Vector3.new(0, half, 0)
					bottom.Position = Vector3.new(0, -half, 0)
					trail.Lifetime = self:Get("length")
					trail.Color = ColorSequence.new(color)
					trail.Transparency = NumberSequence.new({ NumberSequenceKeypoint.new(0, 0.2), NumberSequenceKeypoint.new(1, 1) })
					trail.LightEmission = if self:Get("glow") then 1 else 0
					trail.WidthScale = NumberSequence.new(1, 0.15)
				end
				apply()
				self.apply = apply
			elseif style == "Particles" then
				local emitter = life:Give(Instance.new("ParticleEmitter"))
				emitter.Texture = "rbxasset://textures/particles/sparkles_main.dds"
				emitter.Rate = 40
				emitter.Speed = NumberRange.new(0.5, 2)
				emitter.SpreadAngle = Vector2.new(180, 180)
				emitter.Drag = 2
				emitter.Parent = root
				local function apply()
					local color = controls.color(self:Get("color"))
					emitter.Color = ColorSequence.new(color)
					emitter.Lifetime = NumberRange.new(self:Get("length") * 0.6, self:Get("length"))
					emitter.Size = NumberSequence.new({ NumberSequenceKeypoint.new(0, self:Get("width") * 0.18), NumberSequenceKeypoint.new(1, 0) })
					emitter.Transparency = NumberSequence.new(0.1, 1)
					emitter.LightEmission = if self:Get("glow") then 1 else 0
				end
				apply()
				self.apply = apply
				life:Give(RunService.Heartbeat:Connect(function()
					emitter.Enabled = root.AssemblyLinearVelocity.Magnitude > 4
				end))
			else
				-- Afterimages: every so often while moving, a see-through copy of your body that fades out.
				local folder = life:Give(Instance.new("Folder"))
				folder.Name = "VeilAfterimages"
				folder.Parent = workspace
				local elapsed = 0
				self.apply = function() end
				life:Give(RunService.Heartbeat:Connect(function(dt: number)
					elapsed += dt
					if elapsed < 0.09 or root.AssemblyLinearVelocity.Magnitude < 4 then
						return
					end
					elapsed = 0
					local color = controls.color(self:Get("color"))
					local fade = TweenInfo.new(self:Get("length"), Enum.EasingStyle.Quad, Enum.EasingDirection.Out)
					for _, part in character:GetChildren() do
						if part:IsA("BasePart") then
							local ghost = ghostOf(part :: BasePart)
							if ghost then
								ghost.Color = color
								ghost.Transparency = 0.3
								ghost.Material = if self:Get("glow") then Enum.Material.Neon else Enum.Material.ForceField
								ghost.Parent = folder
								TweenService:Create(ghost, fade, { Transparency = 1 }):Play()
								task.delay(self:Get("length") + 0.05, function()
									ghost:Destroy()
								end)
							end
						end
					end
				end))
			end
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
