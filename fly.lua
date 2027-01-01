-- fly.lua — Infinitey mobile-friendly fly + touch UI + in-client log console
-- Phone: tap/drag FLY button, drag joystick to move, hold ▲/▼ to go up/down, tap LOG for logs
-- PC: RightShift toggle | WASD move | Space up | LeftCtrl down
-- Re-pushing this script hot-swaps the UI in place, keeps log history, and keeps flying if it was on.

local Players = game:GetService("Players")
local RunService = game:GetService("RunService")
local UserInputService = game:GetService("UserInputService")
local LogService = game:GetService("LogService")
local ScriptContext = game:GetService("ScriptContext")

local player = Players.LocalPlayer
local env = (typeof(getgenv) == "function" and getgenv()) or _G
local STATE_KEY = "__infinitey_fly"
local LOG_KEY = "__infinitey_logs"
local VERSION = "fly v2-mobile"

local TOGGLE_KEY = Enum.KeyCode.RightShift
local SPEED = 55
local MAX_LOGS = 150
local MAX_LINES = 12

-- ---------- persistent log store (survives script re-pushes) ----------
local logStore = env[LOG_KEY]
if type(logStore) ~= "table" or type(logStore.entries) ~= "table" then
    logStore = { entries = {} }
    env[LOG_KEY] = logStore
end

-- ---------- replace prior instance ----------
local prev = env[STATE_KEY]
local wasFlying = type(prev) == "table" and prev.flying == true
if type(prev) == "table" and type(prev.destroy) == "function" then
    pcall(prev.destroy)
end

local state = {
    version = VERSION,
    alive = true,
    flying = false,
    unseenErrors = 0,
    conns = {},
    flightConns = {},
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

local function log(level, msg)
    local tag = level == "error" and "[ERR]" or level == "warn" and "[WARN]" or "[INFO]"
    local line = tag .. " " .. tostring(msg)
    if level == "info" then
        print(line)
    else
        warn(line)
    end
end

local function getGuiParent()
    if typeof(gethui) == "function" then
        local ok, h = pcall(gethui)
        if ok and h then return h end
    end
    local ok, cg = pcall(function() return game:GetService("CoreGui") end)
    if ok and cg then return cg end
    return player:WaitForChild("PlayerGui")
end

local function corner(parent, radius)
    local c = Instance.new("UICorner")
    c.CornerRadius = UDim.new(radius or 1, 0)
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

-- ---------- build UI ----------
local gui = Instance.new("ScreenGui")
gui.Name = "InfiniteyFlyUI"
gui.ResetOnSpawn = false
gui.IgnoreGuiInset = true
gui.DisplayOrder = 999
gui.ZIndexBehavior = Enum.ZIndexBehavior.Sibling
gui.Parent = getGuiParent()

-- draggable toggle button
local toggle = Instance.new("TextButton")
toggle.Name = "ToggleFly"
toggle.Size = UDim2.fromOffset(64, 64)
toggle.Position = UDim2.new(1, -86, 0, 96)
toggle.BackgroundColor3 = Color3.fromRGB(45, 48, 56)
toggle.TextColor3 = Color3.fromRGB(240, 240, 240)
toggle.Font = Enum.Font.GothamBold
toggle.TextSize = 16
toggle.Text = "FLY"
toggle.AutoButtonColor = false
toggle.Active = true
toggle.Parent = gui
corner(toggle, 1)
stroke(toggle, Color3.fromRGB(255, 255, 255), 0.75, 2)

-- log button
local logBtn = Instance.new("TextButton")
logBtn.Name = "LogButton"
logBtn.Size = UDim2.fromOffset(64, 44)
logBtn.Position = UDim2.new(1, -86, 0, 164)
logBtn.BackgroundColor3 = Color3.fromRGB(45, 48, 56)
logBtn.TextColor3 = Color3.fromRGB(240, 240, 240)
logBtn.Font = Enum.Font.GothamBold
logBtn.TextSize = 12
logBtn.Text = "LOG"
logBtn.AutoButtonColor = false
logBtn.Active = true
logBtn.Parent = gui
corner(logBtn, 0.5)
stroke(logBtn, Color3.fromRGB(255, 255, 255), 0.75, 2)

-- log panel
local panel = Instance.new("Frame")
panel.Name = "LogPanel"
panel.AnchorPoint = Vector2.new(0.5, 0)
panel.Position = UDim2.new(0.5, 0, 0, 68)
panel.Size = UDim2.fromOffset(360, 250)
panel.BackgroundColor3 = Color3.fromRGB(18, 20, 25)
panel.BackgroundTransparency = 0.06
panel.Visible = false
panel.Active = true
panel.Parent = gui
corner(panel, 0.08)
stroke(panel, Color3.fromRGB(255, 255, 255), 0.82, 2)

local title = Instance.new("TextLabel")
title.Name = "Title"
title.BackgroundTransparency = 1
title.Position = UDim2.fromOffset(12, 6)
title.Size = UDim2.new(1, -110, 0, 26)
title.Font = Enum.Font.GothamBold
title.TextSize = 13
title.TextColor3 = Color3.fromRGB(235, 238, 245)
title.TextXAlignment = Enum.TextXAlignment.Left
title.Text = "Infinitey · " .. VERSION
title.Parent = panel

local clearBtn = Instance.new("TextButton")
clearBtn.Name = "Clear"
clearBtn.AnchorPoint = Vector2.new(1, 0)
clearBtn.Position = UDim2.new(1, -46, 0, 6)
clearBtn.Size = UDim2.fromOffset(44, 24)
clearBtn.BackgroundColor3 = Color3.fromRGB(52, 56, 66)
clearBtn.TextColor3 = Color3.fromRGB(235, 238, 245)
clearBtn.Font = Enum.Font.GothamBold
clearBtn.TextSize = 11
clearBtn.Text = "CLR"
clearBtn.AutoButtonColor = false
clearBtn.Parent = panel
corner(clearBtn, 0.3)

local closeBtn = Instance.new("TextButton")
closeBtn.Name = "Close"
closeBtn.AnchorPoint = Vector2.new(1, 0)
closeBtn.Position = UDim2.new(1, -8, 0, 6)
closeBtn.Size = UDim2.fromOffset(32, 24)
closeBtn.BackgroundColor3 = Color3.fromRGB(52, 56, 66)
closeBtn.TextColor3 = Color3.fromRGB(235, 238, 245)
closeBtn.Font = Enum.Font.GothamBold
closeBtn.TextSize = 13
closeBtn.Text = "X"
closeBtn.AutoButtonColor = false
closeBtn.Parent = panel
corner(closeBtn, 0.3)

local logText = Instance.new("TextLabel")
logText.Name = "Lines"
logText.BackgroundTransparency = 1
logText.Position = UDim2.fromOffset(12, 36)
logText.Size = UDim2.new(1, -24, 1, -44)
logText.Font = Enum.Font.Code
logText.TextSize = 13
logText.TextColor3 = Color3.fromRGB(214, 217, 224)
logText.TextXAlignment = Enum.TextXAlignment.Left
logText.TextYAlignment = Enum.TextYAlignment.Top
logText.RichText = true
logText.TextWrapped = false
logText.Text = ""
logText.Parent = panel

-- flight touch controls (visible only while flying)
local controls = Instance.new("Frame")
controls.Name = "Controls"
controls.Size = UDim2.fromScale(1, 1)
controls.BackgroundTransparency = 1
controls.Visible = false
controls.Active = false
controls.Parent = gui

local joyBase = Instance.new("Frame")
joyBase.Name = "Joystick"
joyBase.AnchorPoint = Vector2.new(0, 1)
joyBase.Position = UDim2.new(0, 28, 1, -34)
joyBase.Size = UDim2.fromOffset(150, 150)
joyBase.BackgroundColor3 = Color3.fromRGB(25, 27, 32)
joyBase.BackgroundTransparency = 0.35
joyBase.Active = true
joyBase.Parent = controls
corner(joyBase, 1)
stroke(joyBase, Color3.fromRGB(255, 255, 255), 0.8, 2)

local joyKnob = Instance.new("Frame")
joyKnob.Name = "Knob"
joyKnob.AnchorPoint = Vector2.new(0.5, 0.5)
joyKnob.Position = UDim2.fromScale(0.5, 0.5)
joyKnob.Size = UDim2.fromOffset(62, 62)
joyKnob.BackgroundColor3 = Color3.fromRGB(225, 230, 240)
joyKnob.BackgroundTransparency = 0.15
joyKnob.Parent = joyBase
corner(joyKnob, 1)

local joy = { active = nil, x = 0, y = 0 }

local function updateJoy(input)
    local center = joyBase.AbsolutePosition + joyBase.AbsoluteSize * 0.5
    local pos = Vector2.new(input.Position.X, input.Position.Y)
    local delta = pos - center
    local maxR = joyBase.AbsoluteSize.X * 0.5 - 8
    local mag = delta.Magnitude
    if mag > maxR and mag > 0 then
        delta = delta.Unit * maxR
        mag = maxR
    end
    if maxR > 0 then
        joy.x = delta.X / maxR
        joy.y = delta.Y / maxR
    end
    joyKnob.Position = UDim2.new(0.5, delta.X, 0.5, delta.Y)
end

local function resetJoy()
    joy.active = nil
    joy.x = 0
    joy.y = 0
    joyKnob.Position = UDim2.fromScale(0.5, 0.5)
end

local function makeHoldButton(text, yOffset)
    local b = Instance.new("TextButton")
    b.Name = "Hold" .. text
    b.AnchorPoint = Vector2.new(1, 1)
    b.Position = UDim2.new(1, -28, 1, yOffset)
    b.Size = UDim2.fromOffset(64, 64)
    b.BackgroundColor3 = Color3.fromRGB(45, 48, 56)
    b.BackgroundTransparency = 0.15
    b.TextColor3 = Color3.fromRGB(240, 240, 240)
    b.Font = Enum.Font.GothamBold
    b.TextSize = 24
    b.Text = text
    b.AutoButtonColor = false
    b.Active = true
    b.Parent = controls
    corner(b, 1)
    stroke(b, Color3.fromRGB(255, 255, 255), 0.75, 2)

    local held = false
    local function isPointer(input)
        return input.UserInputType == Enum.UserInputType.Touch
            or input.UserInputType == Enum.UserInputType.MouseButton1
    end
    b.InputBegan:Connect(safe(function(input)
        if isPointer(input) then
            held = true
            b.BackgroundColor3 = Color3.fromRGB(58, 130, 220)
        end
    end))
    b.InputEnded:Connect(safe(function(input)
        if isPointer(input) then
            held = false
            b.BackgroundColor3 = Color3.fromRGB(45, 48, 56)
        end
    end))
    return function() return held end
end

local upHeld = makeHoldButton("▲", -166)
local downHeld = makeHoldButton("▼", -92)

-- ---------- log rendering ----------
local refreshScheduled = false

local function escapeRich(s)
    return (tostring(s):gsub("&", "&amp;"):gsub("<", "&lt;"):gsub(">", "&gt;"))
end

local function refreshLogBtn()
    if state.unseenErrors > 0 and not panel.Visible then
        logBtn.BackgroundColor3 = Color3.fromRGB(176, 48, 48)
        logBtn.Text = "LOG!"
    else
        logBtn.BackgroundColor3 = Color3.fromRGB(45, 48, 56)
        logBtn.Text = "LOG"
    end
end

local function refreshLogs()
    if not state.alive then return end
    local entries = logStore.entries
    local lines = {}
    for i = #entries, 1, -1 do
        local e = entries[i]
        local color = "#d6d9e0"
        local tag = "LOG"
        if e.level == "error" then
            color = "#ff6b6b"
            tag = "ERR"
        elseif e.level == "warn" then
            color = "#ffcc66"
            tag = "WARN"
        end
        table.insert(lines, string.format(
            '<font color="#8a8f99">[%s]</font> <font color="%s">[%s] %s</font>',
            tostring(e.time), color, tag, escapeRich(e.message)
        ))
        if #lines >= MAX_LINES then break end
    end
    if #lines == 0 then
        lines = { '<font color="#8a8f99">no logs yet</font>' }
    end
    logText.Text = table.concat(lines, "\n")
end

local function scheduleLogRefresh()
    if refreshScheduled then return end
    refreshScheduled = true
    task.defer(function()
        refreshScheduled = false
        refreshLogs()
    end)
end

local function appendLog(level, message, time)
    local entries = logStore.entries
    entries[#entries + 1] = { level = level, message = message, time = time }
    if #entries > MAX_LOGS then
        table.remove(entries, 1)
    end
    if level == "error" and not panel.Visible then
        state.unseenErrors += 1
    end
    refreshLogBtn()
    scheduleLogRefresh()
end

local function classify(message, messageType)
    if messageType == Enum.MessageType.MessageError then return "error" end
    if string.sub(message, 1, 5) == "[ERR]" then return "error" end
    if messageType == Enum.MessageType.MessageWarning then return "warn" end
    if string.sub(message, 1, 6) == "[WARN]" then return "warn" end
    return "info"
end

-- ---------- flight logic ----------
local function restoreCharacter()
    local char = player.Character
    if not char then return end
    local root = char:FindFirstChild("HumanoidRootPart")
    if root then
        for _, name in ipairs({ "__InfiniteyFlyVelocity", "__InfiniteyFlyGyro" }) do
            local inst = root:FindFirstChild(name)
            if inst then inst:Destroy() end
        end
    end
    local humanoid = char:FindFirstChildOfClass("Humanoid")
    if humanoid then humanoid.PlatformStand = false end
end

local function updateToggleVisual()
    if state.flying then
        toggle.BackgroundColor3 = Color3.fromRGB(38, 166, 91)
        toggle.Text = "FLY ON"
        toggle.TextSize = 13
    else
        toggle.BackgroundColor3 = Color3.fromRGB(45, 48, 56)
        toggle.Text = "FLY"
        toggle.TextSize = 16
    end
end

local function stop()
    if not state.flying then return end
    state.flying = false
    for _, c in ipairs(state.flightConns) do c:Disconnect() end
    table.clear(state.flightConns)
    restoreCharacter()
    resetJoy()
    controls.Visible = false
    updateToggleVisual()
end

local function computeMove()
    local cam = workspace.CurrentCamera
    if not cam then return Vector3.zero end

    local forward = -joy.y
    local right = joy.x
    local move = cam.CFrame.LookVector * forward + cam.CFrame.RightVector * right

    local vertical = 0
    if upHeld() then vertical += 1 end
    if downHeld() then vertical -= 1 end
    if vertical ~= 0 then
        move += Vector3.yAxis * vertical
    end

    -- keyboard fallback
    if UserInputService:IsKeyDown(Enum.KeyCode.W) then move += cam.CFrame.LookVector end
    if UserInputService:IsKeyDown(Enum.KeyCode.S) then move -= cam.CFrame.LookVector end
    if UserInputService:IsKeyDown(Enum.KeyCode.D) then move += cam.CFrame.RightVector end
    if UserInputService:IsKeyDown(Enum.KeyCode.A) then move -= cam.CFrame.RightVector end
    if UserInputService:IsKeyDown(Enum.KeyCode.Space) then move += Vector3.yAxis end
    if UserInputService:IsKeyDown(Enum.KeyCode.LeftControl) then move -= Vector3.yAxis end

    if move.Magnitude > 1 then
        move = move.Unit
    end
    return move * SPEED
end

local function start()
    if state.flying then return true end
    local char = player.Character
    local root = char and char:FindFirstChild("HumanoidRootPart")
    if not root then
        log("warn", "fly: no character yet")
        return false
    end

    state.flying = true
    local humanoid = char:FindFirstChildOfClass("Humanoid")
    if humanoid then humanoid.PlatformStand = true end

    local bv = Instance.new("BodyVelocity")
    bv.Name = "__InfiniteyFlyVelocity"
    bv.MaxForce = Vector3.new(1e5, 1e5, 1e5)
    bv.P = 12500
    bv.Velocity = Vector3.zero
    bv.Parent = root

    local bg = Instance.new("BodyGyro")
    bg.Name = "__InfiniteyFlyGyro"
    bg.MaxTorque = Vector3.new(1e5, 1e5, 1e5)
    bg.P = 12500
    bg.D = 500
    bg.CFrame = root.CFrame
    bg.Parent = root

    state.flightConns[#state.flightConns + 1] = RunService.RenderStepped:Connect(safe(function()
        if not state.flying then return end
        if not root.Parent then
            stop()
            return
        end
        local cam = workspace.CurrentCamera
        if not cam then return end
        bv.Velocity = computeMove()
        bg.CFrame = CFrame.new(root.Position) * cam.CFrame.Rotation
    end))

    controls.Visible = true
    updateToggleVisual()
    log("info", "fly ON — joystick move, ▲▼ up/down")
    return true
end

local function toggleFly()
    if state.flying then
        stop()
        log("info", "fly OFF")
    else
        start()
    end
end

state.start = start
state.stop = stop
state.toggle = toggleFly

-- ---------- UI interaction wiring ----------
local drag = { active = nil, startInput = Vector2.zero, startPos = Vector2.zero, moved = false }
local DRAG_THRESHOLD = 8

track(toggle.InputBegan:Connect(safe(function(input)
    local isPointer = input.UserInputType == Enum.UserInputType.Touch
        or input.UserInputType == Enum.UserInputType.MouseButton1
    if not isPointer then return end
    drag.active = input
    drag.moved = false
    drag.startInput = Vector2.new(input.Position.X, input.Position.Y)
    drag.startPos = toggle.AbsolutePosition
end)))

track(UserInputService.InputChanged:Connect(safe(function(input)
    if not drag.active then return end
    if drag.active.UserInputType == Enum.UserInputType.Touch then
        if input ~= drag.active then return end
    else
        if not UserInputService:IsMouseButtonPressed(Enum.UserInputType.MouseButton1) then return end
    end
    local pos = Vector2.new(input.Position.X, input.Position.Y)
    local delta = pos - drag.startInput
    if math.abs(delta.X) > DRAG_THRESHOLD or math.abs(delta.Y) > DRAG_THRESHOLD then
        drag.moved = true
    end
    if drag.moved then
        local vp = workspace.CurrentCamera and workspace.CurrentCamera.ViewportSize or Vector2.new(1280, 720)
        local x = math.clamp(drag.startPos.X + delta.X, 0, math.max(0, vp.X - toggle.AbsoluteSize.X))
        local y = math.clamp(drag.startPos.Y + delta.Y, 0, math.max(0, vp.Y - toggle.AbsoluteSize.Y))
        toggle.Position = UDim2.fromOffset(x, y)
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
    if not wasDrag then
        state.toggle()
    end
end)))

-- joystick wiring
track(joyBase.InputBegan:Connect(safe(function(input)
    local isPointer = input.UserInputType == Enum.UserInputType.Touch
        or input.UserInputType == Enum.UserInputType.MouseButton1
    if not isPointer then return end
    joy.active = input
    updateJoy(input)
end)))

track(UserInputService.InputChanged:Connect(safe(function(input)
    if not joy.active then return end
    if joy.active.UserInputType == Enum.UserInputType.Touch then
        if input == joy.active then updateJoy(input) end
    elseif UserInputService:IsMouseButtonPressed(Enum.UserInputType.MouseButton1) then
        updateJoy(input)
    end
end)))

track(UserInputService.InputEnded:Connect(safe(function(input)
    if not joy.active then return end
    if input == joy.active or input.UserInputType == Enum.UserInputType.MouseButton1 then
        resetJoy()
    end
end)))

track(logBtn.Activated:Connect(safe(function()
    panel.Visible = not panel.Visible
    if panel.Visible then
        state.unseenErrors = 0
        refreshLogs()
    end
    refreshLogBtn()
end)))

track(clearBtn.Activated:Connect(safe(function()
    logStore.entries = {}
    refreshLogs()
end)))

track(closeBtn.Activated:Connect(safe(function()
    panel.Visible = false
    refreshLogBtn()
end)))

-- ---------- log capture + keyboard + lifecycle ----------
track(LogService.MessageOut:Connect(function(message, messageType)
    pcall(function()
        local msg = tostring(message)
        if msg == "" then return end
        appendLog(classify(msg, messageType), msg, os.date("%H:%M:%S"))
    end)
end))

track(ScriptContext.Error:Connect(function(message, _stack, script)
    pcall(function()
        local where = "?"
        if typeof(script) == "Instance" then
            local ok, full = pcall(function() return script:GetFullName() end)
            if ok and full then where = full end
        end
        warn("[ERR] " .. tostring(message) .. " @ " .. where)
    end)
end))

track(UserInputService.InputBegan:Connect(safe(function(input, gameProcessed)
    if gameProcessed then return end
    if input.KeyCode == TOGGLE_KEY then
        state.toggle()
    end
end)))

track(player.CharacterAdded:Connect(safe(function()
    if state.flying then
        stop()
        log("warn", "fly OFF — character respawned")
    end
end)))

local keyboardEnabled = UserInputService.KeyboardEnabled
log("info", VERSION .. " ready (" .. (keyboardEnabled and "keyboard+touch" or "touch") .. ")")

updateToggleVisual()
refreshLogs()
refreshLogBtn()

function state.destroy()
    state.alive = false
    stop()
    for _, c in ipairs(state.conns) do c:Disconnect() end
    table.clear(state.conns)
    pcall(function() gui:Destroy() end)
end

env[STATE_KEY] = state

if wasFlying then
    task.defer(function()
        if not state.flying and state.alive then
            local char = player.Character
            if char and char:FindFirstChild("HumanoidRootPart") then
                state.start()
            end
        end
    end)
end

return VERSION .. " loaded"
