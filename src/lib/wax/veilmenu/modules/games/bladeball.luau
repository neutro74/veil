--!nonstrict
-- Blade Ball: Auto Parry. When the real ball is coming for you and will arrive within your reaction window, the
-- parry is pressed for you. The ball is in workspace.Balls, marked with "realBall" and the "target" it chases.
local RunService = game:GetService("RunService")
local Registry = require("../../core/registry")
local env = require("../../core/env")
local util = require("../../core/util")

local PLACES = { 13772394625 }

local function realBall(): BasePart?
	local folder = workspace:FindFirstChild("Balls")
	if not folder then
		return nil
	end
	for _, ball in folder:GetChildren() do
		if ball:IsA("BasePart") and ball:GetAttribute("realBall") then
			return ball
		end
	end
	return nil
end

-- Parry the way Blade Ball scripts do: call the block button's own click handler (so it's exactly a real parry);
-- a mouse click if the executor can't reach it.
local function press()
	local gui = util.player:FindFirstChildOfClass("PlayerGui")
	local hotbar = gui and gui:FindFirstChild("Hotbar")
	local block = hotbar and hotbar:FindFirstChild("Block")
	if block and block:IsA("GuiButton") then
		local fired = false
		for _, c in env.connections((block :: GuiButton).Activated) do
			if type(c.Function) == "function" then
				fired = pcall(c.Function) or fired
			end
		end
		if fired then
			return
		end
	end
	local vim = nil
	pcall(function()
		vim = game:GetService("VirtualInputManager")
	end)
	if vim then
		pcall(vim.SendMouseButtonEvent, vim, 0, 0, 0, true, game, 0)
		pcall(vim.SendMouseButtonEvent, vim, 0, 0, 0, false, game, 0)
		return
	end
	local click = env.get("mouse1click")
	if type(click) == "function" then
		pcall(click)
	end
end

local parry = Registry.define({
	name = "Auto Parry",
	category = "Games",
	game = "Blade Ball",
	games = PLACES,
	icon = "shield-check",
	description = "Parries for you the moment the ball is about to reach you.",
	settings = {
		{ id = "area", kind = "slider", label = "Parry when it'll be within", default = 22, min = 8, max = 60, step = 1, suffix = " studs", hint = "Where the ball will be after your ping and a little more; raise it if you parry late." },
		{ id = "lead", kind = "slider", label = "Look ahead", default = 0.15, min = 0, max = 0.6, step = 0.05, suffix = " s" },
	} :: { any },
	info = function(self: any): string?
		return if self.parries then tostring(self.parries) else nil
	end,
	enable = function(self: any, maid: any)
		self.parries = 0
		-- One parry per throw: locked until the ball picks a new target.
		local locked = false
		local watching: BasePart? = nil
		maid:Give(RunService.Heartbeat:Connect(function()
			local ball, root = realBall(), util.root()
			if not ball or not root then
				return
			end
			if ball ~= watching then
				watching = ball
				locked = false
				maid:Give(ball:GetAttributeChangedSignal("target"):Connect(function()
					locked = false
				end))
			end
			if locked or ball:GetAttribute("target") ~= util.player.Name then
				return
			end
			local ping = util.ping() or 100
			local ahead = ball.Position + ball.AssemblyLinearVelocity * (self:Get("lead") + ping / 1000)
			if (ahead - root.Position).Magnitude < self:Get("area") or (ball.Position - root.Position).Magnitude < self:Get("area") * 0.6 then
				locked = true
				self.parries += 1
				press()
			end
		end))
		maid:Give(function()
			self.parries = nil
		end)
	end,
})

local spam = Registry.define({
	name = "Clash Spam",
	category = "Games",
	game = "Blade Ball",
	games = PLACES,
	icon = "lightning-bolt",
	description = "In a close clash (the ball flying back and forth fast), parries as fast as it can.",
	settings = {
		{ id = "within", kind = "slider", label = "When the ball is within", default = 18, min = 6, max = 40, step = 1, suffix = " studs" },
	} :: { any },
	enable = function(self: any, maid: any)
		maid:Give(RunService.Heartbeat:Connect(function()
			local ball, root = realBall(), util.root()
			if ball and root and (ball.Position - root.Position).Magnitude <= self:Get("within") and ball.AssemblyLinearVelocity.Magnitude > 120 then
				press()
			end
		end))
	end,
})

return { parry, spam }
