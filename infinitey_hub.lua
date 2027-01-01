-- Infinitey Hub UI (Mobile-Friendly + Toggleable)
-- In-game launcher for all Infinitey tools (Dex, SimpleSpy, Infinite Yield, F3X, Loggers, MCP Bridge, etc.)

local Players = game:GetService("Players")
local CoreGui = game:GetService("CoreGui")
local UserInputService = game:GetService("UserInputService")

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
		desc = "FE admin command bar with 300+ commands (fly, noclip, esp, etc.).",
	},
	{
		id = "dex",
		name = "Dex Explorer",
		category = "Explorer & Spy",
		path = "dex.lua",
		desc = "Inspect the live DataModel hierarchy, properties, and scripts.",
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
		desc = "Capture RemoteEvent/RemoteFunction calls and generate replay code.",
	},
	{
		id = "f3x",
		name = "F3X Building Tools",
		category = "Admin & FE",
		path = "f3x.lua",
		desc = "In-game part building, moving, resizing, and coloring tools.",
	},
	{
		id = "console",
		name = "Console",
		category = "Logging & Debug",
		path = "console.lua",
		desc = "In-game developer console for outputs, warnings, and errors.",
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
		desc = "Save/download the current Roblox place and scripts.",
	},
	{
		id = "advdecompiler",
		name = "Advanced Decompiler V3",
		category = "Explorer & Spy",
		path = "AdvancedDecompilerV3/init.lua",
		desc = "Loads AdvancedDecompilerV3 and registers decompile().",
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
		desc = "FE gravity controller for walking on walls and ceilings.",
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
		statusBtn.Text = "..."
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
				statusBtn.Text = "OK"
				statusBtn.BackgroundColor3 = Color3.fromRGB(46, 138, 87)
			else
				statusBtn.Text = "Err"
				statusBtn.BackgroundColor3 = Color3.fromRGB(165, 55, 55)
				warn("[Infinitey Hub] Failed to launch " .. tool.name .. ": " .. tostring(err))
			end
			task.delay(2.0, function()
				if statusBtn and statusBtn.Parent then
					statusBtn.Text = (tool.id == "mcp") and "Connect" or "Launch"
					statusBtn.BackgroundColor3 = (tool.id == "mcp")
						and Color3.fromRGB(46, 138, 87)
						or Color3.fromRGB(56, 107, 212)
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

-- Floating Toggle Button (always visible to hide/open the Hub)
local toggleBtn = Instance.new("TextButton")
toggleBtn.Name = "HubToggleBtn"
toggleBtn.Size = UDim2.new(0, 74, 0, 28)
toggleBtn.Position = UDim2.new(0, 12, 0, 56)
toggleBtn.BackgroundColor3 = Color3.fromRGB(34, 39, 52)
toggleBtn.Font = Enum.Font.GothamBold
toggleBtn.Text = "IY Hub"
toggleBtn.TextColor3 = Color3.fromRGB(238, 242, 250)
toggleBtn.TextSize = 12
toggleBtn.ZIndex = 20
toggleBtn.Parent = screenGui
Instance.new("UICorner", toggleBtn).CornerRadius = UDim.new(0, 14)

local toggleStroke = Instance.new("UIStroke")
toggleStroke.Color = Color3.fromRGB(70, 115, 215)
toggleStroke.Thickness = 1.5
toggleStroke.Parent = toggleBtn

-- Responsive Main Frame (fits mobile & desktop cleanly)
local mainFrame = Instance.new("Frame")
mainFrame.Name = "MainFrame"
mainFrame.AnchorPoint = Vector2.new(0.5, 0.5)
mainFrame.Size = UDim2.fromScale(0.92, 0.78)
mainFrame.Position = UDim2.fromScale(0.5, 0.5)
mainFrame.BackgroundColor3 = Color3.fromRGB(20, 22, 28)
mainFrame.BorderSizePixel = 0
mainFrame.ClipsDescendants = true
mainFrame.Parent = screenGui

local sizeConstraint = Instance.new("UISizeConstraint")
sizeConstraint.MinSize = Vector2.new(280, 250)
sizeConstraint.MaxSize = Vector2.new(430, 360)
sizeConstraint.Parent = mainFrame

Instance.new("UICorner", mainFrame).CornerRadius = UDim.new(0, 10)

local mainStroke = Instance.new("UIStroke")
mainStroke.Color = Color3.fromRGB(48, 54, 68)
mainStroke.Thickness = 1
mainStroke.Parent = mainFrame

-- Header (compact 34px)
local header = Instance.new("Frame")
header.Name = "Header"
header.Size = UDim2.new(1, 0, 0, 34)
header.BackgroundColor3 = Color3.fromRGB(28, 31, 40)
header.BorderSizePixel = 0
header.Parent = mainFrame

local titleLabel = Instance.new("TextLabel")
titleLabel.Size = UDim2.new(1, -76, 1, 0)
titleLabel.Position = UDim2.new(0, 10, 0, 0)
titleLabel.BackgroundTransparency = 1
titleLabel.Font = Enum.Font.GothamBold
titleLabel.Text = "Infinitey Hub"
titleLabel.TextColor3 = Color3.fromRGB(238, 242, 250)
titleLabel.TextSize = 14
titleLabel.TextXAlignment = Enum.TextXAlignment.Left
titleLabel.Parent = header

local hideBtn = Instance.new("TextButton")
hideBtn.Size = UDim2.new(0, 26, 0, 22)
hideBtn.Position = UDim2.new(1, -60, 0.5, -11)
hideBtn.BackgroundColor3 = Color3.fromRGB(42, 47, 60)
hideBtn.Font = Enum.Font.GothamBold
hideBtn.Text = "-"
hideBtn.TextColor3 = Color3.fromRGB(220, 225, 235)
hideBtn.TextSize = 15
hideBtn.Parent = header
Instance.new("UICorner", hideBtn).CornerRadius = UDim.new(0, 6)

local closeBtn = Instance.new("TextButton")
closeBtn.Size = UDim2.new(0, 26, 0, 22)
closeBtn.Position = UDim2.new(1, -30, 0.5, -11)
closeBtn.BackgroundColor3 = Color3.fromRGB(150, 50, 55)
closeBtn.Font = Enum.Font.GothamBold
closeBtn.Text = "X"
closeBtn.TextColor3 = Color3.fromRGB(255, 255, 255)
closeBtn.TextSize = 12
closeBtn.Parent = header
Instance.new("UICorner", closeBtn).CornerRadius = UDim.new(0, 6)

-- Body Container
local body = Instance.new("Frame")
body.Name = "Body"
body.Size = UDim2.new(1, 0, 1, -34)
body.Position = UDim2.new(0, 0, 0, 34)
body.BackgroundTransparency = 1
body.Parent = mainFrame

-- Search Box (compact 28px)
local searchBox = Instance.new("TextBox")
searchBox.Size = UDim2.new(1, -16, 0, 28)
searchBox.Position = UDim2.new(0, 8, 0, 8)
searchBox.BackgroundColor3 = Color3.fromRGB(30, 34, 44)
searchBox.PlaceholderText = "Search (dex, spy, admin, f3x, save)..."
searchBox.PlaceholderColor3 = Color3.fromRGB(125, 134, 152)
searchBox.Text = ""
searchBox.TextColor3 = Color3.fromRGB(235, 240, 248)
searchBox.Font = Enum.Font.Gotham
searchBox.TextSize = 12
searchBox.ClearTextOnFocus = false
searchBox.TextXAlignment = Enum.TextXAlignment.Left
searchBox.Parent = body
Instance.new("UICorner", searchBox).CornerRadius = UDim.new(0, 6)

local searchPad = Instance.new("UIPadding")
searchPad.PaddingLeft = UDim.new(0, 8)
searchPad.PaddingRight = UDim.new(0, 8)
searchPad.Parent = searchBox

-- Category Tabs (compact 26px)
local tabBar = Instance.new("ScrollingFrame")
tabBar.Size = UDim2.new(1, -16, 0, 26)
tabBar.Position = UDim2.new(0, 8, 0, 42)
tabBar.BackgroundTransparency = 1
tabBar.ScrollBarThickness = 0
tabBar.CanvasSize = UDim2.new(0, 0, 0, 0)
tabBar.AutomaticCanvasSize = Enum.AutomaticSize.X
tabBar.ScrollingDirection = Enum.ScrollingDirection.X
tabBar.Parent = body

local tabLayout = Instance.new("UIListLayout")
tabLayout.FillDirection = Enum.FillDirection.Horizontal
tabLayout.Padding = UDim.new(0, 5)
tabLayout.Parent = tabBar

-- Tool List
local listFrame = Instance.new("ScrollingFrame")
listFrame.Size = UDim2.new(1, -16, 1, -118)
listFrame.Position = UDim2.new(0, 8, 0, 74)
listFrame.BackgroundTransparency = 1
listFrame.ScrollBarThickness = 3
listFrame.ScrollBarImageColor3 = Color3.fromRGB(80, 90, 110)
listFrame.CanvasSize = UDim2.new(0, 0, 0, 0)
listFrame.AutomaticCanvasSize = Enum.AutomaticSize.Y
listFrame.Parent = body

local listLayout = Instance.new("UIListLayout")
listLayout.Padding = UDim.new(0, 6)
listLayout.Parent = listFrame

-- MCP Quick Footer (compact 34px, responsive)
local mcpBar = Instance.new("Frame")
mcpBar.Size = UDim2.new(1, -16, 0, 34)
mcpBar.Position = UDim2.new(0, 8, 1, -40)
mcpBar.BackgroundColor3 = Color3.fromRGB(28, 32, 42)
mcpBar.BorderSizePixel = 0
mcpBar.Parent = body
Instance.new("UICorner", mcpBar).CornerRadius = UDim.new(0, 7)

local hostInput = Instance.new("TextBox")
hostInput.Size = UDim2.new(1, -142, 0, 24)
hostInput.Position = UDim2.new(0, 6, 0.5, -12)
hostInput.BackgroundColor3 = Color3.fromRGB(20, 23, 30)
hostInput.PlaceholderText = "Host IP"
hostInput.PlaceholderColor3 = Color3.fromRGB(120, 128, 145)
hostInput.Text = (env.InfiniteyMCPConfig and env.InfiniteyMCPConfig.host) or "127.0.0.1"
hostInput.TextColor3 = Color3.fromRGB(230, 236, 246)
hostInput.Font = Enum.Font.Gotham
hostInput.TextSize = 11
hostInput.ClearTextOnFocus = false
hostInput.Parent = mcpBar
Instance.new("UICorner", hostInput).CornerRadius = UDim.new(0, 5)

local portInput = Instance.new("TextBox")
portInput.Size = UDim2.new(0, 50, 0, 24)
portInput.Position = UDim2.new(1, -132, 0.5, -12)
portInput.BackgroundColor3 = Color3.fromRGB(20, 23, 30)
portInput.PlaceholderText = "38451"
portInput.Text = tostring((env.InfiniteyMCPConfig and env.InfiniteyMCPConfig.port) or 38451)
portInput.TextColor3 = Color3.fromRGB(230, 236, 246)
portInput.Font = Enum.Font.Gotham
portInput.TextSize = 11
portInput.ClearTextOnFocus = false
portInput.Parent = mcpBar
Instance.new("UICorner", portInput).CornerRadius = UDim.new(0, 5)

local mcpConnectBtn = Instance.new("TextButton")
mcpConnectBtn.Size = UDim2.new(0, 72, 0, 24)
mcpConnectBtn.Position = UDim2.new(1, -78, 0.5, -12)
mcpConnectBtn.BackgroundColor3 = Color3.fromRGB(46, 138, 87)
mcpConnectBtn.Font = Enum.Font.GothamBold
mcpConnectBtn.Text = "Connect"
mcpConnectBtn.TextColor3 = Color3.fromRGB(255, 255, 255)
mcpConnectBtn.TextSize = 11
mcpConnectBtn.Parent = mcpBar
Instance.new("UICorner", mcpConnectBtn).CornerRadius = UDim.new(0, 5)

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
	btn.TextSize = 11
	btn.Parent = tabBar
	Instance.new("UICorner", btn).CornerRadius = UDim.new(0, 6)

	local pad = Instance.new("UIPadding", btn)
	pad.PaddingLeft = UDim.new(0, 8)
	pad.PaddingRight = UDim.new(0, 8)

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
	card.Size = UDim2.new(1, -4, 0, 52)
	card.BackgroundColor3 = Color3.fromRGB(28, 32, 41)
	card.BorderSizePixel = 0
	card.Parent = listFrame
	Instance.new("UICorner", card).CornerRadius = UDim.new(0, 7)

	local nameLbl = Instance.new("TextLabel")
	nameLbl.Size = UDim2.new(1, -86, 0, 18)
	nameLbl.Position = UDim2.new(0, 8, 0, 5)
	nameLbl.BackgroundTransparency = 1
	nameLbl.Font = Enum.Font.GothamBold
	nameLbl.Text = tool.name .. "  [" .. tool.category .. "]"
	nameLbl.TextColor3 = Color3.fromRGB(238, 242, 250)
	nameLbl.TextSize = 12
	nameLbl.TextTruncate = Enum.TextTruncate.AtEnd
	nameLbl.TextXAlignment = Enum.TextXAlignment.Left
	nameLbl.Parent = card

	local descLbl = Instance.new("TextLabel")
	descLbl.Size = UDim2.new(1, -86, 0, 24)
	descLbl.Position = UDim2.new(0, 8, 0, 23)
	descLbl.BackgroundTransparency = 1
	descLbl.Font = Enum.Font.Gotham
	descLbl.Text = tool.desc
	descLbl.TextColor3 = Color3.fromRGB(165, 174, 192)
	descLbl.TextSize = 10
	descLbl.TextWrapped = true
	descLbl.TextTruncate = Enum.TextTruncate.AtEnd
	descLbl.TextXAlignment = Enum.TextXAlignment.Left
	descLbl.TextYAlignment = Enum.TextYAlignment.Top
	descLbl.Parent = card

	local launchBtn = Instance.new("TextButton")
	launchBtn.Size = UDim2.new(0, 70, 0, 26)
	launchBtn.Position = UDim2.new(1, -76, 0.5, -13)
	launchBtn.BackgroundColor3 = Color3.fromRGB(56, 107, 212)
	launchBtn.Font = Enum.Font.GothamBold
	launchBtn.Text = "Launch"
	launchBtn.TextColor3 = Color3.fromRGB(255, 255, 255)
	launchBtn.TextSize = 11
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
		id = "mcp",
		name = "MCP Bridge",
		path = "mcp_bridge.lua",
	}, mcpConnectBtn)
end)

-- Hide / Show & Close
local function setHubVisible(visible)
	mainFrame.Visible = visible
	toggleStroke.Color = visible
		and Color3.fromRGB(70, 115, 215)
		or Color3.fromRGB(95, 105, 125)
end

hideBtn.MouseButton1Click:Connect(function()
	setHubVisible(false)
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

-- Dragging helper (Mouse + Touch)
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

print("[Infinitey Hub] Loaded! Tap 'IY Hub' anytime to hide/open.")
