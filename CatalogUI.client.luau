--!strict
-- CatalogUI.client.lua
-- MYKEA (Mia + Myla) in-game furniture catalog panel, was like a play on words
-- Click a piece to enter PLACING mode (handled by FurniturePlacer).

local Players           = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local UserInputService  = game:GetService("UserInputService")

local player    = Players.LocalPlayer
local playerGui = player:WaitForChild("PlayerGui")

local BB      = ReplicatedStorage:WaitForChild("BlueprintBattles")
local Shared  = BB:WaitForChild("Shared")
local Remotes = BB:WaitForChild("Remotes")
local Catalog = require(Shared:WaitForChild("FurnitureCatalog"))
local RankConfig = require(Shared:WaitForChild("RankConfig"))
local PlayerDataChanged = Remotes:WaitForChild("PlayerDataChanged") :: RemoteEvent

local MYKEA_BLUE   = Color3.fromRGB(0, 81, 186)
local MYKEA_YELLOW = Color3.fromRGB(255, 218, 26)
local CARD_BG      = Color3.fromRGB(245, 245, 245)
local CARD_BORDER  = Color3.fromRGB(220, 220, 220)
local TEXT_DARK    = Color3.fromRGB(20, 30, 60)

-- ===== Build UI =====
local gui = Instance.new("ScreenGui")
gui.Name = "CatalogUI"
gui.ResetOnSpawn = false
gui.IgnoreGuiInset = true
gui.Parent = playerGui

-- Toggle button (bottom-right)
local toggle = Instance.new("TextButton")
toggle.Name = "ToggleButton"
toggle.AnchorPoint = Vector2.new(1, 1)
toggle.Position = UDim2.new(1, -20, 1, -20)
toggle.Size = UDim2.fromOffset(180, 56)
toggle.BackgroundColor3 = MYKEA_YELLOW
toggle.TextColor3 = MYKEA_BLUE
toggle.Font = Enum.Font.GothamBlack
toggle.Text = "OPEN MYKEA"
toggle.TextScaled = true
toggle.AutoButtonColor = true
toggle.Parent = gui
local tcorner = Instance.new("UICorner")
tcorner.CornerRadius = UDim.new(0, 12)
tcorner.Parent = toggle
local tstroke = Instance.new("UIStroke")
tstroke.Color = MYKEA_BLUE
tstroke.Thickness = 3
tstroke.Parent = toggle

-- Panel
local panel = Instance.new("Frame")
panel.Name = "Panel"
panel.AnchorPoint = Vector2.new(1, 1)
panel.Position = UDim2.new(1, -20, 1, -90)
panel.Size = UDim2.fromOffset(420, 520)
panel.BackgroundColor3 = MYKEA_BLUE
panel.BorderSizePixel = 0
panel.Visible = false
panel.Parent = gui
local pcorner = Instance.new("UICorner")
pcorner.CornerRadius = UDim.new(0, 14)
pcorner.Parent = panel
local pstroke = Instance.new("UIStroke")
pstroke.Color = MYKEA_YELLOW
pstroke.Thickness = 3
pstroke.Parent = panel

local title = Instance.new("TextLabel")
title.BackgroundTransparency = 1
title.Position = UDim2.fromOffset(16, 10)
title.Size = UDim2.new(1, -32, 0, 36)
title.Font = Enum.Font.GothamBlack
title.TextScaled = true
title.TextColor3 = MYKEA_YELLOW
title.TextXAlignment = Enum.TextXAlignment.Left
title.Text = "MYKEA CATALOG"
title.Parent = panel

local hint = Instance.new("TextLabel")
hint.BackgroundTransparency = 1
hint.Position = UDim2.fromOffset(16, 46)
hint.Size = UDim2.new(1, -32, 0, 22)
hint.Font = Enum.Font.Gotham
hint.TextScaled = true
hint.TextColor3 = Color3.fromRGB(220, 230, 255)
hint.TextXAlignment = Enum.TextXAlignment.Left
hint.Text = "Click an item, then click your plot. R=rotate ghost, ESC=cancel."
hint.Parent = panel

local scroll = Instance.new("ScrollingFrame")
scroll.Name = "List"
scroll.Position = UDim2.fromOffset(12, 76)
scroll.Size = UDim2.new(1, -24, 1, -88)
scroll.BackgroundTransparency = 1
scroll.BorderSizePixel = 0
scroll.ScrollBarThickness = 6
scroll.AutomaticCanvasSize = Enum.AutomaticSize.Y
scroll.CanvasSize = UDim2.new(0, 0, 0, 0)
scroll.Parent = panel

local grid = Instance.new("UIGridLayout")
grid.CellSize = UDim2.fromOffset(186, 110)
grid.CellPadding = UDim2.fromOffset(10, 10)
grid.SortOrder = Enum.SortOrder.LayoutOrder
grid.Parent = scroll

local Constants = require(Shared:WaitForChild("Constants"))
local MarketplaceService = game:GetService("MarketplaceService")

-- Local cache of unlocked items (updated when PlayerDataChanged fires)
local unlocked: {[string]: boolean} = RankConfig.unlockedItemsAt(1)
local isVip: boolean = false
local cards: {[string]: TextButton} = {}
local GOLD = Color3.fromRGB(255, 200, 60)

local function applyLockState(card: TextButton, itemId: string)
    local isVipItem = Catalog.isVip(itemId)
    local req = RankConfig.requiredLevelFor(itemId)
    local available = isVipItem and isVip or (not isVipItem and unlocked[itemId] == true)
    local cta: TextLabel? = card:FindFirstChild("CTA") :: TextLabel?
    local lockTag: TextLabel? = card:FindFirstChild("LockTag") :: TextLabel?

    if available then
        card.AutoButtonColor = true
        card.BackgroundColor3 = CARD_BG
        card.Active = true
        if cta then cta.Text = "PLACE"; cta.BackgroundColor3 = MYKEA_YELLOW; cta.TextColor3 = MYKEA_BLUE end
        if lockTag then
            -- Keep a small VIP tag visible even when usable, so VIPs can see what's premium
            if isVipItem then
                lockTag.Visible = true
                lockTag.Text = "VIP"
                lockTag.BackgroundColor3 = GOLD
                lockTag.TextColor3 = Color3.fromRGB(60, 30, 0)
            else
                lockTag.Visible = false
            end
        end
    else
        card.AutoButtonColor = false
        card.BackgroundColor3 = isVipItem and Color3.fromRGB(245, 232, 200) or Color3.fromRGB(225, 225, 225)
        card.Active = false
        if cta then
            if isVipItem then
                cta.Text = "GET VIP"
                cta.BackgroundColor3 = GOLD
                cta.TextColor3 = Color3.fromRGB(60, 30, 0)
            else
                cta.Text = "LOCKED"
                cta.BackgroundColor3 = Color3.fromRGB(160,160,160)
                cta.TextColor3 = Color3.fromRGB(80,80,80)
            end
        end
        if lockTag then
            lockTag.Visible = true
            if isVipItem then
                lockTag.Text = "VIP"
                lockTag.BackgroundColor3 = GOLD
                lockTag.TextColor3 = Color3.fromRGB(60, 30, 0)
            else
                lockTag.Text = (req == math.huge) and "???" or ("LV " .. req)
                lockTag.BackgroundColor3 = MYKEA_BLUE
                lockTag.TextColor3 = MYKEA_YELLOW
            end
        end
    end
end

-- ===== Build cards =====
local function makeCard(itemId: string, layoutOrder: number): TextButton
    local item = Catalog.items[itemId]
    local btn = Instance.new("TextButton")
    btn.Name = itemId
    btn.AutoButtonColor = true
    btn.BackgroundColor3 = CARD_BG
    btn.LayoutOrder = layoutOrder
    btn.Text = ""
    local c = Instance.new("UICorner")
    c.CornerRadius = UDim.new(0, 10)
    c.Parent = btn
    local s = Instance.new("UIStroke")
    s.Color = CARD_BORDER
    s.Thickness = 1.5
    s.Parent = btn

    local cat = Instance.new("TextLabel")
    cat.BackgroundTransparency = 1
    cat.Position = UDim2.fromOffset(10, 8)
    cat.Size = UDim2.new(1, -20, 0, 16)
    cat.Font = Enum.Font.Gotham
    cat.TextScaled = true
    cat.TextXAlignment = Enum.TextXAlignment.Left
    cat.TextColor3 = MYKEA_BLUE
    cat.Text = string.upper(item.category)
    cat.Parent = btn

    local name = Instance.new("TextLabel")
    name.BackgroundTransparency = 1
    name.Position = UDim2.fromOffset(10, 28)
    name.Size = UDim2.new(1, -20, 0, 36)
    name.Font = Enum.Font.GothamBlack
    name.TextScaled = true
    name.TextXAlignment = Enum.TextXAlignment.Left
    name.TextColor3 = TEXT_DARK
    name.Text = item.displayName
    name.Parent = btn

    -- Color swatch (default tint)
    local swatch = Instance.new("Frame")
    swatch.BackgroundColor3 = item.defaultColor
    swatch.Position = UDim2.new(0, 10, 1, -28)
    swatch.Size = UDim2.fromOffset(20, 20)
    swatch.BorderSizePixel = 0
    local sc = Instance.new("UICorner")
    sc.CornerRadius = UDim.new(1, 0)
    sc.Parent = swatch
    local ss = Instance.new("UIStroke")
    ss.Color = CARD_BORDER
    ss.Thickness = 1
    ss.Parent = swatch
    swatch.Parent = btn

    local cta = Instance.new("TextLabel")
    cta.Name = "CTA"
    cta.BackgroundColor3 = MYKEA_YELLOW
    cta.AnchorPoint = Vector2.new(1, 1)
    cta.Position = UDim2.new(1, -10, 1, -10)
    cta.Size = UDim2.fromOffset(74, 24)
    cta.Font = Enum.Font.GothamBlack
    cta.TextScaled = true
    cta.TextColor3 = MYKEA_BLUE
    cta.Text = "PLACE"
    local cc = Instance.new("UICorner")
    cc.CornerRadius = UDim.new(0, 6)
    cc.Parent = cta
    cta.Parent = btn

    -- Lock tag (top-right corner)
    local lockTag = Instance.new("TextLabel")
    lockTag.Name = "LockTag"
    lockTag.AnchorPoint = Vector2.new(1, 0)
    lockTag.Position = UDim2.new(1, -8, 0, 8)
    lockTag.Size = UDim2.fromOffset(56, 22)
    lockTag.BackgroundColor3 = MYKEA_BLUE
    lockTag.TextColor3 = MYKEA_YELLOW
    lockTag.Font = Enum.Font.GothamBlack
    lockTag.TextScaled = true
    lockTag.Text = ""
    lockTag.Visible = false
    local lc = Instance.new("UICorner"); lc.CornerRadius = UDim.new(0, 6); lc.Parent = lockTag
    lockTag.Parent = btn

    btn.MouseButton1Click:Connect(function()
        local isVipItem = Catalog.isVip(itemId)
        if isVipItem and not isVip then
            if Constants.VIP_GAMEPASS_ID and Constants.VIP_GAMEPASS_ID > 0 then
                MarketplaceService:PromptGamePassPurchase(player, Constants.VIP_GAMEPASS_ID)
            else
                warn("[CatalogUI] VIP gamepass id not configured (Constants.VIP_GAMEPASS_ID)")
            end
            return
        end
        if not isVipItem and not unlocked[itemId] then return end
        local placer = _G.BlueprintPlacer
        if placer then
            placer.startPlacing(itemId)
        end
    end)

    cards[itemId] = btn
    applyLockState(btn, itemId)
    return btn
end

for i, id in ipairs(Catalog.order) do
    makeCard(id, i).Parent = scroll
end

-- React to player data updates: re-evaluate lock state for every card
PlayerDataChanged.OnClientEvent:Connect(function(payload)
    local changed = false
    if payload.unlocked then unlocked = payload.unlocked; changed = true end
    if payload.isVip ~= nil then isVip = payload.isVip; changed = true end
    if changed then
        for id, card in pairs(cards) do
            applyLockState(card, id)
        end
    end
end)

-- ===== Toggle =====
local function setOpen(open: boolean)
    panel.Visible = open
    toggle.Text = open and "CLOSE MYKEA" or "OPEN MYKEA"
end
toggle.MouseButton1Click:Connect(function() setOpen(not panel.Visible) end)

UserInputService.InputBegan:Connect(function(input, processed)
    if processed then return end
    if input.KeyCode == Enum.KeyCode.E then
        setOpen(not panel.Visible)
    end
end)

print("[CatalogUI] ready (" .. #Catalog.order .. " items)")
