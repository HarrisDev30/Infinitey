-- Infinitey Hub (Compact & Mobile-Friendly)
-- Simple in-game launcher with built-in Logs and MCP Bridge tab.

local Players = game:GetService("Players")
local CoreGui = game:GetService("CoreGui")
local HttpService = game:GetService("HttpService")
local LogService = game:GetService("LogService")
local UserInputService = game:GetService("UserInputService")

local getgenvFn = (type(getgenv) == "function" and getgenv) or function() return _G end
local env = getgenvFn()

if type(env.InfiniteyHubStop) == "function" then
	pcall(env.InfiniteyHubStop)
end

local config = env.InfiniteyHubConfig or {}
local BASE_URL = config.baseUrl or "https://raw.githubusercontent.com/HarrisDev30/Infinitey/main/"
local CONFIG_FILE = "infinitey_mcp_config.json"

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
	{ name = "Infinite Yield", path = "iyfd.lua" },
	{ name = "Dex Explorer", path = "dex.lua" },
	{ name = "Dex++", path = "dexplusplus.lua" },
	{ name = "SimpleSpy V3", path = "SimpleSpyV3/main.lua" },
	{ name = "F3X Building Tools", path = "f3x.lua" },
	{ name = "Console", path = "console.lua" },
	{ name = "Executor", path = "executor.lua" },
	{ name = "Animation Logger", path = "animationlogger.lua" },
	{ name = "Audio Logger", path = "audiologger.lua" },
	{ name = "Server Scanner", path = "serverscanner.lua" },
	{ name = "SaveInstance", path = "UniversalSynSaveInstance.lua", invokeReturn = true },
	{ name = "Advanced Decompiler", path = "AdvancedDecompilerV3/init.lua" },
	{ name = "Konstant Decompiler", path = "konstant.lua" },
	{ name = "Wall Walker", path = "wallwalker.lua" },
	{ name = "VR Script", path = "vr.lua" },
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

-- Build UI
local screenGui = Instance.new("ScreenGui")
screenGui.Name = "InfiniteyHubGui"
screenGui.ResetOnSpawn = false
screenGui.ZIndexBehavior = Enum.ZIndexBehavior.Sibling
screenGui.Parent = getGuiParent()

-- Small floating toggle pill
local toggleBtn = Instance.new("TextButton")
toggleBtn.Name = "HubToggleBtn"
toggleBtn.Size = UDim2.new(0, 56, 0, 26)
toggleBtn.Position = UDim2.new(0, 12, 0, 54)
toggleBtn.BackgroundColor3 = Color3.fromRGB(30, 34, 44)
toggleBtn.Font = Enum.Font.GothamBold
toggleBtn.Text = "IY"
toggleBtn.TextColor3 = Color3.fromRGB(235, 240, 250)
toggleBtn.TextSize = 12
toggleBtn.ZIndex = 20
toggleBtn.Parent = screenGui
Instance.new("UICorner", toggleBtn).CornerRadius = UDim.new(0, 13)

local toggleStroke = Instance.new("UIStroke", toggleBtn)
toggleStroke.Color = Color3.fromRGB(68, 114, 210)
toggleStroke.Thickness = 1.5

-- Compact Main Window (fits comfortably on phone screens)
local mainFrame = Instance.new("Frame")
mainFrame.Name = "MainFrame"
mainFrame.AnchorPoint = Vector2.new(0.5, 0.5)
mainFrame.Size = UDim2.fromScale(0.76, 0.64)
mainFrame.Position = UDim2.fromScale(0.5, 0.5)
mainFrame.BackgroundColor3 = Color3.fromRGB(22, 24, 30)
mainFrame.BorderSizePixel = 0
mainFrame.ClipsDescendants = true
mainFrame.Parent = screenGui

local sizeLimit = Instance.new("UISizeConstraint", mainFrame)
sizeLimit.MinSize = Vector2.new(250, 200)
sizeLimit.MaxSize = Vector2.new(330, 245)

Instance.new("UICorner", mainFrame).CornerRadius = UDim.new(0, 9)

local mainStroke = Instance.new("UIStroke", mainFrame)
mainStroke.Color = Color3.fromRGB(48, 54, 68)
mainStroke.Thickness = 1

-- Header (30px)
local header = Instance.new("Frame")
header.Size = UDim2.new(1, 0, 0, 30)
header.BackgroundColor3 = Color3.fromRGB(30, 33, 42)
header.BorderSizePixel = 0
header.Parent = mainFrame

local titleLbl = Instance.new("TextLabel")
titleLbl.Size = UDim2.new(1, -64, 1, 0)
titleLbl.Position = UDim2.new(0, 10, 0, 0)
titleLbl.BackgroundTransparency = 1
titleLbl.Font = Enum.Font.GothamBold
titleLbl.Text = "Infinitey"
titleLbl.TextColor3 = Color3.fromRGB(238, 242, 250)
titleLbl.TextSize = 13
titleLbl.TextXAlignment = Enum.TextXAlignment.Left
titleLbl.Parent = header

local hideBtn = Instance.new("TextButton")
hideBtn.Size = UDim2.new(0, 24, 0, 20)
hideBtn.Position = UDim2.new(1, -54, 0.5, -10)
hideBtn.BackgroundColor3 = Color3.fromRGB(46, 52, 66)
hideBtn.Font = Enum.Font.GothamBold
hideBtn.Text = "-"
hideBtn.TextColor3 = Color3.fromRGB(230, 235, 245)
hideBtn.TextSize = 14
hideBtn.Parent = header
Instance.new("UICorner", hideBtn).CornerRadius = UDim.new(0, 5)

local closeBtn = Instance.new("TextButton")
closeBtn.Size = UDim2.new(0, 24, 0, 20)
closeBtn.Position = UDim2.new(1, -27, 0.5, -10)
closeBtn.BackgroundColor3 = Color3.fromRGB(150, 52, 56)
closeBtn.Font = Enum.Font.GothamBold
closeBtn.Text = "X"
closeBtn.TextColor3 = Color3.fromRGB(255, 255, 255)
closeBtn.TextSize = 11
closeBtn.Parent = header
Instance.new("UICorner", closeBtn).CornerRadius = UDim.new(0, 5)

-- Tab Bar (26px)
local tabBar = Instance.new("Frame")
tabBar.Size = UDim2.new(1, -12, 0, 26)
tabBar.Position = UDim2.new(0, 6, 0, 34)
tabBar.BackgroundTransparency = 1
tabBar.Parent = mainFrame

local tabLayout = Instance.new("UIListLayout", tabBar)
tabLayout.FillDirection = Enum.FillDirection.Horizontal
tabLayout.Padding = UDim.new(0, 6)

-- Content Area
local contentArea = Instance.new("Frame")
contentArea.Size = UDim2.new(1, -12, 1, -68)
contentArea.Position = UDim2.new(0, 6, 0, 64)
contentArea.BackgroundTransparency = 1
contentArea.Parent = mainFrame

-- Page 1: Tools
local toolsPage = Instance.new("Frame")
toolsPage.Size = UDim2.fromScale(1, 1)
toolsPage.BackgroundTransparency = 1
toolsPage.Parent = contentArea

local searchBox = Instance.new("TextBox")
searchBox.Size = UDim2.new(1, 0, 0, 26)
searchBox.BackgroundColor3 = Color3.fromRGB(32, 36, 46)
searchBox.PlaceholderText = "Search tools..."
searchBox.PlaceholderColor3 = Color3.fromRGB(130, 140, 158)
searchBox.Text = ""
searchBox.TextColor3 = Color3.fromRGB(235, 240, 248)
searchBox.Font = Enum.Font.Gotham
searchBox.TextSize = 12
searchBox.ClearTextOnFocus = false
searchBox.TextXAlignment = Enum.TextXAlignment.Left
searchBox.Parent = toolsPage
Instance.new("UICorner", searchBox).CornerRadius = UDim.new(0, 6)
local sPad = Instance.new("UIPadding", searchBox)
sPad.PaddingLeft = UDim.new(0, 8)
sPad.PaddingRight = UDim.new(0, 8)

local toolsList = Instance.new("ScrollingFrame")
toolsList.Size = UDim2.new(1, 0, 1, -32)
toolsList.Position = UDim2.new(0, 0, 0, 32)
toolsList.BackgroundTransparency = 1
toolsList.ScrollBarThickness = 3
toolsList.ScrollBarImageColor3 = Color3.fromRGB(80, 90, 110)
toolsList.CanvasSize = UDim2.new(0, 0, 0, 0)
toolsList.AutomaticCanvasSize = Enum.AutomaticSize.Y
toolsList.Parent = toolsPage

local toolsLayout = Instance.new("UIListLayout", toolsList)
toolsLayout.Padding = UDim.new(0, 4)

-- Page 1b: Scripts (Agent-made / custom scripts from scripts.json + infinitey_scripts/)
local scriptsPage = Instance.new("Frame")
scriptsPage.Size = UDim2.fromScale(1, 1)
scriptsPage.BackgroundTransparency = 1
scriptsPage.Visible = false
scriptsPage.Parent = contentArea

local scriptsHeader = Instance.new("Frame")
scriptsHeader.Size = UDim2.new(1, 0, 0, 24)
scriptsHeader.BackgroundTransparency = 1
scriptsHeader.Parent = scriptsPage

local scriptsInfoLbl = Instance.new("TextLabel")
scriptsInfoLbl.Size = UDim2.new(1, -66, 1, 0)
scriptsInfoLbl.BackgroundTransparency = 1
scriptsInfoLbl.Font = Enum.Font.Gotham
scriptsInfoLbl.Text = "Agent & Custom Scripts"
scriptsInfoLbl.TextColor3 = Color3.fromRGB(160, 170, 188)
scriptsInfoLbl.TextSize = 11
scriptsInfoLbl.TextXAlignment = Enum.TextXAlignment.Left
scriptsInfoLbl.Parent = scriptsHeader

local refreshScriptsBtn = Instance.new("TextButton")
refreshScriptsBtn.Size = UDim2.new(0, 60, 0, 22)
refreshScriptsBtn.Position = UDim2.new(1, -60, 0, 1)
refreshScriptsBtn.BackgroundColor3 = Color3.fromRGB(46, 52, 66)
refreshScriptsBtn.Font = Enum.Font.GothamMedium
refreshScriptsBtn.Text = "Refresh"
refreshScriptsBtn.TextColor3 = Color3.fromRGB(230, 235, 245)
refreshScriptsBtn.TextSize = 11
refreshScriptsBtn.Parent = scriptsHeader
Instance.new("UICorner", refreshScriptsBtn).CornerRadius = UDim.new(0, 5)

local scriptsList = Instance.new("ScrollingFrame")
scriptsList.Size = UDim2.new(1, 0, 1, -28)
scriptsList.Position = UDim2.new(0, 0, 0, 28)
scriptsList.BackgroundTransparency = 1
scriptsList.ScrollBarThickness = 3
scriptsList.ScrollBarImageColor3 = Color3.fromRGB(80, 90, 110)
scriptsList.CanvasSize = UDim2.new(0, 0, 0, 0)
scriptsList.AutomaticCanvasSize = Enum.AutomaticSize.Y
scriptsList.Parent = scriptsPage

local scriptsLayout = Instance.new("UIListLayout", scriptsList)
scriptsLayout.Padding = UDim.new(0, 4)

-- Page 2: Built-in Logs
local logsPage = Instance.new("Frame")
logsPage.Size = UDim2.fromScale(1, 1)
logsPage.BackgroundTransparency = 1
logsPage.Visible = false
logsPage.Parent = contentArea

local clearLogsBtn = Instance.new("TextButton")
clearLogsBtn.Size = UDim2.new(0, 56, 0, 22)
clearLogsBtn.Position = UDim2.new(1, -56, 0, 0)
clearLogsBtn.BackgroundColor3 = Color3.fromRGB(46, 52, 66)
clearLogsBtn.Font = Enum.Font.GothamMedium
clearLogsBtn.Text = "Clear"
clearLogsBtn.TextColor3 = Color3.fromRGB(230, 235, 245)
clearLogsBtn.TextSize = 11
clearLogsBtn.Parent = logsPage
Instance.new("UICorner", clearLogsBtn).CornerRadius = UDim.new(0, 5)

local logsInfoLbl = Instance.new("TextLabel")
logsInfoLbl.Size = UDim2.new(1, -64, 0, 22)
logsInfoLbl.BackgroundTransparency = 1
logsInfoLbl.Font = Enum.Font.Gotham
logsInfoLbl.Text = "Live Output"
logsInfoLbl.TextColor3 = Color3.fromRGB(160, 170, 188)
logsInfoLbl.TextSize = 11
logsInfoLbl.TextXAlignment = Enum.TextXAlignment.Left
logsInfoLbl.Parent = logsPage

local logsList = Instance.new("ScrollingFrame")
logsList.Size = UDim2.new(1, 0, 1, -26)
logsList.Position = UDim2.new(0, 0, 0, 26)
logsList.BackgroundColor3 = Color3.fromRGB(16, 18, 24)
logsList.BorderSizePixel = 0
logsList.ScrollBarThickness = 3
logsList.ScrollBarImageColor3 = Color3.fromRGB(80, 90, 110)
logsList.CanvasSize = UDim2.new(0, 0, 0, 0)
logsList.AutomaticCanvasSize = Enum.AutomaticSize.Y
logsList.Parent = logsPage
Instance.new("UICorner", logsList).CornerRadius = UDim.new(0, 6)

local logsLayout = Instance.new("UIListLayout", logsList)
logsLayout.Padding = UDim.new(0, 2)
local lPad = Instance.new("UIPadding", logsList)
lPad.PaddingLeft = UDim.new(0, 6)
lPad.PaddingRight = UDim.new(0, 6)
lPad.PaddingTop = UDim.new(0, 4)

-- Page 3: MCP Bridge
local mcpPage = Instance.new("Frame")
mcpPage.Size = UDim2.fromScale(1, 1)
mcpPage.BackgroundTransparency = 1
mcpPage.Visible = false
mcpPage.Parent = contentArea

local hostInput = Instance.new("TextBox")
hostInput.Size = UDim2.new(1, 0, 0, 28)
hostInput.Position = UDim2.new(0, 0, 0, 4)
hostInput.BackgroundColor3 = Color3.fromRGB(32, 36, 46)
hostInput.PlaceholderText = "Laptop IP (e.g. 10.184.41.251)"
hostInput.PlaceholderColor3 = Color3.fromRGB(130, 140, 158)
hostInput.Text = (env.InfiniteyMCPConfig and env.InfiniteyMCPConfig.host) or "127.0.0.1"
hostInput.TextColor3 = Color3.fromRGB(235, 240, 248)
hostInput.Font = Enum.Font.Gotham
hostInput.TextSize = 12
hostInput.ClearTextOnFocus = false
hostInput.Parent = mcpPage
Instance.new("UICorner", hostInput).CornerRadius = UDim.new(0, 6)

local portInput = Instance.new("TextBox")
portInput.Size = UDim2.new(1, 0, 0, 28)
portInput.Position = UDim2.new(0, 0, 0, 38)
portInput.BackgroundColor3 = Color3.fromRGB(32, 36, 46)
portInput.PlaceholderText = "Port (38451)"
portInput.PlaceholderColor3 = Color3.fromRGB(130, 140, 158)
portInput.Text = tostring((env.InfiniteyMCPConfig and env.InfiniteyMCPConfig.port) or 38451)
portInput.TextColor3 = Color3.fromRGB(235, 240, 248)
portInput.Font = Enum.Font.Gotham
portInput.TextSize = 12
portInput.ClearTextOnFocus = false
portInput.Parent = mcpPage
Instance.new("UICorner", portInput).CornerRadius = UDim.new(0, 6)

local mcpConnectBtn = Instance.new("TextButton")
mcpConnectBtn.Size = UDim2.new(0.62, -3, 0, 30)
mcpConnectBtn.Position = UDim2.new(0, 0, 0, 74)
mcpConnectBtn.BackgroundColor3 = Color3.fromRGB(46, 138, 87)
mcpConnectBtn.Font = Enum.Font.GothamBold
mcpConnectBtn.Text = "Connect MCP"
mcpConnectBtn.TextColor3 = Color3.fromRGB(255, 255, 255)
mcpConnectBtn.TextSize = 12
mcpConnectBtn.Parent = mcpPage
Instance.new("UICorner", mcpConnectBtn).CornerRadius = UDim.new(0, 6)

local autoConnect = savedMcp.autoConnect == true
local autoBtn = Instance.new("TextButton")
autoBtn.Size = UDim2.new(0.38, -3, 0, 30)
autoBtn.Position = UDim2.new(0.62, 3, 0, 74)
autoBtn.BackgroundColor3 = autoConnect and Color3.fromRGB(56, 107, 212) or Color3.fromRGB(46, 52, 66)
autoBtn.Font = Enum.Font.GothamBold
autoBtn.Text = autoConnect and "Auto: ON" or "Auto: OFF"
autoBtn.TextColor3 = Color3.fromRGB(255, 255, 255)
autoBtn.TextSize = 11
autoBtn.Parent = mcpPage
Instance.new("UICorner", autoBtn).CornerRadius = UDim.new(0, 6)

local mcpStatusLbl = Instance.new("TextLabel")
mcpStatusLbl.Size = UDim2.new(1, 0, 0, 32)
mcpStatusLbl.Position = UDim2.new(0, 0, 0, 110)
mcpStatusLbl.BackgroundTransparency = 1
mcpStatusLbl.Font = Enum.Font.Gotham
mcpStatusLbl.Text = "Use 127.0.0.1 on laptop, or your laptop IP on phone."
mcpStatusLbl.TextColor3 = Color3.fromRGB(160, 170, 188)
mcpStatusLbl.TextSize = 11
mcpStatusLbl.TextWrapped = true
mcpStatusLbl.TextXAlignment = Enum.TextXAlignment.Left
mcpStatusLbl.Parent = mcpPage

-- Built-in Log Capture
local MAX_LOG_LINES = 80
local logEntries = {}

local function appendLog(msg, color)
	local lbl = Instance.new("TextLabel")
	lbl.Size = UDim2.new(1, 0, 0, 0)
	lbl.AutomaticSize = Enum.AutomaticSize.Y
	lbl.BackgroundTransparency = 1
	lbl.Font = Enum.Font.Code
	lbl.Text = tostring(msg)
	lbl.TextColor3 = color or Color3.fromRGB(215, 222, 235)
	lbl.TextSize = 11
	lbl.TextWrapped = true
	lbl.TextXAlignment = Enum.TextXAlignment.Left
	lbl.Parent = logsList
	table.insert(logEntries, lbl)
	if #logEntries > MAX_LOG_LINES then
		local oldest = table.remove(logEntries, 1)
		if oldest then oldest:Destroy() end
	end
end

local connections = {}

table.insert(connections, LogService.MessageOut:Connect(function(message, msgType)
	local color = Color3.fromRGB(215, 222, 235)
	if msgType == Enum.MessageType.MessageWarning then
		color = Color3.fromRGB(240, 195, 85)
	elseif msgType == Enum.MessageType.MessageError then
		color = Color3.fromRGB(235, 95, 95)
	end
	appendLog(message, color)
end))

clearLogsBtn.MouseButton1Click:Connect(function()
	for _, lbl in ipairs(logEntries) do
		lbl:Destroy()
	end
	table.clear(logEntries)
end)

-- Tab Switching
local pages = { Tools = toolsPage, Scripts = scriptsPage, Logs = logsPage, MCP = mcpPage }
local tabButtons = {}

local function selectTab(name)
	for n, page in pairs(pages) do
		page.Visible = (n == name)
		tabButtons[n].BackgroundColor3 = (n == name)
			and Color3.fromRGB(56, 107, 212)
			or Color3.fromRGB(34, 38, 48)
	end
end

for _, name in ipairs({ "Tools", "Scripts", "Logs", "MCP" }) do
	local btn = Instance.new("TextButton")
	btn.Size = UDim2.new(0.25, -5, 1, 0)
	btn.BackgroundColor3 = Color3.fromRGB(34, 38, 48)
	btn.Font = Enum.Font.GothamBold
	btn.Text = name
	btn.TextColor3 = Color3.fromRGB(235, 240, 248)
	btn.TextSize = 11
	btn.Parent = tabBar
	Instance.new("UICorner", btn).CornerRadius = UDim.new(0, 6)
	btn.MouseButton1Click:Connect(function()
		selectTab(name)
	end)
	tabButtons[name] = btn
end
selectTab("Tools")

-- Tool Launcher
local function runTool(tool, btn, defaultLabel)
	btn.Text = "..."
	btn.BackgroundColor3 = Color3.fromRGB(70, 95, 140)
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
				btn.BackgroundColor3 = Color3.fromRGB(46, 138, 87)
			else
				btn.Text = "Err"
				btn.BackgroundColor3 = Color3.fromRGB(165, 55, 55)
				warn("[Infinitey] " .. tool.name .. " failed: " .. tostring(err))
			end
			task.delay(1.8, function()
				if btn and btn.Parent then
					btn.Text = defaultLabel
					btn.BackgroundColor3 = (defaultLabel == "Connect MCP")
						and Color3.fromRGB(46, 138, 87)
						or Color3.fromRGB(56, 107, 212)
				end
			end)
		end
	end)
end

local toolRows = {}
for _, tool in ipairs(TOOLS) do
	local row = Instance.new("Frame")
	row.Size = UDim2.new(1, -4, 0, 30)
	row.BackgroundColor3 = Color3.fromRGB(30, 34, 43)
	row.BorderSizePixel = 0
	row.Parent = toolsList
	Instance.new("UICorner", row).CornerRadius = UDim.new(0, 6)

	local nameLbl = Instance.new("TextLabel")
	nameLbl.Size = UDim2.new(1, -64, 1, 0)
	nameLbl.Position = UDim2.new(0, 8, 0, 0)
	nameLbl.BackgroundTransparency = 1
	nameLbl.Font = Enum.Font.GothamMedium
	nameLbl.Text = tool.name
	nameLbl.TextColor3 = Color3.fromRGB(235, 240, 248)
	nameLbl.TextSize = 12
	nameLbl.TextTruncate = Enum.TextTruncate.AtEnd
	nameLbl.TextXAlignment = Enum.TextXAlignment.Left
	nameLbl.Parent = row

	local runBtn = Instance.new("TextButton")
	runBtn.Size = UDim2.new(0, 52, 0, 22)
	runBtn.Position = UDim2.new(1, -56, 0.5, -11)
	runBtn.BackgroundColor3 = Color3.fromRGB(56, 107, 212)
	runBtn.Font = Enum.Font.GothamBold
	runBtn.Text = "Run"
	runBtn.TextColor3 = Color3.fromRGB(255, 255, 255)
	runBtn.TextSize = 11
	runBtn.Parent = row
	Instance.new("UICorner", runBtn).CornerRadius = UDim.new(0, 5)

	runBtn.MouseButton1Click:Connect(function()
		runTool(tool, runBtn, "Run")
	end)

	table.insert(toolRows, { name = string.lower(tool.name), row = row })
end

searchBox:GetPropertyChangedSignal("Text"):Connect(function()
	local q = string.lower(searchBox.Text or "")
	for _, entry in ipairs(toolRows) do
		entry.row.Visible = (q == "") or (string.find(entry.name, q, 1, true) ~= nil)
	end
end)

-- Scripts Tab Loader (scripts.json + local infinitey_scripts/)
local function createScriptRow(entry)
	local row = Instance.new("Frame")
	row.Size = UDim2.new(1, -4, 0, 30)
	row.BackgroundColor3 = Color3.fromRGB(30, 34, 43)
	row.BorderSizePixel = 0
	row.Parent = scriptsList
	Instance.new("UICorner", row).CornerRadius = UDim.new(0, 6)

	local nameLbl = Instance.new("TextLabel")
	nameLbl.Size = UDim2.new(1, -64, 1, 0)
	nameLbl.Position = UDim2.new(0, 8, 0, 0)
	nameLbl.BackgroundTransparency = 1
	nameLbl.Font = Enum.Font.GothamMedium
	nameLbl.Text = entry.name
	nameLbl.TextColor3 = Color3.fromRGB(235, 240, 248)
	nameLbl.TextSize = 12
	nameLbl.TextTruncate = Enum.TextTruncate.AtEnd
	nameLbl.TextXAlignment = Enum.TextXAlignment.Left
	nameLbl.Parent = row

	local runBtn = Instance.new("TextButton")
	runBtn.Size = UDim2.new(0, 52, 0, 22)
	runBtn.Position = UDim2.new(1, -56, 0.5, -11)
	runBtn.BackgroundColor3 = Color3.fromRGB(56, 107, 212)
	runBtn.Font = Enum.Font.GothamBold
	runBtn.Text = "Run"
	runBtn.TextColor3 = Color3.fromRGB(255, 255, 255)
	runBtn.TextSize = 11
	runBtn.Parent = row
	Instance.new("UICorner", runBtn).CornerRadius = UDim.new(0, 5)

	runBtn.MouseButton1Click:Connect(function()
		runTool(entry, runBtn, "Run")
	end)
end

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
					createScriptRow({
						name = tostring(item.name),
						path = tostring(item.path),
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
						createScriptRow({
							name = "[Local] " .. fileName,
							path = "infinitey_scripts/" .. fileName,
						})
						count += 1
					end
				end
			end
		end
	end

	if count == 0 then
		local emptyLbl = Instance.new("TextLabel")
		emptyLbl.Size = UDim2.new(1, 0, 0, 28)
		emptyLbl.BackgroundTransparency = 1
		emptyLbl.Font = Enum.Font.Gotham
		emptyLbl.Text = "No scripts found in scripts.json or infinitey_scripts/."
		emptyLbl.TextColor3 = Color3.fromRGB(150, 160, 178)
		emptyLbl.TextSize = 11
		emptyLbl.Parent = scriptsList
	end
end

refreshScriptsBtn.MouseButton1Click:Connect(refreshScriptsTab)
task.spawn(refreshScriptsTab)

local function connectMcpFromInputs()
	local h = hostInput.Text ~= "" and hostInput.Text or "127.0.0.1"
	local p = tonumber(portInput.Text) or 38451
	env.InfiniteyMCPConfig = { host = h, port = p }
	saveMcpConfig({ host = h, port = p, autoConnect = autoConnect })
	mcpStatusLbl.Text = "Connecting to " .. h .. ":" .. tostring(p) .. "..."
	runTool({ name = "MCP Bridge", path = "mcp_bridge.lua" }, mcpConnectBtn, "Connect MCP")
end

mcpConnectBtn.MouseButton1Click:Connect(function()
	if not savedMcp.host then
		autoConnect = true
		autoBtn.Text = "Auto: ON"
		autoBtn.BackgroundColor3 = Color3.fromRGB(56, 107, 212)
	end
	connectMcpFromInputs()
end)

autoBtn.MouseButton1Click:Connect(function()
	autoConnect = not autoConnect
	autoBtn.Text = autoConnect and "Auto: ON" or "Auto: OFF"
	autoBtn.BackgroundColor3 = autoConnect and Color3.fromRGB(56, 107, 212) or Color3.fromRGB(46, 52, 66)
	local h = hostInput.Text ~= "" and hostInput.Text or "127.0.0.1"
	local p = tonumber(portInput.Text) or 38451
	saveMcpConfig({ host = h, port = p, autoConnect = autoConnect })
end)

-- Hide / Open / Close
local function setHubVisible(visible)
	mainFrame.Visible = visible
	toggleStroke.Color = visible
		and Color3.fromRGB(68, 114, 210)
		or Color3.fromRGB(95, 105, 125)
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

closeBtn.MouseButton1Click:Connect(function()
	env.InfiniteyHubStop()
end)

-- Draggable helper (Mouse + Touch)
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
			if delta.Magnitude > 6 then
				moved = true
			end
			target.Position = UDim2.new(
				startPos.X.Scale,
				startPos.X.Offset + delta.X,
				startPos.Y.Scale,
				startPos.Y.Offset + delta.Y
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
