--!strict
-- Saves the menu (each module's keybind, settings and, for the ones that persist, whether it is on) to
-- VeilMenu/config.json, a moment after the last change.
local HttpService = game:GetService("HttpService")

local env = require("./env")
local Registry = require("./registry")

local Config = {}

local FILE = "config.json"
local VERSION = 1

local function valid(setting: any, value: any): boolean
	if typeof(value) ~= typeof(setting.default) then
		return false
	end
	if setting.kind == "choice" and setting.options then
		return table.find(setting.options, value) ~= nil
	end
	if setting.kind == "slider" and type(value) == "number" then
		return value >= (setting.min or -math.huge) and value <= (setting.max or math.huge)
	end
	return true
end

function Config.snapshot(): { [string]: any }
	local modules = {}
	for _, m in Registry.modules do
		local entry: { [string]: any } = { key = m.key, values = m.values }
		if m.persist then
			entry.enabled = m.enabled
		end
		if next(m.data) then
			entry.data = m.data
		end
		modules[m.name] = entry
	end
	return { version = VERSION, modules = modules }
end

function Config.save(): boolean
	local ok, json = pcall(HttpService.JSONEncode, HttpService, Config.snapshot())
	return ok and env.write(FILE, json)
end

-- Applies the saved config. Returns whether there was one. Modules are turned on afterwards by main (so the
-- UI exists first); this only says which.
function Config.load(): (boolean, { any })
	local raw = env.read(FILE)
	local turnOn = {}
	if not raw then
		for _, m in Registry.modules do
			if m.default then
				table.insert(turnOn, m)
			end
		end
		return false, turnOn
	end
	local ok, saved = pcall(HttpService.JSONDecode, HttpService, raw)
	if not ok or type(saved) ~= "table" or type(saved.modules) ~= "table" then
		return false, turnOn
	end
	for _, m in Registry.modules do
		local entry = saved.modules[m.name]
		if type(entry) == "table" then
			if type(entry.key) == "string" then
				m.key = entry.key
			end
			if type(entry.values) == "table" then
				for _, setting in m.settings do
					local value = entry.values[setting.id]
					if value ~= nil and valid(setting, value) then
						m.values[setting.id] = value
					end
				end
			end
			if type(entry.data) == "table" then
				m.data = entry.data
			end
			if m.persist and entry.enabled == true then
				table.insert(turnOn, m)
			end
		elseif m.default then
			table.insert(turnOn, m)
		end
	end
	return true, turnOn
end

-- Profiles: named snapshots beside the live config ("Profile 1" -> profile-1.json).
local function profileFile(name: string): string
	return "profile-" .. name:lower():gsub("%W+", "-") .. ".json"
end

function Config.saveProfile(name: string): boolean
	local ok, json = pcall(HttpService.JSONEncode, HttpService, Config.snapshot())
	return ok and env.write(profileFile(name), json)
end

-- Applies a profile to the running menu: keys, settings, and on/off for the modules that remember it.
function Config.loadProfile(name: string): (boolean, string)
	local raw = env.read(profileFile(name))
	if not raw then
		return false, "Nothing saved in " .. name .. " yet."
	end
	local ok, saved = pcall(HttpService.JSONDecode, HttpService, raw)
	if not ok or type(saved) ~= "table" or type(saved.modules) ~= "table" then
		return false, name .. " couldn't be read."
	end
	for _, m in Registry.modules do
		local entry = saved.modules[m.name]
		if type(entry) == "table" then
			if type(entry.key) == "string" then
				m:SetKey(entry.key)
			end
			if type(entry.values) == "table" then
				for _, setting in m.settings do
					local value = entry.values[setting.id]
					if setting.kind ~= "action" and value ~= nil and valid(setting, value) then
						m:Set(setting.id, value)
					end
				end
			end
			if m.persist and m.toggleable then
				m:SetEnabled(entry.enabled == true)
			end
		end
	end
	Config.save()
	return true, name .. " loaded."
end

local serial = 0
function Config.saveSoon()
	serial += 1
	local mine = serial
	task.delay(1.2, function()
		if mine == serial then
			Config.save()
		end
	end)
end

function Config.reset()
	for _, m in Registry.modules do
		if m.toggleable then
			m:SetEnabled(m.default and m.persist)
		end
		m:SetKey(m.defaultKey)
		for _, setting in m.settings do
			if setting.kind ~= "action" then
				m:Set(setting.id, setting.default)
			end
		end
	end
	Config.save()
end

return Config
