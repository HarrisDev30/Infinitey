-- chest_tp.lua
-- Verified against PlaceId 5777228223 (GameId 1235188606) on 2027-01-01.
-- Finds active chest models under Workspace.Interactions.Nodes.Treasure (or tag TreasureChestPosition)
-- and moves the LocalPlayer (or mounted model) cleanly above or beside the chest bounding box.

local Players = game:GetService("Players")
local Workspace = game:GetService("Workspace")
local CollectionService = game:GetService("CollectionService")

local TREASURE_TAG = "TreasureChestPosition"
local DEFAULT_NAME_FILTER = "chest"
local DEFAULT_LANDING_MODE = "top" -- "top" avoids terrain clipping on elevated spawns; "side" places beside chest
local DEFAULT_TOP_PADDING = 2.0
local DEFAULT_SIDE_PADDING = 3.0
local DEFAULT_VISIT_DELAY = 1.5
local FALLBACK_FEET_TO_ROOT = 3.5 -- boy_pablo30 measured: HipHeight 2.558 + HRP half-height 0.93 = 3.488

local ChestTool = {}
local activeRunId = 0

local function isFiniteNumber(n)
    return type(n) == "number" and n == n and math.abs(n) < math.huge
end

local function isFiniteVector3(v)
    return typeof(v) == "Vector3"
        and isFiniteNumber(v.X)
        and isFiniteNumber(v.Y)
        and isFiniteNumber(v.Z)
end

local function getTreasureFolder()
    local interactions = Workspace:FindFirstChild("Interactions")
    if not interactions then
        return nil, "Workspace.Interactions not found"
    end
    local nodes = interactions:FindFirstChild("Nodes")
    if not nodes then
        return nil, "Workspace.Interactions.Nodes not found"
    end
    local treasure = nodes:FindFirstChild("Treasure")
    if not treasure then
        return nil, "Workspace.Interactions.Nodes.Treasure not found"
    end
    return treasure, nil
end

local function getTreasureSlots()
    local treasure = getTreasureFolder()
    if treasure then
        return treasure:GetChildren(), "Workspace.Interactions.Nodes.Treasure"
    end
    local tagged = CollectionService:GetTagged(TREASURE_TAG)
    if #tagged > 0 then
        return tagged, "CollectionService:" .. TREASURE_TAG
    end
    return {}, "none"
end

local function getLocalCharacter()
    local player = Players.LocalPlayer
    if not player then
        return nil, nil, nil, "LocalPlayer unavailable"
    end
    local character = player.Character
    if not character or not character.Parent then
        return nil, nil, nil, "Character not spawned"
    end
    local root = character:FindFirstChild("HumanoidRootPart")
    if not root or not root:IsA("BasePart") then
        return nil, nil, nil, "HumanoidRootPart not found"
    end
    local humanoid = character:FindFirstChildOfClass("Humanoid")
    if humanoid and humanoid.Health <= 0 then
        return nil, nil, nil, "Character is dead"
    end
    return character, root, humanoid, nil
end

local function getFeetToRootOffset(root, humanoid)
    if humanoid and isFiniteNumber(humanoid.HipHeight) and humanoid.HipHeight > 0 then
        return humanoid.HipHeight + (root.Size.Y * 0.5)
    end
    return FALLBACK_FEET_TO_ROOT
end

local function clearModelVelocity(model, fallbackRoot)
    if fallbackRoot and fallbackRoot:IsA("BasePart") then
        fallbackRoot.AssemblyLinearVelocity = Vector3.zero
        fallbackRoot.AssemblyAngularVelocity = Vector3.zero
    end
    if model and model:IsA("Model") then
        local targetRoot = model.PrimaryPart or model:FindFirstChild("HumanoidRootPart")
        if targetRoot and targetRoot:IsA("BasePart") and targetRoot ~= fallbackRoot then
            targetRoot.AssemblyLinearVelocity = Vector3.zero
            targetRoot.AssemblyAngularVelocity = Vector3.zero
        end
    end
end

local function getModelBounds(inst)
    if not inst or not inst.Parent then
        return nil, nil, nil
    end
    if inst:IsA("Model") then
        local okPiv, pivCF = pcall(function()
            return inst:GetPivot()
        end)
        local okBB, bbCF, bbSize = pcall(function()
            return inst:GetBoundingBox()
        end)
        if okBB and typeof(bbCF) == "CFrame" and isFiniteVector3(bbCF.Position) and isFiniteVector3(bbSize) then
            local pivotPos = (okPiv and typeof(pivCF) == "CFrame" and isFiniteVector3(pivCF.Position)) and pivCF.Position or bbCF.Position
            return pivotPos, bbCF.Position, bbSize
        end
        if okPiv and typeof(pivCF) == "CFrame" and isFiniteVector3(pivCF.Position) then
            return pivCF.Position, pivCF.Position, Vector3.zero
        end
        return nil, nil, nil
    end
    if inst:IsA("BasePart") then
        if isFiniteVector3(inst.Position) and isFiniteVector3(inst.Size) then
            return inst.Position, inst.Position, inst.Size
        end
    end
    return nil, nil, nil
end

local function readChestState(inst)
    local hpObj = inst:FindFirstChild("Health", true)
    local maxHpObj = inst:FindFirstChild("MaxHealth", true)
    local deadObj = inst:FindFirstChild("Dead", true)
    local health = (hpObj and hpObj:IsA("ValueBase") and isFiniteNumber(hpObj.Value)) and hpObj.Value or nil
    local maxHealth = (maxHpObj and maxHpObj:IsA("ValueBase") and isFiniteNumber(maxHpObj.Value)) and maxHpObj.Value or nil
    local isDead = false
    if deadObj and deadObj:IsA("BoolValue") then
        isDead = deadObj.Value == true
    elseif health ~= nil and health <= 0 then
        isDead = true
    end
    return health, maxHealth, isDead
end

local function matchesFilter(name, filterLower)
    if not filterLower or filterLower == "" or filterLower == "*" then
        return true
    end
    return string.find(string.lower(name), filterLower, 1, true) ~= nil
end

function ChestTool.findChests(options)
    local opts = (type(options) == "table") and options or {}
    local rawFilter = (type(options) == "string") and options or opts.filter
    local filterLower = string.lower(rawFilter == nil and DEFAULT_NAME_FILTER or tostring(rawFilter))
    local includeDead = opts.includeDead == true

    local slots, source = getTreasureSlots()
    if #slots == 0 then
        return {}, "No treasure slots found (" .. source .. ")"
    end

    local _, root = getLocalCharacter()
    local origin = (root and isFiniteVector3(root.Position)) and root.Position or nil

    local results = {}
    for _, slot in ipairs(slots) do
        local variant = slot:GetAttribute("PresentVariant")
        local wrapMaterial = slot:GetAttribute("PresentWrapMaterial")
        for _, child in ipairs(slot:GetChildren()) do
            if (child:IsA("Model") or child:IsA("BasePart")) and matchesFilter(child.Name, filterLower) then
                local health, maxHealth, isDead = readChestState(child)
                if includeDead or not isDead then
                    local pivotPos, bbCenter, bbSize = getModelBounds(child)
                    if pivotPos then
                        local dist = origin and (bbCenter - origin).Magnitude or nil
                        table.insert(results, {
                            node = slot.Name,
                            name = child.Name,
                            instance = child,
                            path = child:GetFullName(),
                            position = pivotPos,
                            boundsCenter = bbCenter,
                            boundsSize = bbSize,
                            topY = bbCenter.Y + (bbSize.Y * 0.5),
                            bottomY = bbCenter.Y - (bbSize.Y * 0.5),
                            distance = dist,
                            health = health,
                            maxHealth = maxHealth,
                            dead = isDead,
                            variant = variant,
                            wrapMaterial = wrapMaterial,
                        })
                    end
                end
            end
        end
    end

    table.sort(results, function(a, b)
        local da = a.distance or math.huge
        local db = b.distance or math.huge
        if da ~= db then
            return da < db
        end
        return a.path < b.path
    end)

    return results, nil
end

function ChestTool.printChests(options)
    local chests, err = ChestTool.findChests(options)
    if err then
        warn("[ChestTool] " .. err)
        return chests, err
    end
    if #chests == 0 then
        print("[ChestTool] No matching active chests found.")
        return chests, nil
    end

    print(string.format("[ChestTool] Found %d chest(s):", #chests))
    for i, entry in ipairs(chests) do
        local distText = entry.distance and string.format("%.1f studs", entry.distance) or "unknown dist"
        local hpText = (entry.health and entry.maxHealth) and string.format("%d/%d HP", entry.health, entry.maxHealth) or "HP n/a"
        local variantText = entry.variant and tostring(entry.variant) or "n/a"
        print(string.format(
            "  [%d] node=%s | %s (%s) | %s | %s | dead=%s | pos=(%.1f, %.1f, %.1f)",
            i,
            entry.node,
            entry.name,
            variantText,
            distText,
            hpText,
            tostring(entry.dead),
            entry.boundsCenter.X,
            entry.boundsCenter.Y,
            entry.boundsCenter.Z
        ))
    end
    return chests, nil
end

local function computeLandingPosition(entry, root, humanoid, options)
    local opts = (type(options) == "table") and options or {}
    local mode = opts.mode or DEFAULT_LANDING_MODE
    local feetToRoot = getFeetToRootOffset(root, humanoid)
    local center = entry.boundsCenter or entry.position
    local size = entry.boundsSize or Vector3.zero

    if isFiniteNumber(opts.yOffset) then
        return entry.position + Vector3.new(0, opts.yOffset, 0)
    end

    if mode == "side" then
        local delta = root.Position - center
        local flat = Vector3.new(delta.X, 0, delta.Z)
        local dir = (flat.Magnitude > 0.01) and flat.Unit or Vector3.new(0, 0, 1)
        local horizRadius = math.max(size.X, size.Z) * 0.5
        local padding = isFiniteNumber(opts.padding) and opts.padding or DEFAULT_SIDE_PADDING
        local standY = (center.Y - (size.Y * 0.5)) + feetToRoot + 0.5
        return Vector3.new(center.X, standY, center.Z) + (dir * (horizRadius + padding))
    end

    local padding = isFiniteNumber(opts.padding) and opts.padding or DEFAULT_TOP_PADDING
    local topY = center.Y + (size.Y * 0.5)
    return Vector3.new(center.X, topY + feetToRoot + padding, center.Z)
end

function ChestTool.teleportToPosition(position, options)
    if not isFiniteVector3(position) then
        return false, "Target position is invalid"
    end
    local character, root, humanoid, err = getLocalCharacter()
    if not character or not root then
        return false, err
    end

    local opts = (type(options) == "table") and options or {}
    local unsit = opts.unsit == true
    local moveTarget = character

    if humanoid and humanoid.SeatPart then
        if unsit then
            humanoid.Sit = false
            task.wait(0.05)
        else
            local seatModel = humanoid.SeatPart:FindFirstAncestorOfClass("Model")
            if seatModel and seatModel ~= character then
                moveTarget = seatModel
            end
        end
    end

    local rotation = root.CFrame.Rotation
    if moveTarget ~= character then
        local okRot, pivCF = pcall(function()
            return moveTarget:GetPivot()
        end)
        if okRot and typeof(pivCF) == "CFrame" then
            rotation = pivCF.Rotation
        end
    end

    local targetCFrame = CFrame.new(position) * rotation
    clearModelVelocity(moveTarget, root)

    local ok, moveErr = pcall(function()
        moveTarget:PivotTo(targetCFrame)
    end)
    if not ok then
        local fallbackOk, fallbackErr = pcall(function()
            root.CFrame = targetCFrame
        end)
        if not fallbackOk then
            return false, tostring(moveErr) .. " | fallback failed: " .. tostring(fallbackErr)
        end
    end

    clearModelVelocity(moveTarget, root)
    return true, nil
end

function ChestTool.teleportToChest(target, options)
    local entry = nil
    local inst = nil

    if type(target) == "table" and typeof(target.instance) == "Instance" then
        entry = target
        inst = target.instance
    elseif typeof(target) == "Instance" then
        inst = target
    elseif type(target) == "string" or type(target) == "number" then
        return ChestTool.teleportToNode(target, options)
    else
        return false, "Expected chest entry, Instance, or node id"
    end

    if not inst or not inst.Parent then
        return false, "Chest instance is no longer in Workspace"
    end

    local pivotPos, bbCenter, bbSize = getModelBounds(inst)
    if not pivotPos then
        return false, "Could not read chest bounds"
    end

    local _, root, humanoid, err = getLocalCharacter()
    if not root then
        return false, err
    end

    local liveEntry = {
        position = pivotPos,
        boundsCenter = bbCenter,
        boundsSize = bbSize,
    }
    local landingPos = computeLandingPosition(liveEntry, root, humanoid, options)
    local ok, tpErr = ChestTool.teleportToPosition(landingPos, options)
    if not ok then
        return false, tpErr
    end
    return true, entry and entry.path or inst:GetFullName()
end

function ChestTool.teleportToNode(nodeName, options)
    if type(nodeName) ~= "string" and type(nodeName) ~= "number" then
        return false, "Node name must be a string or number"
    end
    local wanted = tostring(nodeName)
    local chests, err = ChestTool.findChests(options)
    if err then
        return false, err
    end
    for _, entry in ipairs(chests) do
        if entry.node == wanted then
            return ChestTool.teleportToChest(entry, options)
        end
    end
    return false, "No active chest found in node " .. wanted
end

function ChestTool.teleportToNearest(options)
    local chests, err = ChestTool.findChests(options)
    if err then
        return false, err
    end
    if #chests == 0 then
        return false, "No matching active chests found"
    end
    return ChestTool.teleportToChest(chests[1], options)
end

function ChestTool.stop()
    activeRunId = activeRunId + 1
end

function ChestTool.visitAll(delaySeconds, options, onVisit)
    local delaySec = (delaySeconds == nil) and DEFAULT_VISIT_DELAY or delaySeconds
    if not isFiniteNumber(delaySec) or delaySec < 0 then
        return false, "delaySeconds must be a non-negative finite number"
    end

    activeRunId = activeRunId + 1
    local myRunId = activeRunId

    local chests, err = ChestTool.findChests(options)
    if err then
        return false, err
    end
    if #chests == 0 then
        return false, "No matching active chests found"
    end

    local visited = 0
    for i, entry in ipairs(chests) do
        if myRunId ~= activeRunId then
            return false, string.format("Stopped after %d/%d chest(s)", visited, #chests)
        end
        local ok, result = ChestTool.teleportToChest(entry, options)
        if ok then
            visited = visited + 1
            if type(onVisit) == "function" then
                pcall(onVisit, entry, i, #chests)
            end
        else
            warn(string.format("[ChestTool] Skipped node %s: %s", entry.node, tostring(result)))
        end
        if i < #chests and delaySec > 0 then
            local elapsed = 0
            while elapsed < delaySec do
                if myRunId ~= activeRunId then
                    return false, string.format("Stopped after %d/%d chest(s)", visited, #chests)
                end
                elapsed = elapsed + task.wait(math.min(0.1, delaySec - elapsed))
            end
        end
    end

    return true, string.format("Visited %d/%d chest(s)", visited, #chests)
end

if typeof(getgenv) == "function" then
    local env = getgenv()
    if type(env) == "table" then
        env.ChestTool = ChestTool
    end
end

return ChestTool
