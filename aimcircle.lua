-- aimcircle.lua — Adjustable FOV circle + aimbot + mobile-friendly UI
--
-- Features:
--   * FOV circle centered on screen, adjustable radius (slider)
--   * Aimbot locks camera at nearest target inside the circle (smooth, adjustable speed)
--   * UI: floating AIM toggle, CFG panel with sliders/toggles, draggable on touch
--   * Config persists to aimcircle_config.json
--
-- Future improvements:
--   * Add a new control by appending an entry to FEATURES (the panel builds itself).
--   * Read/write settings at runtime through env.__infinitey_aimcircle.config
--     or env.__infinitey_aimcircle.setConfig(key, value).
--   * Aimbot reads all tunables from `config`, so new behavior can be added in
--     findBestTarget() / applyAim() without touching the UI code.

local Players = game:GetService("Players")
local RunService = game:GetService("RunService")
local UserInputService = game:GetService("UserInputService")
local HttpService = game:GetService("HttpService")
local LogService = game:GetService("LogService")

local player = Players.LocalPlayer
local env = (typeof(getgenv) == "function" and getgenv()) or _G
local STATE_KEY = "__infinitey_aimcircle"
local CONFIG_FILE = "aimcircle_config.json"
local VERSION = "aimcircle v1"

-- ---------- replace a previous instance (hot-swap safe) ----------
local prev = env[STATE_KEY]
local wasEnabled = type(prev) == "table" and type(prev.config) == "table" and prev.config.enabled == true
if type(prev) == "table" and type(prev.destroy) == "function" then
	pcall(prev.destroy)
end

-- ---------- config ----------
local DEFAULTS = {
	enabled = false,
	fovRadius = 120,   -- pixels
	aimSpeed = 45,     -- 1..100 (% per 60fps frame blend)
	maxDistance = 500, -- studs
	aimPart = "Head",  -- "Head" | "Body"
	teamCheck = true,
	wallCheck = false,
	showCircle = true,
}

local FEATURES = {
	{ key = "fovRadius", label = "FOV Radius", kind = "slider", min = 20, max = 360, step = 1,
		format = function(v) return tostring(math.round(v)) .. " px" end },
	{ key = "aimSpeed", label = "Aim Speed", kind = "slider", min = 1, max = 100, step = 1,
		format = function(v) return tostring(math.round(v)) .. "%" end },
	{ key = "maxDistance", label = "Max Distance", kind = "slider", min = 50, max = 1000, step = 10,
		format = function(v) return tostring(math.round(v)) .. " studs" end },
	{ key = "aimPart", label = "Aim Part", kind = "cycle", values = { "Head", "Body" },
		format = function(v) return string.upper(tostring(v)) end },
	{ key = "teamCheck", label = "Team Check", kind = "toggle",
		format = function(v) return v and "ON" or "OFF" end },
	{ key = "wallCheck", label = "Wall Check", kind = "toggle",
		format = function(v) return v and "ON" or "OFF" end },
	{ key = "showCircle", label = "Show Circle", kind = "toggle",
		format = function(v) return v and "ON" or "OFF" end },
}

local featureByKey = {}
for _, f in ipairs(FEATURES) do
	featureByKey[f.key] = f
end

local function sanitizeValue(def, value)
	if def.kind == "slider" then
		local n = tonumber(value)
		if not n then return nil end
		if def.step and def.step > 0 then
			n = math.floor(n / def.step + 0.5) * def.step
		end
		return math.clamp(n, def.min, def.max)
	elseif def.kind == "toggle" then
		if type(value) == "boolean" then return value end
		return nil
	elseif def.kind == "cycle" then
		for _, v in ipairs(def.values) do
			if v == value then return v end
		end
		return nil
	end
	return nil
end

local function loadConfig()
	local cfg = {}
	for k, v in pairs(DEFAULTS) do cfg[k] = v end
	if type(readfile) == "function" and type(isfile) == "function" then
		local okExists, exists = pcall(isfile, CONFIG_FILE)
		if okExists and exists then
			local okRead, raw = pcall(readfile, CONFIG_FILE)
			if okRead and type(raw) == "string" then
				local okDec, tbl = pcall(function() return HttpService:JSONDecode(raw) end)
				if okDec and type(tbl) == "table" then
					for key, def in pairs(featureByKey) do
						local v = sanitizeValue(def, tbl[key])
						if v ~= nil then cfg[key] = v end
					end
					if type(tbl.enabled) == "boolean" then cfg.enabled = tbl.enabled end
				end
			end
		end
	end
	return cfg
end

local config = loadConfig()
if wasEnabled then config.enabled = true end

local saveScheduled = false
local function saveConfig()
	if type(writefile) ~= "function" then return end
	pcall(function()
		writefile(CONFIG_FILE, HttpService:JSONEncode(config))
	end)
end

local function scheduleSave()
	if saveScheduled then return end
	saveScheduled = true
	task.delay(0.4, function()
		saveScheduled = false
		saveConfig()
	end)
end

-- ---------- helpers ----------
local state = {
	version = VERSION,
	alive = true,
	config = config,
	conns = {},
	target = nil,
	targetDist = nil,
	lastCircleMode = nil,
	lastStatus = nil,
	lastStatusAt = 0,
	featureControls = {},
	ui = {},
}

local function safe(fn)
	return function(...)
		local ok, err = xpcall(fn, debug.traceback, ...)
		if not ok then
			warn("[ERR] " .. tostring(err))
		end
	end
end

local function track(conn)
	state.conns[#state.conns + 1] = conn
	return conn
end

local function getGuiParent()
	if type(gethui) == "function" then
		local ok, hui = pcall(gethui)
		if ok and hui then return hui end
	end
	local ok, cg = pcall(function() return game:GetService("CoreGui") end)
	if ok and cg then return cg end
	return player:WaitForChild("PlayerGui")
end

local function corner(parent, scale)
	local c = Instance.new("UICorner")
	c.CornerRadius = UDim.new(scale or 0.2, 0)
	c.Parent = parent
	return c
end

local function stroke(parent, color, transparency, thickness)
	local s = Instance.new("UIStroke")
	s.Color = color or Color3.fromRGB(255, 255, 255)
	s.Transparency = transparency or 0.75
	s.Thickness = thickness or 2
	s.Parent = parent
	return s
end

local function makeLabel(parent, text, size, color, bold)
	local lbl = Instance.new("TextLabel")
	lbl.BackgroundTransparency = 1
	lbl.Font = bold and Enum.Font.GothamBold or Enum.Font.GothamMedium
	lbl.TextSize = size or 12
	lbl.TextColor3 = color or Color3.fromRGB(235, 238, 245)
	lbl.Text = text or ""
	lbl.TextXAlignment = Enum.TextXAlignment.Left
	lbl.Parent = parent
	return lbl
end

local function makeButton(parent, text)
	local btn = Instance.new("TextButton")
	btn.AutoButtonColor = false
	btn.BackgroundColor3 = Color3.fromRGB(46, 52, 66)
	btn.Font = Enum.Font.GothamBold
	btn.TextSize = 11
	btn.TextColor3 = Color3.fromRGB(240, 243, 250)
	btn.Text = text or ""
	btn.Parent = parent
	corner(btn, 0.3)
	return btn
end

-- ---------- build UI ----------
local gui = Instance.new("ScreenGui")
gui.Name = "InfiniteyAimCircleUI"
gui.ResetOnSpawn = false
gui.IgnoreGuiInset = true
gui.DisplayOrder = 999
gui.ZIndexBehavior = Enum.ZIndexBehavior.Sibling
gui.Parent = getGuiParent()

-- FOV circle (centered on screen, always visible while showCircle is on)
local circle = Instance.new("Frame")
circle.Name = "FovCircle"
circle.AnchorPoint = Vector2.new(0.5, 0.5)
circle.Position = UDim2.fromScale(0.5, 0.5)
circle.Size = UDim2.fromOffset(config.fovRadius * 2, config.fovRadius * 2)
circle.BackgroundTransparency = 1
circle.BorderSizePixel = 0
circle.Active = false
circle.ZIndex = 2
circle.Parent = gui
corner(circle, 1)
local circleStroke = stroke(circle, Color3.fromRGB(200, 205, 215), 0.4, 2)

local function applyCircle()
	circle.Size = UDim2.fromOffset(config.fovRadius * 2, config.fovRadius * 2)
	circle.Visible = config.showCircle
end

-- Floating AIM toggle pill (draggable, tap to toggle)
local aimBtn = makeButton(gui, "AIM")
aimBtn.Name = "AimToggle"
aimBtn.Size = UDim2.fromOffset(72, 44)
aimBtn.Position = UDim2.fromOffset(12, 90)
aimBtn.TextSize = 14
aimBtn.ZIndex = 20
aimBtn.Active = true
corner(aimBtn, 0.4)
stroke(aimBtn, Color3.fromRGB(255, 255, 255), 0.75, 2)

-- Floating CFG pill (opens settings panel)
local cfgBtn = makeButton(gui, "CFG")
cfgBtn.Name = "ConfigToggle"
cfgBtn.Size = UDim2.fromOffset(72, 30)
cfgBtn.Position = UDim2.fromOffset(12, 138)
cfgBtn.TextSize = 12
cfgBtn.ZIndex = 20
cfgBtn.Active = true
corner(cfgBtn, 0.4)
stroke(cfgBtn, Color3.fromRGB(255, 255, 255), 0.75, 2)

-- Settings panel
local panel = Instance.new("Frame")
panel.Name = "SettingsPanel"
panel.AnchorPoint = Vector2.new(0, 0.5)
panel.Position = UDim2.new(0, 92, 0.5, 0)
panel.Size = UDim2.fromOffset(252, 300)
panel.BackgroundColor3 = Color3.fromRGB(20, 22, 28)
panel.BackgroundTransparency = 0.04
panel.BorderSizePixel = 0
panel.Active = true
panel.Visible = false
panel.ZIndex = 15
panel.Parent = gui
corner(panel, 0.06)
stroke(panel, Color3.fromRGB(255, 255, 255), 0.82, 2)

local header = Instance.new("Frame")
header.Name = "Header"
header.Size = UDim2.new(1, 0, 0, 32)
header.BackgroundColor3 = Color3.fromRGB(30, 33, 42)
header.BorderSizePixel = 0
header.Active = true
header.Parent = panel
corner(header, 0.3)

local title = makeLabel(header, "Aimbot", 13, Color3.fromRGB(238, 242, 250), true)
title.Position = UDim2.fromOffset(10, 0)
title.Size = UDim2.new(1, -96, 1, 0)

local panelEnableBtn = makeButton(header, "OFF")
panelEnableBtn.Size = UDim2.fromOffset(46, 24)
panelEnableBtn.Position = UDim2.new(1, -74, 0.5, -12)

local closeBtn = makeButton(header, "X")
closeBtn.Size = UDim2.fromOffset(26, 24)
closeBtn.Position = UDim2.new(1, -26, 0.5, -12)
closeBtn.TextSize = 11

-- scrolling feature list
local featureScroll = Instance.new("ScrollingFrame")
featureScroll.Name = "Features"
featureScroll.Position = UDim2.fromOffset(0, 32)
featureScroll.Size = UDim2.new(1, 0, 1, -32 - 24)
featureScroll.BackgroundTransparency = 1
featureScroll.BorderSizePixel = 0
featureScroll.ScrollBarThickness = 3
featureScroll.ScrollBarImageColor3 = Color3.fromRGB(90, 100, 120)
featureScroll.CanvasSize = UDim2.new(0, 0, 0, 0)
featureScroll.AutomaticCanvasSize = Enum.AutomaticSize.Y
featureScroll.ScrollBarImageTransparency = 0.3
featureScroll.Parent = panel

local featureLayout = Instance.new("UIListLayout")
featureLayout.Padding = UDim.new(0, 2)
featureLayout.SortOrder = Enum.SortOrder.LayoutOrder
featureLayout.Parent = featureScroll

local featurePad = Instance.new("UIPadding")
featurePad.PaddingLeft = UDim.new(0, 10)
featurePad.PaddingRight = UDim.new(0, 10)
featurePad.PaddingTop = UDim.new(0, 4)
featurePad.PaddingBottom = UDim.new(0, 4)
featurePad.Parent = featureScroll

-- status footer
local statusLbl = makeLabel(panel, "Status: OFF", 11, Color3.fromRGB(160, 170, 188), false)
statusLbl.Name = "Status"
statusLbl.Position = UDim2.new(0, 10, 1, -22)
statusLbl.Size = UDim2.new(1, -20, 0, 18)
statusLbl.TextTruncate = Enum.TextTruncate.AtEnd

-- ---------- slider drag state (shared) ----------
local sliderDrag = { activeTrack = nil, activeInput = nil, updateFn = nil }

local function pointerPosition(input)
	return Vector2.new(input.Position.X, input.Position.Y)
end

local function isPointerInput(input)
	return input.UserInputType == Enum.UserInputType.Touch
		or input.UserInputType == Enum.UserInputType.MouseButton1
end

local function buildSliderRow(def, parent)
	local row = Instance.new("Frame")
	row.Name = def.key
	row.Size = UDim2.new(1, 0, 0, 38)
	row.BackgroundTransparency = 1
	row.Parent = parent

	local lbl = makeLabel(row, def.label, 12)
	lbl.Position = UDim2.fromOffset(0, 0)
	lbl.Size = UDim2.new(1, -60, 0, 16)

	local valLbl = makeLabel(row, "", 12, Color3.fromRGB(140, 200, 255), true)
	valLbl.Position = UDim2.new(1, -70, 0, 0)
	valLbl.Size = UDim2.fromOffset(70, 16)
	valLbl.TextXAlignment = Enum.TextXAlignment.Right

	local track = Instance.new("Frame")
	track.Name = "Track"
	track.Position = UDim2.fromOffset(0, 20)
	track.Size = UDim2.new(1, 0, 0, 22)
	track.BackgroundTransparency = 1
	track.Active = true
	track.Parent = row

	local bar = Instance.new("Frame")
	bar.AnchorPoint = Vector2.new(0, 0.5)
	bar.Position = UDim2.new(0, 0, 0.5, 0)
	bar.Size = UDim2.new(1, 0, 0, 8)
	bar.BackgroundColor3 = Color3.fromRGB(42, 47, 60)
	bar.BorderSizePixel = 0
	bar.Parent = track
	corner(bar, 1)

	local fill = Instance.new("Frame")
	fill.AnchorPoint = Vector2.new(0, 0.5)
	fill.Position = UDim2.new(0, 0, 0.5, 0)
	fill.Size = UDim2.fromScale(0.5, 1)
	fill.BackgroundColor3 = Color3.fromRGB(72, 150, 245)
	fill.BorderSizePixel = 0
	fill.Parent = bar
	corner(fill, 1)

	local knob = Instance.new("Frame")
	knob.AnchorPoint = Vector2.new(0.5, 0.5)
	knob.Position = UDim2.new(0.5, 0, 0.5, 0)
	knob.Size = UDim2.fromOffset(18, 18)
	knob.BackgroundColor3 = Color3.fromRGB(240, 243, 250)
	knob.BorderSizePixel = 0
	knob.Parent = track
	corner(knob, 1)

	local function setVisual(v)
		local pct = (v - def.min) / (def.max - def.min)
		fill.Size = UDim2.fromScale(math.clamp(pct, 0, 1), 1)
		knob.Position = UDim2.new(math.clamp(pct, 0, 1), 0, 0.5, 0)
		valLbl.Text = def.format and def.format(v) or tostring(v)
	end

	local function valueFromX(x)
		local pos = track.AbsolutePosition
		local width = math.max(1, track.AbsoluteSize.X)
		local pct = math.clamp((x - pos.X) / width, 0, 1)
		local raw = def.min + pct * (def.max - def.min)
		return sanitizeValue(def, raw)
	end

	track.InputBegan:Connect(safe(function(input)
		if not isPointerInput(input) then return end
		sliderDrag.activeTrack = track
		sliderDrag.activeInput = input
		sliderDrag.updateFn = setVisual
		local v = valueFromX(input.Position.X)
		state.setConfig(def.key, v)
	end))

	state.featureControls[def.key] = function(v)
		setVisual(v)
	end
	return row
end

local function buildToggleRow(def, parent)
	local row = Instance.new("Frame")
	row.Name = def.key
	row.Size = UDim2.new(1, 0, 0, 27)
	row.BackgroundTransparency = 1
	row.Parent = parent

	local lbl = makeLabel(row, def.label, 12)
	lbl.Position = UDim2.fromOffset(0, 0)
	lbl.Size = UDim2.new(1, -86, 1, 0)

	local btn = makeButton(row, "OFF")
	btn.AnchorPoint = Vector2.new(1, 0.5)
	btn.Position = UDim2.new(1, 0, 0.5, 0)
	btn.Size = UDim2.fromOffset(80, 23)

	local function setVisual(v)
		local on = v == true
		btn.Text = def.format and def.format(v) or (on and "ON" or "OFF")
		if def.kind == "toggle" then
			btn.BackgroundColor3 = on and Color3.fromRGB(38, 166, 91) or Color3.fromRGB(46, 52, 66)
		else
			btn.BackgroundColor3 = Color3.fromRGB(56, 107, 212)
		end
	end

	btn.Activated:Connect(safe(function()
		local cur = config[def.key]
		if def.kind == "toggle" then
			state.setConfig(def.key, not cur)
		else
			local values = def.values
			local idx = 1
			for i, v in ipairs(values) do
				if v == cur then idx = i break end
			end
			state.setConfig(def.key, values[(idx % #values) + 1])
		end
	end))

	state.featureControls[def.key] = setVisual
	return row
end

for order, def in ipairs(FEATURES) do
	local row
	if def.kind == "slider" then
		row = buildSliderRow(def, featureScroll)
	else
		row = buildToggleRow(def, featureScroll)
	end
	row.LayoutOrder = order
end

-- ---------- config mutation + UI refresh ----------
local function refreshToggleButtons()
	local on = config.enabled == true
	aimBtn.Text = on and "AIM ON" or "AIM OFF"
	aimBtn.TextSize = 12
	aimBtn.BackgroundColor3 = on and Color3.fromRGB(38, 166, 91) or Color3.fromRGB(45, 48, 56)
	panelEnableBtn.Text = on and "ON" or "OFF"
	panelEnableBtn.BackgroundColor3 = on and Color3.fromRGB(38, 166, 91) or Color3.fromRGB(46, 52, 66)
end

local function refreshFeature(key)
	local def = featureByKey[key]
	local ctrl = state.featureControls[key]
	if def and ctrl then
		ctrl(config[key])
	end
end

function state.setConfig(key, value)
	if key == "enabled" then
		config.enabled = value == true
		refreshToggleButtons()
		state.lastStatus = nil
		scheduleSave()
		return
	end
	local def = featureByKey[key]
	if not def then return end
	local clean = sanitizeValue(def, value)
	if clean == nil then return end
	config[key] = clean
	refreshFeature(key)
	if key == "fovRadius" or key == "showCircle" then
		applyCircle()
	end
	scheduleSave()
end

function state.toggleEnabled(force)
	if force ~= nil then
		state.setConfig("enabled", force == true)
	else
		state.setConfig("enabled", not config.enabled)
	end
end

-- ---------- draggable helper (touch + mouse) ----------
local function makeDraggable(handle, target, onTap, clampToScreen)
	local drag = { active = nil, startInput = Vector2.zero, startAbs = Vector2.zero, moved = false }
	local threshold = 8

	track(handle.InputBegan:Connect(safe(function(input)
		if not isPointerInput(input) then return end
		drag.active = input
		drag.moved = false
		drag.startInput = pointerPosition(input)
		drag.startAbs = target.AbsolutePosition
	end)))

	track(UserInputService.InputChanged:Connect(safe(function(input)
		if not drag.active then return end
		if drag.active.UserInputType == Enum.UserInputType.Touch then
			if input ~= drag.active then return end
		else
			if not UserInputService:IsMouseButtonPressed(Enum.UserInputType.MouseButton1) then return end
		end
		local pos = pointerPosition(input)
		local delta = pos - drag.startInput
		if math.abs(delta.X) > threshold or math.abs(delta.Y) > threshold then
			drag.moved = true
		end
		if drag.moved then
			local newX = drag.startAbs.X + delta.X
			local newY = drag.startAbs.Y + delta.Y
			if clampToScreen then
				local vp = workspace.CurrentCamera and workspace.CurrentCamera.ViewportSize or Vector2.new(1280, 720)
				local sz = target.AbsoluteSize
				newX = math.clamp(newX, 0, math.max(0, vp.X - sz.X))
				newY = math.clamp(newY, 0, math.max(0, vp.Y - sz.Y))
			end
			local sz = target.AbsoluteSize
			local ap = target.AnchorPoint
			target.Position = UDim2.fromOffset(
				newX + ap.X * sz.X,
				newY + ap.Y * sz.Y
			)
		end
	end)))

	track(UserInputService.InputEnded:Connect(safe(function(input)
		if not drag.active then return end
		local match
		if drag.active.UserInputType == Enum.UserInputType.Touch then
			match = input == drag.active
		else
			match = input.UserInputType == Enum.UserInputType.MouseButton1
		end
		if not match then return end
		local wasDrag = drag.moved
		drag.active = nil
		if not wasDrag and onTap then
			onTap()
		end
	end)))
end

makeDraggable(aimBtn, aimBtn, function()
	state.toggleEnabled()
end)

makeDraggable(cfgBtn, cfgBtn, function()
	panel.Visible = not panel.Visible
	cfgBtn.BackgroundColor3 = panel.Visible and Color3.fromRGB(56, 107, 212) or Color3.fromRGB(46, 52, 66)
end)

makeDraggable(header, panel, nil, true)

panelEnableBtn.Activated:Connect(safe(function()
	state.toggleEnabled()
end))

closeBtn.Activated:Connect(safe(function()
	panel.Visible = false
	cfgBtn.BackgroundColor3 = Color3.fromRGB(46, 52, 66)
end))

-- shared slider input handling
track(UserInputService.InputChanged:Connect(safe(function(input)
	if not sliderDrag.activeTrack then return end
	if sliderDrag.activeInput and sliderDrag.activeInput.UserInputType == Enum.UserInputType.Touch then
		if input ~= sliderDrag.activeInput then return end
	else
		if not UserInputService:IsMouseButtonPressed(Enum.UserInputType.MouseButton1) then return end
	end
	local key = sliderDrag.activeTrack.Parent.Name
	local def = featureByKey[key]
	if not def then return end
	local pos = sliderDrag.activeTrack.AbsolutePosition
	local width = math.max(1, sliderDrag.activeTrack.AbsoluteSize.X)
	local pct = math.clamp((input.Position.X - pos.X) / width, 0, 1)
	local raw = def.min + pct * (def.max - def.min)
	state.setConfig(key, raw)
end)))

track(UserInputService.InputEnded:Connect(safe(function(input)
	if not sliderDrag.activeTrack then return end
	if input == sliderDrag.activeInput or input.UserInputType == Enum.UserInputType.MouseButton1 then
		sliderDrag.activeTrack = nil
		sliderDrag.activeInput = nil
		sliderDrag.updateFn = nil
	end
end)))

-- ---------- aimbot logic ----------
local HEAD_NAMES = { "HitboxHead", "PhysicalHitboxHead", "Head" }
local BODY_NAMES = { "HitboxBody", "UpperTorso", "Torso", "HumanoidRootPart" }

local function findFirstPart(character, names)
	for _, name in ipairs(names) do
		local part = character:FindFirstChild(name)
		if part and part:IsA("BasePart") then
			return part
		end
	end
	return nil
end

local function getAimPosition(character)
	local names = config.aimPart == "Body" and BODY_NAMES or HEAD_NAMES
	local part = findFirstPart(character, names)
	if not part then
		part = findFirstPart(character, HEAD_NAMES) or findFirstPart(character, BODY_NAMES)
	end
	if not part then return nil end
	return part.Position, part
end

local function getCharacter(pl)
	local char = pl.Character
	if char and char.Parent then return char end
	local wsChar = workspace:FindFirstChild(pl.Name)
	if wsChar and wsChar:IsA("Model") then return wsChar end
	return char
end

local function getTeamId(pl)
	if pl.Team ~= nil then return pl.Team end
	local ok, attr = pcall(function() return pl:GetAttribute("Team") or pl:GetAttribute("team") end)
	if ok and attr ~= nil then return attr end
	return nil
end

local function isSameTeam(a, b)
	local ta, tb = getTeamId(a), getTeamId(b)
	return ta ~= nil and tb ~= nil and ta == tb
end

local function hasLineOfSight(camPos, targetPos, targetChar, localChar)
	local params = RaycastParams.new()
	params.FilterType = Enum.RaycastFilterType.Exclude
	local ignore = {}
	if localChar then table.insert(ignore, localChar) end
	if targetChar then table.insert(ignore, targetChar) end
	params.FilterDescendantsInstances = ignore
	params.IgnoreWater = true
	local result = workspace:Raycast(camPos, targetPos - camPos, params)
	return result == nil
end

local function findBestTarget(cam)
	local vp = cam.ViewportSize
	local center = vp * 0.5
	local camPos = cam.CFrame.Position
	local localChar = getCharacter(player)

	local bestChar, bestPos, bestDist, bestPlayer = nil, nil, math.huge, nil

	for _, pl in ipairs(Players:GetPlayers()) do
		if pl ~= player then
			local char = getCharacter(pl)
			if char and char ~= localChar then
				local hum = char:FindFirstChildOfClass("Humanoid")
				local valid = hum ~= nil and hum.Health > 0
				if valid and config.teamCheck and isSameTeam(player, pl) then
					valid = false
				end
				if valid then
					local aimPos = getAimPosition(char)
					if aimPos then
						local dist3d = (aimPos - camPos).Magnitude
						if dist3d <= config.maxDistance then
							local screenPos, onScreen = cam:WorldToViewportPoint(aimPos)
							if onScreen and screenPos.Z > 0 then
								local screenVec = Vector2.new(screenPos.X, screenPos.Y)
								local dist2d = (screenVec - center).Magnitude
								if dist2d <= config.fovRadius and dist2d < bestDist then
									local visible = true
									if config.wallCheck then
										visible = hasLineOfSight(camPos, aimPos, char, localChar)
									end
									if visible then
										bestChar, bestPos, bestDist, bestPlayer = char, aimPos, dist2d, pl
									end
								end
							end
						end
					end
				end
			end
		end
	end

	return bestPlayer, bestChar, bestPos, bestDist
end

local function applyAim(cam, targetPos, dt)
	local origin = cam.CFrame.Position
	local toTarget = targetPos - origin
	if toTarget.Magnitude < 0.01 then return end
	local desired = toTarget.Unit
	local current = cam.CFrame.LookVector
	local speed = math.clamp(config.aimSpeed / 100, 0.01, 1)
	local alpha = 1 - (1 - speed) ^ (dt * 60)
	local newLook = current:Lerp(desired, alpha)
	if newLook.Magnitude < 1e-4 then
		newLook = desired
	else
		newLook = newLook.Unit
	end
	-- Keep camera position, rotate view toward target (no roll).
	if math.abs(newLook.Y) > 0.999 then
		cam.CFrame = CFrame.lookAt(origin, origin + newLook, Vector3.zAxis)
	else
		cam.CFrame = CFrame.lookAt(origin, origin + newLook, Vector3.yAxis)
	end
end

local lastFrame = os.clock()

local function onRender()
	if not state.alive then return end
	local cam = workspace.CurrentCamera
	if not cam then return end

	local now = os.clock()
	local dt = math.clamp(now - lastFrame, 0, 0.1)
	lastFrame = now

	local targetPlayer, targetChar, targetPos, targetDist = nil, nil, nil, nil

	if config.enabled then
		targetPlayer, targetChar, targetPos, targetDist = findBestTarget(cam)
		if targetPos then
			applyAim(cam, targetPos, dt)
		end
	end

	state.target = targetChar
	state.targetPlayer = targetPlayer
	state.targetDist = targetDist

	-- circle color feedback
	local mode
	if not config.enabled then
		mode = "off"
	elseif targetPlayer then
		mode = "locked"
	else
		mode = "idle"
	end
	if mode ~= state.lastCircleMode then
		state.lastCircleMode = mode
		if mode == "locked" then
			circleStroke.Color = Color3.fromRGB(255, 85, 85)
			circleStroke.Transparency = 0.1
		elseif mode == "idle" then
			circleStroke.Color = Color3.fromRGB(80, 225, 150)
			circleStroke.Transparency = 0.15
		else
			circleStroke.Color = Color3.fromRGB(200, 205, 215)
			circleStroke.Transparency = 0.45
		end
	end

	-- status text (throttled)
	if now - state.lastStatusAt >= 0.1 then
		state.lastStatusAt = now
		local text
		if not config.enabled then
			text = "Status: OFF"
		elseif targetPlayer then
			local vp = cam.ViewportSize
			local px = targetDist and math.floor(targetDist) or 0
			text = string.format("Target: %s  (%d px, %.0f%% speed)", targetPlayer.Name, px, config.aimSpeed)
		else
			text = "Target: none inside circle"
		end
		if text ~= state.lastStatus then
			state.lastStatus = text
			statusLbl.Text = text
		end
	end
end

RunService:BindToRenderStep("__InfiniteyAimCircle", Enum.RenderPriority.Last.Value, safe(onRender))

-- ---------- keyboard shortcuts ----------
track(UserInputService.InputBegan:Connect(safe(function(input, gameProcessed)
	if gameProcessed then return end
	if input.KeyCode == Enum.KeyCode.Z then
		state.toggleEnabled()
	elseif input.KeyCode == Enum.KeyCode.H then
		panel.Visible = not panel.Visible
		cfgBtn.BackgroundColor3 = panel.Visible and Color3.fromRGB(56, 107, 212) or Color3.fromRGB(46, 52, 66)
	end
end)))

-- ---------- logging + lifecycle ----------
track(LogService.MessageOut:Connect(function(message, messageType)
	if messageType == Enum.MessageType.MessageError then
		local msg = tostring(message)
		if string.find(msg, "aimcircle", 1, true) then
			warn("[aimcircle] " .. msg)
		end
	end
end))

function state.destroy()
	state.alive = false
	pcall(function()
		RunService:UnbindFromRenderStep("__InfiniteyAimCircle")
	end)
	for _, c in ipairs(state.conns) do
		pcall(function() c:Disconnect() end)
	end
	table.clear(state.conns)
	pcall(function() gui:Destroy() end)
end

env[STATE_KEY] = state

-- initial UI sync
applyCircle()
refreshToggleButtons()
for key in pairs(featureByKey) do
	refreshFeature(key)
end

print("[aimcircle] " .. VERSION .. " ready — UI buttons: AIM / CFG")
return VERSION .. " loaded"
