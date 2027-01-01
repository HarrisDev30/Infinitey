-- Infinitey Hub UI
-- In-game launcher for all Infinitey tools (Dex, SimpleSpy, Infinite Yield, F3X, Loggers, MCP Bridge, etc.)

local Players = game:GetService("Players")
local CoreGui = game:GetService("CoreGui")
local UserInputService = game:GetService("UserInputService")
local TweenService = game:GetService("TweenService")

local getgenvFn = (type(getgenv) == "function" and getgenv) or function() return _G end
local env = getgenvFn()

if type(env.InfiniteyHubStop) == "function" then
	pcall(env.InfiniteyHubStop)
end

local config = env.InfiniteyHubConfig or {}
local BASE_URL = config.baseUrl or "https://raw.githubusercontent.com/HarrisDev30/Infinitey/main/"

local TOOLS = {
	{
		id = "iy",
		name = "Infinite Yield",
		category = "Admin & FE",
		path = "iyfd.lua",
		desc = "Classic FE admin command bar with 300+ commands (fly, noclip, esp, teleport, etc.).",
	},
	{
		id = "dex",
		name = "Dex Explorer",
		category = "Explorer & Spy",
		path = "dex.lua",
		desc = "Inspect the live DataModel hierarchy, properties, and scripts in-game.",
	},
	{
		id = "dexpp",
		name = "Dex++",
		category = "Explorer & Spy",
		path = "dexplusplus.lua",
		desc = "Enhanced Dex Explorer with extra script viewer and property tools.",
	},
	{
		id = "simplespy",
		name = "SimpleSpy V3",
		category = "Explorer & Spy",
		path = "SimpleSpyV3/main.lua",
		desc = "Capture RemoteEvent and RemoteFunction calls and generate replay scripts.",
	},
	{
		id = "f3x",
		name = "F3X Building Tools",
		category = "Admin & FE",
		path = "f3x.lua",
		desc = "In-game part building, moving, resizing, coloring, and mesh editing tools.",
	},
	{
		id = "console",
		name = "Console",
		category = "Logging & Debug",
		path = "console.lua",
		desc = "Custom in-game developer console for viewing outputs, warnings, and errors.",
	},
	{
		id = "executor",
		name = "In-Game Executor",
		category = "Logging & Debug",
		path = "executor.lua",
		desc = "Lightweight Luau script editor and runner inside the game.",
	},
	{
		id = "animlogger",
		name = "Animation Logger",
		category = "Logging & Debug",
		path = "animationlogger.lua",
		desc = "Log AnimationIds played by characters and copy asset IDs.",
	},
	{
		id = "audiologger",
		name = "Audio Logger",
		category = "Logging & Debug",
		path = "audiologger.lua",
		desc = "Capture Sound asset IDs playing in the current game.",
	},
	{
		id = "serverscanner",
		name = "Server Scanner",
		category = "Utility & MCP",
		path = "serverscanner.lua",
		desc = "Scan and inspect active servers for the current place.",
	},
	{
		id = "saveinstance",
		name = "Universal SaveInstance",
		category = "Utility & MCP",
		path = "UniversalSynSaveInstance.lua",
		invokeReturn = true,
		desc = "Save/download the current Roblox place and scripts to your executor workspace.",
	},
	{
		id = "advdecompiler",
		name = "Advanced Decompiler V3",
		category = "Explorer & Spy",
		path = "AdvancedDecompilerV3/init.lua",
		desc = "Loads AdvancedDecompilerV3 and registers the decompile() function.",
	},
	{
		id = "konstant",
		name = "Konstant Decompiler",
		category = "Explorer & Spy",
		path = "konstant.lua",
		desc = "Bytecode-to-Luau decompiler powered by the Konstant API.",
	},
	{
		id = "wallwalker",
		name = "Wall Walker",
		category = "Admin & FE",
		path = "wallwalker.lua",
		desc = "FE gravity/wall-walking controller for walking on walls and ceilings.",
	},
	{
		id = "vr",
		name = "VR Script",
		category = "Admin & FE",
		path = "vr.lua",
		desc = "FE VR mode / hand & head controller emulation script.",
	},
	{
		id = "mcp",
		name = "MCP Bridge",
		category = "Utility & MCP",
		path = "mcp_bridge.lua",
		desc = "Connect this Roblox client to OpenCode / MCP on your laptop.",
	},
}

local CATEGORIES = { "All", "Explorer & Spy", "Admin & FE", "Logging & Debug", "Utility & MCP" }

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
	local url = BASE_URL .. relPath
	return game:HttpGet(url, true)
end

local function launchTool(tool, statusBtn)
	if statusBtn then
		statusBtn.Text = "Loading..."
		statusBtn.BackgroundColor3 = Color3.fromRGB(70, 95, 140)
	end

	task.spawn(function()
		local ok, err = pcall(function()
			local src = loadScriptSource(tool.path)
			local fn, compileErr = loadstring(src, tool.name)
			if not fn then
				error(compileErr or "Failed to compile")
			end
			local ret = fn()
			if tool.invokeReturn and type(ret) == "function" then
				ret()
			end
		end)

		if statusBtn and statusBtn.Parent then
			if ok then
				statusBtn.Text = "Launched"
				statusBtn.BackgroundColor3 = Color3.fromRGB(46, 138, 87)
			else
				statusBtn.Text = "Error"
				statusBtn.BackgroundColor3 = Color3.fromRGB(165, 55, 55)
				warn("[Infinitey Hub] Failed to launch " .. tool.name .. ": " .. tostring(err))
			end
			task.delay(2.2, function()
				if statusBtn and statusBtn.Parent then
					statusBtn.Text = "Launch"
					statusBtn.BackgroundColor3 = Color3.fromRGB(56, 107, 212)
				end
			end)
		end
	end)
end

-- Build UI
local screenGui = Instance.new("ScreenGui")
screenGui.Name = "InfiniteyHubGui"
screenGui.ResetOnSpawn = false
screenGui.ZIndexBehavior = Enum.ZIndexBehavior.Sibling
screenGui.Parent = getGuiParent()

local mainFrame = Instance.new("Frame")
mainFrame.Name = "MainFrame"
mainFrame.Size = UDim2.new(0, 520, 0, 440)
mainFrame.Position = UDim2.new(0.5, -260, 0.5, -220)
mainFrame.BackgroundColor3 = Color3.fromRGB(20, 22, 28)
mainFrame.BorderSizePixel = 0
mainFrame.ClipsDescendants = true
mainFrame.Parent = screenGui

local mainCorner = Instance.new("UICorner")
mainCorner.CornerRadius = UDim.new(0, 10)
mainCorner.Parent = mainFrame

local mainStroke = Instance.new("UIStroke")
mainStroke.Color = Color3.fromRGB(48, 54, 68)
mainStroke.Thickness = 1
mainStroke.Parent = mainFrame

-- Header
local header = Instance.new("Frame")
header.Name = "Header"
header.Size = UDim2.new(1, 0, 0, 40)
header.BackgroundColor3 = Color3.fromRGB(28, 31, 40)
header.BorderSizePixel = 0
header.Parent = mainFrame

local titleLabel = Instance.new("TextLabel")
titleLabel.Size = UDim2.new(1, -90, 1, 0)
titleLabel.Position = UDim2.new(0, 14, 0, 0)
titleLabel.BackgroundTransparency = 1
titleLabel.Font = Enum.Font.GothamBold
titleLabel.Text = "Infinitey Hub"
titleLabel.TextColor3 = Color3.fromRGB(238, 242, 250)
titleLabel.TextSize = 15
titleLabel.TextXAlignment = Enum.TextXAlignment.Left
titleLabel.Parent = header

local minBtn = Instance.new("TextButton")
minBtn.Size = UDim2.new(0, 30, 0, 26)
minBtn.Position = UDim2.new(1, -70, 0.5, -13)
minBtn.BackgroundColor3 = Color3.fromRGB(42, 47, 60)
minBtn.Font = Enum.Font.GothamBold
minBtn.Text = "-"
minBtn.TextColor3 = Color3.fromRGB(220, 225, 235)
minBtn.TextSize = 16
minBtn.Parent = header
Instance.new("UICorner", minBtn).CornerRadius = UDim.new(0, 6)

local closeBtn = Instance.new("TextButton")
closeBtn.Size = UDim2.new(0, 30, 0, 26)
closeBtn.Position = UDim2.new(1, -36, 0.5, -13)
closeBtn.BackgroundColor3 = Color3.fromRGB(150, 50, 55)
closeBtn.Font = Enum.Font.GothamBold
closeBtn.Text = "X"
closeBtn.TextColor3 = Color3.fromRGB(255, 255, 255)
closeBtn.TextSize = 13
closeBtn.Parent = header
Instance.new("UICorner", closeBtn).CornerRadius = UDim.new(0, 6)

-- Body Container
local body = Instance.new("Frame")
body.Name = "Body"
body.Size = UDim2.new(1, 0, 1, -40)
body.Position = UDim2.new(0, 0, 0, 40)
body.BackgroundTransparency = 1
body.Parent = mainFrame

-- Search Box
local searchBox = Instance.new("TextBox")
searchBox.Size = UDim2.new(1, -24, 0, 32)
searchBox.Position = UDim2.new(0, 12, 0, 10)
searchBox.BackgroundColor3 = Color3.fromRGB(30, 34, 44)
searchBox.PlaceholderText = "Search tools (e.g. dex, spy, admin, f3x, save)..."
searchBox.PlaceholderColor3 = Color3.fromRGB(125, 134, 152)
searchBox.Text = ""
searchBox.TextColor3 = Color3.fromRGB(235, 240, 248)
searchBox.Font = Enum.Font.Gotham
searchBox.TextSize = 13
searchBox.ClearTextOnFocus = false
searchBox.TextXAlignment = Enum.TextXAlignment.Left
searchBox.Parent = body
Instance.new("UICorner", searchBox).CornerRadius = UDim.new(0, 7)

local searchPad = Instance.new("UIPadding")
searchPad.PaddingLeft = UDim.new(0, 10)
searchPad.PaddingRight = UDim.new(0, 10)
searchPad.Parent = searchBox

-- Category Tabs
local tabBar = Instance.new("ScrollingFrame")
tabBar.Size = UDim2.new(1, -24, 0, 30)
tabBar.Position = UDim2.new(0, 12, 0, 48)
tabBar.BackgroundTransparency = 1
tabBar.ScrollBarThickness = 0
tabBar.CanvasSize = UDim2.new(0, 0, 0, 0)
tabBar.AutomaticCanvasSize = Enum.AutomaticSize.X
tabBar.ScrollingDirection = Enum.ScrollingDirection.X
tabBar.Parent = body

local tabLayout = Instance.new("UIListLayout")
tabLayout.FillDirection = Enum.FillDirection.Horizontal
tabLayout.Padding = UDim.new(0, 6)
tabLayout.Parent = tabBar

-- Tool List
local listFrame = Instance.new("ScrollingFrame")
listFrame.Size = UDim2.new(1, -24, 1, -138)
listFrame.Position = UDim2.new(0, 12, 0, 84)
listFrame.BackgroundTransparency = 1
listFrame.ScrollBarThickness = 4
listFrame.ScrollBarImageColor3 = Color3.fromRGB(80, 90, 110)
listFrame.CanvasSize = UDim2.new(0, 0, 0, 0)
listFrame.AutomaticCanvasSize = Enum.AutomaticSize.Y
listFrame.Parent = body

local listLayout = Instance.new("UIListLayout")
listLayout.Padding = UDim.new(0, 8)
listLayout.Parent = listFrame

-- MCP Quick Footer
local mcpBar = Instance.new("Frame")
mcpBar.Size = UDim2.new(1, -24, 0, 38)
mcpBar.Position = UDim2.new(0, 12, 1, -46)
mcpBar.BackgroundColor3 = Color3.fromRGB(28, 32, 42)
mcpBar.BorderSizePixel = 0
mcpBar.Parent = body
Instance.new("UICorner", mcpBar).CornerRadius = UDim.new(0, 8)

local hostInput = Instance.new("TextBox")
hostInput.Size = UDim2.new(1, -195, 0, 26)
hostInput.Position = UDim2.new(0, 8, 0.5, -13)
hostInput.BackgroundColor3 = Color3.fromRGB(20, 23, 30)
hostInput.PlaceholderText = "MCP Host IP (e.g. 10.184.41.251)"
hostInput.PlaceholderColor3 = Color3.fromRGB(120, 128, 145)
hostInput.Text = (env.InfiniteyMCPConfig and env.InfiniteyMCPConfig.host) or "127.0.0.1"
hostInput.TextColor3 = Color3.fromRGB(230, 236, 246)
hostInput.Font = Enum.Font.Gotham
hostInput.TextSize = 12
hostInput.ClearTextOnFocus = false
hostInput.Parent = mcpBar
Instance.new("UICorner", hostInput).CornerRadius = UDim.new(0, 6)

local portInput = Instance.new("TextBox")
portInput.Size = UDim2.new(0, 62, 0, 26)
portInput.Position = UDim2.new(1, -180, 0.5, -13)
portInput.BackgroundColor3 = Color3.fromRGB(20, 23, 30)
portInput.PlaceholderText = "38451"
portInput.Text = tostring((env.InfiniteyMCPConfig and env.InfiniteyMCPConfig.port) or 38451)
portInput.TextColor3 = Color3.fromRGB(230, 236, 246)
portInput.Font = Enum.Font.Gotham
portInput.TextSize = 12
portInput.ClearTextOnFocus = false
portInput.Parent = mcpBar
Instance.new("UICorner", portInput).CornerRadius = UDim.new(0, 6)

local mcpConnectBtn = Instance.new("TextButton")
mcpConnectBtn.Size = UDim2.new(0, 104, 0, 26)
mcpConnectBtn.Position = UDim2.new(1, -112, 0.5, -13)
mcpConnectBtn.BackgroundColor3 = Color3.fromRGB(46, 138, 87)
mcpConnectBtn.Font = Enum.Font.GothamBold
mcpConnectBtn.Text = "Connect MCP"
mcpConnectBtn.TextColor3 = Color3.fromRGB(255, 255, 255)
mcpConnectBtn.TextSize = 12
mcpConnectBtn.Parent = mcpBar
Instance.new("UICorner", mcpConnectBtn).CornerRadius = UDim.new(0, 6)

-- State & Filtering
local activeCategory = "All"
local tabButtons = {}
local toolCards = {}

local function refreshFilter()
	local query = string.lower(searchBox.Text or "")
	for _, entry in ipairs(toolCards) do
		local t = entry.tool
		local catMatch = (activeCategory == "All") or (t.category == activeCategory)
		local textMatch = (query == "")
			or string.find(string.lower(t.name), query, 1, true)
			or string.find(string.lower(t.desc), query, 1, true)
			or string.find(string.lower(t.category), query, 1, true)
		entry.card.Visible = catMatch and (textMatch ~= nil)
	end
end

for _, cat in ipairs(CATEGORIES) do
	local btn = Instance.new("TextButton")
	btn.Size = UDim2.new(0, 0, 1, 0)
	btn.AutomaticSize = Enum.AutomaticSize.X
	btn.BackgroundColor3 = (cat == activeCategory) and Color3.fromRGB(56, 107, 212) or Color3.fromRGB(32, 36, 46)
	btn.Font = Enum.Font.GothamMedium
	btn.Text = cat
	btn.TextColor3 = Color3.fromRGB(235, 240, 248)
	btn.TextSize = 12
	btn.Parent = tabBar
	Instance.new("UICorner", btn).CornerRadius = UDim.new(0, 6)

	local pad = Instance.new("UIPadding", btn)
	pad.PaddingLeft = UDim.new(0, 10)
	pad.PaddingRight = UDim.new(0, 10)

	btn.MouseButton1Click:Connect(function()
		activeCategory = cat
		for c, b in pairs(tabButtons) do
			b.BackgroundColor3 = (c == activeCategory) and Color3.fromRGB(56, 107, 212) or Color3.fromRGB(32, 36, 46)
		end
		refreshFilter()
	end)

	tabButtons[cat] = btn
end

for _, tool in ipairs(TOOLS) do
	local card = Instance.new("Frame")
	card.Size = UDim2.new(1, -6, 0, 64)
	card.BackgroundColor3 = Color3.fromRGB(28, 32, 41)
	card.BorderSizePixel = 0
	card.Parent = listFrame
	Instance.new("UICorner", card).CornerRadius = UDim.new(0, 8)

	local nameLbl = Instance.new("TextLabel")
	nameLbl.Size = UDim2.new(1, -110, 0, 22)
	nameLbl.Position = UDim2.new(0, 12, 0, 8)
	nameLbl.BackgroundTransparency = 1
	nameLbl.Font = Enum.Font.GothamBold
	nameLbl.Text = tool.name .. "  [" .. tool.category .. "]"
	nameLbl.TextColor3 = Color3.fromRGB(238, 242, 250)
	nameLbl.TextSize = 13
	nameLbl.TextXAlignment = Enum.TextXAlignment.Left
	nameLbl.Parent = card

	local descLbl = Instance.new("TextLabel")
	descLbl.Size = UDim2.new(1, -110, 0, 28)
	descLbl.Position = UDim2.new(0, 12, 0, 29)
	descLbl.BackgroundTransparency = 1
	descLbl.Font = Enum.Font.Gotham
	descLbl.Text = tool.desc
	descLbl.TextColor3 = Color3.fromRGB(165, 174, 192)
	descLbl.TextSize = 11
	descLbl.TextWrapped = true
	descLbl.TextXAlignment = Enum.TextXAlignment.Left
	descLbl.TextYAlignment = Enum.TextYAlignment.Top
	descLbl.Parent = card

	local launchBtn = Instance.new("TextButton")
	launchBtn.Size = UDim2.new(0, 84, 0, 30)
	launchBtn.Position = UDim2.new(1, -94, 0.5, -15)
	launchBtn.BackgroundColor3 = Color3.fromRGB(56, 107, 212)
	launchBtn.Font = Enum.Font.GothamBold
	launchBtn.Text = "Launch"
	launchBtn.TextColor3 = Color3.fromRGB(255, 255, 255)
	launchBtn.TextSize = 12
	launchBtn.Parent = card
	Instance.new("UICorner", launchBtn).CornerRadius = UDim.new(0, 6)

	launchBtn.MouseButton1Click:Connect(function()
		launchTool(tool, launchBtn)
	end)

	table.insert(toolCards, { tool = tool, card = card })
end

searchBox:GetPropertyChangedSignal("Text"):Connect(refreshFilter)

mcpConnectBtn.MouseButton1Click:Connect(function()
	env.InfiniteyMCPConfig = {
		host = hostInput.Text ~= "" and hostInput.Text or "127.0.0.1",
		port = tonumber(portInput.Text) or 38451,
	}
	launchTool({
		name = "MCP Bridge",
		path = "mcp_bridge.lua",
	}, mcpConnectBtn)
end)

-- Minimize / Close
local minimized = false
minBtn.MouseButton1Click:Connect(function()
	minimized = not minimized
	body.Visible = not minimized
	minBtn.Text = minimized and "+" or "-"
	local targetSize = minimized and UDim2.new(0, 520, 0, 40) or UDim2.new(0, 520, 0, 440)
	TweenService:Create(mainFrame, TweenInfo.new(0.18, Enum.EasingStyle.Quad, Enum.EasingDirection.Out), {
		Size = targetSize,
	}):Play()
end)

local connections = {}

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

-- Dragging (Mouse + Touch)
local dragging = false
local dragStart, startPos

table.insert(connections, header.InputBegan:Connect(function(input)
	if input.UserInputType == Enum.UserInputType.MouseButton1 or input.UserInputType == Enum.UserInputType.Touch then
		dragging = true
		dragStart = input.Position
		startPos = mainFrame.Position
	end
end))

table.insert(connections, UserInputService.InputChanged:Connect(function(input)
	if dragging and (input.UserInputType == Enum.UserInputType.MouseMovement or input.UserInputType == Enum.UserInputType.Touch) then
		local delta = input.Position - dragStart
		mainFrame.Position = UDim2.new(
			startPos.X.Scale,
			startPos.X.Offset + delta.X,
			startPos.Y.Scale,
			startPos.Y.Offset + delta.Y
		)
	end
end))

table.insert(connections, UserInputService.InputEnded:Connect(function(input)
	if input.UserInputType == Enum.UserInputType.MouseButton1 or input.UserInputType == Enum.UserInputType.Touch then
		dragging = false
	end
end))

print("[Infinitey Hub] Loaded! Search and launch tools from the UI.")
