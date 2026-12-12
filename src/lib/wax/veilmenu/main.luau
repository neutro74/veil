--!strict
-- Veil Menu. Run this file (Run in WaX, or Ctrl+Enter). RightShift opens and closes the menu.
--
-- How it's put together:
--   core/      the registry of modules, config saving, keybinds, theme (Veil's own colours) and helpers
--   ui/        the window, the controls, the HUD layer and notifications, all animated
--   modules/   one file per module, grouped like the menu: movement, render, world, player, interface
-- A module is Registry.define({ name, category, settings, enable = function(self, maid) ... end }): whatever
-- enable sets up goes to `maid`, and turning the module off cleans it all up.

local env = require("./core/env")
local Registry = require("./core/registry")
local Config = require("./core/config")
local Input = require("./core/input")
local Maid = require("./core/maid")
local Window = require("./ui/window")
local hud = require("./ui/hud")
local Notify = require("./ui/notify")
local util = require("./core/util")
local Theme = require("./core/theme")

local shared = env.genv()

-- Running it again replaces the copy that's already running.
local previous = shared.VeilMenu
if type(previous) == "table" and type(previous.unload) == "function" then
	pcall(previous.unload)
end

local maid = Maid.new()
-- Also a small API for your own scripts: getgenv().VeilMenu.modules.Fly:Toggle(), .Speed:Set("speed", 80).
local VeilMenu = { version = "2.0", modules = Registry.byName, window = Window }
shared.VeilMenu = VeilMenu

local unloaded = false
function VeilMenu.unload()
	if unloaded then
		return
	end
	unloaded = true
	Registry.ready = false
	Config.save()
	Window.setVisible(false)
	Registry.shutdown()
	Theme.stop()
	maid:Clean()
	task.delay(0.2, function()
		Window.destroy()
		Notify.clear()
		hud.destroy()
	end)
	if shared.VeilMenu == VeilMenu then
		shared.VeilMenu = nil
	end
end

require("./modules/init")

local hadConfig, turnOn = Config.load()

local parent = env.guiParent()
hud.build(parent)
if hud.screen then
	Theme.root(hud.screen)
end
Window.build(parent)
Window.onClose = VeilMenu.unload
Registry.notify = Notify.push

Input.start(maid)
Input.onMenu = Window.toggle

-- Settings pages first (Menu sets the accent, blur and keys), then whatever was on last time.
for _, m in Registry.modules do
	if not m.toggleable then
		m:SetEnabled(true)
	end
end
for _, m in turnOn do
	m:SetEnabled(true)
end

maid:Give(Registry.Changed:Connect(function()
	if Registry.ready then
		Config.saveSoon()
	end
end))
Registry.ready = true

Window.setVisible(true)
task.delay(0.5, function()
	if unloaded then
		return
	end
	local key = util.keyName(Input.menuKey)
	if hadConfig then
		Notify.push("Veil Menu", `Welcome back. {key} opens and closes the menu.`)
	else
		Notify.push("Veil Menu", `{key} opens and closes the menu. Right-click a module to toggle it.`)
	end
end)

print(`[Veil Menu] {VeilMenu.version} ready, {#Registry.modules} modules`)
return VeilMenu
