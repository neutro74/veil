--!nonstrict
-- Console: the game's output (prints, warnings and errors) in a window, with a filter.
local LogService = game:GetService("LogService")
local Registry = require("../../core/registry")
local Theme = require("../../core/theme")
local kit = require("../../ui/kit")
local Panel = require("../../ui/panel")

local COLORS = {
	[Enum.MessageType.MessageOutput] = "text",
	[Enum.MessageType.MessageInfo] = "muted",
	[Enum.MessageType.MessageWarning] = "warn",
	[Enum.MessageType.MessageError] = "error",
}

return Registry.define({
	name = "Console",
	category = "Utility",
	group = "Scripting",
	icon = "code",
	description = "Everything the game prints, warns and errors, in a window you can filter.",
	settings = {
		{ id = "errors", kind = "toggle", label = "Only warnings and errors", default = false },
	} :: { any },
	enable = function(self: any, maid: any)
		local panel = Panel.new({ name = "Console", title = "Console", icon = "code", width = 640, height = 380, onClose = function()
			self:SetEnabled(false)
		end })
		maid:Give(panel.destroy)
		local filter = ""
		local field = kit.new("TextBox", { Position = UDim2.fromOffset(14, 8), Size = UDim2.new(1, -28, 0, 30), BackgroundColor3 = Theme.surface, PlaceholderText = "Filter", Text = "", TextSize = 12.5, FontFace = Theme.fonts.regular, Parent = panel.body }, { kit.corner(8), kit.pad(10, 10, 0, 0) })
		local list = kit.new("ScrollingFrame", { Position = UDim2.fromOffset(0, 44), Size = UDim2.new(1, 0, 1, -44), ScrollBarThickness = 3, Parent = panel.body }, { kit.pad(14, 14, 4, 10), kit.list(1) })
		local order = 0
		local lines: { TextLabel } = {}
		local function add(text: string, kind: EnumMessageType)
			local role = COLORS[kind] or "text"
			if self:Get("errors") and role ~= "warn" and role ~= "error" then
				return
			end
			order += 1
			local color = if role == "warn" then Color3.fromRGB(255, 214, 102) elseif role == "error" then Color3.fromRGB(255, 107, 120) elseif role == "muted" then Theme.muted else Theme.text
			local line = kit.new("TextLabel", { LayoutOrder = order, Size = UDim2.new(1, 0, 0, 0), AutomaticSize = Enum.AutomaticSize.Y, Text = `{os.date("%H:%M:%S")}  {text}`, TextSize = 11.5, TextWrapped = true, FontFace = Theme.fonts.mono, TextColor3 = color, Parent = list })
			line.Visible = filter == "" or text:lower():find(filter, 1, true) ~= nil
			table.insert(lines, line)
			if #lines > 400 then
				local oldest = table.remove(lines, 1)
				if oldest then
					oldest:Destroy()
				end
			end
			list.CanvasPosition = Vector2.new(0, 1e7)
		end
		field:GetPropertyChangedSignal("Text"):Connect(function()
			filter = field.Text:lower()
			for _, l in lines do
				l.Visible = filter == "" or l.Text:lower():find(filter, 1, true) ~= nil
			end
		end)
		for _, entry in LogService:GetLogHistory() do
			add(entry.message, entry.messageType)
		end
		maid:Give(LogService.MessageOut:Connect(add))
		panel.button("trash-can", "Clear", function()
			for _, l in lines do
				l:Destroy()
			end
			table.clear(lines)
		end)
	end,
})
