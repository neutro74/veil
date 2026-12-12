--!strict
-- Every module of the menu: its name, category, settings and keybind, and turning it on and off. A module's
-- enable(self, maid) sets the feature up and gives everything to `maid`; turning it off cleans the maid.
local Signal = require("./signal")
local Maid = require("./maid")

export type Setting = {
	id: string,
	kind: string, -- "toggle" | "slider" | "choice" | "color" | "key" | "text" | "action" | "players" | "playerlist" | "header"
	label: string,
	default: any,
	min: number?,
	max: number?,
	step: number?,
	suffix: string?,
	options: { string }?,
	placeholder: string?,
	run: ((any) -> ())?,
	hint: string?,
}

export type Spec = {
	name: string,
	category: string,
	description: string,
	icon: string?,
	key: string?,
	persist: boolean?, -- remember on/off between runs (visuals and HUD do; movement starts off)
	toggleable: boolean?, -- false: a settings page that is always on (Menu)
	default: boolean?, -- on the first time the menu runs
	settings: { Setting }?,
	enable: ((any, Maid.Maid) -> ())?,
	disable: ((any) -> ())?,
	changed: ((any, string, any) -> ())?,
	info: ((any) -> string?)?,
}

local Registry = {
	modules = {} :: { any },
	byName = {} :: { [string]: any },
	-- The sections in the sidebar; "Settings" (the menu and HUD modules) sits apart at its bottom.
	categories = { "Movement", "Combat", "Render", "World", "Player", "Utility" },
	settingsCategory = "Settings",
	-- (module, what: "enabled" | "setting" | "key", setting id?)
	Changed = Signal.new() :: any,
	-- True once main has started everything (notifications and saving wait for it).
	ready = false,
	-- Set by main: shows a notification.
	notify = function(_title: string, _text: string?, _kind: string?) end,
}

Registry.descriptions = {
	Movement = "Get around faster, and places you shouldn't.",
	Combat = "Win the fights, from either side.",
	Render = "See more of the game.",
	World = "Bend the world around you.",
	Player = "Tools for you and the server.",
	Utility = "The executor's own tools: remotes, macros, animations and the client.",
	Settings = "How the menu looks and behaves, the HUD, and your profiles.",
}

local Module = {}
Module.__index = Module

-- (spec is a Spec; typed any because each setting's default has its own type.)
function Registry.define(spec: any): any
	local self = setmetatable({
		name = spec.name,
		category = spec.category,
		description = spec.description,
		icon = spec.icon, -- a Builder Icons name (ui/icons.luau)
		key = spec.key or "None",
		defaultKey = spec.key or "None",
		persist = spec.persist == true,
		toggleable = spec.toggleable ~= false,
		default = spec.default == true,
		settings = (spec.settings or {}) :: { Setting },
		values = {} :: { [string]: any },
		data = {} :: { [string]: any }, -- free-form saved state (waypoints)
		enabled = false,
		maid = nil :: Maid.Maid?,
		spec = spec,
	}, Module)
	for _, setting in self.settings do
		self.values[setting.id] = setting.default
	end
	table.insert(Registry.modules, self)
	Registry.byName[spec.name] = self
	return self
end

function Module.Get(self: any, id: string): any
	return self.values[id]
end

function Module.Set(self: any, id: string, value: any, quiet: boolean?)
	if self.values[id] == value then
		return
	end
	self.values[id] = value
	local changed = self.spec.changed
	if changed and self.enabled then
		local ok, err = pcall(changed, self, id, value)
		if not ok then
			warn(`[Veil Menu] {self.name}: {err}`)
		end
	end
	if not quiet then
		Registry.Changed:Fire(self, "setting", id)
	end
end

function Module.SetKey(self: any, key: string)
	self.key = key
	Registry.Changed:Fire(self, "key")
end

function Module.SetEnabled(self: any, on: boolean, quiet: boolean?)
	on = on == true
	if on == self.enabled or (not on and not self.toggleable) then
		return
	end
	self.enabled = on
	if on then
		local maid = Maid.new()
		self.maid = maid
		local enable = self.spec.enable
		if enable then
			local ok, err = pcall(enable, self, maid)
			if not ok then
				warn(`[Veil Menu] {self.name} failed to start: {err}`)
				self.enabled = false
				self.maid = nil
				maid:Clean()
				Registry.notify(self.name, "Couldn't turn on here: " .. tostring(err):gsub("^.-:%d+: ", ""), "bad")
				Registry.Changed:Fire(self, "enabled")
				return
			end
		end
	else
		local maid = self.maid
		self.maid = nil
		if maid then
			maid:Clean()
		end
		local disable = self.spec.disable
		if disable then
			pcall(disable, self)
		end
	end
	if not quiet then
		Registry.Changed:Fire(self, "enabled")
	end
end

function Module.Toggle(self: any)
	self:SetEnabled(not self.enabled)
end

-- Short live detail for the HUD's module list ("60", "Velocity"), or nil.
function Module.Info(self: any): string?
	local info = self.spec.info
	if not info then
		return nil
	end
	local ok, text = pcall(info, self)
	return if ok and text ~= nil then tostring(text) else nil
end

function Registry.inCategory(category: string): { any }
	local list = {}
	for _, m in Registry.modules do
		if m.category == category then
			table.insert(list, m)
		end
	end
	return list
end

function Registry.shutdown()
	for _, m in Registry.modules do
		if m.enabled then
			m.toggleable = true
			m:SetEnabled(false, true)
		end
	end
end

return Registry
