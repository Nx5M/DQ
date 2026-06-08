-- segmen ini adalah isi dari real script kamu

-- INIT GLOBAL TABLES (FIX ERROR)
_G.HirosHubConnection = _G.HirosHubConnection or {}
_G.HirosHubThreads = _G.HirosHubThreads or {}

-- Auto-execute guard: wait until game fully loaded, LocalPlayer and PlayerGui exist
if not game:IsLoaded() then 
    game.Loaded:Wait() 
end

repeat task.wait() until game:GetService("Players").LocalPlayer
repeat task.wait() until game:GetService("Players").LocalPlayer:FindFirstChild("PlayerGui")

-- 🔥 HARD RESET PREVIOUS SCRIPT
if _G.HirosHubConnection then
    for _, v in pairs(_G.HirosHubConnection) do
        pcall(function()
            v:Disconnect()
        end)
    end
end

if _G.HirosHubThreads then
    for _, v in pairs(_G.HirosHubThreads) do
        pcall(function()
            task.cancel(v)
        end)
    end
end

_G.HirosHubConnection = {}
_G.HirosHubThreads = {}

-- REMOVE OLD UI COMPLETELY
pcall(function()
    local pg = game:GetService("Players").LocalPlayer:FindFirstChild("PlayerGui")
    if pg then
        for _, v in pairs(pg:GetChildren()) do
            if v:IsA("ScreenGui") and v.Name:find("Hiros") then
                v:Destroy()
            end
        end
    end
end)

_G.HirosHubLoaded = false

local Players           = game:GetService("Players")
local RunService        = game:GetService("RunService")
local TweenService      = game:GetService("TweenService")
local UserInputService  = game:GetService("UserInputService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local HttpService       = game:GetService("HttpService")
local Lighting          = game:GetService("Lighting")
local TeleportService   = game:GetService("TeleportService")
local GuiService        = game:GetService("GuiService")

-- UI yield tuning for mobile devices (helps avoid freeze during heavy UI construction)
local _isMobileUI = UserInputService and UserInputService.TouchEnabled
local UI_YIELD    = _isMobileUI and 0.03 or 0

local LP = Players.LocalPlayer
local Char, HRP, Hum

local LEAP_COOLDOWN = 0.15
local lastLeap      = 0
local isLeaping     = false
local CONFIG_FILE   = "HirosHubConfig_v9.json"

local LOBBY_ID = 2414851778

local S = {
    SellFilter = {
        weapon  = {Common = true, Uncommon = true, Rare = true, Epic = true, Legendary = false},
        chest   = {Common = true, Uncommon = true, Rare = true, Epic = true, Legendary = false},
        helmet  = {Common = true, Uncommon = true, Rare = true, Epic = true, Legendary = false},
        ability = {Common = true, Uncommon = true, Rare = true, Epic = true, Legendary = false},
        ring    = {Common = true, Uncommon = true, Rare = true, Epic = true, Legendary = false}
    },
    AutoFarm            = false,
    AutoSell            = false,
    AutoBonusBoss       = false,
    RemoveAllUI         = false,
    UniversalSpam       = false,
    OverclockSpam       = true,
    SpamSpeed           = 0,
    RemoveVFX           = true,
    RemoveTextures      = false,
    GhostMode           = false,
    AutoPosition        = true,
    PosMode             = "Top",
    MoveMode            = "Tween",
    PosDistance         = 12,
    TPBypass            = true,
    AutoStart           = false,
    AutoRetry           = false,
    PosHeight           = 12,
    TweenSpeed          = 15,
    Running             = false,
    Minimized           = false,
    AutoSave            = true,
    CurrentTheme        = "Blue",
    UiSize              = "Medium",
    CustomBackgroundUrl = "",
    AutoDailyRaid       = false,
    AutoReady           = false,
    DailyRaidTier       = "Tier 1",
    DailyRaidDungeon    = "Hela Raid",
    
    -- New: Join Raid toggle (spams PlaySolo payload)
    JoinRaid            = false,
    JoinSpamInterval    = 0.12,  -- seconds between spam bursts
    JoinSpamBurst       = 6,     -- clicks per burst
    
    -- Auto-load player avatar on script execution
    AutoLoadAvatar      = true,
    
    -- internal: store previous AutoStart when JoinRaid links it
    JoinRaidPrevAutoStart = nil,
}

-- [ AUTO-REJOIN LOGIC ] --
-- Auto-rejoin removed per user request

-- [ THEME & CONFIG SETUP ] --
local Themes = {
    Blue     = Color3.fromRGB(36, 87, 197),
    Red      = Color3.fromRGB(197, 36, 36),
    Purple   = Color3.fromRGB(130, 36, 197),
    Galaxy   = Color3.fromRGB(255, 0, 150),
    Forest   = Color3.fromRGB(36, 197, 87),
    Gold     = Color3.fromRGB(212, 175, 55),
    Rose     = Color3.fromRGB(255, 87, 137),
    Cyan     = Color3.fromRGB(0, 255, 255),
    Emerald  = Color3.fromRGB(80, 220, 100),
    Midnight = Color3.fromRGB(45, 45, 65),
}

-- // REMOTE SETUP (FIXED) \\ --
local DataRemote = ReplicatedStorage:FindFirstChild("dataRemoteEvent")
local SellRemote
local StartRemote

local function RefreshRemotes()
    local rs = game:GetService("ReplicatedStorage")
    DataRemote = rs:FindFirstChild("dataRemoteEvent")
    
    local folder = rs:FindFirstChild("remotes")
    if folder then
        StartRemote = folder:FindFirstChild("changeStartValue")
        SellRemote  = folder:FindFirstChild("sellItemEvent")
    end
end
RefreshRemotes()

local remoteThread = task.spawn(function()
    -- Wait until staged loader finishes
    if not _G.HirosHubLoaded then
        repeat task.wait() until _G.HirosHubLoaded
    end

    while true do
        task.wait(2)
        pcall(RefreshRemotes)
    end
end)
table.insert(_G.HirosHubThreads, remoteThread)

-- // MAP DETECTION \\ --
local CurrentMap = "unknown"

local function DetectCurrentMap()
    -- Method 1: Workspace attribute
    local attr = workspace:GetAttribute("MapName") or workspace:GetAttribute("DungeonName")
    if attr then 
        return tostring(attr):lower() 
    end
    
    -- Method 2: StringValues in workspace root
    for _, v in ipairs(workspace:GetChildren()) do
        if v:IsA("StringValue") and (v.Name:lower():find("map") or v.Name:lower():find("dungeon")) then
            return v.Value:lower()
        end
    end
    
    -- Method 3: Named folders in workspace (map geometry folders)
    for _, v in ipairs(workspace:GetChildren()) do
        local n = v.Name:lower()
        if n:find("yokai") or n:find("samurai") then 
            return "yokai peak" 
        end
        if n:find("abyssal") or n:find("voidrealm") then 
            return "abyssal void" 
        end
    end
    
    -- Method 4: Detect from boss names in DungeonEnemies (works mid-dungeon)
    local de = workspace:FindFirstChild("DungeonEnemies")
    if de then
        for _, child in ipairs(de:GetDescendants()) do
            if child:IsA("Model") then
                local n = child.Name:lower()
                if n:find("tatsu") or n:find("sangor") or n:find("sarugami") then 
                    return "yokai peak" 
                end
                if n:find("voidborn") or n:find("voidshade") or n:find("adelys") or n:find("eldritch") then 
                    return "abyssal void" 
                end
            end
        end
    end
    return "unknown"
end

local mapThread = task.spawn(function()
    -- Wait until staged loader finishes
    if not _G.HirosHubLoaded then
        repeat task.wait() until _G.HirosHubLoaded
    end

    task.wait(2)
    pcall(function() CurrentMap = DetectCurrentMap() end)
    
    while true do
        task.wait(4)
        pcall(function() CurrentMap = DetectCurrentMap() end)
    end
end)
table.insert(_G.HirosHubThreads, mapThread)

-- // CONFIG SAVE / LOAD \\ --
local function SaveConfig()
    if S.AutoSave and writefile then
        pcall(function()
            writefile(CONFIG_FILE, HttpService:JSONEncode(S))
        end)
    end
end

local function LoadConfig()
    if isfile and isfile(CONFIG_FILE) then
        local success, data = pcall(function()
            return game:GetService("HttpService"):JSONDecode(readfile(CONFIG_FILE))
        end)

        if success and data then
            for k, v in pairs(data) do
                if S[k] ~= nil then
                    S[k] = v
                end
            end
        else
            warn("Failed to load config")
        end
    end
end
LoadConfig()
S.RemoveAllUI = false

-- Auto-load avatar when script executes (tries humanoid description first)
if S.AutoLoadAvatar then
    local autoLoadThread = task.spawn(function()
        -- Wait until staged loader finishes
        if not _G.HirosHubLoaded then
            repeat task.wait() until _G.HirosHubLoaded
        end

        repeat task.wait() until Players.LocalPlayer
        local attempts = 0
        
        while attempts < 6 do
            attempts = attempts + 1
            pcall(function()
                if Players.GetHumanoidDescriptionFromUserId and LP and LP.UserId and LP.LoadCharacterWithHumanoidDescription then
                    local ok, desc = pcall(function() 
                        return Players:GetHumanoidDescriptionFromUserId(LP.UserId) 
                    end)
                    if ok and desc then
                        pcall(function() LP:LoadCharacterWithHumanoidDescription(desc) end)
                        return
                    end
                end
                if LP and LP.LoadCharacter then
                    pcall(function() LP:LoadCharacter() end)
                end
            end)
            task.wait(0.6)
        end
    end)
    table.insert(_G.HirosHubThreads, autoLoadThread)
end

local vfxBlacklist = {
    ["ParticleEmitter"] = true, ["Trail"] = true, ["Beam"] = true,
    ["PointLight"] = true, ["SpotLight"] = true, ["SurfaceLight"] = true,
    ["Explosion"] = true, ["Fire"] = true, ["Smoke"] = true, ["Sparkles"] = true,
    ["BlurEffect"] = true, ["BloomEffect"] = true, ["SunRaysEffect"] = true,
    ["Atmosphere"] = true, ["ColorCorrectionEffect"] = true,
    ["DepthOfFieldEffect"] = true
}

local effectFolders = {
    ["Effects"] = true, ["FX"] = true, ["Spells"] = true, ["Projectiles"] = true,
    ["Abilities"] = true, ["SpellEffects"] = true, ["Magic"] = true
}

local function handleNewDescendant(v)
    if S.RemoveVFX then
        if vfxBlacklist[v.ClassName] or v:IsA("PostEffect") then
            task.defer(function() 
                if v and v.Parent then v:Destroy() end 
            end)
        elseif v.Parent and effectFolders[v.Parent.Name] then
            task.defer(function() 
                if v and v.Parent then v:Destroy() end 
            end)
        end
    end

    if S.RemoveTextures then
        if v:IsA("Texture") or v:IsA("Decal") or v:IsA("SurfaceAppearance") then
            task.defer(function() 
                if v and v.Parent then v:Destroy() end 
            end)
        elseif v:IsA("BasePart") then
            v.Material = Enum.Material.SmoothPlastic
        end
    end
end

table.insert(_G.HirosHubConnection, workspace.DescendantAdded:Connect(handleNewDescendant))
table.insert(_G.HirosHubConnection, Lighting.DescendantAdded:Connect(handleNewDescendant))

-- // AGGRESSIVE SPELL REMOVER (DUNGEON QUEST SPECIFIC) \\ --
table.insert(_G.HirosHubConnection, workspace.ChildAdded:Connect(function(child)
    if not S.RemoveVFX then return end
    task.wait()
    
    if not child or not child.Parent then return end
    
    -- Safe list
    if child.Name == "DungeonEnemies" or child.Name == "DropFolder" then return end
    if child:IsA("Folder") then return end
    if child:FindFirstChildOfClass("Humanoid") then return end
    if Players:GetPlayerFromCharacter(child) then return end
    
    -- If it's a Model or BasePart and none of the above, it's almost certainly a spell/projectile
    if child:IsA("Model") or child:IsA("BasePart") then
        pcall(function() child:Destroy() end)
    end
end))

local cleanThread = task.spawn(function()
    if not _G.HirosHubLoaded then 
        repeat task.wait() until _G.HirosHubLoaded 
    end

    while true do
        if not (S.RemoveVFX or S.RemoveTextures) then
            task.wait(4) -- idle sleep when removals disabled
        else
            if S.RemoveVFX then
                for folderName, _ in pairs(effectFolders) do
                    local folder = workspace:FindFirstChild(folderName)
                    if folder then 
                        pcall(function() folder:ClearAllChildren() end) 
                    end
                end
            end

            for _, v in ipairs(workspace:GetDescendants()) do
                if S.RemoveVFX and (vfxBlacklist[v.ClassName] or v:IsA("PostEffect")) then
                    pcall(function() v:Destroy() end)
                end

                if S.RemoveTextures then
                    if v:IsA("Texture") or v:IsA("Decal") or v:IsA("SurfaceAppearance") then
                        pcall(function() v:Destroy() end)
                    elseif v:IsA("BasePart") and v.Material ~= Enum.Material.SmoothPlastic then
                        v.Material = Enum.Material.SmoothPlastic
                    end
                end
            end

            if S.RemoveVFX then
                for _, v in ipairs(Lighting:GetDescendants()) do
                    if vfxBlacklist[v.ClassName] or v:IsA("PostEffect") then
                        pcall(function() v:Destroy() end)
                    end
                end
            end

            task.wait(6) -- pause after an intensive cleanup pass
        end
    end
end)
table.insert(_G.HirosHubThreads, cleanThread)

-- // UI PROTECTION SYSTEM \\ --
local function IsOurUI(gui)
    if not gui then return false end
    local current = gui
    
    while current do
        if current:IsA("ScreenGui") and (current.Name == "HirosHub_BlueHub_DQ" or current.Name == "HirosDropdown") then
            return true
        end
        current = current.Parent
    end
    return false
end

local function WipeUI()
    for _, gui in pairs(LP.PlayerGui:GetChildren()) do
        if gui:IsA("ScreenGui") and gui.Name ~= "HirosHub_BlueHub_DQ" then
            pcall(function() gui:Destroy() end)
        end
    end
end

local uiThread = task.spawn(function()
    if not _G.HirosHubLoaded then 
        repeat task.wait() until _G.HirosHubLoaded 
    end

    while true do
        if not S.RemoveAllUI then
            task.wait(3)
        else
            task.wait(1)
            WipeUI()
        end
    end
end)
table.insert(_G.HirosHubThreads, uiThread)

table.insert(_G.HirosHubConnection, LP.PlayerGui.ChildAdded:Connect(function(child)
    task.wait()
    if not S.RemoveAllUI then return end
    if not child:IsA("ScreenGui") then return end
    if IsOurUI(child) then return end
    if child.Name == "Chat" or child.Name == "CoreGui" then return end
    
    pcall(function() child:Destroy() end)
end))

-- // CORE COMBAT HELPERS \\ --
local function RefreshChar()
    Char = LP.Character
    if not Char then return false end
    
    HRP = Char:FindFirstChild("HumanoidRootPart")
    Hum = Char:FindFirstChildOfClass("Humanoid")
    return HRP ~= nil and Hum ~= nil
end

-- // ABSOLUTE MOB SCANNER \\ --
local RadarCache = {}
local radarThread = task.spawn(function()
    if not _G.HirosHubLoaded then 
        repeat task.wait() until _G.HirosHubLoaded 
    end

    while true do
        -- Idle when not actively farming to reduce CPU
        if not (S.Running and S.AutoFarm) then
            task.wait(1.5)
            continue
        end
        
        local temp = {}
        local dungeonFolder = workspace:FindFirstChild("DungeonEnemies")
        
        if dungeonFolder then
            -- Prefer scanning DungeonEnemies when present (much cheaper and accurate)
            for _, m in ipairs(dungeonFolder:GetDescendants()) do
                if m:IsA("Model") and m ~= Char and not Players:GetPlayerFromCharacter(m) then
                    local hum = m:FindFirstChildOfClass("Humanoid")
                    local hrp = m:FindFirstChild("HumanoidRootPart") or m:FindFirstChild("Torso")
                    local isBossAnchorBypass = (hum and hum.MaxHealth >= 1000)
                    
                    if hum and hum.Health > 0 and hrp and (not hrp.Anchored or isBossAnchorBypass) then
                        table.insert(temp, hrp)
                    end
                end
            end
        else
            for _, m in ipairs(workspace:GetDescendants()) do
                if m:IsA("Model") and m ~= Char and not Players:GetPlayerFromCharacter(m) then
                    local mName = m.Name:lower()
                    if mName:find("statue") then continue end

                    local hum = m:FindFirstChildOfClass("Humanoid")
                    local hrp = m:FindFirstChild("HumanoidRootPart") or m:FindFirstChild("Torso")

                    local dungeonFolder2 = workspace:FindFirstChild("DungeonEnemies")
                    local isDungeonMob = dungeonFolder2 and m:IsDescendantOf(dungeonFolder2)
                    
                    local isBossAnchorBypass = isDungeonMob
                        or (hum and hum.MaxHealth >= 1000)
                        or mName:find("boss") or mName:find("tatsu") or mName:find("sangor")
                        or mName:find("leonaru") or mName:find("adelys") or mName:find("voidborn")
                        or mName:find("sarugami") or mName:find("goliath") or mName:find("hela")
                        or mName:find("warlord") or mName:find("eldritch") or mName:find("ancient")
                        or mName:find("overlord") or mName:find("titan") or mName:find("king")
                        or mName:find("lord") or mName:find("guardian") or mName:find("demon")
                        or mName:find("dragon") or mName:find("commander") or mName:find("raid")

                    if hum and hum.Health > 0 and hrp and (not hrp.Anchored or isBossAnchorBypass) then
                        table.insert(temp, hrp)
                    end
                end
            end
        end
        RadarCache = temp

        task.wait(0.6)
    end
end)
table.insert(_G.HirosHubThreads, radarThread)

local currentTarget = nil
local function GetBestTarget()
    if not HRP then return nil end

    local mobs = {}
    for _, hrp in ipairs(RadarCache) do
        if hrp and hrp.Parent and hrp.Parent:FindFirstChild("HumanoidRootPart") then
            table.insert(mobs, hrp.Parent)
        end
    end
    
    if #mobs == 0 then 
        currentTarget = nil
        return nil 
    end

    local bestMob = nil
    local bestScore = -math.huge

    for _, mob in ipairs(mobs) do
        local hrp = mob:FindFirstChild("HumanoidRootPart")
        local hum = mob:FindFirstChildOfClass("Humanoid")
        if not hrp or not hum then continue end

        local origin = hrp.Position
        local mag = (HRP.Position - origin).Magnitude
        
        local mName = mob.Name:lower()
        local mobHum = mob:FindFirstChildOfClass("Humanoid")
        
        local isPriorityBoss = (mobHum and mobHum.MaxHealth >= 2000)
            or mName:find("boss") or mName:find("raid") or mName:find("tatsu")
            or mName:find("sangor") or mName:find("leonaru") or mName:find("adelys")
            or mName:find("voidborn") or mName:find("goliath") or mName:find("hela")
            or mName:find("sarugami") or mName:find("warlord") or mName:find("eldritch")
            or mName:find("ancient") or mName:find("overlord") or mName:find("titan")
            or mName:find("demon") or mName:find("king") or mName:find("lord")
            or mName:find("guardian") or mName:find("dragon") or mName:find("commander")

        -- Density calculation for clustering priority
        local nearby = 0
        local nearbyLimit = 6
        
        for _, other in ipairs(mobs) do
            if other ~= mob then
                local otherHRP = other:FindFirstChild("HumanoidRootPart")
                if otherHRP then
                    local dist = (origin - otherHRP.Position).Magnitude
                    if dist <= 35 then
                        nearby = nearby + 1
                        if nearby >= nearbyLimit then break end
                    end
                end
            end
        end
        
        -- [ SCRIPT TERPOTONG DI SINI DARI SUMBER ASLI / SCRIPT CUT OFF HERE ] --
end
