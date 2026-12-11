--!strict
-- Executor features, looked up by name so the menu still runs (with less) where one is missing.
local Players = game:GetService("Players")

local G: any = getfenv()

local env = {}

function env.get(name: string): any
	local ok, value = pcall(function()
		return G[name]
	end)
	return if ok then value else nil
end

function env.has(name: string): boolean
	return type(env.get(name)) == "function"
end

-- The shared table re-runs use to find (and unload) the previous copy.
function env.genv(): { [any]: any }
	local getter = env.get("getgenv")
	if type(getter) == "function" then
		local ok, value = pcall(getter)
		if ok and type(value) == "table" then
			return value
		end
	end
	return _G
end

-- Where the menu's ScreenGuis go: beside the executor's hidden gui (CoreGui), else the player's PlayerGui.
-- (A ScreenGui inside another ScreenGui is never drawn, so not gethui() itself.)
function env.guiParent(): Instance
	local getter = env.get("gethui")
	if type(getter) == "function" then
		local ok, hui = pcall(getter)
		if ok and typeof(hui) == "Instance" then
			return if hui:IsA("ScreenGui") and hui.Parent then hui.Parent else hui
		end
	end
	local ok, core = pcall(function()
		local coreGui = game:GetService("CoreGui")
		local _ = coreGui:GetChildren()
		return coreGui
	end)
	if ok and core then
		return core
	end
	return Players.LocalPlayer:WaitForChild("PlayerGui")
end

local FOLDER = "VeilMenu"

function env.canSave(): boolean
	return env.has("writefile") and env.has("readfile") and env.has("isfile")
end

function env.read(name: string): string?
	if not env.canSave() then
		return nil
	end
	local path = FOLDER .. "/" .. name
	local ok, data = pcall(function()
		return if env.get("isfile")(path) then env.get("readfile")(path) else nil
	end)
	return if ok and type(data) == "string" then data else nil
end

function env.write(name: string, data: string): boolean
	if not env.canSave() then
		return false
	end
	return (pcall(function()
		local isfolder, makefolder = env.get("isfolder"), env.get("makefolder")
		if type(isfolder) == "function" and type(makefolder) == "function" and not isfolder(FOLDER) then
			makefolder(FOLDER)
		end
		env.get("writefile")(FOLDER .. "/" .. name, data)
	end))
end

-- getconnections(signal), or an empty list.
function env.connections(signal: any): { any }
	local getter = env.get("getconnections")
	if type(getter) ~= "function" then
		return {}
	end
	local ok, list = pcall(getter, signal)
	return if ok and type(list) == "table" then list else {}
end

return env
