-- aimcircle.lua — Adjustable FOV circle + aimbot with a dedicated mobile UI
--
-- Features:
--   * FOV circle centered on screen, adjustable radius
--   * Aimbot locks camera at nearest target inside the circle (smooth, adjustable speed)
--   * Dedicated mobile menu: tabbed (Aimbot / Target / Visuals), large touch controls
--   * Single draggable floating toggle pill to show/hide the menu (with live status dot)
--   * Config persists to aimcircle_config.json
--
-- Future improvements:
--   * Add a new control by appending an entry to FEATURES and placing its row with a
--     page builder (makeSliderRow / makeSwitchRow / makeSegmentedRow).
--   * Read/write settings at runtime through env.__infinitey_aimcircle.config
--     or env.__infinitey_aimcircle.setConfig(key, value).
--   * open/close the menu from other scripts with env.__infinitey_aimcircle.openMenu(true).

local Players = game:GetService("Players")
local RunService = game:GetService("RunService")
local UserInputService = game:GetService("UserInputService")
local HttpService = game:GetService("HttpService")
local LogService = game:GetService("LogService")

local player = Players.LocalPlayer
local env = (typeof(getgenv) == "function" and getgenv()) or _G
local STATE_KEY = "__infinitey_aimcircle"
local CONFIG_FILE = "aimcircle_config.json"
local VERSION = "aimcircle v2"

-- ---------- replace a previous instance (hot-swap safe) ----------
local prev = env[STATE_KEY]
local wasEnabled = type(prev) == "table" and type(prev.config) == "table" and prev.config.enabled == true
if type(prev) == "table" and type(prev.destroy) == "function" then
	pcall(prev.destroy)
end

-- ---------- config ----------
local FEATURES = {
	{ key = "snapMode", label = "Snap Lock", kind = "toggle", default = true,
		format = function(v) return v and "ON" or "OFF" end },
	{ key = "stickyTarget", label = "Sticky Target", kind = "toggle", default = true,
		format = function(v) return v and "ON" or "OFF" end },
	{ key = "fovRadius", label = "FOV Radius", kind = "slider", default = 120, min = 20, max = 360, step = 1,
		format = function(v) return tostring(math.round(v)) .. " px" end },
	{ key = "aimSpeed", label = "Aim Speed", kind = "slider", default = 35, min = 1, max = 100, step = 1,
		format = function(v) return tostring(math.round(v)) .. "%" end },
	{ key = "deadzone", label = "Deadzone", kind = "slider", default = 3, min = 0, max = 15, step = 1,
		format = function(v) return tostring(math.round(v)) .. " px" end },
	{ key = "lockGraceTime", label = "Lock Grace", kind = "slider", default = 0.25, min = 0, max = 0.6, step = 0.05,
		format = function(v) return string.format("%.2fs", v) end },
	{ key = "prediction", label = "Prediction", kind = "slider", default = 0, min = 0, max = 100, step = 5,
		format = function(v) return tostring(math.round(v)) .. "%" end },
	{ key = "maxDistance", label = "Max Distance", kind = "slider", default = 500, min = 50, max = 1000, step = 10,
		format = function(v) return tostring(math.round(v)) .. " studs" end },
	{ key = "aimPart", label = "Target Bone", kind = "cycle", default = "Head", values = { "Head", "Body" },
		format = function(v) return string.upper(tostring(v)) end },
	{ key = "teamCheck", label = "Team Check", kind = "toggle", default = true,
		format = function(v) return v and "ON" or "OFF" end },
	{ key = "wallCheck", label = "Wall Check", kind = "toggle", default = false,
		format = function(v) return v and "ON" or "OFF" end },
	{ key = "showCircle", label = "FOV Circle", kind = "toggle", default = true,
		format = function(v) return v and "ON" or "OFF" end },
	{ key = "playerXRay", label = "Player X-Ray", kind = "toggle", default = false,
		format = function(v) return v and "ON" or "OFF" end },
	{ key = "espBoxes", label = "ESP Boxes", kind = "toggle", default = false,
		format = function(v) return v and "ON" or "OFF" end },
	{ key = "espNames", label = "ESP Names", kind = "toggle", default = false,
		format = function(v) return v and "ON" or "OFF" end },
	{ key = "espHealth", label = "ESP Health", kind = "toggle", default = false,
		format = function(v) return v and "ON" or "OFF" end },
	{ key = "espTracers", label = "ESP Tracers", kind = "toggle", default = false,
		format = function(v) return v and "ON" or "OFF" end },
}

local DEFAULTS = { enabled = false }
local featureByKey = {
	enabled = { key = "enabled", label = "Aimbot", kind = "toggle", default = false,
		format = function(v) return v and "ON" or "OFF" end },
}
for _, f in ipairs(FEATURES) do
	DEFAULTS[f.key] = f.default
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
				end
			end
		end
	end
	return cfg
end

local config = loadConfig()
-- Preserve the previous instance's live settings across a hot-swap.
if type(prev) == "table" and type(prev.config) == "table" then
	for key, def in pairs(featureByKey) do
		local v = sanitizeValue(def, prev.config[key])
		if v ~= nil then config[key] = v end
	end
	config.enabled = prev.config.enabled == true
end
if wasEnabled then config.enabled = true end

local saveScheduled = false
local function saveConfig()
	saveScheduled = false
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

-- ---------- shared state + helpers ----------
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
	activeTab = "Aimbot",
	menuOpen = false,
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

local function makeTextButton(parent, text)
	local btn = Instance.new("TextButton")
	btn.AutoButtonColor = false
	btn.BackgroundColor3 = Color3.fromRGB(46, 52, 66)
	btn.Font = Enum.Font.GothamBold
	btn.TextSize = 11
	btn.TextColor3 = Color3.fromRGB(240, 243, 250)
	btn.Text = text or ""
	btn.Parent = parent
	return btn
end

local function makeCard(parent, height)
	local card = Instance.new("Frame")
	card.Size = UDim2.new(1, 0, 0, height)
	card.BackgroundColor3 = Color3.fromRGB(28, 32, 41)
	card.BorderSizePixel = 0
	card.Parent = parent
	corner(card, 0.16)
	return card
end

local function styleToggleButton(btn, on)
	btn.Text = on and "ON" or "OFF"
	btn.BackgroundColor3 = on and Color3.fromRGB(38, 166, 91) or Color3.fromRGB(52, 57, 72)
	btn.TextColor3 = Color3.fromRGB(245, 248, 255)
end

local function pointerPosition(input)
	return Vector2.new(input.Position.X, input.Position.Y)
end

local function isPointerInput(input)
	return input.UserInputType == Enum.UserInputType.Touch
		or input.UserInputType == Enum.UserInputType.MouseButton1
end

-- ---------- build UI ----------
local COLORS = {
	bg = Color3.fromRGB(18, 20, 26),
	header = Color3.fromRGB(24, 27, 35),
	card = Color3.fromRGB(28, 32, 41),
	text = Color3.fromRGB(235, 238, 245),
	muted = Color3.fromRGB(148, 158, 176),
	accent = Color3.fromRGB(86, 180, 255),
	tabActive = Color3.fromRGB(56, 107, 212),
	tabIdle = Color3.fromRGB(31, 35, 45),
	green = Color3.fromRGB(56, 190, 120),
	red = Color3.fromRGB(255, 88, 88),
}

local gui = Instance.new("ScreenGui")
gui.Name = "InfiniteyAimCircleUI"
gui.ResetOnSpawn = false
gui.IgnoreGuiInset = true
gui.DisplayOrder = 999
gui.ZIndexBehavior = Enum.ZIndexBehavior.Sibling
gui.Parent = getGuiParent()

-- ---------- FOV circle ----------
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
local circleStroke = stroke(circle, Color3.fromRGB(200, 205, 215), 0.45, 2)

local function applyCircle()
	circle.Size = UDim2.fromOffset(config.fovRadius * 2, config.fovRadius * 2)
	circle.Visible = config.showCircle
end

-- ---------- single floating toggle pill (show/hide UI) ----------
local menuBtn = makeTextButton(gui, "AIM")
menuBtn.Name = "MenuToggle"
menuBtn.Size = UDim2.fromOffset(74, 38)
menuBtn.Position = UDim2.fromOffset(14, 110)
menuBtn.BackgroundColor3 = Color3.fromRGB(26, 30, 40)
menuBtn.TextSize = 13
menuBtn.TextXAlignment = Enum.TextXAlignment.Right
menuBtn.ZIndex = 20
menuBtn.Active = true
corner(menuBtn, 0.5)
local menuBtnStroke = stroke(menuBtn, Color3.fromRGB(59, 130, 246), 0.35, 1.5)
local menuBtnPad = Instance.new("UIPadding", menuBtn)
menuBtnPad.PaddingRight = UDim.new(0, 14)

local menuBtnDot = Instance.new("Frame")
menuBtnDot.Name = "StatusDot"
menuBtnDot.AnchorPoint = Vector2.new(0, 0.5)
menuBtnDot.Position = UDim2.new(0, 12, 0.5, 0)
menuBtnDot.Size = UDim2.fromOffset(9, 9)
menuBtnDot.BackgroundColor3 = Color3.fromRGB(150, 155, 165)
menuBtnDot.BorderSizePixel = 0
menuBtnDot.ZIndex = 21
menuBtnDot.Parent = menuBtn
corner(menuBtnDot, 1)

-- ---------- dedicated mobile menu ----------
local function computeMenuSize(vp)
	return math.clamp(vp.X - 24, 286, 380), math.clamp(vp.Y - 24, 260, 330)
end

local screenVp = workspace.CurrentCamera and workspace.CurrentCamera.ViewportSize or Vector2.new(1280, 720)
local MENU_W, MENU_H = computeMenuSize(screenVp)

local panel = Instance.new("Frame")
panel.Name = "AimbotMenu"
panel.AnchorPoint = Vector2.new(0.5, 0.5)
panel.Position = UDim2.fromScale(0.5, 0.5)
panel.Size = UDim2.fromOffset(MENU_W, MENU_H)
panel.BackgroundColor3 = COLORS.bg
panel.BackgroundTransparency = 0.02
panel.BorderSizePixel = 0
panel.Active = true
panel.Visible = false
panel.ClipsDescendants = true
panel.ZIndex = 15
panel.Parent = gui
corner(panel, 0.06)
stroke(panel, Color3.fromRGB(52, 60, 78), 0.2, 1.4)

-- header (42px tall for easy mobile drag & tap)
local header = Instance.new("Frame")
header.Name = "Header"
header.Size = UDim2.new(1, 0, 0, 42)
header.BackgroundColor3 = COLORS.header
header.BorderSizePixel = 0
header.Active = true
header.Parent = panel

local accentBar = Instance.new("Frame")
accentBar.Size = UDim2.fromOffset(4, 20)
accentBar.Position = UDim2.fromOffset(12, 11)
accentBar.BackgroundColor3 = COLORS.green
accentBar.BorderSizePixel = 0
accentBar.Parent = header
corner(accentBar, 1)

local title = makeLabel(header, "AIMBOT", 15, COLORS.text, true)
title.Position = UDim2.fromOffset(24, 0)
title.Size = UDim2.new(1, -150, 1, 0)

local masterBtn = makeTextButton(header, "OFF")
masterBtn.Name = "MasterToggle"
masterBtn.AnchorPoint = Vector2.new(1, 0.5)
masterBtn.Position = UDim2.new(1, -50, 0.5, 0)
masterBtn.Size = UDim2.fromOffset(64, 30)
masterBtn.TextSize = 12
corner(masterBtn, 0.45)

local closeBtn = makeTextButton(header, "X")
closeBtn.Name = "Close"
closeBtn.AnchorPoint = Vector2.new(1, 0.5)
closeBtn.Position = UDim2.new(1, -10, 0.5, 0)
closeBtn.Size = UDim2.fromOffset(32, 30)
closeBtn.BackgroundColor3 = Color3.fromRGB(44, 48, 60)
closeBtn.TextSize = 13
corner(closeBtn, 0.35)

-- tabs (34px tall)
local tabBar = Instance.new("Frame")
tabBar.Name = "Tabs"
tabBar.Position = UDim2.fromOffset(10, 48)
tabBar.Size = UDim2.new(1, -20, 0, 34)
tabBar.BackgroundColor3 = Color3.fromRGB(24, 28, 37)
tabBar.BorderSizePixel = 0
tabBar.Parent = panel
corner(tabBar, 0.32)
local tabPad = Instance.new("UIPadding", tabBar)
tabPad.PaddingLeft = UDim.new(0, 3)
tabPad.PaddingRight = UDim.new(0, 3)
tabPad.PaddingTop = UDim.new(0, 3)
tabPad.PaddingBottom = UDim.new(0, 3)

local tabLayout = Instance.new("UIListLayout")
tabLayout.FillDirection = Enum.FillDirection.Horizontal
tabLayout.Padding = UDim.new(0, 4)
tabLayout.Parent = tabBar

local pages = {}
local tabButtons = {}

-- content (stretches cleanly between tabs and footer)
local content = Instance.new("Frame")
content.Name = "Content"
content.Position = UDim2.fromOffset(10, 88)
content.Size = UDim2.new(1, -20, 1, -124)
content.BackgroundTransparency = 1
content.Parent = panel

-- footer (anchored to bottom)
local footer = Instance.new("Frame")
footer.Name = "Footer"
footer.Position = UDim2.new(0, 0, 1, -32)
footer.Size = UDim2.new(1, 0, 0, 32)
footer.BackgroundColor3 = COLORS.header
footer.BorderSizePixel = 0
footer.Parent = panel

local footerLine = Instance.new("Frame")
footerLine.Name = "FooterLine"
footerLine.Size = UDim2.new(1, 0, 0, 1)
footerLine.BackgroundColor3 = Color3.fromRGB(42, 46, 58)
footerLine.BorderSizePixel = 0
footerLine.Parent = footer

local statusDot = Instance.new("Frame")
statusDot.Name = "StatusDot"
statusDot.AnchorPoint = Vector2.new(0.5, 0.5)
statusDot.Position = UDim2.new(0, 16, 0.5, 0)
statusDot.Size = UDim2.fromOffset(8, 8)
statusDot.BackgroundColor3 = Color3.fromRGB(150, 155, 165)
statusDot.BorderSizePixel = 0
statusDot.Parent = footer
corner(statusDot, 1)

local statusLbl = makeLabel(footer, "Aimbot OFF — toggle ON above", 11, COLORS.muted, false)
statusLbl.Name = "Status"
statusLbl.Position = UDim2.new(0, 28, 0, 0)
statusLbl.Size = UDim2.new(1, -74, 1, 0)
statusLbl.TextTruncate = Enum.TextTruncate.AtEnd

local versionLbl = makeLabel(footer, "v2", 10, Color3.fromRGB(100, 108, 124), false)
versionLbl.Position = UDim2.new(1, -42, 0, 0)
versionLbl.Size = UDim2.new(0, 34, 1, 0)
versionLbl.TextXAlignment = Enum.TextXAlignment.Right

local function selectTab(name)
	if not pages[name] then return end
	state.activeTab = name
	for n, page in pairs(pages) do
		page.Visible = (n == name)
	end
	for n, btn in pairs(tabButtons) do
		local active = (n == name)
		btn.BackgroundColor3 = active and COLORS.tabActive or COLORS.tabIdle
		btn.TextColor3 = active and Color3.fromRGB(255, 255, 255) or Color3.fromRGB(158, 168, 186)
	end
end

for _, name in ipairs({ "Aimbot", "Target", "Visuals" }) do
	local page = Instance.new("ScrollingFrame")
	page.Name = name .. "Page"
	page.Size = UDim2.fromScale(1, 1)
	page.BackgroundTransparency = 1
	page.BorderSizePixel = 0
	page.ScrollBarThickness = 3
	page.ScrollBarImageColor3 = Color3.fromRGB(70, 78, 96)
	page.CanvasSize = UDim2.new(0, 0, 0, 0)
	page.AutomaticCanvasSize = Enum.AutomaticSize.Y
	page.Visible = false
	page.Parent = content

	local pageLayout = Instance.new("UIListLayout")
	pageLayout.FillDirection = Enum.FillDirection.Vertical
	pageLayout.Padding = UDim.new(0, 8)
	pageLayout.SortOrder = Enum.SortOrder.LayoutOrder
	pageLayout.Parent = page

	local pagePad = Instance.new("UIPadding")
	pagePad.PaddingLeft = UDim.new(0, 4)
	pagePad.PaddingRight = UDim.new(0, 4)
	pagePad.PaddingTop = UDim.new(0, 4)
	pagePad.PaddingBottom = UDim.new(0, 10)
	pagePad.Parent = page
	pages[name] = page

	local tab = makeTextButton(tabBar, name)
	tab.Size = UDim2.new(1 / 3, -2, 1, 0)
	tab.BackgroundColor3 = COLORS.tabIdle
	tab.TextColor3 = Color3.fromRGB(158, 168, 186)
	tab.TextSize = 11
	corner(tab, 0.4)
	tab.Activated:Connect(safe(function()
		selectTab(name)
	end))
	tabButtons[name] = tab
end

-- ---------- mobile-friendly row builders ----------
local sliderDrag = { activeTrack = nil, activeInput = nil, startX = 0, startY = 0, engaged = false }
local SLIDER_DRAG_THRESHOLD = 6

local function makeSliderRow(parent, key)
	local def = featureByKey[key]
	local card = makeCard(parent, 54)
	card.Name = key

	local lbl = makeLabel(card, def.label, 12, COLORS.text, true)
	lbl.Position = UDim2.fromOffset(10, 5)
	lbl.Size = UDim2.new(1, -100, 0, 16)

	local valLbl = makeLabel(card, "", 12, COLORS.accent, true)
	valLbl.AnchorPoint = Vector2.new(1, 0)
	valLbl.Position = UDim2.new(1, -10, 0, 5)
	valLbl.Size = UDim2.fromOffset(88, 16)
	valLbl.TextXAlignment = Enum.TextXAlignment.Right

	local minusBtn = makeTextButton(card, "-")
	minusBtn.Position = UDim2.fromOffset(8, 25)
	minusBtn.Size = UDim2.fromOffset(24, 24)
	minusBtn.TextSize = 14
	minusBtn.BackgroundColor3 = Color3.fromRGB(38, 42, 54)
	corner(minusBtn, 0.35)

	local plusBtn = makeTextButton(card, "+")
	plusBtn.AnchorPoint = Vector2.new(1, 0)
	plusBtn.Position = UDim2.new(1, -8, 0, 25)
	plusBtn.Size = UDim2.fromOffset(24, 24)
	plusBtn.TextSize = 14
	plusBtn.BackgroundColor3 = Color3.fromRGB(38, 42, 54)
	corner(plusBtn, 0.35)

	local stepAmt = (def.step and def.step > 0) and def.step or 1
	minusBtn.Activated:Connect(safe(function()
		state.setConfig(key, (config[key] or def.default) - stepAmt)
	end))
	plusBtn.Activated:Connect(safe(function()
		state.setConfig(key, (config[key] or def.default) + stepAmt)
	end))

	local track = Instance.new("Frame")
	track.Name = "Track"
	track.Position = UDim2.fromOffset(40, 25)
	track.Size = UDim2.new(1, -80, 0, 24)
	track.BackgroundTransparency = 1
	track.Active = true
	track.Parent = card

	local bar = Instance.new("Frame")
	bar.AnchorPoint = Vector2.new(0, 0.5)
	bar.Position = UDim2.new(0, 0, 0.5, 0)
	bar.Size = UDim2.new(1, 0, 0, 8)
	bar.BackgroundColor3 = Color3.fromRGB(44, 49, 62)
	bar.BorderSizePixel = 0
	bar.Parent = track
	corner(bar, 1)

	local fill = Instance.new("Frame")
	fill.AnchorPoint = Vector2.new(0, 0.5)
	fill.Position = UDim2.new(0, 0, 0.5, 0)
	fill.Size = UDim2.fromScale(0.5, 1)
	fill.BackgroundColor3 = COLORS.green
	fill.BorderSizePixel = 0
	fill.Parent = bar
	corner(fill, 1)

	local knob = Instance.new("Frame")
	knob.AnchorPoint = Vector2.new(0.5, 0.5)
	knob.Position = UDim2.new(0.5, 0, 0.5, 0)
	knob.Size = UDim2.fromOffset(20, 20)
	knob.BackgroundColor3 = Color3.fromRGB(240, 243, 250)
	knob.BorderSizePixel = 0
	knob.Parent = track
	corner(knob, 1)

	local function setVisual(v)
		local pct = math.clamp((v - def.min) / (def.max - def.min), 0, 1)
		fill.Size = UDim2.fromScale(pct, 1)
		knob.Position = UDim2.new(pct, 0, 0.5, 0)
		valLbl.Text = def.format and def.format(v) or tostring(v)
	end

	track.InputBegan:Connect(safe(function(input)
		if not isPointerInput(input) then return end
		sliderDrag.activeTrack = track
		sliderDrag.activeInput = input
		sliderDrag.startX = input.Position.X
		sliderDrag.startY = input.Position.Y
		sliderDrag.engaged = false
	end))

	state.featureControls[key] = setVisual
	return card
end

local function makeSwitchRow(parent, key, desc, height)
	local card = makeCard(parent, height or 44)
	card.Name = key

	local lbl = makeLabel(card, featureByKey[key].label, 12, COLORS.text, true)
	lbl.Position = UDim2.fromOffset(10, 5)
	lbl.Size = UDim2.new(1, -84, 0, 16)

	if desc then
		local sub = makeLabel(card, desc, 10, COLORS.muted, false)
		sub.Position = UDim2.fromOffset(10, 22)
		sub.Size = UDim2.new(1, -84, 0, 14)
	end

	local btn = makeTextButton(card, "OFF")
	btn.AnchorPoint = Vector2.new(1, 0.5)
	btn.Position = UDim2.new(1, -10, 0.5, 0)
	btn.Size = UDim2.fromOffset(54, 26)
	corner(btn, 1)

	btn.Activated:Connect(safe(function()
		if key == "enabled" then
			state.toggleEnabled()
		else
			state.setConfig(key, not config[key])
		end
	end))

	state.featureControls[key] = function(v)
		styleToggleButton(btn, v == true)
	end
	return card
end

local function makeSegmentedRow(parent, key)
	local def = featureByKey[key]
	local card = makeCard(parent, 42)
	card.Name = key

	local lbl = makeLabel(card, def.label, 12, COLORS.text, true)
	lbl.Position = UDim2.fromOffset(10, 0)
	lbl.Size = UDim2.new(1, -168, 1, 0)

	local seg = Instance.new("Frame")
	seg.AnchorPoint = Vector2.new(1, 0.5)
	seg.Position = UDim2.new(1, -8, 0.5, 0)
	seg.Size = UDim2.fromOffset(148, 30)
	seg.BackgroundColor3 = Color3.fromRGB(38, 42, 54)
	seg.BorderSizePixel = 0
	seg.Parent = card
	corner(seg, 0.4)

	local segLayout = Instance.new("UIListLayout")
	segLayout.FillDirection = Enum.FillDirection.Horizontal
	segLayout.Padding = UDim.new(0, 2)
	segLayout.HorizontalAlignment = Enum.HorizontalAlignment.Center
	segLayout.VerticalAlignment = Enum.VerticalAlignment.Center
	segLayout.Parent = seg

	local buttons = {}
	local function update(v)
		for value, btn in pairs(buttons) do
			local active = (value == v)
			btn.BackgroundColor3 = active and COLORS.green or Color3.fromRGB(46, 51, 64)
			btn.TextColor3 = active and Color3.fromRGB(255, 255, 255) or Color3.fromRGB(168, 178, 196)
		end
	end

	for _, value in ipairs(def.values) do
		local btn = makeTextButton(seg, def.format(value))
		btn.Size = UDim2.fromOffset(68, 24)
		btn.TextSize = 11
		corner(btn, 0.35)
		btn.Activated:Connect(safe(function()
			state.setConfig(key, value)
		end))
		buttons[value] = btn
	end

	state.featureControls[key] = update
	return card
end

-- ---------- pages ----------
do
	local page = pages["Aimbot"]
	local r1 = makeSwitchRow(page, "enabled", "Auto-lock target inside circle", 46)
	r1.LayoutOrder = 1
	local r2 = makeSwitchRow(page, "snapMode", "Instant hard-snap (ignore speed)", 44)
	r2.LayoutOrder = 2
	local r3 = makeSliderRow(page, "aimSpeed")
	r3.LayoutOrder = 3
	local r4 = makeSliderRow(page, "deadzone")
	r4.LayoutOrder = 4
	local r5 = makeSegmentedRow(page, "aimPart")
	r5.LayoutOrder = 5
end

do
	local page = pages["Target"]
	local r1 = makeSwitchRow(page, "stickyTarget", "Stay locked onto current target", 44)
	r1.LayoutOrder = 1
	local r2 = makeSliderRow(page, "lockGraceTime")
	r2.LayoutOrder = 2
	local r3 = makeSliderRow(page, "prediction")
	r3.LayoutOrder = 3
	local r4 = makeSliderRow(page, "maxDistance")
	r4.LayoutOrder = 4
	local r5 = makeSwitchRow(page, "teamCheck", "Ignore teammates", 44)
	r5.LayoutOrder = 5
	local r6 = makeSwitchRow(page, "wallCheck", "Require line of sight", 44)
	r6.LayoutOrder = 6
end

do
	local page = pages["Visuals"]
	local r1 = makeSliderRow(page, "fovRadius")
	r1.LayoutOrder = 1
	local r2 = makeSwitchRow(page, "showCircle", "Draw radius on screen", 44)
	r2.LayoutOrder = 2
	local r3 = makeSwitchRow(page, "playerXRay", "Highlight players through walls", 44)
	r3.LayoutOrder = 3
	local r4 = makeSwitchRow(page, "espBoxes", "2D bounding box through walls", 44)
	r4.LayoutOrder = 4
	local r5 = makeSwitchRow(page, "espNames", "Show name and distance", 44)
	r5.LayoutOrder = 5
	local r6 = makeSwitchRow(page, "espHealth", "Show health bar beside box", 44)
	r6.LayoutOrder = 6
	local r7 = makeSwitchRow(page, "espTracers", "Line from bottom to enemy", 44)
	r7.LayoutOrder = 7

	local legend = makeCard(page, 34)
	legend.Name = "Legend"
	legend.LayoutOrder = 8
	local legendLayout = Instance.new("UIListLayout")
	legendLayout.FillDirection = Enum.FillDirection.Horizontal
	legendLayout.VerticalAlignment = Enum.VerticalAlignment.Center
	legendLayout.Padding = UDim.new(0, 16)
	legendLayout.Parent = legend
	local legendPad = Instance.new("UIPadding")
	legendPad.PaddingLeft = UDim.new(0, 12)
	legendPad.Parent = legend

	local legendItems = {
		{ color = Color3.fromRGB(200, 205, 215), label = "Off" },
		{ color = COLORS.green, label = "Armed" },
		{ color = COLORS.red, label = "Locked" },
	}
	for _, item in ipairs(legendItems) do
		local entry = Instance.new("Frame")
		entry.Size = UDim2.fromOffset(80, 20)
		entry.BackgroundTransparency = 1
		entry.Parent = legend

		local dot = Instance.new("Frame")
		dot.AnchorPoint = Vector2.new(0, 0.5)
		dot.Position = UDim2.new(0, 0, 0.5, 0)
		dot.Size = UDim2.fromOffset(10, 10)
		dot.BackgroundColor3 = item.color
		dot.BorderSizePixel = 0
		dot.Parent = entry
		corner(dot, 1)

		local lbl = makeLabel(entry, item.label, 11, COLORS.muted, false)
		lbl.Position = UDim2.fromOffset(16, 0)
		lbl.Size = UDim2.new(1, -16, 1, 0)
	end
end

selectTab("Aimbot")

-- ---------- config mutation + UI refresh ----------
local function refreshFeature(key)
	local def = featureByKey[key]
	local ctrl = state.featureControls[key]
	if def and ctrl then
		ctrl(config[key])
	end
	applyCircle()
end

local function refreshEnabledUI()
	local on = config.enabled == true
	styleToggleButton(masterBtn, on)
	menuBtnDot.BackgroundColor3 = on and COLORS.green or Color3.fromRGB(150, 155, 165)
	menuBtnStroke.Color = on and COLORS.green or Color3.fromRGB(59, 130, 246)
end

function state.setConfig(key, value)
	if key == "enabled" then
		config.enabled = value == true
		refreshEnabledUI()
		refreshFeature("enabled")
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
	scheduleSave()
end

function state.toggleEnabled(force)
	if force ~= nil then
		state.setConfig("enabled", force == true)
	else
		state.setConfig("enabled", not config.enabled)
	end
end

function state.openMenu(open)
	if open == nil then
		open = not state.menuOpen
	end
	state.menuOpen = open == true
	panel.Visible = state.menuOpen
	if not state.menuOpen then
		sliderDrag.activeTrack = nil
		sliderDrag.activeInput = nil
	end
	menuBtn.BackgroundColor3 = state.menuOpen and COLORS.tabActive or Color3.fromRGB(26, 30, 40)
end

state.selectTab = selectTab
state.ui = {
	gui = gui,
	panel = panel,
	circle = circle,
	pages = pages,
	tabs = tabButtons,
}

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
			local sz = target.AbsoluteSize
			if clampToScreen then
				local vp = workspace.CurrentCamera and workspace.CurrentCamera.ViewportSize or Vector2.new(1280, 720)
				newX = math.clamp(newX, 0, math.max(0, vp.X - sz.X))
				newY = math.clamp(newY, 0, math.max(0, vp.Y - sz.Y))
			end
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

makeDraggable(menuBtn, menuBtn, function()
	state.openMenu()
end, true)

makeDraggable(header, panel, nil, true)

local vpConn = nil

local function clampFrameToViewport(frame, vp)
	local sz = frame.AbsoluteSize
	local ap = frame.AnchorPoint
	local minX = ap.X * sz.X
	local minY = ap.Y * sz.Y
	local maxX = math.max(minX, vp.X - (1 - ap.X) * sz.X)
	local maxY = math.max(minY, vp.Y - (1 - ap.Y) * sz.Y)
	frame.Position = UDim2.fromOffset(
		math.clamp(frame.AbsolutePosition.X + minX, minX, maxX),
		math.clamp(frame.AbsolutePosition.Y + minY, minY, maxY)
	)
end

local function onViewportChanged()
	local cam = workspace.CurrentCamera
	if not cam then return end
	local vp = cam.ViewportSize
	MENU_W, MENU_H = computeMenuSize(vp)
	panel.Size = UDim2.fromOffset(MENU_W, MENU_H)
	clampFrameToViewport(panel, vp)
	clampFrameToViewport(menuBtn, vp)
end

local function bindCameraViewport()
	if vpConn then
		pcall(function() vpConn:Disconnect() end)
		vpConn = nil
	end
	local cam = workspace.CurrentCamera
	if cam then
		vpConn = cam:GetPropertyChangedSignal("ViewportSize"):Connect(safe(onViewportChanged))
	end
	state.lastAimLook = nil
	onViewportChanged()
end

bindCameraViewport()
track(workspace:GetPropertyChangedSignal("CurrentCamera"):Connect(safe(bindCameraViewport)))

masterBtn.Activated:Connect(safe(function()
	state.toggleEnabled()
end))

closeBtn.Activated:Connect(safe(function()
	state.openMenu(false)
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
	if not def or def.kind ~= "slider" then return end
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

local smoothedVelCache = setmetatable({}, { __mode = "k" })
local lastPosCache = setmetatable({}, { __mode = "k" })
local aimFrameCache = setmetatable({}, { __mode = "k" })
local aimFrameId = 0
local losCache = setmetatable({}, { __mode = "k" })
local losParams = RaycastParams.new()
losParams.FilterType = Enum.RaycastFilterType.Exclude
losParams.IgnoreWater = true
local losIgnore = {}
local MAX_PRED_OFFSET = 2.5
local TELEPORT_RESET_DIST = 25
local MAX_RAW_SPEED = 250
local VEL_SMOOTH_K = 15
local LOS_CACHE_TTL = 0.07

local StatsService = game:GetService("Stats")
local lastPingRead = 0
local cachedHalfRtt = 0

local function getHalfRtt()
	local now = os.clock()
	if now - lastPingRead < 0.25 then
		return cachedHalfRtt
	end
	lastPingRead = now
	local ok, ms = pcall(function()
		return StatsService.Network.ServerStatsItem["Data Ping"]:GetValue()
	end)
	if ok and type(ms) == "number" and ms >= 0 then
		cachedHalfRtt = math.clamp((ms / 1000) * 0.5, 0, 0.25)
	end
	return cachedHalfRtt
end

local function getAimPosition(character, dt)
	local cachedFrame = aimFrameCache[character]
	if cachedFrame and cachedFrame.id == aimFrameId then
		return cachedFrame.pos, cachedFrame.part
	end
	local names = config.aimPart == "Body" and BODY_NAMES or HEAD_NAMES
	local part = findFirstPart(character, names)
	if not part then
		part = findFirstPart(character, HEAD_NAMES) or findFirstPart(character, BODY_NAMES)
	end
	if not part then return nil end
	local pos = part.Position
	local prevPos = lastPosCache[character]
	lastPosCache[character] = pos
	if prevPos and (pos - prevPos).Magnitude > TELEPORT_RESET_DIST then
		smoothedVelCache[character] = nil
	end
	if config.prediction > 0 then
		local rawVel = part.AssemblyLinearVelocity or Vector3.zero
		if rawVel.Magnitude > MAX_RAW_SPEED then
			smoothedVelCache[character] = nil
			rawVel = Vector3.zero
		end
		local prevVel = smoothedVelCache[character]
		local blend = math.clamp(1 - math.exp(-VEL_SMOOTH_K * (dt or 0.016)), 0, 1)
		local vel = prevVel and prevVel:Lerp(rawVel, blend) or rawVel
		smoothedVelCache[character] = vel
		if vel.Magnitude > 0.1 then
			local baseLead = 0.15 + getHalfRtt() * 0.5
			local leadTime = (config.prediction / 100) * math.clamp(baseLead, 0.05, 0.25)
			local offset = Vector3.new(vel.X, vel.Y * 0.4, vel.Z) * leadTime
			if offset.Magnitude > MAX_PRED_OFFSET then
				offset = offset.Unit * MAX_PRED_OFFSET
			end
			pos = pos + offset
		end
	end
	aimFrameCache[character] = { id = aimFrameId, pos = pos, part = part }
	return pos, part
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

local function hasLineOfSight(camPos, targetPos, targetChar, localChar, now)
	local cached = losCache[targetChar]
	if cached and (now - cached.at) < LOS_CACHE_TTL then
		return cached.visible
	end
	table.clear(losIgnore)
	if localChar then losIgnore[#losIgnore + 1] = localChar end
	if targetChar then losIgnore[#losIgnore + 1] = targetChar end
	losParams.FilterDescendantsInstances = losIgnore
	local result = workspace:Raycast(camPos, targetPos - camPos, losParams)
	local visible = result == nil
	losCache[targetChar] = { at = now, visible = visible }
	return visible
end

local frameSnapshot = {}
local function buildPlayerSnapshot(localChar)
	table.clear(frameSnapshot)
	for _, pl in ipairs(Players:GetPlayers()) do
		if pl ~= player and pl.Parent then
			local char = getCharacter(pl)
			if char and char ~= localChar then
				local hum = char:FindFirstChildOfClass("Humanoid")
				if hum and hum.Health > 0 then
					local isEnemy = (not config.teamCheck) or (not isSameTeam(player, pl))
					if isEnemy then
						frameSnapshot[pl] = { char = char, hum = hum }
					end
				end
			end
		end
	end
	return frameSnapshot
end

local function evaluatePlayer(pl, snap, cam, camPos, center, localChar, radiusLimit, dt, now)
	if not snap then return nil end
	local char = snap.char
	local aimPos, aimPart = getAimPosition(char, dt)
	if not aimPos or not aimPart then return nil end
	local dist3d = (aimPos - camPos).Magnitude
	if dist3d > config.maxDistance then return nil end
	local screenPos, onScreen = cam:WorldToViewportPoint(aimPos)
	if not onScreen or screenPos.Z <= 0 then return nil end
	local dist2d = (Vector2.new(screenPos.X, screenPos.Y) - center).Magnitude
	if dist2d > radiusLimit then return nil end
	if config.wallCheck and not hasLineOfSight(camPos, aimPos, char, localChar, now) then return nil end
	return char, aimPos, dist2d, aimPart
end

local function findBestTarget(cam, now, dt, localChar, snapshot)
	aimFrameId += 1
	local vp = cam.ViewportSize
	local center = vp * 0.5
	local camPos = cam.CFrame.Position

	-- Sticky target: stay locked onto current target with 1.35x circle hysteresis
	if config.stickyTarget and state.targetPlayer then
		local stickyRadius = config.fovRadius * 1.35
		local snap = snapshot[state.targetPlayer]
		local sChar, sPos, sDist, sPart = evaluatePlayer(state.targetPlayer, snap, cam, camPos, center, localChar, stickyRadius, dt, now)
		if sChar then
			state.lastLockAt = now
			return state.targetPlayer, sChar, sPos, sDist, sPart
		end
		-- Anti-snapback grace window: hold lock briefly if target slips out during a quick strafe
		if snap and config.lockGraceTime > 0 and (now - (state.lastLockAt or 0)) <= config.lockGraceTime then
			local aimPos, aimPart = getAimPosition(snap.char, dt)
			if aimPos and aimPart and (aimPos - camPos).Magnitude <= config.maxDistance then
				local sp = cam:WorldToViewportPoint(aimPos)
				if sp.Z > 0 then
					local dist2d = (Vector2.new(sp.X, sp.Y) - center).Magnitude
					return state.targetPlayer, snap.char, aimPos, dist2d, aimPart
				end
			end
		end
	end

	local bestChar, bestPos, bestDist, bestScore, bestPlayer, bestPart = nil, nil, math.huge, math.huge, nil, nil
	local stickyBias = config.fovRadius * 0.18
	for pl, snap in pairs(snapshot) do
		local char, aimPos, dist2d, aimPart = evaluatePlayer(pl, snap, cam, camPos, center, localChar, config.fovRadius, dt, now)
		if char then
			local score = (pl == state.targetPlayer) and (dist2d - stickyBias) or dist2d
			if score < bestScore then
				bestChar, bestPos, bestDist, bestScore, bestPlayer, bestPart = char, aimPos, dist2d, score, pl, aimPart
			end
		end
	end

	if bestPlayer then
		state.lastLockAt = now
	end
	return bestPlayer, bestChar, bestPos, bestDist, bestPart
end

local function applyAim(cam, targetPos, dt, dist2d)
	local origin = cam.CFrame.Position
	local toTarget = targetPos - origin
	if toTarget.Magnitude < 0.01 then return end
	local desired = toTarget.Unit
	local current = state.lastAimLook or cam.CFrame.LookVector
	local newLook
	if config.snapMode then
		newLook = desired
	elseif dist2d and config.deadzone > 0 and dist2d <= config.deadzone then
		newLook = current
	else
		-- Resolution-independent smoothstep catch-up curve
		local speed = math.clamp(config.aimSpeed / 100, 0.01, 1)
		local gapFactor = 1
		if dist2d then
			local ratio = dist2d / math.max(1, config.fovRadius)
			local t = math.clamp((ratio - 0.15) / 0.70, 0, 1)
			local smoothT = t * t * (3 - 2 * t)
			gapFactor = 1 + 2 * smoothT
		end
		local alpha = 1 - math.exp(-speed * 18 * gapFactor * dt)
		newLook = current:Lerp(desired, math.clamp(alpha, 0, 1))
		if newLook.Magnitude < 1e-4 then
			newLook = desired
		else
			newLook = newLook.Unit
		end
	end
	state.lastAimLook = newLook
	if math.abs(newLook.Y) > 0.999 then
		cam.CFrame = CFrame.lookAt(origin, origin + newLook, Vector3.zAxis)
	else
		cam.CFrame = CFrame.lookAt(origin, origin + newLook, Vector3.yAxis)
	end
end

-- ---------- player-only X-Ray (Highlight chams) ----------
local xrayHighlights = {}
local lastXRaySync = 0

local function clearPlayerXRay()
	for pl, hl in pairs(xrayHighlights) do
		if hl and hl.Parent then
			pcall(function() hl:Destroy() end)
		end
		xrayHighlights[pl] = nil
	end
end

local function syncPlayerXRay(lockedPlayer, snapshot)
	if not config.playerXRay then
		if next(xrayHighlights) ~= nil then
			clearPlayerXRay()
		end
		return
	end

	local seen = {}
	for pl, snap in pairs(snapshot) do
		local char = snap.char
		seen[pl] = true
		local hl = xrayHighlights[pl]
		if not hl or not hl.Parent then
			hl = Instance.new("Highlight")
			hl.Name = "InfiniteyPlayerXRay"
			hl.DepthMode = Enum.HighlightDepthMode.AlwaysOnTop
			hl.FillTransparency = 0.55
			hl.OutlineTransparency = 0.05
			hl.OutlineColor = Color3.fromRGB(255, 255, 255)
			hl.Parent = gui
			xrayHighlights[pl] = hl
		end
		if hl.Adornee ~= char then
			hl.Adornee = char
		end
		local col = (pl == lockedPlayer) and COLORS.red or COLORS.accent
		if hl.FillColor ~= col then
			hl.FillColor = col
		end
	end

	for pl, hl in pairs(xrayHighlights) do
		if not seen[pl] then
			if hl and hl.Parent then
				pcall(function() hl:Destroy() end)
			end
			xrayHighlights[pl] = nil
		end
	end
end

-- ---------- 2D Wallhack ESP (Box / Name / Health / Tracer) ----------
local espFolder = Instance.new("Folder")
espFolder.Name = "InfiniteyESP"
espFolder.Parent = gui
local espEntries = {}

local function removeEspEntry(pl)
	local entry = espEntries[pl]
	if not entry then return end
	if entry.root and entry.root.Parent then
		pcall(function() entry.root:Destroy() end)
	end
	espEntries[pl] = nil
end

local function clearESP()
	for pl in pairs(espEntries) do
		removeEspEntry(pl)
	end
end

local function getOrCreateEspEntry(pl)
	local entry = espEntries[pl]
	if entry and entry.root and entry.root.Parent then
		return entry
	end
	local root = Instance.new("Folder")
	root.Name = "ESP_" .. tostring(pl.UserId)
	root.Parent = espFolder

	local box = Instance.new("Frame")
	box.BackgroundTransparency = 1
	box.BorderSizePixel = 0
	box.ZIndex = 1
	box.Visible = false
	box.Parent = root
	local boxStroke = stroke(box, COLORS.accent, 0.1, 1.5)

	local nameLbl = Instance.new("TextLabel")
	nameLbl.BackgroundTransparency = 1
	nameLbl.Font = Enum.Font.GothamBold
	nameLbl.TextSize = 11
	nameLbl.TextColor3 = Color3.fromRGB(245, 248, 255)
	nameLbl.TextStrokeTransparency = 0.4
	nameLbl.TextXAlignment = Enum.TextXAlignment.Center
	nameLbl.Size = UDim2.fromOffset(180, 16)
	nameLbl.AnchorPoint = Vector2.new(0.5, 1)
	nameLbl.ZIndex = 1
	nameLbl.Visible = false
	nameLbl.Parent = root

	local hpBg = Instance.new("Frame")
	hpBg.BackgroundColor3 = Color3.fromRGB(16, 18, 24)
	hpBg.BackgroundTransparency = 0.25
	hpBg.BorderSizePixel = 0
	hpBg.ZIndex = 1
	hpBg.Visible = false
	hpBg.Parent = root

	local hpFill = Instance.new("Frame")
	hpFill.AnchorPoint = Vector2.new(0, 1)
	hpFill.Position = UDim2.fromScale(0, 1)
	hpFill.Size = UDim2.fromScale(1, 1)
	hpFill.BackgroundColor3 = COLORS.green
	hpFill.BorderSizePixel = 0
	hpFill.ZIndex = 1
	hpFill.Parent = hpBg

	local tracer = Instance.new("Frame")
	tracer.AnchorPoint = Vector2.new(0.5, 0.5)
	tracer.BackgroundColor3 = COLORS.accent
	tracer.BackgroundTransparency = 0.25
	tracer.BorderSizePixel = 0
	tracer.ZIndex = 1
	tracer.Visible = false
	tracer.Parent = root

	entry = {
		root = root,
		box = box,
		boxStroke = boxStroke,
		nameLbl = nameLbl,
		hpBg = hpBg,
		hpFill = hpFill,
		tracer = tracer,
	}
	espEntries[pl] = entry
	return entry
end

local function updateESP(cam, lockedPlayer, snapshot)
	local anyOn = config.espBoxes or config.espNames or config.espHealth or config.espTracers
	if not anyOn then
		if next(espEntries) ~= nil then
			clearESP()
		end
		return
	end

	local vp = cam.ViewportSize
	local camPos = cam.CFrame.Position
	local tracerOrigin = Vector2.new(vp.X * 0.5, vp.Y - 4)
	local seen = {}

	for pl, snap in pairs(snapshot) do
		local char = snap.char
		local hum = snap.hum
		local rootPart = char:FindFirstChild("HumanoidRootPart") or char:FindFirstChild("Head")
		if rootPart and rootPart:IsA("BasePart") then
			local dist3d = (rootPart.Position - camPos).Magnitude
			if dist3d <= config.maxDistance then
				local topWorld = rootPart.Position + Vector3.new(0, 2.7, 0)
				local botWorld = rootPart.Position - Vector3.new(0, 3.1, 0)
				local topS, topOn = cam:WorldToViewportPoint(topWorld)
				local botS, botOn = cam:WorldToViewportPoint(botWorld)
				if topS.Z > 0 and botS.Z > 0 and (topOn or botOn) then
					seen[pl] = true
					local entry = getOrCreateEspEntry(pl)
					local h = math.max(8, botS.Y - topS.Y)
					local w = math.max(6, h * 0.55)
					local cx = (topS.X + botS.X) * 0.5
					local topY = topS.Y
					local col = (pl == lockedPlayer) and COLORS.red or COLORS.accent
					local colChanged = entry.lastCol ~= col
					if colChanged then entry.lastCol = col end

					if config.espBoxes then
						entry.box.Visible = true
						entry.box.Position = UDim2.fromOffset(cx - w * 0.5, topY)
						entry.box.Size = UDim2.fromOffset(w, h)
						if colChanged then entry.boxStroke.Color = col end
					else
						entry.box.Visible = false
					end

					if config.espNames then
						entry.nameLbl.Visible = true
						entry.nameLbl.Position = UDim2.fromOffset(cx, topY - 2)
						local dInt = math.floor(dist3d)
						if entry.lastDist ~= dInt then
							entry.lastDist = dInt
							entry.nameLbl.Text = string.format("%s [%dm]", pl.Name, dInt)
						end
						if colChanged then entry.nameLbl.TextColor3 = col end
					else
						entry.nameLbl.Visible = false
					end

					if config.espHealth then
						local maxHp = math.max(1, hum.MaxHealth)
						local pct = math.clamp(hum.Health / maxHp, 0, 1)
						local pctStep = math.floor(pct * 100 + 0.5)
						entry.hpBg.Visible = true
						entry.hpBg.Position = UDim2.fromOffset(cx - w * 0.5 - 6, topY)
						entry.hpBg.Size = UDim2.fromOffset(3, h)
						if entry.lastHpStep ~= pctStep then
							entry.lastHpStep = pctStep
							entry.hpFill.Size = UDim2.fromScale(1, pct)
							entry.hpFill.BackgroundColor3 = Color3.fromRGB(
								math.floor(255 * (1 - pct)),
								math.floor(220 * pct),
								70
							)
						end
					else
						entry.hpBg.Visible = false
					end

					if config.espTracers then
						local targetPt = Vector2.new(cx, botS.Y)
						local diff = targetPt - tracerOrigin
						local len = diff.Magnitude
						if len > 1 then
							local mid = (tracerOrigin + targetPt) * 0.5
							entry.tracer.Visible = true
							entry.tracer.Position = UDim2.fromOffset(mid.X, mid.Y)
							entry.tracer.Size = UDim2.fromOffset(len, 1.5)
							entry.tracer.Rotation = math.deg(math.atan2(diff.Y, diff.X))
							if colChanged then entry.tracer.BackgroundColor3 = col end
						else
							entry.tracer.Visible = false
						end
					else
						entry.tracer.Visible = false
					end
				end
			end
		end
	end

	for pl in pairs(espEntries) do
		if not seen[pl] then
			removeEspEntry(pl)
		end
	end
end

local lastFrame = os.clock()

local function onRender()
	if not state.alive then return end
	local cam = workspace.CurrentCamera
	if not cam then return end

	local now = os.clock()
	local dt = math.clamp(now - lastFrame, 0, 0.05)
	lastFrame = now

	local localChar = getCharacter(player)
	local anyVisual = config.playerXRay or config.espBoxes or config.espNames or config.espHealth or config.espTracers
	local snapshot = (config.enabled or anyVisual) and buildPlayerSnapshot(localChar) or frameSnapshot

	local targetPlayer, targetChar, targetPos, targetDist, targetPart = nil, nil, nil, nil, nil

	if config.enabled then
		targetPlayer, targetChar, targetPos, targetDist, targetPart = findBestTarget(cam, now, dt, localChar, snapshot)
		if targetPos and targetPlayer and targetChar and targetPart and targetPart.Parent then
			applyAim(cam, targetPos, dt, targetDist)
		elseif state.lastAimLook then
			-- Smooth release blend so losing lock doesn't teleport the camera back
			local camLook = cam.CFrame.LookVector
			local blended = state.lastAimLook:Lerp(camLook, math.clamp(1 - math.exp(-14 * dt), 0, 1))
			if blended:Dot(camLook) > 0.9998 or blended.Magnitude < 1e-4 then
				state.lastAimLook = nil
			else
				blended = blended.Unit
				state.lastAimLook = blended
				local origin = cam.CFrame.Position
				if math.abs(blended.Y) > 0.999 then
					cam.CFrame = CFrame.lookAt(origin, origin + blended, Vector3.zAxis)
				else
					cam.CFrame = CFrame.lookAt(origin, origin + blended, Vector3.yAxis)
				end
			end
		end
	else
		state.lastAimLook = nil
	end

	state.target = targetChar
	state.targetPlayer = targetPlayer
	state.targetDist = targetDist

	if now - lastXRaySync >= 0.15 then
		lastXRaySync = now
		syncPlayerXRay(targetPlayer, snapshot)
	end

	updateESP(cam, targetPlayer, snapshot)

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
		local color, transparency
		if mode == "locked" then
			color, transparency = COLORS.red, 0.1
		elseif mode == "idle" then
			color, transparency = COLORS.green, 0.15
		else
			color, transparency = Color3.fromRGB(200, 205, 215), 0.45
		end
		circleStroke.Color = color
		circleStroke.Transparency = transparency
		statusDot.BackgroundColor3 = color
		menuBtnDot.BackgroundColor3 = color
	end

	if now - state.lastStatusAt >= 0.1 then
		state.lastStatusAt = now
		local text
		if not config.enabled then
			text = "Aimbot OFF — toggle ON in header"
		elseif targetPlayer then
			local px = targetDist and math.floor(targetDist) or 0
			text = string.format("Target: %s  (%d px)", targetPlayer.Name, px)
		else
			text = "No target inside circle"
		end
		if text ~= state.lastStatus then
			state.lastStatus = text
			statusLbl.Text = text
		end
	end
end

RunService:BindToRenderStep("__InfiniteyAimCircle", Enum.RenderPriority.Last.Value + 1, safe(onRender))

-- ---------- keyboard shortcuts ----------
track(UserInputService.InputBegan:Connect(safe(function(input, gameProcessed)
	if gameProcessed then return end
	if input.KeyCode == Enum.KeyCode.Z then
		state.toggleEnabled()
	elseif input.KeyCode == Enum.KeyCode.H then
		state.openMenu()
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
	state.lastAimLook = nil
	state.target = nil
	state.targetPlayer = nil
	state.targetDist = nil
	sliderDrag.activeTrack = nil
	sliderDrag.activeInput = nil
	table.clear(smoothedVelCache)
	table.clear(lastPosCache)
	table.clear(aimFrameCache)
	table.clear(losCache)
	pcall(function()
		RunService:UnbindFromRenderStep("__InfiniteyAimCircle")
	end)
	clearPlayerXRay()
	clearESP()
	if vpConn then
		pcall(function() vpConn:Disconnect() end)
		vpConn = nil
	end
	for _, c in ipairs(state.conns) do
		pcall(function() c:Disconnect() end)
	end
	table.clear(state.conns)
	pcall(function() gui:Destroy() end)
end

env[STATE_KEY] = state

-- initial UI sync
applyCircle()
refreshEnabledUI()
for key in pairs(featureByKey) do
	refreshFeature(key)
end
state.openMenu(false)

print("[aimcircle] " .. VERSION .. " ready — tap AIM pill to show/hide UI")
return VERSION .. " loaded"
