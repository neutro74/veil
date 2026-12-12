--!strict
-- The menu's own settings: the key that opens it, blur, size, motion, profiles, and unloading.
local Registry = require("../../core/registry")
local Input = require("../../core/input")
local Config = require("../../core/config")
local env = require("../../core/env")
local Window = require("../../ui/window")
local anim = require("../../ui/anim")
local Theme = require("../../core/theme")

local function apply(self: any, id: string?)
	if not id or id == "blur" then
		Window.blur = self:Get("blur")
		Window.applyBlur()
	end
	if not id or id == "scale" then
		Window.setScale(self:Get("scale") / 100)
	end
	if not id or id == "key" then
		Input.menuKey = self:Get("key")
		Window.refreshFooter()
	end
	if not id or id == "motion" then
		anim.reduced = self:Get("motion")
	end
	if not id or id == "theme" then
		Theme.apply(self:Get("theme"))
	end
	if not id or id == "rainbowSpeed" then
		Theme.rainbowSpeed = self:Get("rainbowSpeed") / 100
	end
	if not id or id == "rainbow" then
		if self:Get("rainbow") ~= Theme.rainbowAccent then
			Theme.setRainbowAccent(self:Get("rainbow"))
		end
	end
end

return Registry.define({
	name = "Menu",
	category = "Settings",
	icon = "three-sliders-horizontal",
	toggleable = false,
	description = "Themes, the key that opens the menu, blur, size, profiles and unloading.",
	settings = {
		{ id = "lookHeader", kind = "header", label = "Look", default = false },
		{ id = "theme", kind = "choice", label = "Theme", default = "Veil", options = Theme.paletteNames() },
		{ id = "rainbow", kind = "toggle", label = "Rainbow accent", default = false },
		{
			id = "rainbowSpeed",
			kind = "slider",
			label = "Rainbow speed",
			default = 12,
			min = 2,
			max = 60,
			step = 1,
			hint = "Also how fast anything you've coloured Rainbow cycles: ESP, tracers, trails, chams.",
		},
		{ id = "menuHeader", kind = "header", label = "Menu", default = false },
		{ id = "key", kind = "key", label = "Menu key", default = "RightShift" },
		{ id = "blur", kind = "toggle", label = "Blur the game behind the menu", default = true },
		{ id = "scale", kind = "slider", label = "Size", default = 100, min = 70, max = 130, step = 5, suffix = "%" },
		{ id = "motion", kind = "toggle", label = "Reduce motion", default = false },
		{ id = "profileHeader", kind = "header", label = "Profiles", default = false },
		{ id = "profile", kind = "choice", label = "Profile", default = "Profile 1", options = { "Profile 1", "Profile 2", "Profile 3", "Profile 4" } },
		{
			id = "saveProfile",
			kind = "action",
			label = "Save to profile",
			icon = "floppy-disk",
			default = false,
			run = function(self: any)
				local name = self:Get("profile")
				if Config.saveProfile(name) then
					Registry.notify(name, "Saved every module, setting and keybind.", "good")
				else
					Registry.notify("Couldn't save", "This client has no file storage.", "bad")
				end
			end,
		},
		{
			id = "loadProfile",
			kind = "action",
			label = "Load profile",
			icon = "arrow-rotate-right",
			default = false,
			run = function(self: any)
				local ok, message = Config.loadProfile(self:Get("profile"))
				Registry.notify(self:Get("profile"), message, if ok then "good" else "bad")
			end,
		},
		{
			id = "reset",
			kind = "action",
			label = "Reset all",
			icon = "trash-can",
			default = false,
			run = function()
				Config.reset()
				Registry.notify("Reset", "Every module is back to its defaults.")
			end,
		},
		{
			id = "unload",
			kind = "action",
			label = "Unload",
			icon = "door-open-arrow-to-bottom-right",
			default = false,
			run = function()
				local shared = env.genv().VeilMenu
				if shared and shared.unload then
					shared.unload()
				end
			end,
		},
	} :: { any },
	enable = function(self: any, _maid: any)
		apply(self)
	end,
	changed = function(self: any, id: any, _value: any)
		apply(self, id)
	end,
})
