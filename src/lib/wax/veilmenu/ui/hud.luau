--!strict
-- The always-visible layer (module list, watermark, notifications, crosshair, radar, tracers): one ScreenGui
-- under the menu's, so the menu covers it.
local kit = require("./kit")

local hud = {
	screen = nil :: ScreenGui?,
	-- Highlights and BillboardGuis live here (beside the HUD), not inside the game's characters.
	world = nil :: Folder?,
}

function hud.build(parent: Instance)
	hud.screen = kit.new("ScreenGui", {
		Name = "VeilMenuHUD",
		IgnoreGuiInset = true,
		ResetOnSpawn = false,
		ZIndexBehavior = Enum.ZIndexBehavior.Sibling,
		DisplayOrder = 999,
		Parent = parent,
	})
	hud.world = kit.new("Folder", { Name = "VeilMenuWorld", Parent = parent })
end

-- A full-screen, click-through frame on the HUD for one feature; destroy it to remove the feature's drawing.
function hud.layer(name: string, zindex: number?): Frame
	return kit.new("Frame", {
		Name = name,
		BackgroundTransparency = 1,
		Size = UDim2.fromScale(1, 1),
		ZIndex = zindex or 1,
		Parent = hud.screen,
	})
end

function hud.destroy()
	if hud.screen then
		hud.screen:Destroy()
		hud.screen = nil
	end
	if hud.world then
		hud.world:Destroy()
		hud.world = nil
	end
end

return hud
