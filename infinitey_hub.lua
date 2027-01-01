-- Infinitey Hub (Mobile-First Redesign)
-- Clean, touch-friendly in-game launcher with Tools, Scripts, Logs, and MCP Bridge.

local Players = game:GetService("Players")
local CoreGui = game:GetService("CoreGui")
local HttpService = game:GetService("HttpService")
local LogService = game:GetService("LogService")
local TweenService = game:GetService("TweenService")
local UserInputService = game:GetService("UserInputService")

local getgenvFn = (type(getgenv) == "function" and getgenv) or function() return _G end
local env = getgenvFn()

if type(env.InfiniteyHubStop) == "function" then
	pcall(env.InfiniteyHubStop)
end

local config = env.InfiniteyHubConfig or {}
local BASE_URL = config.baseUrl or "https://raw.githubusercontent.com/HarrisDev30/Infinitey/main/"
local CONFIG_FILE = "infinitey_mcp_config.json"

local THEME = {
	bg = Color3.fromRGB(18, 21, 28),
	surface = Color3.fromRGB(26, 30, 40),
	card = Color3.fromRGB(31, 36, 48),
	cardAlt = Color3.fromRGB(23, 27, 36),
	input = Color3.fromRGB(24, 28, 38),
	border = Color3.fromRGB(48, 56, 74),
	text = Color3.fromRGB(240, 244, 252),
	muted = Color3.fromRGB(148, 160, 182),
	accent = Color3.fromRGB(59, 130, 246),
	accentSoft = Color3.fromRGB(37, 58, 96),
	success = Color3.fromRGB(34, 165, 95),
	warn = Color3.fromRGB(245, 190, 75),
	danger = Color3.fromRGB(215, 68, 74),
	dangerSoft = Color3.fromRGB(120, 42, 48),
}

local function loadSavedMcpConfig()
	if type(readfile) == "function" and type(isfile) == "function" then
		local okExists, exists = pcall(isfile, CONFIG_FILE)
		if okExists and exists then
			local okRead, raw = pcall(readfile, CONFIG_FILE)
			if okRead and type(raw) == "string" then
				local okDec, tbl = pcall(function() return HttpService:JSONDecode(raw) end)
				if okDec and type(tbl) == "table" then
					return tbl
				end
			end
		end
	end
	return nil
end

local function saveMcpConfig(tbl)
	if type(writefile) == "function" then
		pcall(function()
			writefile(CONFIG_FILE, HttpService:JSONEncode(tbl))
		end)
	end
end

local savedMcp = loadSavedMcpConfig() or {}
if savedMcp.host and not (env.InfiniteyMCPConfig and env.InfiniteyMCPConfig.host) then
	env.InfiniteyMCPConfig = {
		host = savedMcp.host,
		port = tonumber(savedMcp.port) or 38451,
	}
end

local TOOLS = {
	{ name = "Infinite Yield", path = "iyfd.lua", desc = "Admin command bar & utilities" },
	{ name = "Dex Explorer", path = "dex.lua", desc = "Inspect game hierarchy & properties" },
	{ name = "Dex++", path = "dexplusplus.lua", desc = "Enhanced explorer with extra tools" },
	{ name = "SimpleSpy V3", path = "SimpleSpyV3/main.lua", desc = "RemoteEvent & RemoteFunction spy" },
	{ name = "F3X Building Tools", path = "f3x.lua", desc = "In-game building & part editor" },
	{ name = "Console", path = "console.lua", desc = "External developer output viewer" },
	{ name = "Executor", path = "executor.lua", desc = "Run custom Lua snippets" },
	{ name = "Animation Logger", path = "animationlogger.lua", desc = "Capture playing animation IDs" },
	{ name = "Audio Logger", path = "audiologger.lua", desc = "Find active sound asset IDs" },
	{ name = "Server Scanner", path = "serverscanner.lua", desc = "Scan server instances & scripts" },
	{ name = "SaveInstance", path = "UniversalSynSaveInstance.lua", invokeReturn = true, desc = "Export current place to file" },
	{ name = "Advanced Decompiler", path = "AdvancedDecompilerV3/init.lua", desc = "Decompile LocalScripts & Modules" },
	{ name = "Konstant Decompiler", path = "konstant.lua", desc = "Alternative Lua decompiler" },
	{ name = "Wall Walker", path = "wallwalker.lua", desc = "Walk on walls & ceilings" },
	{ name = "VR Script", path = "vr.lua", desc = "VR mode utilities" },
}

local function getGuiParent()
	if type(gethui) == "function" then
		local ok, hui = pcall(gethui)
		if ok and hui then return hui end
	end
	local ok, cg = pcall(function() return CoreGui end)
	if ok and cg then return cg end
	local lp = Players.LocalPlayer
	return lp and lp:WaitForChild("PlayerGui")
end

local function loadScriptSource(relPath)
	if type(readfile) == "function" and type(isfile) == "function" then
		local okExists, exists = pcall(isfile, relPath)
		if okExists and exists then
			local okRead, content = pcall(readfile, relPath)
			if okRead and type(content) == "string" and content ~= "" then
				return content
			end
		end
	end
	return game:HttpGet(BASE_URL .. relPath, true)
end

local function addCorner(parent, radius)
	local c = Instance.new("UICorner")
	c.CornerRadius = UDim.new(0, radius)
	c.Parent = parent
	return c
end

local function addStroke(parent, color, thickness, transparency)
	local s = Instance.new("UIStroke")
	s.Color = color or THEME.border
	s.Thickness = thickness or 1
	s.Transparency = transparency or 0
	s.ApplyStrokeMode = Enum.ApplyStrokeMode.Border
	s.Parent = parent
	return s
end

local function addPadding(parent, l, r, t, b)
	local p = Instance.new("UIPadding")
	p.PaddingLeft = UDim.new(0, l or 0)
	p.PaddingRight = UDim.new(0, r or l or 0)
	p.PaddingTop = UDim.new(0, t or 0)
	p.PaddingBottom = UDim.new(0, b or t or 0)
	p.Parent = parent
	return p
end

local function tween(obj, props, dur)
	local t = TweenService:Create(obj, TweenInfo.new(dur or 0.16, Enum.EasingStyle.Quad, Enum.EasingDirection.Out), props)
	t:Play()
	return t
end

-- Build UI
local screenGui = Instance.new("ScreenGui")
screenGui.Name = "InfiniteyHubGui"
screenGui.ResetOnSpawn = false
screenGui.IgnoreGuiInset = false
screenGui.ZIndexBehavior = Enum.ZIndexBehavior.Sibling
screenGui.Parent = getGuiParent()

-- Floating Toggle Pill (Thumb-friendly 64x38)
local toggleBtn = Instance.new("TextButton")
toggleBtn.Name = "HubToggleBtn"
toggleBtn.Size = UDim2.new(0, 64, 0, 38)
toggleBtn.Position = UDim2.new(0, 14, 0, 60)
toggleBtn.BackgroundColor3 = THEME.surface
toggleBtn.AutoButtonColor = false
toggleBtn.Font = Enum.Font.GothamBold
toggleBtn.Text = "IY"
toggleBtn.TextColor3 = THEME.text
toggleBtn.TextSize = 14
toggleBtn.ZIndex = 20
toggleBtn.Parent = screenGui
addCorner(toggleBtn, 19)
local toggleStroke = addStroke(toggleBtn, THEME.accent, 1.5)

local toggleDot = Instance.new("Frame")
toggleDot.Size = UDim2.new(0, 8, 0, 8)
toggleDot.Position = UDim2.new(0, 12, 0.5, -4)
toggleDot.BackgroundColor3 = THEME.accent
toggleDot.BorderSizePixel = 0
toggleDot.ZIndex = 21
toggleDot.Parent = toggleBtn
addCorner(toggleDot, 4)

-- Main Window (Responsive for both portrait & landscape mobile screens)
local mainFrame = Instance.new("Frame")
mainFrame.Name = "MainFrame"
mainFrame.AnchorPoint = Vector2.new(0.5, 0.5)
mainFrame.Size = UDim2.fromScale(0.88, 0.80)
mainFrame.Position = UDim2.fromScale(0.5, 0.5)
mainFrame.BackgroundColor3 = THEME.bg
mainFrame.BorderSizePixel = 0
mainFrame.ClipsDescendants = true
mainFrame.Parent = screenGui

local sizeLimit = Instance.new("UISizeConstraint", mainFrame)
sizeLimit.MinSize = Vector2.new(280, 260)
sizeLimit.MaxSize = Vector2.new(440, 380)

addCorner(mainFrame, 14)
addStroke(mainFrame, THEME.border, 1.2)

-- Header (44px tall for comfortable drag & tap)
local header = Instance.new("Frame")
header.Name = "Header"
header.Size = UDim2.new(1, 0, 0, 44)
header.BackgroundColor3 = THEME.surface
header.BorderSizePixel = 0
header.Parent = mainFrame

local headerDivider = Instance.new("Frame")
headerDivider.Size = UDim2.new(1, 0, 0, 1)
headerDivider.Position = UDim2.new(0, 0, 1, -1)
headerDivider.BackgroundColor3 = THEME.border
headerDivider.BorderSizePixel = 0
headerDivider.Parent = header

local brandDot = Instance.new("Frame")
brandDot.Size = UDim2.new(0, 10, 0, 10)
brandDot.Position = UDim2.new(0, 14, 0.5, -5)
brandDot.BackgroundColor3 = THEME.accent
brandDot.BorderSizePixel = 0
brandDot.Parent = header
addCorner(brandDot, 5)

local titleLbl = Instance.new("TextLabel")
titleLbl.Size = UDim2.new(1, -120, 1, 0)
titleLbl.Position = UDim2.new(0, 32, 0, 0)
titleLbl.BackgroundTransparency = 1
titleLbl.Font = Enum.Font.GothamBold
titleLbl.Text = "Infinitey Hub"
titleLbl.TextColor3 = THEME.text
titleLbl.TextSize = 15
titleLbl.TextXAlignment = Enum.TextXAlignment.Left
titleLbl.Parent = header

local hideBtn = Instance.new("TextButton")
hideBtn.Size = UDim2.new(0, 34, 0, 30)
hideBtn.Position = UDim2.new(1, -80, 0.5, -15)
hideBtn.BackgroundColor3 = THEME.card
hideBtn.AutoButtonColor = false
hideBtn.Font = Enum.Font.GothamBold
hideBtn.Text = "-"
hideBtn.TextColor3 = THEME.text
hideBtn.TextSize = 18
hideBtn.Parent = header
addCorner(hideBtn, 8)
addStroke(hideBtn, THEME.border, 1)

local closeBtn = Instance.new("TextButton")
closeBtn.Size = UDim2.new(0, 34, 0, 30)
closeBtn.Position = UDim2.new(1, -40, 0.5, -15)
closeBtn.BackgroundColor3 = THEME.dangerSoft
closeBtn.AutoButtonColor = false
closeBtn.Font = Enum.Font.GothamBold
closeBtn.Text = "X"
closeBtn.TextColor3 = THEME.text
closeBtn.TextSize = 13
closeBtn.Parent = header
addCorner(closeBtn, 8)
addStroke(closeBtn, THEME.danger, 1, 0.4)

-- Segmented Tab Bar (36px tall)
local tabBarBg = Instance.new("Frame")
tabBarBg.Size = UDim2.new(1, -20, 0, 36)
tabBarBg.Position = UDim2.new(0, 10, 0, 52)
tabBarBg.BackgroundColor3 = THEME.surface
tabBarBg.BorderSizePixel = 0
tabBarBg.Parent = mainFrame
addCorner(tabBarBg, 10)
addStroke(tabBarBg, THEME.border, 1)
addPadding(tabBarBg, 4, 4, 4, 4)

local tabLayout = Instance.new("UIListLayout", tabBarBg)
tabLayout.FillDirection = Enum.FillDirection.Horizontal
tabLayout.HorizontalAlignment = Enum.HorizontalAlignment.Center
tabLayout.VerticalAlignment = Enum.VerticalAlignment.Center
tabLayout.Padding = UDim.new(0, 4)

-- Content Area
local contentArea = Instance.new("Frame")
contentArea.Size = UDim2.new(1, -20, 1, -98)
contentArea.Position = UDim2.new(0, 10, 0, 94)
contentArea.BackgroundTransparency = 1
contentArea.Parent = mainFrame

-- ==========================================
-- Page 1: Tools
-- ==========================================
local toolsPage = Instance.new("Frame")
toolsPage.Size = UDim2.fromScale(1, 1)
toolsPage.BackgroundTransparency = 1
toolsPage.Parent = contentArea

local searchWrap = Instance.new("Frame")
searchWrap.Size = UDim2.new(1, 0, 0, 36)
searchWrap.BackgroundColor3 = THEME.input
searchWrap.BorderSizePixel = 0
searchWrap.Parent = toolsPage
addCorner(searchWrap, 9)
addStroke(searchWrap, THEME.border, 1)

local searchBox = Instance.new("TextBox")
searchBox.Size = UDim2.new(1, -40, 1, 0)
searchBox.Position = UDim2.new(0, 10, 0, 0)
searchBox.BackgroundTransparency = 1
searchBox.PlaceholderText = "Search tools..."
searchBox.PlaceholderColor3 = THEME.muted
searchBox.Text = ""
searchBox.TextColor3 = THEME.text
searchBox.Font = Enum.Font.Gotham
searchBox.TextSize = 13
searchBox.ClearTextOnFocus = false
searchBox.TextXAlignment = Enum.TextXAlignment.Left
searchBox.Parent = searchWrap

local clearSearchBtn = Instance.new("TextButton")
clearSearchBtn.Size = UDim2.new(0, 28, 0, 28)
clearSearchBtn.Position = UDim2.new(1, -32, 0.5, -14)
clearSearchBtn.BackgroundColor3 = THEME.card
clearSearchBtn.AutoButtonColor = false
clearSearchBtn.Font = Enum.Font.GothamBold
clearSearchBtn.Text = "x"
clearSearchBtn.TextColor3 = THEME.muted
clearSearchBtn.TextSize = 13
clearSearchBtn.Visible = false
clearSearchBtn.Parent = searchWrap
addCorner(clearSearchBtn, 7)

local toolsList = Instance.new("ScrollingFrame")
toolsList.Size = UDim2.new(1, 0, 1, -44)
toolsList.Position = UDim2.new(0, 0, 0, 44)
toolsList.BackgroundTransparency = 1
toolsList.BorderSizePixel = 0
toolsList.ScrollBarThickness = 4
toolsList.ScrollBarImageColor3 = THEME.border
toolsList.CanvasSize = UDim2.new(0, 0, 0, 0)
toolsList.AutomaticCanvasSize = Enum.AutomaticSize.Y
toolsList.Parent = toolsPage

local toolsLayout = Instance.new("UIListLayout", toolsList)
toolsLayout.Padding = UDim.new(0, 6)
addPadding(toolsList, 0, 6, 0, 6)

-- ==========================================
-- Page 2: Scripts
-- ==========================================
local scriptsPage = Instance.new("Frame")
scriptsPage.Size = UDim2.fromScale(1, 1)
scriptsPage.BackgroundTransparency = 1
scriptsPage.Visible = false
scriptsPage.Parent = contentArea

local scriptsHeader = Instance.new("Frame")
scriptsHeader.Size = UDim2.new(1, 0, 0, 34)
scriptsHeader.BackgroundTransparency = 1
scriptsHeader.Parent = scriptsPage

local scriptsInfoLbl = Instance.new("TextLabel")
scriptsInfoLbl.Size = UDim2.new(1, -86, 1, 0)
scriptsInfoLbl.BackgroundTransparency = 1
scriptsInfoLbl.Font = Enum.Font.GothamMedium
scriptsInfoLbl.Text = "Agent & Local Scripts"
scriptsInfoLbl.TextColor3 = THEME.muted
scriptsInfoLbl.TextSize = 12
scriptsInfoLbl.TextXAlignment = Enum.TextXAlignment.Left
scriptsInfoLbl.Parent = scriptsHeader

local refreshScriptsBtn = Instance.new("TextButton")
refreshScriptsBtn.Size = UDim2.new(0, 78, 0, 30)
refreshScriptsBtn.Position = UDim2.new(1, -78, 0.5, -15)
refreshScriptsBtn.BackgroundColor3 = THEME.card
refreshScriptsBtn.AutoButtonColor = false
refreshScriptsBtn.Font = Enum.Font.GothamBold
refreshScriptsBtn.Text = "Refresh"
refreshScriptsBtn.TextColor3 = THEME.text
refreshScriptsBtn.TextSize = 12
refreshScriptsBtn.Parent = scriptsHeader
addCorner(refreshScriptsBtn, 8)
addStroke(refreshScriptsBtn, THEME.border, 1)

local scriptsList = Instance.new("ScrollingFrame")
scriptsList.Size = UDim2.new(1, 0, 1, -40)
scriptsList.Position = UDim2.new(0, 0, 0, 40)
scriptsList.BackgroundTransparency = 1
scriptsList.BorderSizePixel = 0
scriptsList.ScrollBarThickness = 4
scriptsList.ScrollBarImageColor3 = THEME.border
scriptsList.CanvasSize = UDim2.new(0, 0, 0, 0)
scriptsList.AutomaticCanvasSize = Enum.AutomaticSize.Y
scriptsList.Parent = scriptsPage

local scriptsLayout = Instance.new("UIListLayout", scriptsList)
scriptsLayout.Padding = UDim.new(0, 6)
addPadding(scriptsList, 0, 6, 0, 6)

-- ==========================================
-- Page 3: Built-in Logs
-- ==========================================
local logsPage = Instance.new("Frame")
logsPage.Size = UDim2.fromScale(1, 1)
logsPage.BackgroundTransparency = 1
logsPage.Visible = false
logsPage.Parent = contentArea

local logsHeader = Instance.new("Frame")
logsHeader.Size = UDim2.new(1, 0, 0, 34)
logsHeader.BackgroundTransparency = 1
logsHeader.Parent = logsPage

local logsInfoLbl = Instance.new("TextLabel")
logsInfoLbl.Size = UDim2.new(1, -80, 1, 0)
logsInfoLbl.BackgroundTransparency = 1
logsInfoLbl.Font = Enum.Font.GothamMedium
logsInfoLbl.Text = "Live Output (0)"
logsInfoLbl.TextColor3 = THEME.muted
logsInfoLbl.TextSize = 12
logsInfoLbl.TextXAlignment = Enum.TextXAlignment.Left
logsInfoLbl.Parent = logsHeader

local clearLogsBtn = Instance.new("TextButton")
clearLogsBtn.Size = UDim2.new(0, 72, 0, 30)
clearLogsBtn.Position = UDim2.new(1, -72, 0.5, -15)
clearLogsBtn.BackgroundColor3 = THEME.card
clearLogsBtn.AutoButtonColor = false
clearLogsBtn.Font = Enum.Font.GothamBold
clearLogsBtn.Text = "Clear"
clearLogsBtn.TextColor3 = THEME.text
clearLogsBtn.TextSize = 12
clearLogsBtn.Parent = logsHeader
addCorner(clearLogsBtn, 8)
addStroke(clearLogsBtn, THEME.border, 1)

local logsList = Instance.new("ScrollingFrame")
logsList.Size = UDim2.new(1, 0, 1, -40)
logsList.Position = UDim2.new(0, 0, 0, 40)
logsList.BackgroundColor3 = Color3.fromRGB(13, 15, 20)
logsList.BorderSizePixel = 0
logsList.ScrollBarThickness = 4
logsList.ScrollBarImageColor3 = THEME.border
logsList.CanvasSize = UDim2.new(0, 0, 0, 0)
logsList.AutomaticCanvasSize = Enum.AutomaticSize.Y
logsList.Parent = logsPage
addCorner(logsList, 9)
addStroke(logsList, THEME.border, 1)

local logsLayout = Instance.new("UIListLayout", logsList)
logsLayout.Padding = UDim.new(0, 4)
addPadding(logsList, 8, 8, 8, 8)

-- ==========================================
-- Page 4: MCP Bridge
-- ==========================================
local mcpPage = Instance.new("ScrollingFrame")
mcpPage.Size = UDim2.fromScale(1, 1)
mcpPage.BackgroundTransparency = 1
mcpPage.BorderSizePixel = 0
mcpPage.ScrollBarThickness = 3
mcpPage.ScrollBarImageColor3 = THEME.border
mcpPage.CanvasSize = UDim2.new(0, 0, 0, 0)
mcpPage.AutomaticCanvasSize = Enum.AutomaticSize.Y
mcpPage.Visible = false
mcpPage.Parent = contentArea

local mcpLayout = Instance.new("UIListLayout", mcpPage)
mcpLayout.Padding = UDim.new(0, 8)
addPadding(mcpPage, 0, 4, 2, 6)

local function createLabeledInput(parent, labelText, placeholder, initialText)
	local container = Instance.new("Frame")
	container.Size = UDim2.new(1, 0, 0, 56)
	container.BackgroundTransparency = 1
	container.Parent = parent

	local lbl = Instance.new("TextLabel")
	lbl.Size = UDim2.new(1, 0, 0, 18)
	lbl.BackgroundTransparency = 1
	lbl.Font = Enum.Font.GothamMedium
	lbl.Text = labelText
	lbl.TextColor3 = THEME.muted
	lbl.TextSize = 11
	lbl.TextXAlignment = Enum.TextXAlignment.Left
	lbl.Parent = container

	local box = Instance.new("TextBox")
	box.Size = UDim2.new(1, 0, 0, 36)
	box.Position = UDim2.new(0, 0, 0, 20)
	box.BackgroundColor3 = THEME.input
	box.PlaceholderText = placeholder
	box.PlaceholderColor3 = THEME.muted
	box.Text = initialText
	box.TextColor3 = THEME.text
	box.Font = Enum.Font.Gotham
	box.TextSize = 13
	box.ClearTextOnFocus = false
	box.TextXAlignment = Enum.TextXAlignment.Left
	box.Parent = container
	addCorner(box, 9)
	addStroke(box, THEME.border, 1)
	addPadding(box, 10, 10, 0, 0)
	return box
end

local hostInput = createLabeledInput(
	mcpPage,
	"Host / Laptop IP",
	"e.g. 192.168.1.50 or 127.0.0.1",
	(env.InfiniteyMCPConfig and env.InfiniteyMCPConfig.host) or "127.0.0.1"
)

local portInput = createLabeledInput(
	mcpPage,
	"Port",
	"38451",
	tostring((env.InfiniteyMCPConfig and env.InfiniteyMCPConfig.port) or 38451)
)

local mcpBtnRow = Instance.new("Frame")
mcpBtnRow.Size = UDim2.new(1, 0, 0, 40)
mcpBtnRow.BackgroundTransparency = 1
mcpBtnRow.Parent = mcpPage

local mcpConnectBtn = Instance.new("TextButton")
mcpConnectBtn.Size = UDim2.new(0.62, -4, 1, 0)
mcpConnectBtn.BackgroundColor3 = THEME.success
mcpConnectBtn.AutoButtonColor = false
mcpConnectBtn.Font = Enum.Font.GothamBold
mcpConnectBtn.Text = "Connect MCP"
mcpConnectBtn.TextColor3 = Color3.fromRGB(255, 255, 255)
mcpConnectBtn.TextSize = 13
mcpConnectBtn.Parent = mcpBtnRow
addCorner(mcpConnectBtn, 9)

local autoConnect = savedMcp.autoConnect == true
local autoBtn = Instance.new("TextButton")
autoBtn.Size = UDim2.new(0.38, -4, 1, 0)
autoBtn.Position = UDim2.new(0.62, 4, 0, 0)
autoBtn.BackgroundColor3 = autoConnect and THEME.accent or THEME.card
autoBtn.AutoButtonColor = false
autoBtn.Font = Enum.Font.GothamBold
autoBtn.Text = autoConnect and "Auto: ON" or "Auto: OFF"
autoBtn.TextColor3 = THEME.text
autoBtn.TextSize = 12
autoBtn.Parent = mcpBtnRow
addCorner(autoBtn, 9)
addStroke(autoBtn, THEME.border, 1)

local mcpStatusCard = Instance.new("Frame")
mcpStatusCard.Size = UDim2.new(1, 0, 0, 42)
mcpStatusCard.BackgroundColor3 = THEME.cardAlt
mcpStatusCard.BorderSizePixel = 0
mcpStatusCard.Parent = mcpPage
addCorner(mcpStatusCard, 9)
addStroke(mcpStatusCard, THEME.border, 1)
addPadding(mcpStatusCard, 10, 10, 6, 6)

local mcpStatusLbl = Instance.new("TextLabel")
mcpStatusLbl.Size = UDim2.fromScale(1, 1)
mcpStatusLbl.BackgroundTransparency = 1
mcpStatusLbl.Font = Enum.Font.Gotham
mcpStatusLbl.Text = "Use 127.0.0.1 on laptop, or your laptop IP on phone."
mcpStatusLbl.TextColor3 = THEME.muted
mcpStatusLbl.TextSize = 11
mcpStatusLbl.TextWrapped = true
mcpStatusLbl.TextXAlignment = Enum.TextXAlignment.Left
mcpStatusLbl.Parent = mcpStatusCard

-- ==========================================
-- Built-in Log Capture
-- ==========================================
local MAX_LOG_LINES = 80
local logEntries = {}

local function updateLogCount()
	logsInfoLbl.Text = "Live Output (" .. tostring(#logEntries) .. ")"
end

local function appendLog(msg, color)
	local lbl = Instance.new("TextLabel")
	lbl.Size = UDim2.new(1, 0, 0, 0)
	lbl.AutomaticSize = Enum.AutomaticSize.Y
	lbl.BackgroundTransparency = 1
	lbl.Font = Enum.Font.Code
	lbl.Text = tostring(msg)
	lbl.TextColor3 = color or Color3.fromRGB(215, 224, 240)
	lbl.TextSize = 12
	lbl.TextWrapped = true
	lbl.TextXAlignment = Enum.TextXAlignment.Left
	lbl.Parent = logsList
	table.insert(logEntries, lbl)
	if #logEntries > MAX_LOG_LINES then
		local oldest = table.remove(logEntries, 1)
		if oldest then oldest:Destroy() end
	end
	updateLogCount()
	task.defer(function()
		if logsList and logsList.Parent then
			logsList.CanvasPosition = Vector2.new(0, math.max(0, logsList.AbsoluteCanvasSize.Y))
		end
	end)
end

local connections = {}

table.insert(connections, LogService.MessageOut:Connect(function(message, msgType)
	local color = Color3.fromRGB(215, 224, 240)
	if msgType == Enum.MessageType.MessageWarning then
		color = THEME.warn
	elseif msgType == Enum.MessageType.MessageError then
		color = THEME.danger
	end
	appendLog(message, color)
end))

clearLogsBtn.MouseButton1Click:Connect(function()
	for _, lbl in ipairs(logEntries) do
		lbl:Destroy()
	end
	table.clear(logEntries)
	updateLogCount()
end)

-- ==========================================
-- Tab Switching
-- ==========================================
local pages = { Tools = toolsPage, Scripts = scriptsPage, Logs = logsPage, MCP = mcpPage }
local tabButtons = {}

local function selectTab(name)
	for n, page in pairs(pages) do
		local active = (n == name)
		page.Visible = active
		tween(tabButtons[n], {
			BackgroundColor3 = active and THEME.accent or THEME.surface,
			TextColor3 = active and Color3.fromRGB(255, 255, 255) or THEME.muted,
		}, 0.14)
	end
end

for _, name in ipairs({ "Tools", "Scripts", "Logs", "MCP" }) do
	local btn = Instance.new("TextButton")
	btn.Size = UDim2.new(0.25, -3, 1, 0)
	btn.BackgroundColor3 = THEME.surface
	btn.AutoButtonColor = false
	btn.Font = Enum.Font.GothamBold
	btn.Text = name
	btn.TextColor3 = THEME.muted
	btn.TextSize = 12
	btn.Parent = tabBarBg
	addCorner(btn, 7)
	btn.MouseButton1Click:Connect(function()
		selectTab(name)
	end)
	tabButtons[name] = btn
end
selectTab("Tools")

-- ==========================================
-- Tool & Script Launcher Cards
-- ==========================================
local function runTool(tool, btn, defaultLabel)
	btn.Text = "..."
	btn.BackgroundColor3 = THEME.accentSoft
	task.spawn(function()
		local ok, err = pcall(function()
			local src = loadScriptSource(tool.path)
			local fn, compileErr = loadstring(src, tool.name)
			if not fn then error(compileErr or "Compile error") end
			local ret = fn()
			if tool.invokeReturn and type(ret) == "function" then
				ret()
			end
		end)
		if btn and btn.Parent then
			if ok then
				btn.Text = "OK"
				btn.BackgroundColor3 = THEME.success
			else
				btn.Text = "Err"
				btn.BackgroundColor3 = THEME.danger
				warn("[Infinitey] " .. tool.name .. " failed: " .. tostring(err))
			end
			task.delay(1.8, function()
				if btn and btn.Parent then
					btn.Text = defaultLabel
					btn.BackgroundColor3 = (defaultLabel == "Connect MCP")
						and THEME.success
						or THEME.accent
				end
			end)
		end
	end)
end

local function createItemCard(parent, entry)
	local hasDesc = type(entry.desc) == "string" and entry.desc ~= ""
	local row = Instance.new("Frame")
	row.Size = UDim2.new(1, 0, 0, hasDesc and 52 or 44)
	row.BackgroundColor3 = THEME.card
	row.BorderSizePixel = 0
	row.Parent = parent
	addCorner(row, 10)
	addStroke(row, THEME.border, 1, 0.35)

	local nameLbl = Instance.new("TextLabel")
	nameLbl.Size = UDim2.new(1, -86, 0, 20)
	nameLbl.Position = UDim2.new(0, 12, 0, hasDesc and 7 or 12)
	nameLbl.BackgroundTransparency = 1
	nameLbl.Font = Enum.Font.GothamBold
	nameLbl.Text = entry.name
	nameLbl.TextColor3 = THEME.text
	nameLbl.TextSize = 13
	nameLbl.TextTruncate = Enum.TextTruncate.AtEnd
	nameLbl.TextXAlignment = Enum.TextXAlignment.Left
	nameLbl.Parent = row

	if hasDesc then
		local descLbl = Instance.new("TextLabel")
		descLbl.Size = UDim2.new(1, -86, 0, 16)
		descLbl.Position = UDim2.new(0, 12, 0, 28)
		descLbl.BackgroundTransparency = 1
		descLbl.Font = Enum.Font.Gotham
		descLbl.Text = entry.desc
		descLbl.TextColor3 = THEME.muted
		descLbl.TextSize = 11
		descLbl.TextTruncate = Enum.TextTruncate.AtEnd
		descLbl.TextXAlignment = Enum.TextXAlignment.Left
		descLbl.Parent = row
	end

	local runBtn = Instance.new("TextButton")
	runBtn.Size = UDim2.new(0, 64, 0, 32)
	runBtn.Position = UDim2.new(1, -74, 0.5, -16)
	runBtn.BackgroundColor3 = THEME.accent
	runBtn.AutoButtonColor = false
	runBtn.Font = Enum.Font.GothamBold
	runBtn.Text = "Run"
	runBtn.TextColor3 = Color3.fromRGB(255, 255, 255)
	runBtn.TextSize = 12
	runBtn.Parent = row
	addCorner(runBtn, 8)

	runBtn.MouseButton1Click:Connect(function()
		runTool(entry, runBtn, "Run")
	end)

	return row
end

local toolRows = {}
for _, tool in ipairs(TOOLS) do
	local row = createItemCard(toolsList, tool)
	table.insert(toolRows, {
		searchKey = string.lower(tool.name .. " " .. (tool.desc or "")),
		row = row,
	})
end

searchBox:GetPropertyChangedSignal("Text"):Connect(function()
	local q = string.lower(searchBox.Text or "")
	clearSearchBtn.Visible = (q ~= "")
	for _, entry in ipairs(toolRows) do
		entry.row.Visible = (q == "") or (string.find(entry.searchKey, q, 1, true) ~= nil)
	end
end)

clearSearchBtn.MouseButton1Click:Connect(function()
	searchBox.Text = ""
end)

-- ==========================================
-- Scripts Tab Loader
-- ==========================================
local function refreshScriptsTab()
	for _, child in ipairs(scriptsList:GetChildren()) do
		if child:IsA("Frame") or child:IsA("TextLabel") then
			child:Destroy()
		end
	end

	local count = 0
	local okSrc, rawJson = pcall(loadScriptSource, "scripts.json")
	if okSrc and type(rawJson) == "string" and rawJson ~= "" then
		local okDec, manifest = pcall(function() return HttpService:JSONDecode(rawJson) end)
		if okDec and type(manifest) == "table" then
			for _, item in ipairs(manifest) do
				if type(item) == "table" and item.name and item.path then
					createItemCard(scriptsList, {
						name = tostring(item.name),
						path = tostring(item.path),
						desc = item.desc and tostring(item.desc) or "Manifest script",
						invokeReturn = item.invokeReturn == true,
					})
					count += 1
				end
			end
		end
	end

	if type(listfiles) == "function" and type(isfolder) == "function" then
		local okDir, hasDir = pcall(isfolder, "infinitey_scripts")
		if okDir and hasDir then
			local okList, files = pcall(listfiles, "infinitey_scripts")
			if okList and type(files) == "table" then
				for _, filePath in ipairs(files) do
					local norm = string.gsub(tostring(filePath), "\\", "/")
					local fileName = string.match(norm, "([^/]+)$") or norm
					if string.match(fileName, "%.luau?$") then
						createItemCard(scriptsList, {
							name = fileName,
							desc = "Local script (infinitey_scripts/)",
							path = "infinitey_scripts/" .. fileName,
						})
						count += 1
					end
				end
			end
		end
	end

	scriptsInfoLbl.Text = "Agent & Local Scripts (" .. tostring(count) .. ")"

	if count == 0 then
		local emptyLbl = Instance.new("TextLabel")
		emptyLbl.Size = UDim2.new(1, 0, 0, 44)
		emptyLbl.BackgroundTransparency = 1
		emptyLbl.Font = Enum.Font.Gotham
		emptyLbl.Text = "No scripts found in scripts.json or infinitey_scripts/."
		emptyLbl.TextColor3 = THEME.muted
		emptyLbl.TextSize = 12
		emptyLbl.TextWrapped = true
		emptyLbl.Parent = scriptsList
	end
end

refreshScriptsBtn.MouseButton1Click:Connect(refreshScriptsTab)
task.spawn(refreshScriptsTab)

-- ==========================================
-- MCP Actions
-- ==========================================
local function connectMcpFromInputs()
	local h = hostInput.Text ~= "" and hostInput.Text or "127.0.0.1"
	local p = tonumber(portInput.Text) or 38451
	env.InfiniteyMCPConfig = { host = h, port = p }
	saveMcpConfig({ host = h, port = p, autoConnect = autoConnect })
	mcpStatusLbl.Text = "Connecting to " .. h .. ":" .. tostring(p) .. "..."
	mcpStatusLbl.TextColor3 = THEME.text
	runTool({ name = "MCP Bridge", path = "mcp_bridge.lua" }, mcpConnectBtn, "Connect MCP")
end

mcpConnectBtn.MouseButton1Click:Connect(function()
	if not savedMcp.host then
		autoConnect = true
		autoBtn.Text = "Auto: ON"
		autoBtn.BackgroundColor3 = THEME.accent
	end
	connectMcpFromInputs()
end)

autoBtn.MouseButton1Click:Connect(function()
	autoConnect = not autoConnect
	autoBtn.Text = autoConnect and "Auto: ON" or "Auto: OFF"
	autoBtn.BackgroundColor3 = autoConnect and THEME.accent or THEME.card
	local h = hostInput.Text ~= "" and hostInput.Text or "127.0.0.1"
	local p = tonumber(portInput.Text) or 38451
	saveMcpConfig({ host = h, port = p, autoConnect = autoConnect })
end)

-- ==========================================
-- Hide / Open / Safe 2-Tap Close
-- ==========================================
local function setHubVisible(visible)
	mainFrame.Visible = visible
	tween(toggleStroke, { Color = visible and THEME.accent or THEME.border }, 0.15)
	tween(toggleDot, { BackgroundColor3 = visible and THEME.accent or THEME.muted }, 0.15)
end

hideBtn.MouseButton1Click:Connect(function()
	setHubVisible(false)
end)

env.InfiniteyHubStop = function()
	for _, conn in ipairs(connections) do
		pcall(function() conn:Disconnect() end)
	end
	table.clear(connections)
	if screenGui and screenGui.Parent then
		screenGui:Destroy()
	end
end

local confirmClose = false
closeBtn.MouseButton1Click:Connect(function()
	if not confirmClose then
		confirmClose = true
		closeBtn.Text = "?"
		closeBtn.BackgroundColor3 = THEME.danger
		task.delay(2.2, function()
			if closeBtn and closeBtn.Parent then
				confirmClose = false
				closeBtn.Text = "X"
				closeBtn.BackgroundColor3 = THEME.dangerSoft
			end
		end)
	else
		env.InfiniteyHubStop()
	end
end)

-- ==========================================
-- Draggable Helper (Mouse + Touch + Clamped)
-- ==========================================
local function makeDraggable(handle, target, onTap)
	local dragging = false
	local moved = false
	local dragStart, startPos

	table.insert(connections, handle.InputBegan:Connect(function(input)
		if input.UserInputType == Enum.UserInputType.MouseButton1 or input.UserInputType == Enum.UserInputType.Touch then
			dragging = true
			moved = false
			dragStart = input.Position
			startPos = target.Position
		end
	end))

	table.insert(connections, UserInputService.InputChanged:Connect(function(input)
		if dragging and (input.UserInputType == Enum.UserInputType.MouseMovement or input.UserInputType == Enum.UserInputType.Touch) then
			local delta = input.Position - dragStart
			if delta.Magnitude > 8 then
				moved = true
			end
			local cam = workspace.CurrentCamera
			local vp = cam and cam.ViewportSize or Vector2.new(800, 450)
			local newX = startPos.X.Offset + delta.X
			local newY = startPos.Y.Offset + delta.Y
			local absX = startPos.X.Scale * vp.X + newX
			local absY = startPos.Y.Scale * vp.Y + newY
			local halfW = target.AbsoluteSize.X * target.AnchorPoint.X
			local halfH = target.AbsoluteSize.Y * target.AnchorPoint.Y
			local clampedX = math.clamp(absX, halfW + 4, math.max(halfW + 4, vp.X - (target.AbsoluteSize.X - halfW) - 4))
			local clampedY = math.clamp(absY, halfH + 4, math.max(halfH + 4, vp.Y - (target.AbsoluteSize.Y - halfH) - 4))
			target.Position = UDim2.new(
				startPos.X.Scale,
				clampedX - startPos.X.Scale * vp.X,
				startPos.Y.Scale,
				clampedY - startPos.Y.Scale * vp.Y
			)
		end
	end))

	table.insert(connections, UserInputService.InputEnded:Connect(function(input)
		if input.UserInputType == Enum.UserInputType.MouseButton1 or input.UserInputType == Enum.UserInputType.Touch then
			if dragging and not moved and onTap then
				onTap()
			end
			dragging = false
		end
	end))
end

makeDraggable(header, mainFrame)
makeDraggable(toggleBtn, toggleBtn, function()
	setHubVisible(not mainFrame.Visible)
end)

appendLog("[Infinitey] Ready. Tap 'IY' anytime to hide/open.")

if autoConnect and hostInput.Text ~= "" then
	connectMcpFromInputs()
end
