--[[
    ZIP ZIP ZIP HUB v2.6.1
    EMERALD EDITION
    Giant Battles! | Place ID: 14683282032

    Client-side utility UI.
    Note: this script does not grant server-side invulnerability or bypass
    server-authoritative game mechanics. Unverified game remotes are not called.
]]

local Players = game:GetService("Players")
local RS = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local TweenService = game:GetService("TweenService")
local UIS = game:GetService("UserInputService")
local Workspace = game:GetService("Workspace")
local HttpService = game:GetService("HttpService")

local Player = Players.LocalPlayer
local ENV = (getgenv and getgenv()) or _G
local BACKGROUND_ID = "rbxassetid://133518391270826"
local CONFIG_FILE = "ZipZipZipHub_Config.json"
local config = {autoTarget = false, recoveryMonitor = false, targetRange = 500, targetMarkerHeight = 4, autoLoad = true, deviceMode = "AUTO", autoApproach = false, antiStuck = false, enemyESP = false, crosshairEnabled = false, fpsMonitor = false}
local configStorageAvailable = type(readfile) == "function" and type(writefile) == "function" and type(isfile) == "function"

local C = {
    green = Color3.fromRGB(75, 255, 170),
    green2 = Color3.fromRGB(25, 180, 112),
    dark = Color3.fromRGB(4, 12, 9),
    panel = Color3.fromRGB(8, 24, 17),
    card = Color3.fromRGB(12, 35, 25),
    white = Color3.fromRGB(235, 250, 241),
    muted = Color3.fromRGB(137, 170, 151),
    red = Color3.fromRGB(255, 112, 120),
    amber = Color3.fromRGB(255, 205, 105)
}

if ENV.ZIP_CLEANUP then pcall(ENV.ZIP_CLEANUP) end
if ENV.ZIP_HUB then pcall(function() ENV.ZIP_HUB:Destroy() end) end

local connections = {}
local targetConnection
local godConnection
local targetEnabled = false
local godEnabled = false
local approachEnabled = false
local antiStuckEnabled = false
local approachConnection
local antiStuckConnection
local espConnection
local espEnabled = false
local espHighlights = {}
local espAccumulator = 0
local espStatusLabel

local approachAccumulator = 0
local stuckTimer = 0
local lastJumpAt = 0
local lastApproachGoal
local targetRange = 500
local targetMarkerHeight = 4
local targetMarkerHighlight
local targetMarkerBillboard
local targetMarkerLabel
local targetMarkerTarget
local deviceMode = (UIS.TouchEnabled and not UIS.KeyboardEnabled) and "PHONE" or "PC"
local autoTargetToggle
local recoveryToggle
local movementAutoApproachToggle
local movementAntiStuckToggle
local enemyESPToggle
local autoLoadToggle
local crosshairToggle, fpsToggle
local getMarkerHeightValue
local getRangeValue
local configStatusLabel
local minimized = false
local currentHumanoid
local currentRoot
local savedAutoRotate
local align
local attachment
local statusLabel
local godStatusLabel
local gui
local crosshairFrame
local fpsLabel
local fpsEnabled = false
local fallbackFoeCandidates = setmetatable({}, {__mode = "k"})
local fallbackFoeSeeded = false
local espRescanRequested = false

local function keep(connection)
    table.insert(connections, connection)
    return connection
end

local function disconnect(connection)
    if connection then pcall(function() connection:Disconnect() end) end
end

local foes

local function removeAlignment()
    -- Targeting never changes the camera or forces character rotation.
    currentHumanoid, currentRoot, savedAutoRotate = nil, nil, nil
end

local function getModelRoot(model)
    if not model or not model:IsA("Model") then return nil end
    local humanoid = model:FindFirstChildOfClass("Humanoid")
    local root = model.PrimaryPart
        or (humanoid and humanoid.RootPart)
        or model:FindFirstChild("HumanoidRootPart")
        or model:FindFirstChild("UpperTorso")
        or model:FindFirstChild("Torso")
        or model:FindFirstChild("Head")
    return root and root:IsA("BasePart") and root or nil
end

local function clearESP()
    for model, entry in pairs(espHighlights) do
        if type(entry) == "table" then
            if entry.highlight then pcall(function() entry.highlight:Destroy() end) end
            if entry.billboard then pcall(function() entry.billboard:Destroy() end) end
        elseif entry then
            pcall(function() entry:Destroy() end)
        end
        espHighlights[model] = nil
    end
end

local function stopESP()
    espEnabled = false
    disconnect(espConnection)
    espConnection = nil
    espAccumulator = 0
    clearESP()
    if espStatusLabel then
        espStatusLabel.Text = "ESP: OFF"
        espStatusLabel.TextColor3 = C.muted
    end
end

local function createESPEntry(model, root)
    local highlight = Instance.new("Highlight")
    highlight.Name = "ZipEnemyESP"
    highlight.Adornee = model
    highlight.DepthMode = Enum.HighlightDepthMode.AlwaysOnTop
    highlight.FillColor = C.green
    highlight.OutlineColor = C.white
    highlight.FillTransparency = 0.84
    highlight.OutlineTransparency = 0.06
    highlight.Parent = model

    local billboard = Instance.new("BillboardGui")
    billboard.Name = "ZipEnemyESPInfo"
    billboard.Adornee = root
    billboard.Size = UDim2.fromOffset(154, 38)
    billboard.StudsOffset = Vector3.new(0, 3.6, 0)
    billboard.AlwaysOnTop = true
    billboard.LightInfluence = 0
    billboard.MaxDistance = math.max(targetRange + 100, 150)
    billboard.Parent = root

    local label = Instance.new("TextLabel")
    label.Name = "EnemyInfo"
    label.Size = UDim2.fromScale(1, 1)
    label.BackgroundColor3 = C.dark
    label.BackgroundTransparency = 0.12
    label.BorderSizePixel = 0
    label.TextColor3 = C.green
    label.TextStrokeTransparency = 0.75
    label.TextSize = 10
    label.Font = Enum.Font.GothamBold
    label.TextWrapped = true
    label.TextXAlignment = Enum.TextXAlignment.Center
    label.TextYAlignment = Enum.TextYAlignment.Center
    label.Parent = billboard

    local round = Instance.new("UICorner")
    round.CornerRadius = UDim.new(0, 7)
    round.Parent = label
    local stroke = Instance.new("UIStroke")
    stroke.Color = C.green
    stroke.Thickness = 1
    stroke.Transparency = 0.22
    stroke.Parent = label

    return {highlight = highlight, billboard = billboard, label = label, root = root}
end

local function startESP()
    stopESP()
    seedFallbackCandidates()
    espEnabled = true
    if espStatusLabel then
        espStatusLabel.Text = "ESP: SCANNING..."
        espStatusLabel.TextColor3 = C.amber
    end

    espConnection = RunService.Heartbeat:Connect(function(dt)
        if not espEnabled then return end
        espAccumulator += dt
        if not espRescanRequested and espAccumulator < 0.25 then return end
        espAccumulator = 0
        espRescanRequested = false

        local ok, err = pcall(function()
            local seen = {}
            local count = 0
            local character = Player.Character
            local localRoot = character and getModelRoot(character)

            for _, model in ipairs(foes()) do
                if typeof(model) == "Instance" and model:IsA("Model")
                    and model ~= character and model.Parent then
                    local humanoid = model:FindFirstChildOfClass("Humanoid")
                    local root = getModelRoot(model)
                    if humanoid and humanoid.Health > 0 and root and root:IsDescendantOf(Workspace) then
                        local distance = localRoot and (root.Position - localRoot.Position).Magnitude or 0
                        if not localRoot or distance <= targetRange then
                            seen[model] = true
                            count += 1

                            local entry = espHighlights[model]
                            if not entry or not entry.highlight or not entry.highlight.Parent then
                                entry = createESPEntry(model, root)
                                espHighlights[model] = entry
                            end

                            if entry.highlight then entry.highlight.Adornee = model end
                            if entry.billboard then
                                entry.billboard.Adornee = root
                                if entry.billboard.Parent ~= root then entry.billboard.Parent = root end
                                entry.billboard.MaxDistance = math.max(targetRange + 100, 150)
                            end
                            if entry.label then
                                local health = math.max(0, math.floor(humanoid.Health + 0.5))
                                local maxHealth = math.max(1, math.floor(humanoid.MaxHealth + 0.5))
                                local shortName = string.sub(model.Name, 1, 18)
                                entry.label.Text = string.format("%s  •  %dm\nHP  %d / %d",
                                    shortName, math.floor(distance + 0.5), health, maxHealth)
                            end
                            entry.root = root
                        end
                    end
                end
            end

            for model, entry in pairs(espHighlights) do
                if not seen[model] or not model.Parent then
                    if entry.highlight then pcall(function() entry.highlight:Destroy() end) end
                    if entry.billboard then pcall(function() entry.billboard:Destroy() end) end
                    espHighlights[model] = nil
                end
            end

            if espStatusLabel then
                espStatusLabel.Text = string.format("ESP: ON  •  %d TARGETS", count)
                espStatusLabel.TextColor3 = C.green
            end
        end)
        if not ok then
            warn("[ZIP HUB] ESP scan error: " .. tostring(err))
            if espStatusLabel then
                espStatusLabel.Text = "ESP: SCAN ERROR — RETRYING"
                espStatusLabel.TextColor3 = C.red
            end
        end
    end)
end

local Team
pcall(function()
    Team = require(RS:WaitForChild("TitanCombat"):WaitForChild("Team"))
end)

local function loadConfigFile()
    if not configStorageAvailable then return false, "Executor file APIs unavailable" end
    local ok, result = pcall(function()
        if not isfile(CONFIG_FILE) then return nil end
        return HttpService:JSONDecode(readfile(CONFIG_FILE))
    end)
    if not ok then return false, "Could not read config: " .. tostring(result) end
    if type(result) == "table" then
        for key, default in pairs(config) do
            if result[key] ~= nil and type(result[key]) == type(default) then config[key] = result[key] end
        end
    end
    return true, "Configuration loaded"
end

local function saveConfigFile()
    if not configStorageAvailable then return false, "Executor file APIs unavailable" end
    local ok, err = pcall(function()
        writefile(CONFIG_FILE, HttpService:JSONEncode(config))
    end)
    if not ok then return false, "Save failed: " .. tostring(err) end
    return true, "Saved to " .. CONFIG_FILE
end

-- Read saved values before building sliders and toggles.
if configStorageAvailable then loadConfigFile() end
targetRange = config.targetRange
targetMarkerHeight = config.targetMarkerHeight or 4

foes = function()
    local output, seenModels, seenTables = {}, {}, {}

    local function add(value)
        if typeof(value) == "Instance" then
            local model
            if value:IsA("Model") then
                model = value
            elseif value:IsA("BasePart") then
                model = value:FindFirstAncestorOfClass("Model")
            elseif value:IsA("Folder") then
                for _, child in ipairs(value:GetDescendants()) do
                    if child:IsA("Model") then add(child) end
                end
            end
            if model and model.Parent and not seenModels[model] then
                seenModels[model] = true
                output[#output + 1] = model
            end
        elseif type(value) == "table" and not seenTables[value] then
            seenTables[value] = true
            for key, item in pairs(value) do
                if typeof(key) == "Instance" and item == true then add(key) end
                add(item)
            end
        end
    end

    -- Ask the game's own team module on EVERY pass. This list is never cached,
    -- so freshly spawned opponents and replacements are picked up immediately.
    if Team and type(Team.foes) == "function" then
        local ok, result = pcall(Team.foes)
        if not ok then ok, result = pcall(Team.foes, Team) end
        if ok and result ~= nil then add(result) end
    end

    -- Merge a live Workspace candidate registry as a fallback for NPC/titan
    -- models not returned by Team.foes(). Candidates are added by DescendantAdded
    -- and revalidated every scan, so dead/removed models cannot stay stale.
    for model in pairs(fallbackFoeCandidates) do
        if not model or not model.Parent then
            fallbackFoeCandidates[model] = nil
        elseif model ~= Player.Character
            and not Players:GetPlayerFromCharacter(model)
            and model:FindFirstChildOfClass("Humanoid")
            and getModelRoot(model) then
            local hum = model:FindFirstChildOfClass("Humanoid")
            if hum and hum.Health > 0 then add(model) end
        end
    end

    return output
end

local function registerFallbackCandidate(instance)
    if not instance then return end
    local model = instance:IsA("Model") and instance
        or instance:FindFirstAncestorOfClass("Model")
    if model and model ~= Player.Character and model.Parent then
        fallbackFoeCandidates[model] = true
    end
end

local function seedFallbackCandidates()
    if fallbackFoeSeeded then return end
    fallbackFoeSeeded = true
    for _, instance in ipairs(Workspace:GetDescendants()) do
        if instance:IsA("Model") then
            registerFallbackCandidate(instance)
        end
    end
end

-- Keep the fallback registry current even while ESP is toggled off.
keep(Workspace.DescendantAdded:Connect(function(instance)
    registerFallbackCandidate(instance)
    espRescanRequested = true
end))
keep(Workspace.DescendantRemoving:Connect(function(instance)
    if instance:IsA("Model") then
        fallbackFoeCandidates[instance] = nil
    end
    espRescanRequested = true
end))
local function clearTargetMarker()
    if targetMarkerHighlight then pcall(function() targetMarkerHighlight:Destroy() end) end
    if targetMarkerBillboard then pcall(function() targetMarkerBillboard:Destroy() end) end
    targetMarkerHighlight, targetMarkerBillboard, targetMarkerLabel, targetMarkerTarget = nil, nil, nil, nil
end

local function updateTargetMarker(targetPart, targetHumanoid, distance)
    local model = targetPart and targetPart:FindFirstAncestorOfClass("Model")
    if not model or not targetHumanoid or not gui or not gui.Parent then
        clearTargetMarker()
        return
    end

    if targetMarkerTarget ~= model then
        clearTargetMarker()
        targetMarkerTarget = model

        local highlight = Instance.new("Highlight")
        highlight.Name = "ZipTargetLockHighlight"
        highlight.Adornee = model
        highlight.DepthMode = Enum.HighlightDepthMode.AlwaysOnTop
        highlight.FillColor = C.green
        highlight.OutlineColor = C.white
        highlight.FillTransparency = 0.68
        highlight.OutlineTransparency = 0
        highlight.Parent = gui
        targetMarkerHighlight = highlight

        local billboard = Instance.new("BillboardGui")
        billboard.Name = "ZipTargetLockInfo"
        billboard.Adornee = targetPart
        billboard.Size = UDim2.fromOffset(164, 42)
        billboard.StudsOffset = Vector3.new(0, targetMarkerHeight, 0)
        billboard.AlwaysOnTop = true
        billboard.LightInfluence = 0
        billboard.MaxDistance = math.max(targetRange + 50, 100)
        billboard.Parent = targetPart
        targetMarkerBillboard = billboard

        local label = Instance.new("TextLabel")
        label.Name = "TargetInfo"
        label.Size = UDim2.fromScale(1, 1)
        label.BackgroundColor3 = C.dark
        label.BackgroundTransparency = 0.12
        label.BorderSizePixel = 0
        label.TextColor3 = C.green
        label.TextStrokeTransparency = 0.65
        label.TextSize = 11
        label.Font = Enum.Font.GothamBold
        label.TextWrapped = true
        label.TextXAlignment = Enum.TextXAlignment.Center
        label.TextYAlignment = Enum.TextYAlignment.Center
        label.Parent = billboard
        local round = Instance.new("UICorner")
        round.CornerRadius = UDim.new(0, 7)
        round.Parent = label
        local stroke = Instance.new("UIStroke")
        stroke.Color = C.green
        stroke.Thickness = 1
        stroke.Transparency = 0.18
        stroke.Parent = label
        targetMarkerLabel = label
    end

    if targetMarkerHighlight then targetMarkerHighlight.Adornee = model end
    if targetMarkerBillboard then
        targetMarkerBillboard.Adornee = targetPart
        targetMarkerBillboard.StudsOffset = Vector3.new(0, targetMarkerHeight, 0)
        targetMarkerBillboard.MaxDistance = math.max(targetRange + 50, 100)
    end
    if targetMarkerLabel then
        local health = math.max(0, math.floor(targetHumanoid.Health + 0.5))
        local maxHealth = math.max(1, math.floor(targetHumanoid.MaxHealth + 0.5))
        targetMarkerLabel.Text = string.format("TARGET LOCK  •  %dm\nHP  %d / %d", math.floor(distance + 0.5), health, maxHealth)
    end
end

local function isInteractionBusy(character)
    if not character then return true end
    local flags = {"Ragdolled", "HandHeld", "SkyDrop", "TentacleHover", "Dash"}
    for _, key in ipairs(flags) do
        if character:GetAttribute(key) then return true end
    end
    local hold = character:GetAttribute("Hold")
    local blocked = {
        Struggle = true, Carried = true, Climb = true, Mantle = true,
        PackFly = true, PackFlyBack = true, JumpLeap = true,
        RunLeap = true, HandHold = true
    }
    return blocked[hold or ""] == true
end

local function findTarget(character, root)
    local nearest, best = nil, targetRange
    for _, model in ipairs(foes()) do
        if typeof(model) == "Instance" and model:IsA("Model") and model ~= character then
            local hum = model:FindFirstChildOfClass("Humanoid")
            local part = getModelRoot(model)
            if hum and part and hum.Health > 0
                and not model:GetAttribute("Ragdolled")
                and not model:GetAttribute("HandHeld") then
                local delta = part.Position - root.Position
                local distance = Vector3.new(delta.X, 0, delta.Z).Magnitude
                if distance < best then
                    nearest, best = part, distance
                end
            end
        end
    end
    return nearest
end

local function stopTarget()
    targetEnabled = false
    disconnect(targetConnection)
    targetConnection = nil
    removeAlignment()
    clearTargetMarker()
    if statusLabel then statusLabel.Text = "●  TARGET LOCK: OFF" end
end

local function startTarget()
    stopTarget()
    targetEnabled = true
    if statusLabel then statusLabel.Text = "●  TARGET LOCK: SEARCHING" end
    local scanClock = 0
    targetConnection = RunService.Heartbeat:Connect(function(dt)
        if not targetEnabled then return end
        scanClock += dt
        if scanClock < 0.12 then return end
        scanClock = 0
        local character = Player.Character
        local hum = character and character:FindFirstChildOfClass("Humanoid")
        local root = character and character:FindFirstChild("HumanoidRootPart")
        if not hum or not root or hum.Health <= 0 or isInteractionBusy(character) then
            removeAlignment()
            clearTargetMarker()
            if statusLabel then
                statusLabel.Text = character and isInteractionBusy(character) and "●  TARGET: PAUSED" or "●  TARGET: WAITING"
            end
            return
        end
        local target = findTarget(character, root)
        if target then
            -- Visual target lock only; movement and camera remain under player control.
            local targetModel = target:FindFirstAncestorOfClass("Model")
            local targetHumanoid = targetModel and targetModel:FindFirstChildOfClass("Humanoid")
            local distance = (target.Position - root.Position).Magnitude
            updateTargetMarker(target, targetHumanoid, distance)
            if statusLabel then statusLabel.Text = "●  TARGET: LOCKED" end
        else
            removeAlignment()
            clearTargetMarker()
            if statusLabel then statusLabel.Text = "●  TARGET: NO ENEMY" end
        end
    end)
end

local function stopApproach()
    approachEnabled = false
    disconnect(approachConnection)
    approachConnection = nil
    approachAccumulator = 0
    lastApproachGoal = nil
    local character = Player.Character
    local hum = character and character:FindFirstChildOfClass("Humanoid")
    local root = character and character:FindFirstChild("HumanoidRootPart")
    if hum and root then
        pcall(function() hum:MoveTo(root.Position) end)
    end
end

local function startApproach()
    stopApproach()
    approachEnabled = true
    approachConnection = RunService.Heartbeat:Connect(function(dt)
        if not approachEnabled then return end
        approachAccumulator += dt
        if approachAccumulator < 0.18 then return end
        approachAccumulator = 0
        local character = Player.Character
        local hum = character and character:FindFirstChildOfClass("Humanoid")
        local root = character and character:FindFirstChild("HumanoidRootPart")
        if not hum or not root or hum.Health <= 0 or isInteractionBusy(character) then
            if lastApproachGoal and hum and root then pcall(function() hum:MoveTo(root.Position) end) end
            lastApproachGoal = nil
            return
        end
        local target = findTarget(character, root)
        if not target then
            if lastApproachGoal then pcall(function() hum:MoveTo(root.Position) end) end
            lastApproachGoal = nil
            return
        end
        local offset = root.Position - target.Position
        local flat = Vector3.new(offset.X, 0, offset.Z)
        if flat.Magnitude <= 7 then
            if lastApproachGoal then pcall(function() hum:MoveTo(root.Position) end) end
            lastApproachGoal = nil
            return
        end
        local goal = target.Position + flat.Unit * 6
        if not lastApproachGoal or (goal - lastApproachGoal).Magnitude >= 2 then
            lastApproachGoal = goal
            pcall(function() hum:MoveTo(goal) end)
        end
    end)
end

local function stopAntiStuck()
    antiStuckEnabled = false
    disconnect(antiStuckConnection)
    antiStuckConnection = nil
    stuckTimer = 0
end

local function startAntiStuck()
    stopAntiStuck()
    antiStuckEnabled = true
    antiStuckConnection = RunService.Heartbeat:Connect(function(dt)
        if not antiStuckEnabled then return end
        local character = Player.Character
        local hum = character and character:FindFirstChildOfClass("Humanoid")
        local root = character and character:FindFirstChild("HumanoidRootPart")
        local humanoidState = hum and hum:GetState()
        if not hum or not root or hum.Health <= 0 or hum.Sit or isInteractionBusy(character)
            or humanoidState == Enum.HumanoidStateType.Swimming
            or humanoidState == Enum.HumanoidStateType.Climbing
            or humanoidState == Enum.HumanoidStateType.Seated
            or hum.FloorMaterial == Enum.Material.Air or hum.MoveDirection.Magnitude < 0.15 then
            stuckTimer = 0
            return
        end
        local horizontalSpeed = Vector3.new(root.AssemblyLinearVelocity.X, 0, root.AssemblyLinearVelocity.Z).Magnitude
        if horizontalSpeed < 0.65 then
            stuckTimer += dt
            if stuckTimer >= 1.6 and (os.clock() - lastJumpAt) >= 3 then
                lastJumpAt = os.clock()
                stuckTimer = 0
                pcall(function() hum.Jump = true end)
            end
        else
            stuckTimer = 0
        end
    end)
end

local function stopGod()
    godEnabled = false
    disconnect(godConnection)
    godConnection = nil
    if godStatusLabel then godStatusLabel.Text = "Status: monitor off" end
end

local function startGod()
    stopGod()
    godEnabled = true
    if godStatusLabel then godStatusLabel.Text = "Status: monitoring local state" end
    godConnection = RunService.Heartbeat:Connect(function()
        if not godEnabled then return end
        local character = Player.Character
        local hum = character and character:FindFirstChildOfClass("Humanoid")
        if not hum then
            if godStatusLabel then godStatusLabel.Text = "Status: waiting for character" end
        elseif hum.Health <= 0 then
            if godStatusLabel then godStatusLabel.Text = "Status: character defeated" end
        elseif character:GetAttribute("Ragdolled") then
            if godStatusLabel then godStatusLabel.Text = "Status: ragdoll detected (server controlled)" end
        else
            if godStatusLabel then godStatusLabel.Text = "Status: character active" end
        end
    end)
end

local function cleanup()
    stopTarget()
    stopGod()
    stopApproach()
    stopAntiStuck()
    stopESP()
    for _, connection in ipairs(connections) do disconnect(connection) end
    table.clear(connections)
    removeAlignment()
    ENV.ZIP_TARGET = nil
    ENV.ZIP_CLEANUP = nil
    ENV.ZIP_HUB = nil
end

ENV.ZIP_CLEANUP = cleanup
ENV.ZIP_TARGET = function(value)
    if value then startTarget() else stopTarget() end
end

local function create(class, props, parent)
    local object = Instance.new(class)
    for key, value in pairs(props) do object[key] = value end
    object.Parent = parent
    return object
end

local function corner(object, radius)
    create("UICorner", {CornerRadius = UDim.new(0, radius or 10)}, object)
end

local function outline(object, color, thickness, transparency)
    return create("UIStroke", {
        Color = color or C.green,
        Thickness = thickness or 1,
        Transparency = transparency or 0.35
    }, object)
end

local function grad(object, a, b, rotation)
    create("UIGradient", {
        Color = ColorSequence.new(a, b),
        Rotation = rotation or 90
    }, object)
end

local function text(parent, value, size, pos, color, font)
    return create("TextLabel", {
        BackgroundTransparency = 1,
        Text = value,
        TextSize = size,
        Position = pos,
        Size = UDim2.new(1, 0, 0, size + 8),
        TextColor3 = color or C.white,
        Font = font or Enum.Font.GothamMedium,
        TextXAlignment = Enum.TextXAlignment.Left,
        TextYAlignment = Enum.TextYAlignment.Center
    }, parent)
end

gui = create("ScreenGui", {
    Name = "ZipZipZipHub",
    ResetOnSpawn = false,
    IgnoreGuiInset = true,
    ZIndexBehavior = Enum.ZIndexBehavior.Sibling
}, nil)

local parentOk = pcall(function() gui.Parent = game:GetService("CoreGui") end)
if not parentOk or not gui.Parent then
    gui.Parent = Player:WaitForChild("PlayerGui")
end
ENV.ZIP_HUB = gui

crosshairFrame = create("Frame", {
    Name = "ZipCrosshair",
    AnchorPoint = Vector2.new(0.5, 0.5),
    Position = UDim2.fromScale(0.5, 0.5),
    Size = UDim2.fromOffset(22, 22),
    BackgroundTransparency = 1,
    Visible = false,
    ZIndex = 50
}, gui)
local function crosshairLine(position, size)
    create("Frame", {
        Position = position,
        Size = size,
        BackgroundColor3 = C.green,
        BorderSizePixel = 0,
        ZIndex = 51
    }, crosshairFrame)
end
crosshairLine(UDim2.fromOffset(10, 0), UDim2.fromOffset(2, 6))
crosshairLine(UDim2.fromOffset(10, 16), UDim2.fromOffset(2, 6))
crosshairLine(UDim2.fromOffset(0, 10), UDim2.fromOffset(6, 2))
crosshairLine(UDim2.fromOffset(16, 10), UDim2.fromOffset(6, 2))
crosshairLine(UDim2.fromOffset(9, 9), UDim2.fromOffset(4, 4))

local main = create("Frame", {
    Name = "MainWindow",
    Size = UDim2.fromOffset(650, 430),
    Position = UDim2.new(0.5, -325, 0.5, -215),
    BackgroundColor3 = C.dark,
    BorderSizePixel = 0,
    ClipsDescendants = true
}, gui)
corner(main, 17)
outline(main, C.green, 1.5, 0.18)
grad(main, Color3.fromRGB(8, 29, 19), C.dark, 35)

local uiScale = create("UIScale", {Scale = 1}, main)
local function resizeUi()
    local camera = Workspace.CurrentCamera
    if not camera then return end
    local viewport = camera.ViewportSize
    if deviceMode == "PHONE" then
        uiScale.Scale = math.clamp(math.min(viewport.X / 680, viewport.Y / 460), 0.48, 0.92)
    else
        uiScale.Scale = math.clamp(math.min(viewport.X / 710, viewport.Y / 490), 0.52, 1)
    end
end
resizeUi()
keep(Workspace:GetPropertyChangedSignal("CurrentCamera"):Connect(resizeUi))
if Workspace.CurrentCamera then
    keep(Workspace.CurrentCamera:GetPropertyChangedSignal("ViewportSize"):Connect(resizeUi))
end

create("ImageLabel", {
    Name = "CustomBackground",
    Size = UDim2.fromScale(1, 1),
    BackgroundTransparency = 1,
    Image = BACKGROUND_ID,
    ImageTransparency = 0.27,
    ScaleType = Enum.ScaleType.Crop,
    ZIndex = 0
}, main)

local shade = create("Frame", {
    Size = UDim2.fromScale(1, 1),
    BackgroundColor3 = Color3.fromRGB(2, 12, 8),
    BackgroundTransparency = 0.17,
    BorderSizePixel = 0,
    ZIndex = 1
}, main)
corner(shade, 17)

local header = create("Frame", {
    Size = UDim2.new(1, 0, 0, 76),
    BackgroundColor3 = Color3.fromRGB(7, 37, 24),
    BackgroundTransparency = 0.08,
    BorderSizePixel = 0,
    ZIndex = 2
}, main)
grad(header, Color3.fromRGB(12, 75, 45), Color3.fromRGB(4, 20, 14), 0)

local title = text(header, "ZIP ZIP ZIP", 24, UDim2.fromOffset(20, 8), C.green, Enum.Font.GothamBlack)
title.Size = UDim2.fromOffset(300, 30)
local sub = text(header, "H U B   /   E M E R A L D   E D I T I O N", 10, UDim2.fromOffset(22, 43), C.muted, Enum.Font.GothamBold)
sub.ZIndex = 3

local version = text(header, "v2.6.1", 11, UDim2.new(1, -130, 0, 27), C.green, Enum.Font.GothamBold)
version.Size = UDim2.fromOffset(52, 20)
version.TextXAlignment = Enum.TextXAlignment.Center

fpsEnabled = config.fpsMonitor == true
fpsLabel = text(header, "FPS --", 9, UDim2.new(1, -205, 0, 29), C.muted, Enum.Font.GothamBold)
fpsLabel.Size = UDim2.fromOffset(74, 16)
fpsLabel.TextXAlignment = Enum.TextXAlignment.Right
fpsLabel.Visible = fpsEnabled
local fpsElapsed, fpsFrames = 0, 0
keep(RunService.RenderStepped:Connect(function(dt)
    fpsElapsed += dt
    fpsFrames += 1
    if fpsElapsed >= 0.5 then
        if fpsLabel and fpsLabel.Parent and fpsEnabled then
            local fps = math.floor(fpsFrames / math.max(fpsElapsed, 0.001) + 0.5)
            fpsLabel.Text = "FPS  " .. tostring(fps)
        end
        fpsElapsed, fpsFrames = 0, 0
    end
end))

local function headButton(symbol, x)
    local b = create("TextButton", {
        Position = UDim2.new(1, x, 0, 22),
        Size = UDim2.fromOffset(30, 30),
        BackgroundColor3 = C.card,
        Text = symbol,
        TextColor3 = C.green,
        TextSize = 19,
        Font = Enum.Font.GothamBold,
        AutoButtonColor = false,
        ZIndex = 5
    }, header)
    corner(b, 8)
    outline(b, C.green, 1, 0.35)
    return b
end
local minimize = headButton("-", -78)
local close = headButton("x", -40)

local sidebar = create("ScrollingFrame", {
    Position = UDim2.fromOffset(13, 90),
    Size = UDim2.fromOffset(158, 326),
    BackgroundColor3 = C.panel,
    BackgroundTransparency = 0.06,
    BorderSizePixel = 0,
    ScrollBarThickness = 3,
    ScrollBarImageColor3 = C.green,
    ScrollingDirection = Enum.ScrollingDirection.Y,
    Active = true,
    CanvasSize = UDim2.new(0, 0, 0, 380),
    ZIndex = 2
}, main)
corner(sidebar, 12)
outline(sidebar, C.green, 1, 0.62)
text(sidebar, "NAVIGATION", 10, UDim2.fromOffset(13, 8), C.muted, Enum.Font.GothamBold)

local contentFrame = create("Frame", {
    Position = UDim2.fromOffset(183, 90),
    Size = UDim2.new(1, -196, 1, -104),
    BackgroundColor3 = C.panel,
    BackgroundTransparency = 0.05,
    BorderSizePixel = 0,
    ClipsDescendants = true,
    ZIndex = 2
}, main)
corner(contentFrame, 12)
outline(contentFrame, C.green, 1, 0.62)

-- v2.4: silent companion. The portrait keeps its idle blink animation,
-- while its caption stays fixed and it never reacts with speech bubbles.
local helperPanel, helperLine, portraitWorld, portraitCamera, portraitFallback
local portraitModel, portraitBasePivot
local helperPendingMessage, helperWorkerRunning = nil, false
local helperLastSpeech, helperLastText = 0, ""

local function buildHeadPortrait(character)
    if not portraitWorld or not portraitCamera then return end
    local ok, err = pcall(function()
        if not character or not character.Parent then return end
        local sourceHead = character:FindFirstChild("Head")
        if not sourceHead or not sourceHead:IsA("BasePart") then return end

        portraitWorld:ClearAllChildren()
        portraitModel, portraitBasePivot = nil, nil
        local model = Instance.new("Model")
        model.Name = "HeadOnlyPortrait"

        local headWasArchivable = sourceHead.Archivable
        sourceHead.Archivable = true
        local head = sourceHead:Clone()
        sourceHead.Archivable = headWasArchivable
        if not head then error("Head clone returned nil") end

        head.Name = "PortraitHead"
        head.Anchored = true
        head.CanCollide = false
        head.LocalTransparencyModifier = 0
        head.Transparency = 0
        head.Parent = model

        -- Keep only accessories attached to the head; never clone the body.
        local headAttachments = {}
        for _, item in ipairs(sourceHead:GetChildren()) do
            if item:IsA("Attachment") then headAttachments[item.Name] = true end
        end
        for _, accessory in ipairs(character:GetChildren()) do
            if accessory:IsA("Accessory") then
                local handle = accessory:FindFirstChild("Handle")
                local keepAccessory = false
                if handle and handle:IsA("BasePart") then
                    local weld = handle:FindFirstChildWhichIsA("Weld")
                    if weld and (weld.Part0 == sourceHead or weld.Part1 == sourceHead) then
                        keepAccessory = true
                    end
                    for _, point in ipairs(handle:GetChildren()) do
                        if point:IsA("Attachment") and headAttachments[point.Name] then
                            keepAccessory = true
                            break
                        end
                    end
                end
                if keepAccessory then
                    local wasArchivable = accessory.Archivable
                    accessory.Archivable = true
                    local copy = accessory:Clone()
                    accessory.Archivable = wasArchivable
                    if copy then
                        for _, part in ipairs(copy:GetDescendants()) do
                            if part:IsA("BasePart") then
                                part.Anchored = true
                                part.CanCollide = false
                                part.LocalTransparencyModifier = 0
                                part.Transparency = 0
                            elseif part:IsA("Script") or part:IsA("LocalScript") then
                                part:Destroy()
                            end
                        end
                        copy.Parent = model
                    end
                end
            end
        end

        for _, item in ipairs(model:GetDescendants()) do
            if item:IsA("BasePart") then
                item.Anchored = true
                item.CanCollide = false
                item.LocalTransparencyModifier = 0
            end
        end

        -- Move the isolated head assembly close to the viewport origin.
        local pivot = model:GetPivot()
        model:PivotTo(CFrame.new(0, 0, 0) * pivot.Rotation)
        model.Parent = portraitWorld
        portraitModel = model
        portraitBasePivot = model:GetPivot()

        local boxCF, boxSize = model:GetBoundingBox()
        local center = boxCF.Position
        local largest = math.max(boxSize.X, boxSize.Y, boxSize.Z, 0.5)
        local distance = largest * 2.15
        local front = head.CFrame.LookVector
        if front.Magnitude < 0.01 then front = Vector3.new(0, 0, -1) end
        portraitCamera.FieldOfView = 32
        portraitCamera.CFrame = CFrame.lookAt(center + front.Unit * distance, center)
        if portraitFallback then portraitFallback.Visible = false end
    end)
    if not ok then
        warn("[ZIP HUB] Head portrait build failed: " .. tostring(err))
        if portraitFallback then portraitFallback.Visible = true end
    end
end

local companionOk, companionError = pcall(function()
    helperPanel = create("Frame", {
        Name = "CompanionPanel",
        Position = UDim2.fromOffset(9, 8),
        Size = UDim2.new(1, -18, 0, 76),
        BackgroundColor3 = Color3.fromRGB(3, 18, 13),
        BackgroundTransparency = 0.08,
        BorderSizePixel = 0,
        ZIndex = 8
    }, contentFrame)
    corner(helperPanel, 11)
    outline(helperPanel, C.green, 1.2, 0.28)

    portraitFallback = create("ImageLabel", {
        Name = "HeadshotFallback",
        Position = UDim2.fromOffset(5, 5),
        Size = UDim2.fromOffset(66, 66),
        BackgroundColor3 = Color3.fromRGB(5, 30, 21),
        BackgroundTransparency = 0,
        Image = "",
        ScaleType = Enum.ScaleType.Crop,
        BorderSizePixel = 0,
        ZIndex = 9
    }, helperPanel)
    corner(portraitFallback, 9)
    task.spawn(function()
        local ok, image = pcall(function()
            local content, _ = Players:GetUserThumbnailAsync(Player.UserId, Enum.ThumbnailType.HeadShot, Enum.ThumbnailSize.Size420x420)
            return content
        end)
        if ok and portraitFallback and portraitFallback.Parent then
            portraitFallback.Image = image
            portraitFallback.Visible = true
        end
    end)

    local portrait = create("ViewportFrame", {
        Name = "HeadPortrait",
        Position = UDim2.fromOffset(5, 5),
        Size = UDim2.fromOffset(66, 66),
        BackgroundTransparency = 1,
        BorderSizePixel = 0,
        ZIndex = 10
    }, helperPanel)
    corner(portrait, 9)
    outline(portrait, C.green, 1, 0.35)
    portraitWorld = Instance.new("WorldModel")
    portraitWorld.Parent = portrait
    portraitCamera = Instance.new("Camera")
    portraitCamera.FieldOfView = 34
    portraitCamera.Parent = portrait
    portrait.CurrentCamera = portraitCamera

    -- The cloned avatar head keeps its original face. No artificial eyes,
    -- blink bars or mouth are drawn over the portrait.
    local helperName = text(helperPanel, "ZIP COMPANION  /  ONLINE", 9, UDim2.fromOffset(80, 8), C.green, Enum.Font.GothamBlack)
    helperName.Size = UDim2.new(1, -90, 0, 15)
    helperName.ZIndex = 10
    helperLine = text(helperPanel, "Подключаюсь к системе... ♡", 11, UDim2.fromOffset(80, 27), C.white, Enum.Font.GothamMedium)
    helperLine.Size = UDim2.new(1, -92, 0, 38)
    helperLine.TextWrapped = true
    helperLine.TextYAlignment = Enum.TextYAlignment.Top
    helperLine.ZIndex = 10
end)
if not companionOk then
    warn("[ZIP HUB] Companion UI fallback: " .. tostring(companionError))
    pcall(function() if helperPanel then helperPanel:Destroy() end end)
    helperPanel = create("Frame", {
        Name = "CompanionPanelFallback",
        Position = UDim2.fromOffset(9, 8),
        Size = UDim2.new(1, -18, 0, 76),
        BackgroundColor3 = Color3.fromRGB(3, 18, 13),
        BorderSizePixel = 0,
        ZIndex = 8
    }, contentFrame)
    corner(helperPanel, 11)
    outline(helperPanel, C.green, 1, 0.28)
    local fallbackMark = text(helperPanel, "♡", 28, UDim2.fromOffset(10, 12), C.green, Enum.Font.GothamBlack)
    fallbackMark.Size = UDim2.fromOffset(55, 48)
    helperLine = text(helperPanel, "Загружаю характер... ♡", 11, UDim2.fromOffset(80, 19), C.white, Enum.Font.GothamMedium)
    helperLine.Size = UDim2.new(1, -90, 0, 40)
    helperLine.TextWrapped = true
end


local helperRareLines = {
    "Я не зависла. Я просто эффектно думаю.",
    "Если что — я ничего не видела. Почти.",
    "У меня есть план. Он красивый. Детали уточняются.",
    "Система стабильна. Моё любопытство — нет.",
    "О, новая кнопочка. Не нажимай... ладно, нажимай.",
    "Я бы подмигнула, но уже моргнула. Считай, это оно.",
    "Маленький совет: иногда лучший ход — не паниковать.",
    "Записала в невидимый блокнот. Он очень секретный.",
    "Ты играешь, я слежу за пикселями. Идеальная команда.",
    "Кажется, сегодня у нас настроение побеждать."
}
local helperTabLines = {
    Combat = {"Боевой раздел открыт. Держу цели в поле зрения.", "Так, посмотрим, кто тут самый смелый.", "Прицел внимания наведён. Камеру не трогаю, честно."},
    ["God Mode"] = {"Проверяем состояние. Без магии и обещаний бессмертия.", "Я наблюдаю за показателями. Выглядит подозрительно интересно."},
    Movement = {"Движение! Только без внезапных кульбитов, пожалуйста.", "Следим за перемещением. Ноги — под твоим контролем."},
    Farm = {"Фарм-раздел. Работаем умно, а не вслепую.", "Пока изучаю инструменты. Я за аккуратность."},
    Objects = {"Объекты на радаре. Ничего подозрительного... пока.", "Смотрю, что тут можно подобрать без сюрпризов."},
    Visuals = {"О, красота! Изумрудный стиль тебе идёт.", "Визуальная часть — моя маленькая слабость."},
    Settings = {"Настройки. Тут даже хаос можно разложить по полочкам.", "Проверим параметры. Я люблю порядок."},
    Config = {"Конфигурация открыта. Сохраняй свои лучшие настройки.", "Бэкап — это любовь. Особенно перед экспериментами."}
}
local helperToggleLines = {
    on = {"Готово! Включила.", "Принято. Работаю в фоне.", "Есть контакт! Функция активна."},
    off = {"Выключено. Даю функции отдохнуть.", "Окей, отключила. Ничего лишнего.", "Принято. Перевожу в режим сна."}
}
local function helperTalk(message, speaking, allowRare, force)
    if not helperLine or not helperLine.Parent then return end
    message = tostring(message or "")
    if message == "" then return end

    local now = os.clock()
    if not force and message == helperLastText and now - helperLastSpeech < 0.9 then return end

    if allowRare ~= false and math.random(1, 100) <= 8 then
        message = helperRareLines[math.random(1, #helperRareLines)]
    end
    if helperPendingMessage == message then return end

    -- Keep only the newest pending line. The line currently being typed is
    -- allowed to finish, so rapid tab/toggle clicks cannot corrupt the text.
    helperPendingMessage = message
    if helperWorkerRunning then return end
    helperWorkerRunning = true

    task.spawn(function()
        while helperPendingMessage and gui and gui.Parent and helperLine and helperLine.Parent do
            local currentMessage = helperPendingMessage
            helperPendingMessage = nil
            helperLastSpeech = os.clock()
            helperLastText = currentMessage

            local chars = {}
            for _, codepoint in utf8.codes(currentMessage) do
                chars[#chars + 1] = utf8.char(codepoint)
            end

            helperLine.Text = ""
            local elapsed = 0
            for i = 1, #chars do
                if not gui or not gui.Parent or not helperLine or not helperLine.Parent then break end
                helperLine.Text = table.concat(chars, "", 1, i)
                elapsed += 0.022

                if portraitModel and portraitModel.Parent and portraitBasePivot then
                    local phase = elapsed * 10
                    local movement = CFrame.new(0, math.abs(math.sin(phase * 1.3)) * 0.025, 0)
                        * CFrame.Angles(
                            math.sin(phase * 0.8) * math.rad(1.8),
                            math.sin(phase) * math.rad(3.5),
                            math.sin(phase * 1.15) * math.rad(2.4)
                        )
                    pcall(function()
                        portraitModel:PivotTo(portraitBasePivot * movement)
                    end)
                end
                task.wait(0.022)
            end

            if portraitModel and portraitModel.Parent and portraitBasePivot then
                pcall(function() portraitModel:PivotTo(portraitBasePivot) end)
            end
        end
        helperWorkerRunning = false
    end)
end

local pages, tabButtons = {}, {}
local function makePage(name)
    local page = create("ScrollingFrame", {
        Name = name,
        Position = UDim2.fromOffset(12, 92),
        Size = UDim2.new(1, -24, 1, -104),
        BackgroundTransparency = 1,
        BorderSizePixel = 0,
        ScrollBarThickness = 5,
        ScrollBarImageColor3 = C.green,
        ScrollingDirection = Enum.ScrollingDirection.Y,
        Active = true,
        ElasticBehavior = Enum.ElasticBehavior.WhenScrollable,
        CanvasSize = UDim2.new(0, 0, 0, 0),
        Visible = false,
        ZIndex = 3
    }, contentFrame)
    local layout = create("UIListLayout", {
        Padding = UDim.new(0, 9),
        SortOrder = Enum.SortOrder.LayoutOrder
    }, page)
    keep(layout:GetPropertyChangedSignal("AbsoluteContentSize"):Connect(function()
        page.CanvasSize = UDim2.new(0, 0, 0, layout.AbsoluteContentSize.Y + 14)
    end))
    pages[name] = page
    return page
end

local function section(page, name)
    local item = text(page, string.upper(name), 11, UDim2.new(), C.green, Enum.Font.GothamBlack)
    item.Size = UDim2.new(1, -4, 0, 25)
    return item
end

local function card(page, name, description, height)
    local frame = create("Frame", {
        Size = UDim2.new(1, -5, 0, height or 64),
        BackgroundColor3 = C.card,
        BackgroundTransparency = 0.04,
        BorderSizePixel = 0,
        ZIndex = 4
    }, page)
    corner(frame, 10)
    outline(frame, C.green, 1, 0.78)
    local heading = text(frame, name, 13, UDim2.fromOffset(13, 6), C.white, Enum.Font.GothamBold)
    heading.Size = UDim2.new(1, -82, 0, 22)
    local desc = text(frame, description, 10, UDim2.fromOffset(13, 31), C.muted)
    desc.Size = UDim2.new(1, -20, 0, 25)
    desc.TextWrapped = true
    return frame
end

local function toggle(page, name, description, callback)
    local frame = card(page, name, description, 68)
    local button = create("TextButton", {
        Position = UDim2.new(1, -58, 0.5, -12),
        Size = UDim2.fromOffset(43, 24),
        BackgroundColor3 = Color3.fromRGB(38, 55, 45),
        Text = "",
        AutoButtonColor = false,
        ZIndex = 6
    }, frame)
    corner(button, 20)
    local dot = create("Frame", {
        Position = UDim2.fromOffset(3, 3),
        Size = UDim2.fromOffset(18, 18),
        BackgroundColor3 = C.white,
        ZIndex = 7
    }, button)
    corner(dot, 20)
    local enabled = false
    local function set(value)
        enabled = value == true
        TweenService:Create(dot, TweenInfo.new(0.16), {
            Position = enabled and UDim2.new(1, -21, 0, 3) or UDim2.fromOffset(3, 3),
            BackgroundColor3 = enabled and C.green or C.white
        }):Play()
        TweenService:Create(button, TweenInfo.new(0.16), {
            BackgroundColor3 = enabled and Color3.fromRGB(10, 125, 70) or Color3.fromRGB(38, 55, 45)
        }):Play()
        if callback then
            local ok, err = pcall(callback, enabled)
            if not ok then warn("[ZIP HUB] Toggle error:", err) end
        end
    end
    button.MouseButton1Click:Connect(function()
        set(not enabled)
        local lines = enabled and helperToggleLines.on or helperToggleLines.off
        helperTalk(name .. ": " .. lines[math.random(1, #lines)], true)
    end)
    return {Set = set, Get = function() return enabled end}
end

local function info(page, name, description, tagText)
    local frame = card(page, name, description, 64)
    local tag = text(frame, tagText or "INFO", 9, UDim2.new(1, -58, 0, 7), C.green, Enum.Font.GothamBlack)
    tag.Size = UDim2.fromOffset(48, 16)
    tag.TextXAlignment = Enum.TextXAlignment.Center
    return frame
end

local function slider(page, name, minValue, maxValue, initial, callback)
    local frame = card(page, name, "Value: " .. tostring(initial), 76)
    local valueLabel = frame:FindFirstChildWhichIsA("TextLabel")
    local track = create("Frame", {
        Position = UDim2.new(0, 13, 1, -19),
        Size = UDim2.new(1, -26, 0, 5),
        BackgroundColor3 = Color3.fromRGB(35, 58, 44),
        BorderSizePixel = 0,
        ZIndex = 5
    }, frame)
    corner(track, 5)
    local fill = create("Frame", {
        Size = UDim2.new((initial - minValue) / (maxValue - minValue), 0, 1, 0),
        BackgroundColor3 = C.green,
        BorderSizePixel = 0,
        ZIndex = 6
    }, track)
    corner(fill, 5)
    local knob = create("TextButton", {
        AnchorPoint = Vector2.new(0.5, 0.5),
        Position = UDim2.new((initial - minValue) / (maxValue - minValue), 0, 0.5, 0),
        Size = UDim2.fromOffset(15, 15),
        BackgroundColor3 = C.white,
        Text = "",
        AutoButtonColor = false,
        ZIndex = 7
    }, track)
    corner(knob, 20)
    local dragging = false
    local value = initial
    local function setFromX(x)
        local alpha = math.clamp((x - track.AbsolutePosition.X) / track.AbsoluteSize.X, 0, 1)
        value = math.floor((minValue + (maxValue - minValue) * alpha) + 0.5)
        fill.Size = UDim2.new(alpha, 0, 1, 0)
        knob.Position = UDim2.new(alpha, 0, 0.5, 0)
        frame:FindFirstChildWhichIsA("TextLabel").Text = name .. "  |  " .. tostring(value)
        if callback then callback(value) end
    end
    knob.InputBegan:Connect(function(input)
        if input.UserInputType == Enum.UserInputType.MouseButton1 or input.UserInputType == Enum.UserInputType.Touch then dragging = true end
    end)
    keep(UIS.InputChanged:Connect(function(input)
        if dragging and (input.UserInputType == Enum.UserInputType.MouseMovement or input.UserInputType == Enum.UserInputType.Touch) then
            setFromX(input.Position.X)
        end
    end))
    keep(UIS.InputEnded:Connect(function(input)
        if input.UserInputType == Enum.UserInputType.MouseButton1 or input.UserInputType == Enum.UserInputType.Touch then
            if dragging then
                dragging = false
                helperTalk(name .. " — " .. tostring(value) .. ". Настройка применена.", true)
            end
        end
    end))
    return function() return value end
end

local combat = makePage("Combat")
local configPage = makePage("Config")
local god = makePage("God Mode")
local movement = makePage("Movement")
local farm = makePage("Farm")
local objects = makePage("Objects")
local visuals = makePage("Visuals")
local settings = makePage("Settings")

section(combat, "TARGET CONTROL")
statusLabel = text(combat, "●  TARGET LOCK: OFF", 10, UDim2.new(), C.muted, Enum.Font.GothamBold)
statusLabel.Size = UDim2.new(1, -4, 0, 20)
autoTargetToggle = toggle(combat, "Target Lock", "Marks the nearest valid opponent and displays distance and health. Does not rotate your character or camera.", function(value)
    config.autoTarget = value
    if value then startTarget() else stopTarget() end
end)
section(combat, "TARGET OPTIONS")
getMarkerHeightValue = slider(combat, "Marker height", 2, 12, config.targetMarkerHeight or 4, function(value)
    targetMarkerHeight = value
    config.targetMarkerHeight = value
    if targetMarkerBillboard then targetMarkerBillboard.StudsOffset = Vector3.new(0, value, 0) end
end)
getRangeValue = slider(combat, "Target range", 50, 1000, config.targetRange, function(value)
    targetRange = value
    config.targetRange = value
end)
info(combat, "Camera-safe targeting", "Target Lock is visual only. It never writes camera properties or changes player movement.", "SAFE")
enemyESPToggle = toggle(combat, "Enemy ESP", "Highlights valid opponents through walls. Client-side visual only.", function(value)
    config.enemyESP = value
    if value then startESP() else stopESP() end
end)

section(god, "LOCAL STATE MONITOR")
godStatusLabel = text(god, "Status: monitor off", 10, UDim2.new(), C.muted, Enum.Font.GothamBold)
godStatusLabel.Size = UDim2.new(1, -4, 0, 20)
recoveryToggle = toggle(god, "Recovery monitor", "Displays local character state; does not alter server-owned health or ragdoll.", function(value)
    config.recoveryMonitor = value
    if value then startGod() else stopGod() end
end)
info(god, "True God Mode", "Not available from a normal client-side script. Server-authoritative damage and immunity cannot be guaranteed.", "LIMIT")
info(god, "Anti-ragdoll / anti-stun", "Disabled until a safe, verified game-specific recovery method is identified.", "INFO")

section(movement, "STABLE MOVEMENT")
info(movement, "Auto Approach", "Temporarily removed in v1.9 because it could fight player input and cause unpredictable movement.", "REMOVED")
movementAntiStuckToggle = toggle(movement, "Anti-Stuck", "Only jumps if you are trying to move, grounded, and remain nearly motionless for 1.6 seconds.", function(value)
    config.antiStuck = value
    if value then startAntiStuck() else stopAntiStuck() end
end)
info(movement, "Camera protection", "No forced turning, camera locking, camera offsets or automatic movement are active in this version.", "SAFE")

section(farm, "AUTOMATION")
info(farm, "Auto Farm", "Not enabled: game objectives and valid interactions need to be verified.", "WAIT")
info(farm, "Auto Collect", "No unknown remote calls are made.", "SAFE")
info(farm, "Auto Recover", "Use the local state monitor to observe character state.", "INFO")

section(objects, "WORLD INTERACTION")
info(objects, "Grab Players", "HeftEvent was found, but its argument format is unknown. No guessed payload is sent.", "WAIT")
info(objects, "Grab Vehicles", "Requires verified vehicle interaction logic.", "WAIT")
info(objects, "Grab Buildings", "Requires verified object interaction logic.", "WAIT")

section(visuals, "LIVE OVERLAY")
espStatusLabel = text(visuals, "ESP: OFF", 10, UDim2.new(), C.muted, Enum.Font.GothamBold)
espStatusLabel.Size = UDim2.new(1, -4, 0, 20)
info(visuals, "Enemy ESP labels", "Refreshes every 0.25s and immediately rescans when models spawn or disappear. Rebuilds labels after deaths and respawns.", "LIVE")
crosshairToggle = toggle(visuals, "Center crosshair", "Displays a small emerald crosshair while the hub window is hidden. It does not aim or move the camera.", function(value)
    config.crosshairEnabled = value
    if crosshairFrame then crosshairFrame.Visible = value and not main.Visible end
end)
fpsToggle = toggle(visuals, "FPS monitor", "Shows a live FPS counter in the menu header.", function(value)
    config.fpsMonitor = value
    fpsEnabled = value
    if fpsLabel then fpsLabel.Visible = value end
end)

section(visuals, "APPEARANCE")
info(visuals, "Emerald glass theme", "Dark translucent panels, emerald outlines and soft gradients.", "ON")
info(visuals, "Custom background", "Texture ID: 133518391270826", "ON")
info(visuals, "Responsive layout", "The window scales to the current viewport.", "ON")

section(settings, "HUB SETTINGS")
info(settings, "Version", "ZIP ZIP ZIP HUB v2.6.1 — Emerald ESP + Motion Companion", "READY")
info(settings, "Game", "Giant Battles! | 14683282032", "INFO")
info(settings, "UI hotkey", "Press RightShift on PC to hide or show the hub. On touch devices use the header controls.", "INFO")
info(settings, "Cleanup", "Close the window to stop target tracking, ESP, monitoring and movement loops.", "INFO")

section(configPage, "CONFIGURATION")
configStatusLabel = text(configPage, "Storage: checking...", 10, UDim2.new(), C.muted, Enum.Font.GothamBold)
configStatusLabel.Size = UDim2.new(1, -4, 0, 20)

local function configAction(page, titleText, description, buttonText, callback)
    local frame = card(page, titleText, description, 70)
    local button = create("TextButton", {
        Position = UDim2.new(1, -100, 0.5, -14), Size = UDim2.fromOffset(88, 28),
        BackgroundColor3 = Color3.fromRGB(10, 100, 59), Text = buttonText,
        TextColor3 = C.white, TextSize = 10, Font = Enum.Font.GothamBold,
        AutoButtonColor = true, ZIndex = 7
    }, frame)
    corner(button, 8)
    outline(button, C.green, 1, 0.35)
    button.MouseButton1Click:Connect(callback)
    return button
end

local function syncConfigValues()
    config.autoTarget = autoTargetToggle and autoTargetToggle.Get() or false
    config.recoveryMonitor = recoveryToggle and recoveryToggle.Get() or false
    config.autoApproach = movementAutoApproachToggle and movementAutoApproachToggle.Get() or false
    config.antiStuck = movementAntiStuckToggle and movementAntiStuckToggle.Get() or false
    config.enemyESP = enemyESPToggle and enemyESPToggle.Get() or false
    config.crosshairEnabled = crosshairToggle and crosshairToggle.Get() or false
    config.fpsMonitor = fpsToggle and fpsToggle.Get() or false
    config.targetMarkerHeight = getMarkerHeightValue and getMarkerHeightValue() or targetMarkerHeight
    config.targetRange = getRangeValue and getRangeValue() or targetRange
    config.autoLoad = autoLoadToggle and autoLoadToggle.Get() or config.autoLoad
    config.deviceMode = deviceMode
end

configAction(configPage, "Save settings", "Save toggles and slider values to a local JSON file.", "SAVE", function()
    syncConfigValues()
    local ok, message = saveConfigFile()
    configStatusLabel.Text = (ok and "Saved: " or "Error: ") .. message
    configStatusLabel.TextColor3 = ok and C.green or C.red
end)

configAction(configPage, "Load settings", "Read the saved configuration. Toggles apply now; slider values apply on next launch.", "LOAD", function()
    local ok, message = loadConfigFile()
    if ok then
        if autoTargetToggle then autoTargetToggle.Set(config.autoTarget) end
        if recoveryToggle then recoveryToggle.Set(config.recoveryMonitor) end
        if movementAutoApproachToggle then movementAutoApproachToggle.Set(config.autoApproach) end
        if movementAntiStuckToggle then movementAntiStuckToggle.Set(config.antiStuck) end
        if enemyESPToggle then enemyESPToggle.Set(config.enemyESP) end
        if crosshairToggle then crosshairToggle.Set(config.crosshairEnabled) end
        if fpsToggle then fpsToggle.Set(config.fpsMonitor) end
        configStatusLabel.Text = "Loaded. Slider values apply after reload."
        configStatusLabel.TextColor3 = C.green
    else
        configStatusLabel.Text = message
        configStatusLabel.TextColor3 = C.red
    end
end)

configAction(configPage, "Reset settings", "Restore default values and switch off active options.", "RESET", function()
    config.autoTarget = false; config.recoveryMonitor = false
    config.autoApproach = false; config.antiStuck = false; config.enemyESP = false
    config.targetMarkerHeight = 4; config.targetRange = 500; config.autoLoad = true
    config.crosshairEnabled = false; config.fpsMonitor = false
    if autoTargetToggle then autoTargetToggle.Set(false) end
    if recoveryToggle then recoveryToggle.Set(false) end
    if movementAutoApproachToggle then movementAutoApproachToggle.Set(false) end
    if movementAntiStuckToggle then movementAntiStuckToggle.Set(false) end
    if enemyESPToggle then enemyESPToggle.Set(false) end
    if crosshairToggle then crosshairToggle.Set(false) end
    if fpsToggle then fpsToggle.Set(false) end
    local saved, saveMessage = saveConfigFile()
    configStatusLabel.Text = saved and "Defaults restored and saved." or "Defaults restored in memory; " .. saveMessage
    configStatusLabel.TextColor3 = C.amber
end)

autoLoadToggle = toggle(configPage, "Auto-load on launch", "Automatically apply the saved toggles when the hub starts.", function(value)
    config.autoLoad = value
end)

if configStorageAvailable then
    local loaded, message = loadConfigFile()
    configStatusLabel.Text = loaded and "Storage: local file available" or ("Storage: " .. message)
    configStatusLabel.TextColor3 = loaded and C.green or C.amber
else
    configStatusLabel.Text = "Storage: Xeno file APIs unavailable"
    configStatusLabel.TextColor3 = C.amber
end

local tabs = {
    {"Combat", "COMBAT"}, {"God Mode", "GOD MODE"}, {"Movement", "MOVEMENT"},
    {"Farm", "FARM"}, {"Objects", "OBJECTS"}, {"Visuals", "VISUALS"}, {"Settings", "SETTINGS"},
    {"Config", "CONFIG"}
}
local function selectTab(name)
    local lines = helperTabLines[name]
    if lines then helperTalk(lines[math.random(1, #lines)], true) end
    for tabName, page in pairs(pages) do page.Visible = tabName == name end
    for tabName, button in pairs(tabButtons) do
        local selected = tabName == name
        button.BackgroundColor3 = selected and Color3.fromRGB(10, 90, 53) or Color3.fromRGB(9, 29, 20)
        button.TextColor3 = selected and C.green or C.white
        local line = button:FindFirstChildOfClass("UIStroke")
        if line then
            line.Transparency = selected and 0.12 or 0.8
            line.Thickness = selected and 1.5 or 1
        end
    end
end

if autoLoadToggle then autoLoadToggle.Set(config.autoLoad) end
if config.autoLoad then
    if autoTargetToggle then autoTargetToggle.Set(config.autoTarget) end
    if recoveryToggle then recoveryToggle.Set(config.recoveryMonitor) end
    if movementAntiStuckToggle then movementAntiStuckToggle.Set(config.antiStuck) end
    if crosshairToggle then crosshairToggle.Set(config.crosshairEnabled) end
    if fpsToggle then fpsToggle.Set(config.fpsMonitor) end
end

for index, data in ipairs(tabs) do
    local name, caption = data[1], data[2]
    local button = create("TextButton", {
        Name = "Tab_" .. name,
        Position = UDim2.fromOffset(8, 35 + (index - 1) * 39),
        Size = UDim2.new(1, -16, 0, 33),
        BackgroundColor3 = Color3.fromRGB(9, 29, 20),
        Text = "   " .. caption,
        TextColor3 = C.white,
        TextSize = 11,
        Font = Enum.Font.GothamBold,
        TextXAlignment = Enum.TextXAlignment.Left,
        AutoButtonColor = false,
        ZIndex = 4
    }, sidebar)
    corner(button, 8)
    outline(button, C.green, 1, 0.8)
    tabButtons[name] = button
    button.MouseButton1Click:Connect(function() selectTab(name) end)
end
selectTab("Combat")
helperTalk("Привет! Я ZIP — твоя напарница. Кнопки нажимай смело, а я присмотрю за системой. ♡", true, false, true)
if config.autoLoad then
    -- Find the newly-created movement controls by their callback-backed setters.
    if movementAutoApproachToggle then movementAutoApproachToggle.Set(config.autoApproach) end
    if movementAntiStuckToggle then movementAntiStuckToggle.Set(config.antiStuck) end
    if enemyESPToggle then enemyESPToggle.Set(config.enemyESP) end
end

local footer = text(sidebar, "●  SYSTEM READY", 9, UDim2.fromOffset(12, 350), C.green, Enum.Font.GothamBold)
footer.Size = UDim2.new(1, -20, 0, 15)

-- Dragging starts only on the unused header area, not on the window buttons.
local dragging, dragStart, startPosition = false, nil, nil
header.InputBegan:Connect(function(input)
    if input.UserInputType == Enum.UserInputType.MouseButton1 or input.UserInputType == Enum.UserInputType.Touch then
        local x = input.Position.X
        if x < minimize.AbsolutePosition.X then
            dragging = true
            dragStart = input.Position
            startPosition = main.Position
        end
    end
end)
keep(UIS.InputChanged:Connect(function(input)
    if dragging and (input.UserInputType == Enum.UserInputType.MouseMovement or input.UserInputType == Enum.UserInputType.Touch) then
        local delta = input.Position - dragStart
        main.Position = UDim2.new(
            startPosition.X.Scale, startPosition.X.Offset + delta.X,
            startPosition.Y.Scale, startPosition.Y.Offset + delta.Y
        )
    end
end))
keep(UIS.InputEnded:Connect(function(input)
    if input.UserInputType == Enum.UserInputType.MouseButton1 or input.UserInputType == Enum.UserInputType.Touch then dragging = false end
end))
keep(UIS.InputBegan:Connect(function(input, processed)
    if processed then return end
    if input.KeyCode == Enum.KeyCode.RightShift then
        main.Visible = not main.Visible
        if crosshairFrame then
            crosshairFrame.Visible = config.crosshairEnabled and not main.Visible
        end
    end
end))

minimize.MouseButton1Click:Connect(function()
    minimized = not minimized
    sidebar.Visible = not minimized
    contentFrame.Visible = not minimized
    TweenService:Create(main, TweenInfo.new(0.22), {
        Size = minimized and UDim2.fromOffset(270, 76) or UDim2.fromOffset(650, 430)
    }):Play()
end)

close.MouseButton1Click:Connect(function()
    cleanup()
    if gui then gui:Destroy() end
end)

keep(Player.CharacterAdded:Connect(function(character)
    task.spawn(function()
        local ready = character:WaitForChild("Head", 10)
        if ready then buildHeadPortrait(character) end
    end)
    removeAlignment()
    if statusLabel and targetEnabled then statusLabel.Text = "●  TARGET: RESPAWNING" end
end))

-- Build the portrait for the character already loaded when the hub starts.
task.spawn(function()
    local character = Player.Character or Player.CharacterAdded:Wait()
    local ready = character:WaitForChild("Head", 10)
    if ready then buildHeadPortrait(character) end
end)

-- Startup device-mode chooser.
local chooser = create("Frame", {
    Name = "DeviceModeChooser", Size = UDim2.fromScale(1, 1),
    BackgroundColor3 = Color3.fromRGB(0, 5, 3), BackgroundTransparency = 0.12,
    BorderSizePixel = 0, ZIndex = 30
}, gui)
local chooserCard = create("Frame", {
    AnchorPoint = Vector2.new(0.5, 0.5), Position = UDim2.fromScale(0.5, 0.5),
    Size = UDim2.fromOffset(360, 220), BackgroundColor3 = C.panel,
    BorderSizePixel = 0, ZIndex = 31
}, chooser)
corner(chooserCard, 16)
outline(chooserCard, C.green, 1.5, 0.12)
grad(chooserCard, Color3.fromRGB(13, 55, 35), C.dark, 90)
local chooserTitle = text(chooserCard, "CHOOSE YOUR DEVICE", 17, UDim2.fromOffset(20, 20), C.green, Enum.Font.GothamBlack)
chooserTitle.Size = UDim2.new(1, -40, 0, 28)
local chooserDesc = text(chooserCard, "Select an optimized interface layout", 11, UDim2.fromOffset(20, 54), C.muted)
chooserDesc.Size = UDim2.new(1, -40, 0, 22)
local function modeButton(label, detail, x, mode)
    local button = create("TextButton", {
        Position = UDim2.fromOffset(x, 94), Size = UDim2.fromOffset(148, 88),
        BackgroundColor3 = C.card, Text = label .. "\n" .. detail,
        TextColor3 = C.white, TextSize = 12, Font = Enum.Font.GothamBold,
        AutoButtonColor = true, ZIndex = 32
    }, chooserCard)
    corner(button, 11)
    outline(button, C.green, 1, 0.35)
    button.MouseButton1Click:Connect(function()
        deviceMode = mode
        config.deviceMode = mode
        resizeUi()
        local ok = saveConfigFile()
        chooser:Destroy()
        if configStatusLabel then
            configStatusLabel.Text = ok and ("Device mode saved: " .. mode) or ("Mode selected: " .. mode .. " (not saved)")
            configStatusLabel.TextColor3 = ok and C.green or C.amber
        end
    end)
end
modeButton("PHONE", "Touch + compact", 22, "PHONE")
modeButton("PC", "Mouse + keyboard", 190, "PC")

print("[ZIP ZIP ZIP HUB] v2.6.1 loaded")
print("[ZIP ZIP ZIP HUB] Emerald ESP + Motion Companion Edition")
print("[ZIP ZIP ZIP HUB] Background: " .. BACKGROUND_ID)
print("[ZIP ZIP ZIP HUB] Animated companion initialized")
