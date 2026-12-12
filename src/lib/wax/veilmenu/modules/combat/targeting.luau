--!strict
-- Shared by the combat modules: who to fight. The nearest enemy to you, or to your crosshair, alive, in range,
-- skipping teammates unless asked.
local Players = game:GetService("Players")
local util = require("../../core/util")

local targeting = {}

function targeting.enemies(includeTeam: boolean?): { Player }
	local list = {}
	for _, p in Players:GetPlayers() do
		if p ~= util.player and util.alive(p) and util.root(p) and (includeTeam or not util.teammate(p)) then
			table.insert(list, p)
		end
	end
	return list
end

-- Nearest to you within `range` studs.
function targeting.nearest(range: number, includeTeam: boolean?): Player?
	local me = util.root()
	if not me then
		return nil
	end
	local best, bestD = nil, range
	for _, p in targeting.enemies(includeTeam) do
		local d = ((util.root(p) :: BasePart).Position - me.Position).Magnitude
		if d < bestD then
			best, bestD = p, d
		end
	end
	return best
end

-- Nearest to the middle of the screen, within `fov` pixels and `range` studs.
function targeting.aimed(fov: number, range: number, includeTeam: boolean?): Player?
	local camera = util.camera()
	local centre = camera.ViewportSize / 2
	local best, bestD = nil, fov
	for _, p in targeting.enemies(includeTeam) do
		local root = util.root(p) :: BasePart
		if util.distance(root.Position) > range then
			continue
		end
		local point, on = camera:WorldToViewportPoint(root.Position)
		if on then
			local d = (Vector2.new(point.X, point.Y) - centre).Magnitude
			if d < bestD then
				best, bestD = p, d
			end
		end
	end
	return best
end

function targeting.part(p: Player, which: string?): BasePart?
	local character = util.character(p)
	if not character then
		return nil
	end
	if which == "Head" then
		return util.head(character)
	end
	return util.root(p)
end

return targeting
