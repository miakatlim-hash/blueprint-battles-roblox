--!strict
-- CustomizePanel.client.lua
-- Floating MYKEA-styled panel that appears when a piece is selected.
-- Lets the player change the piece's color, material, and scale. Auto-applies on click/drag.

local Players           = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService        = game:GetService("RunService")
local UserInputService  = game:GetService("UserInputService")

local player    = Players.LocalPlayer
local playerGui = player:WaitForChild("PlayerGui")

local BB      = ReplicatedStorage:WaitForChild("BlueprintBattles")
local Shared  = BB:WaitForChild("Shared")
local Remotes = BB:WaitForChild("Remotes")

local Options = require(Shared:WaitForChild("CustomizationOptions"))
local RequestCustomize = Remotes:WaitForChild("RequestCustomize") :: RemoteEvent

local MYKEA_BLUE   = Color3.fromRGB(0, 81, 186)
local MYKEA_YELLOW = Color3.fromRGB(255, 218, 26)
local CARD_BG      = Color3.fromRGB(245, 245, 245)
local TEXT_DARK    = Color3.fromRGB(20, 30, 60)

-- ===== Build UI =====
local gui = Instance.new("ScreenGui")
gui.Name = "CustomizePanel"
gui.ResetOnSpawn = false
gui.IgnoreGuiInset = true
gui.Parent = playerGui

local panel = Instance.new("Frame")
panel.Name = "Panel"
panel.AnchorPoint = Vector2.new(0, 1)
panel.Position = UDim2.new(0, 20, 1, -20)
panel.Size = UDim2.fromOffset(380, 460)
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
title.Position = UDim2.fromOffset(16, 12)
title.Size = UDim2.new(1, -32, 0, 30)
title.Font = Enum.Font.GothamBlack
title.TextScaled = true
title.TextColor3 = MYKEA_YELLOW
title.TextXAlignment = Enum.TextXAlignment.Left
title.Text = "CUSTOMIZE"
title.Parent = panel

local pieceLabel = Instance.new("TextLabel")
pieceLabel.BackgroundTransparency = 1
pieceLabel.Position = UDim2.fromOffset(16, 42)
pieceLabel.Size = UDim2.new(1, -32, 0, 22)
pieceLabel.Font = Enum.Font.Gotham
pieceLabel.TextScaled = true
pieceLabel.TextColor3 = Color3.fromRGB(220, 230, 255)
pieceLabel.TextXAlignment = Enum.TextXAlignment.Left
pieceLabel.Text = ""
pieceLabel.Parent = panel

local hint = Instance.new("TextLabel")
hint.BackgroundTransparency = 1
hint.AnchorPoint = Vector2.new(1, 0)
hint.Position = UDim2.new(1, -16, 0, 14)
hint.Size = UDim2.fromOffset(120, 22)
hint.Font = Enum.Font.Gotham
hint.TextScaled = true
hint.TextColor3 = Color3.fromRGB(220, 230, 255)
hint.TextXAlignment = Enum.TextXAlignment.Right
hint.Text = "X delete  R rotate"
hint.Parent = panel

-- Section helpers
local function makeSection(parent: Instance, yOffset: number, height: number, name: string): Frame
    local f = Instance.new("Frame")
    f.BackgroundTransparency = 1
    f.Position = UDim2.fromOffset(12, yOffset)
    f.Size = UDim2.new(1, -24, 0, height)
    f.Parent = parent
    local lbl = Instance.new("TextLabel")
    lbl.BackgroundTransparency = 1
    lbl.Position = UDim2.fromOffset(0, 0)
    lbl.Size = UDim2.new(1, 0, 0, 18)
    lbl.Font = Enum.Font.GothamBlack
    lbl.TextScaled = true
    lbl.TextColor3 = MYKEA_YELLOW
    lbl.TextXAlignment = Enum.TextXAlignment.Left
    lbl.Text = name
    lbl.Parent = f
    return f
end

-- ===== Color section =====
local colorSection = makeSection(panel, 76, 160, "COLOR")
local colorGrid = Instance.new("Frame")
colorGrid.BackgroundTransparency = 1
colorGrid.Position = UDim2.fromOffset(0, 22)
colorGrid.Size = UDim2.new(1, 0, 0, 138)
colorGrid.Parent = colorSection
local cgl = Instance.new("UIGridLayout")
cgl.CellSize = UDim2.fromOffset(76, 30)
cgl.CellPadding = UDim2.fromOffset(6, 6)
cgl.SortOrder = Enum.SortOrder.LayoutOrder
cgl.Parent = colorGrid

for i, c in ipairs(Options.Colors) do
    local b = Instance.new("TextButton")
    b.Name = c.name
    b.LayoutOrder = i
    b.BackgroundColor3 = c.color
    b.AutoButtonColor = true
    b.Text = ""
    local cc = Instance.new("UICorner")
    cc.CornerRadius = UDim.new(0, 6)
    cc.Parent = b
    local cs = Instance.new("UIStroke")
    cs.Color = Color3.fromRGB(255, 255, 255)
    cs.Thickness = 1
    cs.Transparency = 0.5
    cs.Parent = b
    b.Parent = colorGrid
    b.MouseButton1Click:Connect(function()
        local piece = _G.BlueprintPlacer and _G.BlueprintPlacer.getSelectedPiece()
        if piece then
            RequestCustomize:FireServer(piece:GetAttribute("PieceId"), { color = c.color })
        end
    end)
end

-- ===== Material section =====
local matSection = makeSection(panel, 244, 86, "MATERIAL")
local matRow = Instance.new("Frame")
matRow.BackgroundTransparency = 1
matRow.Position = UDim2.fromOffset(0, 22)
matRow.Size = UDim2.new(1, 0, 0, 64)
matRow.Parent = matSection
local mgl = Instance.new("UIGridLayout")
mgl.CellSize = UDim2.fromOffset(78, 28)
mgl.CellPadding = UDim2.fromOffset(6, 6)
mgl.SortOrder = Enum.SortOrder.LayoutOrder
mgl.Parent = matRow

for i, m in ipairs(Options.Materials) do
    local b = Instance.new("TextButton")
    b.LayoutOrder = i
    b.BackgroundColor3 = CARD_BG
    b.TextColor3 = TEXT_DARK
    b.Font = Enum.Font.GothamBold
    b.TextScaled = true
    b.Text = m.name
    local c = Instance.new("UICorner")
    c.CornerRadius = UDim.new(0, 6)
    c.Parent = b
    local pad = Instance.new("UIPadding")
    pad.PaddingLeft = UDim.new(0, 6)
    pad.PaddingRight = UDim.new(0, 6)
    pad.PaddingTop = UDim.new(0, 4)
    pad.PaddingBottom = UDim.new(0, 4)
    pad.Parent = b
    b.Parent = matRow
    b.MouseButton1Click:Connect(function()
        local piece = _G.BlueprintPlacer and _G.BlueprintPlacer.getSelectedPiece()
        if piece then
            RequestCustomize:FireServer(piece:GetAttribute("PieceId"), { material = m.name })
        end
    end)
end

-- ===== Scale slider =====
local scaleSection = makeSection(panel, 338, 100, "SIZE")
local track = Instance.new("Frame")
track.Name = "Track"
track.BackgroundColor3 = Color3.fromRGB(28, 48, 92)
track.Position = UDim2.new(0, 0, 0, 36)
track.Size = UDim2.new(1, 0, 0, 14)
local tcr = Instance.new("UICorner")
tcr.CornerRadius = UDim.new(1, 0)
tcr.Parent = track
track.Parent = scaleSection

local fill = Instance.new("Frame")
fill.Name = "Fill"
fill.BackgroundColor3 = MYKEA_YELLOW
fill.Size = UDim2.fromScale(0.4, 1)
local fcr = Instance.new("UICorner")
fcr.CornerRadius = UDim.new(1, 0)
fcr.Parent = fill
fill.Parent = track

local knob = Instance.new("Frame")
knob.Name = "Knob"
knob.AnchorPoint = Vector2.new(0.5, 0.5)
knob.Size = UDim2.fromOffset(28, 28)
knob.Position = UDim2.new(0.4, 0, 0.5, 0)
knob.BackgroundColor3 = MYKEA_YELLOW
local kcr = Instance.new("UICorner")
kcr.CornerRadius = UDim.new(1, 0)
kcr.Parent = knob
local kst = Instance.new("UIStroke")
kst.Color = MYKEA_BLUE
kst.Thickness = 3
kst.Parent = knob
knob.Parent = track

local scaleLabel = Instance.new("TextLabel")
scaleLabel.BackgroundTransparency = 1
scaleLabel.AnchorPoint = Vector2.new(1, 0)
scaleLabel.Position = UDim2.new(1, 0, 0, 0)
scaleLabel.Size = UDim2.fromOffset(80, 18)
scaleLabel.Font = Enum.Font.GothamBold
scaleLabel.TextScaled = true
scaleLabel.TextColor3 = Color3.fromRGB(220, 230, 255)
scaleLabel.TextXAlignment = Enum.TextXAlignment.Right
scaleLabel.Text = "100%"
scaleLabel.Parent = scaleSection

local sliderDragging = false
local currentScale = Options.Scale.default

local function setScaleUI(scale: number)
    currentScale = scale
    local pct = (scale - Options.Scale.min) / (Options.Scale.max - Options.Scale.min)
    fill.Size = UDim2.fromScale(pct, 1)
    knob.Position = UDim2.new(pct, 0, 0.5, 0)
    scaleLabel.Text = string.format("%d%%", math.floor(scale * 100 + 0.5))
end

local function applyScaleFromMouseX(x: number)
    local abs = track.AbsolutePosition.X
    local size = track.AbsoluteSize.X
    local pct = math.clamp((x - abs) / size, 0, 1)
    local scale = Options.Scale.min + pct * (Options.Scale.max - Options.Scale.min)
    setScaleUI(scale)
    local piece = _G.BlueprintPlacer and _G.BlueprintPlacer.getSelectedPiece()
    if piece then
        RequestCustomize:FireServer(piece:GetAttribute("PieceId"), { scale = scale })
    end
end

track.InputBegan:Connect(function(input)
    if input.UserInputType == Enum.UserInputType.MouseButton1
       or input.UserInputType == Enum.UserInputType.Touch then
        sliderDragging = true
        applyScaleFromMouseX(input.Position.X)
    end
end)
UserInputService.InputEnded:Connect(function(input)
    if input.UserInputType == Enum.UserInputType.MouseButton1
       or input.UserInputType == Enum.UserInputType.Touch then
        sliderDragging = false
    end
end)
UserInputService.InputChanged:Connect(function(input)
    if sliderDragging and (input.UserInputType == Enum.UserInputType.MouseMovement
                           or input.UserInputType == Enum.UserInputType.Touch) then
        applyScaleFromMouseX(input.Position.X)
    end
end)

setScaleUI(Options.Scale.default)

-- ===== Show/hide on selection =====
local function refreshFor(piece: Model?)
    if not piece then
        panel.Visible = false
        return
    end
    panel.Visible = true
    pieceLabel.Text = piece.Name:gsub("_", " "):upper()
    setScaleUI(piece:GetAttribute("Scale") or Options.Scale.default)
end

-- The placer module may not be globally registered yet; retry briefly.
task.spawn(function()
    local tries = 0
    while not _G.BlueprintPlacer and tries < 50 do
        task.wait(0.1)
        tries += 1
    end
    if _G.BlueprintPlacer and _G.BlueprintPlacer.onSelectionChanged then
        _G.BlueprintPlacer.onSelectionChanged():Connect(refreshFor)
        refreshFor(_G.BlueprintPlacer.getSelectedPiece())
    end
end)

print("[CustomizePanel] ready")
