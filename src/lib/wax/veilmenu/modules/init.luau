--!strict
-- Every module, in the order the menu lists them.
local list = {
	-- Movement
	require("./movement/fly"),
	require("./movement/speed"),
	require("./movement/jump"),
	require("./movement/noclip"),
	require("./movement/spider"),
	require("./movement/glide"),
	require("./movement/bunnyhop"),
	require("./movement/dash"),
	require("./movement/airwalk"),
	require("./movement/clickteleport"),
	require("./movement/antivoid"),
	require("./movement/waypoints"),
	-- Render
	require("./render/esp"),
	require("./render/chams"),
	require("./render/tracers"),
	require("./render/radar"),
	require("./render/itemesp"),
	require("./render/damage"),
	require("./render/crosshair"),
	require("./render/trail"),
	require("./render/aura"),
	require("./render/xray"),
	require("./render/freecam"),
	require("./render/zoom"),
	require("./render/camera"),
	-- World
	require("./world/performance"),
	require("./world/fullbright"),
	require("./world/ambience"),
	require("./world/gravity"),
	require("./world/interact"),
	-- Player
	require("./player/players"),
	require("./player/deathpoint"),
	require("./player/antiafk"),
	require("./player/antifling"),
	require("./player/autoclicker"),
	require("./player/server"),
	-- Settings
	require("./interface/menu"),
	require("./interface/modulelist"),
	require("./interface/watermark"),
	require("./interface/notifications"),
	require("./interface/keybinds"),
}

return list
