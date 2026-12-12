--!strict
-- Building blocks: kit.new(class, props, children) with Veil defaults, plus corners, strokes, padding,
-- layouts, Builder Icons and the Veil logo.
local Theme = require("../core/theme")

local kit = {}

-- Colours are filled in per call from the theme in use (it can change while the menu runs).
local COLORS: { [string]: { [string]: string } } = {
	Frame = { BackgroundColor3 = "surface" },
	ScrollingFrame = { ScrollBarImageColor3 = "muted" },
	TextLabel = { TextColor3 = "text" },
	TextButton = { TextColor3 = "text", BackgroundColor3 = "surface2" },
	TextBox = { TextColor3 = "text", PlaceholderColor3 = "faint", BackgroundColor3 = "surface" },
}

local DEFAULTS: { [string]: { [string]: any } } = {
	Frame = { BorderSizePixel = 0 },
	ScrollingFrame = {
		BorderSizePixel = 0,
		BackgroundTransparency = 1,
		ScrollBarThickness = 3,
		ScrollBarImageTransparency = 0.7,
		ScrollingDirection = Enum.ScrollingDirection.Y,
		CanvasSize = UDim2.new(),
		AutomaticCanvasSize = Enum.AutomaticSize.Y,
		VerticalScrollBarInset = Enum.ScrollBarInset.Always,
	},
	TextLabel = {
		BorderSizePixel = 0,
		BackgroundTransparency = 1,
		FontFace = Theme.fonts.medium,
		TextSize = 14,
		TextXAlignment = Enum.TextXAlignment.Left,
		TextYAlignment = Enum.TextYAlignment.Center,
	},
	TextButton = {
		BorderSizePixel = 0,
		AutoButtonColor = false,
		Text = "",
		FontFace = Theme.fonts.medium,
		TextSize = 14,
	},
	TextBox = {
		BorderSizePixel = 0,
		ClearTextOnFocus = false,
		FontFace = Theme.fonts.medium,
		TextSize = 14,
		TextXAlignment = Enum.TextXAlignment.Left,
	},
	ImageLabel = { BorderSizePixel = 0, BackgroundTransparency = 1 },
}

-- Props: any property, plus Parent (set last), Accent = "<property>" (follows the theme accent) and
-- Children = { ... }.
function kit.new(class: string, props: { [string]: any }?, children: { any }?): any
	local object: any = Instance.new(class)
	local defaults = DEFAULTS[class]
	if defaults then
		for key, value in defaults do
			object[key] = value
		end
	end
	local colors = COLORS[class]
	if colors then
		for key, role in colors do
			object[key] = Theme[role]
		end
	end
	local parent: Instance? = nil
	if props then
		for key, value in props do
			if key == "Parent" then
				parent = value
			elseif key == "Accent" then
				Theme.bindAccent(object, value, true)
			else
				object[key] = value
			end
		end
	end
	if children then
		for _, child in children do
			child.Parent = object
		end
	end
	if parent then
		object.Parent = parent
	end
	return object
end

function kit.corner(radius: number?): any
	local corner = Instance.new("UICorner")
	corner.CornerRadius = UDim.new(0, radius or Theme.radiusSm)
	return corner
end

function kit.round(): any
	local corner = Instance.new("UICorner")
	corner.CornerRadius = UDim.new(1, 0)
	return corner
end

-- Veil's hairline: rgba(225, 228, 255, 0.075).
function kit.stroke(transparency: number?, color: Color3?, thickness: number?): any
	local stroke = Instance.new("UIStroke")
	stroke.Color = color or Theme.line
	stroke.Transparency = transparency or Theme.lineAlpha
	stroke.Thickness = thickness or 1
	stroke.ApplyStrokeMode = Enum.ApplyStrokeMode.Border
	return stroke
end

function kit.pad(left: number, right: number?, top: number?, bottom: number?): any
	local pad = Instance.new("UIPadding")
	pad.PaddingLeft = UDim.new(0, left)
	pad.PaddingRight = UDim.new(0, right or left)
	pad.PaddingTop = UDim.new(0, top or left)
	pad.PaddingBottom = UDim.new(0, bottom or top or left)
	return pad
end

function kit.list(gap: number?, horizontal: boolean?, align: EnumHorizontalAlignment?, valign: EnumVerticalAlignment?): any
	local layout = Instance.new("UIListLayout")
	layout.Padding = UDim.new(0, gap or 0)
	layout.FillDirection = if horizontal then Enum.FillDirection.Horizontal else Enum.FillDirection.Vertical
	layout.SortOrder = Enum.SortOrder.LayoutOrder
	if align then
		layout.HorizontalAlignment = align
	end
	if valign then
		layout.VerticalAlignment = valign
	end
	return layout
end

-- A soft drop shadow behind `size`-sized content: rings of near-black with growing radius (no image needed).
function kit.shadow(parent: Instance, radius: number, zindex: number?)
	local layers = { { 2, 0.9 }, { 6, 0.94 }, { 12, 0.96 }, { 22, 0.975 } }
	for i, layer in layers do
		local spread, alpha = layer[1], layer[2]
		kit.new("Frame", {
			Name = "Shadow" .. i,
			AnchorPoint = Vector2.new(0.5, 0.5),
			Position = UDim2.new(0.5, 0, 0.5, math.floor(spread / 3)),
			Size = UDim2.new(1, spread * 2, 1, spread * 2),
			BackgroundColor3 = Color3.new(0, 0, 0),
			BackgroundTransparency = alpha,
			ZIndex = zindex or 0,
			Parent = parent,
		}, { kit.corner(radius + spread) })
	end
end

-- An icon from Builder Icons (the font Roblox's own UI draws its icons with), by name: "gear", "eye",
-- "person-running"... Returns a TextLabel sized `size` px; recolour it with TextColor3.
function kit.icon(parent: Instance?, name: string, size: number, color: Color3?): TextLabel
	return kit.new("TextLabel", {
		Name = "Icon",
		Size = UDim2.fromOffset(size, size),
		-- The font turns the name into the icon (a ligature); its private-use characters don't draw on this client.
		Text = name,
		FontFace = Theme.iconFont,
		TextSize = size,
		TextColor3 = color or Theme.muted,
		TextXAlignment = Enum.TextXAlignment.Center,
		TextYAlignment = Enum.TextYAlignment.Center,
		Parent = parent,
	})
end

-- Veil's logo (an image in the engine's own content, rbxasset://textures/veil/logo.png).
function kit.logo(parent: Instance?, size: number): ImageLabel
	return kit.new("ImageLabel", {
		Name = "Logo",
		Size = UDim2.fromOffset(size, size),
		Image = Theme.logo,
		ScaleType = Enum.ScaleType.Fit,
		Parent = parent,
	})
end

-- How wide a string is at a size (BuilderSans Medium), without yielding.
local TextService = game:GetService("TextService")
function kit.textWidth(text: string, size: number, bold: boolean?): number
	local ok, bounds = pcall(TextService.GetTextSize, TextService, text, size, if bold then Enum.Font.BuilderSansBold else Enum.Font.BuilderSansMedium, Vector2.new(10000, 1000))
	return if ok then bounds.X else #text * size * 0.5
end

return kit
