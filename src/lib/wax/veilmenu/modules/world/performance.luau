--!strict
-- Faster games on slow computers (Chromebooks): switches off effects, textures, shadows and post-processing,
-- and puts everything back exactly as it was when turned off.
local Lighting = game:GetService("Lighting")

local Registry = require("../../core/registry")

local EFFECTS = { ParticleEmitter = true, Trail = true, Beam = true, Smoke = true, Fire = true, Sparkles = true }
local POST = { BloomEffect = true, BlurEffect = true, SunRaysEffect = true, ColorCorrectionEffect = true, DepthOfFieldEffect = true }

return Registry.define({
	name = "Performance",
	category = "World",
	group = "Performance",
	icon = "lightning-bolt",
	persist = true,
	description = "Strip effects, textures and shadows for more FPS. Great on Chromebooks.",
	settings = {
		{ id = "effects", kind = "toggle", label = "Particles, trails and fire off", default = true },
		{ id = "textures", kind = "toggle", label = "Textures and decals off", default = true },
		{ id = "materials", kind = "toggle", label = "Flat materials", default = false },
		{ id = "shadows", kind = "toggle", label = "Shadows off", default = true },
		{ id = "post", kind = "toggle", label = "Bloom, blur and sun rays off", default = true },
		{ id = "terrain", kind = "toggle", label = "Simple terrain and water", default = true },
		{ id = "quality", kind = "toggle", label = "Lowest graphics quality", default = true },
	} :: { any },
	enable = function(self: any, maid: any)
		-- object -> { property = original value }
		local saved: { [Instance]: { [string]: any } } = {}
		local function set(object: Instance, prop: string, value: any)
			local entry = saved[object]
			if not entry then
				entry = {}
				saved[object] = entry
			end
			if entry[prop] == nil then
				entry[prop] = (object :: any)[prop]
			end
			(object :: any)[prop] = value
		end

		local function apply(object: Instance)
			local class = object.ClassName
			if EFFECTS[class] and self:Get("effects") then
				set(object, "Enabled", false)
			elseif (class == "Decal" or class == "Texture") and self:Get("textures") then
				set(object, "Transparency", 1)
			elseif object:IsA("BasePart") and self:Get("materials") then
				local material = (object :: BasePart).Material
				if material ~= Enum.Material.SmoothPlastic and material ~= Enum.Material.Neon and material ~= Enum.Material.ForceField then
					set(object, "Material", Enum.Material.SmoothPlastic)
				end
			elseif POST[class] and self:Get("post") and not object.Name:find("^Veil") then
				set(object, "Enabled", false)
			end
		end

		if self:Get("shadows") then
			set(Lighting, "GlobalShadows", false)
		end
		if self:Get("terrain") then
			local terrain = workspace.Terrain
			pcall(set, terrain, "Decoration", false)
			pcall(set, terrain, "WaterWaveSize", 0)
			pcall(set, terrain, "WaterReflectance", 0)
			pcall(set, terrain, "WaterTransparency", 0.6)
		end
		if self:Get("quality") then
			pcall(function()
				local rendering = (settings() :: any).Rendering
				set(rendering, "QualityLevel", Enum.QualityLevel.Level01)
			end)
		end
		for _, object in Lighting:GetChildren() do
			apply(object)
		end
		task.spawn(function()
			local all = workspace:GetDescendants()
			for i, object in all do
				if not self.enabled then
					return
				end
				pcall(apply, object)
				if i % 3000 == 0 then
					task.wait()
				end
			end
		end)
		maid:Give(workspace.DescendantAdded:Connect(function(object)
			pcall(apply, object)
		end))
		maid:Give(Lighting.ChildAdded:Connect(function(object)
			pcall(apply, object)
		end))
		maid:Give(function()
			for object, props in saved do
				for prop, value in props do
					pcall(function()
						(object :: any)[prop] = value
					end)
				end
			end
			table.clear(saved)
		end)
	end,
	-- A setting changed: start again with the new set.
	changed = function(self: any, _id: any, _value: any)
		task.defer(function()
			if self.enabled then
				self:SetEnabled(false, true)
				self:SetEnabled(true, true)
			end
		end)
	end,
})
