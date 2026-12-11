--!strict
-- Keybinds: a module's key toggles it, the menu key shows and hides the menu, and a capture takes the next key
-- for a bind (Escape cancels, Backspace clears). Ignored while typing in chat or a text box.
local UserInputService = game:GetService("UserInputService")

local Registry = require("./registry")
local Maid = require("./maid")
local util = require("./util")

local Input = {
	menuKey = "RightShift",
	onMenu = function() end,
}

local capture: ((string?) -> ())? = nil

-- The next key goes to `callback` ("None" for Backspace, nil for Escape or a click elsewhere).
function Input.capture(callback: (string?) -> ())
	local previous = capture
	capture = callback
	if previous then
		task.spawn(previous, nil)
	end
end

function Input.cancelCapture()
	local previous = capture
	capture = nil
	if previous then
		task.spawn(previous, nil)
	end
end

function Input.capturing(): boolean
	return capture ~= nil
end

function Input.down(key: string?): boolean
	if not key or key == "None" then
		return false
	end
	local ok, code = pcall(function()
		return (Enum.KeyCode :: any)[key]
	end)
	return ok and code ~= nil and UserInputService:IsKeyDown(code)
end

function Input.start(maid: Maid.Maid)
	maid:Give(UserInputService.InputBegan:Connect(function(input: InputObject)
		if input.UserInputType ~= Enum.UserInputType.Keyboard then
			return
		end
		local key = input.KeyCode.Name
		if key == "Unknown" then
			return
		end
		local pending = capture
		if pending then
			capture = nil
			task.spawn(pending, if key == "Escape" then nil elseif key == "Backspace" then "None" else key)
			return
		end
		if util.typing() then
			return
		end
		if key == Input.menuKey then
			Input.onMenu()
			return
		end
		for _, m in Registry.modules do
			if m.key == key and m.toggleable then
				m:Toggle()
			end
		end
	end))
	maid:Give(function()
		capture = nil
	end)
end

return Input
