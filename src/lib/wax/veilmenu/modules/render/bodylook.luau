--!strict
-- Body Look: your character in a different material and colour (force field, neon, glass), on your screen only.
local RunService = game:GetService("RunService")

local Registry = require("../../core/registry")
local util = require("../../core/util")
local controls = require("../../ui/controls")

local MATERIALS = {
	["Force field"] = Enum.Material.ForceField,
	Neon = Enum.Material.Neon,
	Glass = Enum.Material.Glass,
	Plastic = Enum.Material.SmoothPlastic,
}

return Registry.define({
	name = "Body Look",
	category = "Visuals",
	group = "You",
	icon = "paint-brush",
	persist = true,
	description = "Your character as a force field, neon or glass, in any colour. Only you see it.",
	settings = {
		{ id = "material", kind = "choice", label = "Material", default = "Force field", options = { "Force field", "Neon", "Glass", "Plastic" } },
		{ id = "color", kind = "color", label = "Colour", default = "White" },
		{ id = "accessories", kind = "toggle", label = "Hats and hair too", default = true },
		{ id = "hideFace", kind = "toggle", label = "Hide the face", default = false },
	} :: { any },
	enable = function(self: any, maid: any)
		local saved: { [BasePart]: { any } } = {}
		local faces: { [Decal]: number } = {}
		local function restore()
			for part, values in saved do
				if part.Parent then
					part.Material = values[1]
					part.Color = values[2]
					if values[3] ~= nil and part:IsA("MeshPart") then
						(part :: MeshPart).TextureID = values[3]
					end
				end
			end
			table.clear(saved)
			for decal, alpha in faces do
				if decal.Parent then
					decal.Transparency = alpha
				end
			end
			table.clear(faces)
		end
		maid:Give(restore)
		local tick = 0
		maid:Give(RunService.Heartbeat:Connect(function(dt: number)
			tick += dt
			local character = util.character()
			if not character then
				return
			end
			local material = MATERIALS[self:Get("material")] or Enum.Material.ForceField
			local rainbow = self:Get("color") == "Rainbow"
			if tick < 0.05 and not rainbow then
				return
			end
			tick = 0
			for i, part in character:GetDescendants() do
				local isRoot = part.Name == "HumanoidRootPart"
				local isFace = part.Name == "face"
				if part:IsA("BasePart") and not isRoot then
					local p = part :: BasePart
					if not self:Get("accessories") and p:FindFirstAncestorOfClass("Accessory") then
						continue
					end
					if not saved[p] then
						saved[p] = { p.Material, p.Color, if p:IsA("MeshPart") then (p :: MeshPart).TextureID else nil }
					end
					p.Material = material
					p.Color = controls.color(self:Get("color"), (i % 12) / 48)
				elseif part:IsA("Decal") and isFace then
					local d = part :: Decal
					if self:Get("hideFace") then
						if faces[d] == nil then
							faces[d] = d.Transparency
						end
						d.Transparency = 1
					elseif faces[d] ~= nil then
						d.Transparency = faces[d]
						faces[d] = nil
					end
				end
			end
		end))
	end,
	changed = function(self: any, id: any)
		if id == "accessories" then
			self:SetEnabled(false)
			self:SetEnabled(true)
		end
	end,
})
