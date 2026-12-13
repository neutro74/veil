--!strict
-- Chams: colour players' bodies. Glow is Roblox's highlight; Textured, Neon and Glass put a thin shell of that
-- material over every limb (the force-field one animates); Limbs draws a box per limb through walls, each
-- coloured by whether you can see that limb.
local RunService = game:GetService("RunService")
local TweenService = game:GetService("TweenService")

local Registry = require("../../core/registry")
local util = require("../../core/util")
local hud = require("../../ui/hud")
local controls = require("../../ui/controls")

local MATERIALS = {
	Textured = Enum.Material.ForceField,
	Neon = Enum.Material.Neon,
	Glass = Enum.Material.Glass,
}
local SHELL_ALPHA = { Textured = 0, Neon = 0.35, Glass = 0.45 }
local MAX_GLOWS = 30 -- Roblox draws at most 31 Highlights

-- A copy of a limb's shape with no behaviour: the mesh stays, everything else goes.
local function shellOf(part: BasePart, material: EnumMaterial): BasePart?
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
	local shell = copy :: BasePart
	for _, child in shell:GetChildren() do
		if not child:IsA("DataModelMesh") then
			child:Destroy()
		end
	end
	if shell:IsA("MeshPart") then
		(shell :: MeshPart).TextureID = ""
	end
	local mesh = shell:FindFirstChildWhichIsA("SpecialMesh")
	if mesh then
		mesh.TextureId = ""
		mesh.Scale *= 1.04
	else
		shell.Size *= 1.04
	end
	shell.Name = "VeilCham"
	shell.Anchored = true
	shell.CanCollide = false
	shell.CanQuery = false
	shell.CanTouch = false
	shell.CastShadow = false
	shell.Massless = true
	shell.Material = material
	shell.Reflectance = if material == Enum.Material.Glass then 0.25 else 0
	return shell
end

return Registry.define({
	name = "Chams",
	category = "Visuals",
	group = "Players",
	icon = "paint-bucket",
	persist = true,
	description = "Colour players' bodies: glow, animated textures, neon, glass, or per-limb visibility.",
	settings = {
		{ id = "style", kind = "choice", label = "Style", default = "Textured", options = { "Glow", "Textured", "Neon", "Glass", "Limbs" } },
		{ id = "walls", kind = "toggle", label = "Show through walls", default = true, hint = "Glow and Limbs draw over walls; the material styles add an outline for players behind them." },
		{ id = "visible", kind = "color", label = "Visible", default = "White" },
		{ id = "hidden", kind = "color", label = "Behind walls", default = "Grey" },
		{ id = "fill", kind = "slider", label = "Fill", default = 35, min = 0, max = 90, step = 5, suffix = "%" },
		{ id = "pulse", kind = "toggle", label = "Pulse", default = false },
		{ id = "team", kind = "toggle", label = "Use team colours", default = false },
		{ id = "teammates", kind = "toggle", label = "Include teammates", default = true },
		{ id = "self", kind = "toggle", label = "Include yourself", default = false },
	} :: { any },
	info = function(self: any)
		return self:Get("style")
	end,
	enable = function(self: any, maid: any)
		local style = self:Get("style")
		local material = MATERIALS[style]
		local folder = maid:Give(Instance.new("Folder"))
		folder.Name = "VeilChams"
		folder.Parent = workspace
		local entries: { [Model]: any } = {}

		util.eachCharacter(maid, function(target, character, life)
			local entry: any = { target = target, character = character, shells = {}, boxes = {}, sight = {}, sightAt = 0 }
			entries[character] = entry
			life:Give(function()
				entries[character] = nil
			end)
			if not util.waitHumanoid(character, 10) then
				return
			end
			task.wait(0.2) -- let the limbs arrive
			if style == "Glow" or material then
				local glow = life:Give(Instance.new("Highlight"))
				glow.Adornee = character
				glow.Enabled = false
				glow.Parent = hud.world
				entry.glow = glow
			end
			for _, part in character:GetChildren() do
				if not part:IsA("BasePart") then
					continue
				end
				if material then
					local shell = shellOf(part :: BasePart, material)
					if shell then
						shell.Parent = folder
						life:Give(shell)
						table.insert(entry.shells, { part = part, shell = shell })
					end
				elseif style == "Limbs" and part.Name ~= "HumanoidRootPart" and (part :: BasePart).Transparency < 1 then
					local box = life:Give(Instance.new("BoxHandleAdornment"))
					box.Adornee = part :: BasePart
					box.Size = (part :: BasePart).Size * 1.02
					box.ZIndex = 1
					box.Parent = hud.world
					entry.boxes[part.Name] = { part = part, box = box }
				end
			end
		end, self:Get("self"))

		-- Move every shell with its limb in one call per frame.
		local parts: { BasePart } = {}
		local frames: { CFrame } = {}
		maid:Give(RunService.RenderStepped:Connect(function()
			table.clear(parts)
			table.clear(frames)
			for _, entry in entries do
				for _, pair in entry.shells do
					if pair.part.Parent then
						table.insert(parts, pair.shell)
						table.insert(frames, pair.part.CFrame)
					end
				end
			end
			if #parts > 0 then
				workspace:BulkMoveTo(parts, frames, Enum.BulkMoveMode.FireCFrameChanged)
			end
		end))

		-- Colours, visibility and the glow budget, ten times a second.
		local elapsed = 1
		local pulse = 0
		maid:Give(RunService.Heartbeat:Connect(function(dt: number)
			elapsed += dt
			pulse += dt
			if elapsed < 0.1 then
				return
			end
			elapsed = 0
			local camera = util.camera().CFrame.Position
			local visibleColor = controls.color(self:Get("visible"))
			local hiddenColor = controls.color(self:Get("hidden"))
			local fill = self:Get("fill") / 100
			local wave = if self:Get("pulse") then (math.sin(pulse * 3) + 1) / 2 else 1
			local ranked = {}
			for character, entry in entries do
				local shown = entry.target == util.player or self:Get("teammates") or not util.teammate(entry.target)
				local root = util.root(entry.target)
				if not shown or not root or not util.alive(entry.target) then
					if entry.glow then
						entry.glow.Enabled = false
					end
					for _, pair in entry.shells do
						pair.shell.Transparency = 1
					end
					for _, item in entry.boxes do
						item.box.Visible = false
					end
					continue
				end
				local team = if self:Get("team") then util.teamColor(entry.target) else nil
				-- Per-limb line of sight.
				local ignore: { Instance } = { character, folder }
				local mine = util.character()
				if mine then
					table.insert(ignore, mine)
				end
				-- Rays four times a second (the colours still update ten times).
				local now = os.clock()
				if now - entry.sightAt >= 0.25 then
					entry.sightAt = now
					local any = false
					for _, part in character:GetChildren() do
						if part:IsA("BasePart") and part.Name ~= "HumanoidRootPart" then
							local seen = util.canSee(part :: BasePart, ignore)
							entry.sight[part.Name] = seen
							any = any or seen
						end
					end
					entry.anySeen = any
				end
				local anySeen = entry.anySeen == true
				local color = team or (if anySeen then visibleColor else hiddenColor)
				for _, pair in entry.shells do
					pair.shell.Color = team or visibleColor
					pair.shell.Transparency = math.clamp(SHELL_ALPHA[style] + (1 - fill) * 0.4 + (1 - wave) * 0.4, 0, 0.95)
				end
				for name, item in entry.boxes do
					local seen = entry.sight[name] ~= false
					item.box.Visible = true
					item.box.AlwaysOnTop = self:Get("walls")
					item.box.Color3 = team or (if seen then visibleColor else hiddenColor)
					item.box.Transparency = math.clamp(1 - fill * (if seen then 1 else 0.7) * wave, 0.05, 0.95)
				end
				if entry.glow then
					table.insert(ranked, { entry = entry, distance = (root.Position - camera).Magnitude, color = color })
				end
			end
			table.sort(ranked, function(a, b)
				return a.distance < b.distance
			end)
			for i, item in ranked do
				local glow: Highlight = item.entry.glow
				glow.Enabled = i <= MAX_GLOWS
				glow.DepthMode = if self:Get("walls") then Enum.HighlightDepthMode.AlwaysOnTop else Enum.HighlightDepthMode.Occluded
				glow.OutlineColor = item.color
				glow.FillColor = item.color
				if style == "Glow" then
					glow.FillTransparency = 1 - fill * wave
					glow.OutlineTransparency = 0.15
				else
					-- Material styles: just an outline, so players behind walls still show.
					glow.FillTransparency = 1
					glow.OutlineTransparency = if self:Get("walls") then 0.35 else 1
				end
			end
		end))
	end,
	changed = function(self: any, id: any, _value: any)
		-- Style and who's included change what gets built: start again.
		if id == "style" or id == "self" then
			task.defer(function()
				if self.enabled then
					self:SetEnabled(false, true)
					self:SetEnabled(true, true)
				end
			end)
		end
	end,
})
