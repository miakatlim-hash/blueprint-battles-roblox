--!strict
-- FurniturePlacer.client.lua
-- Place / move / rotate / delete furniture on your plot.
--
-- Modes:
--   IDLE     - default. Click an existing piece to enter EDIT mode.
--   PLACING  - a ghost piece follows the mouse; click to place, ESC to cancel.
--   EDITING  - a piece is selected; mouse drag moves it, R rotates, X deletes, ESC deselects.

local Players           = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService        = game:GetService("RunService")
local UserInputService  = game:GetService("UserInputService")
local Workspace         = game:GetService("Workspace")

local player    = Players.LocalPlayer
local mouse     = player:GetMouse()

local BB      = ReplicatedStorage:WaitForChild("BlueprintBattles")
local Shared  = BB:WaitForChild("Shared")
local Remotes = BB:WaitForChild("Remotes")

local Catalog = require(Shared:WaitForChild("FurnitureCatalog"))

local RequestPlace  = Remotes:WaitForChild("RequestPlace")  :: RemoteEvent
local RequestDelete = Remotes:WaitForChild("RequestDelete") :: RemoteEvent
local RequestMove   = Remotes:WaitForChild("RequestMove")   :: RemoteEvent
local RequestRotate = Remotes:WaitForChild("RequestRotate") :: RemoteEvent

-- ===== State =====
local mode: string = "IDLE"
local placingItemId: string? = nil
local ghost: Model? = nil
local ghostYaw: number = 0
local selectedPiece: Model? = nil
local dragging: boolean = false
local selectionBox: SelectionBox? = nil

-- BindableEvent fired whenever the selected piece changes (incl. nil for deselect).
-- Other UIs (e.g. CustomizePanel) listen on this to show/hide themselves.
local selectionChanged = Instance.new("BindableEvent")

-- ===== Helpers =====
local function getMyPlot(): Model?
    -- Server stamps `OwnerUserId` on each plot via PlotManager. Read that.
    local plots = Workspace:FindFirstChild("Plots")
    if not plots then return nil end
    for _, plot in ipairs(plots:GetChildren()) do
        if plot:GetAttribute("OwnerUserId") == player.UserId then
            return plot :: Model
        end
    end
    return nil
end

local function plotFloor(plot: Model): BasePart?
    return plot:FindFirstChild("Floor") :: BasePart
end

local function clearGhost()
    if ghost then ghost:Destroy() end
    ghost = nil
end

local function clearSelection()
    if selectionBox then selectionBox:Destroy() end
    selectionBox = nil
    if selectedPiece then
        selectedPiece = nil
        selectionChanged:Fire(nil)
    end
    dragging = false
end

local function setMode(newMode: string)
    mode = newMode
    if mode ~= "PLACING" then
        clearGhost()
        placingItemId = nil
        ghostYaw = 0
    end
    if mode ~= "EDITING" then
        clearSelection()
    end
end

-- Raycast from mouse onto the local player's plot floor; returns world position or nil.
local function mouseFloorPos(): Vector3?
    local plot = getMyPlot()
    local floor = plot and plotFloor(plot)
    if not floor then return nil end

    local cam = Workspace.CurrentCamera
    local unitRay = cam:ScreenPointToRay(mouse.X, mouse.Y, 1)
    local rp = RaycastParams.new()
    rp.FilterType = Enum.RaycastFilterType.Include
    rp.FilterDescendantsInstances = { floor }
    local hit = Workspace:Raycast(unitRay.Origin, unitRay.Direction * 500, rp)
    if hit then return hit.Position end
    -- Fallback: project onto the floor's Y plane
    local floorY = floor.Position.Y + floor.Size.Y/2
    local origin, dir = unitRay.Origin, unitRay.Direction
    if math.abs(dir.Y) < 1e-4 then return nil end
    local t = (floorY - origin.Y) / dir.Y
    if t <= 0 then return nil end
    return origin + dir * t
end

-- ===== PLACING =====
local function startPlacing(itemId: string)
    if not Catalog.items[itemId] then return end
    setMode("PLACING")
    placingItemId = itemId
    ghostYaw = 0
    ghost = Catalog.build(itemId, Catalog.items[itemId].defaultColor, true)
    if ghost then
        ghost.Name = "Ghost"
        ghost.Parent = Workspace
    end
end

-- ===== EDITING =====
local function selectPiece(piece: Model)
    clearSelection()
    selectedPiece = piece
    setMode("EDITING")
    local box = Instance.new("SelectionBox")
    box.Adornee = piece
    box.LineThickness = 0.08
    box.SurfaceTransparency = 0.85
    box.Color3 = Color3.fromRGB(255, 218, 26) -- MYKEA yellow
    box.SurfaceColor3 = Color3.fromRGB(0, 81, 186) -- MYKEA blue
    box.Parent = piece
    selectionBox = box
    selectionChanged:Fire(piece)
end

local function pieceUnderMouse(): Model?
    local target = mouse.Target
    if not target then return nil end
    local model = target:FindFirstAncestorOfClass("Model")
    while model do
        if model:GetAttribute("PieceId") and model:GetAttribute("OwnerUserId") == player.UserId then
            return model
        end
        model = model.Parent and model.Parent:FindFirstAncestorOfClass("Model") or nil
    end
    return nil
end

-- ===== Input =====
UserInputService.InputBegan:Connect(function(input, processed)
    if processed then return end

    if input.KeyCode == Enum.KeyCode.Escape then
        setMode("IDLE")
        return
    end
    if input.KeyCode == Enum.KeyCode.R then
        if mode == "PLACING" then
            ghostYaw = (ghostYaw + 15) % 360
        elseif mode == "EDITING" and selectedPiece then
            RequestRotate:FireServer(selectedPiece:GetAttribute("PieceId"), 15)
        end
        return
    end
    if input.KeyCode == Enum.KeyCode.X then
        if mode == "EDITING" and selectedPiece then
            RequestDelete:FireServer(selectedPiece:GetAttribute("PieceId"))
            setMode("IDLE")
        end
        return
    end

    if input.UserInputType == Enum.UserInputType.MouseButton1 then
        if mode == "PLACING" and placingItemId then
            local pos = mouseFloorPos()
            if pos then
                local cf = CFrame.new(pos) * CFrame.Angles(0, math.rad(ghostYaw), 0)
                RequestPlace:FireServer(placingItemId, cf)
            end
            -- stay in placing mode so player can place several
            return
        end

        -- IDLE / EDITING: clicking a piece selects it; clicking elsewhere deselects.
        local picked = pieceUnderMouse()
        if picked then
            selectPiece(picked)
            dragging = true
        else
            setMode("IDLE")
        end
    end
end)

UserInputService.InputEnded:Connect(function(input)
    if input.UserInputType == Enum.UserInputType.MouseButton1 then
        dragging = false
    end
end)

-- ===== Per-frame ghost / drag updates =====
local moveAccumulator = 0
RunService.RenderStepped:Connect(function(dt)
    if mode == "PLACING" and ghost then
        local pos = mouseFloorPos()
        if pos then
            ghost:PivotTo(CFrame.new(pos) * CFrame.Angles(0, math.rad(ghostYaw), 0))
        end
    elseif mode == "EDITING" and selectedPiece and dragging then
        moveAccumulator += dt
        if moveAccumulator >= 0.05 then -- ~20 Hz network rate
            moveAccumulator = 0
            local pos = mouseFloorPos()
            if pos then
                local pid = selectedPiece:GetAttribute("PieceId")
                local current = selectedPiece:GetPivot()
                local newCF = CFrame.new(pos) * (current - current.Position) -- preserve rotation
                RequestMove:FireServer(pid, newCF)
            end
        end
    end
end)

-- ===== Public API for the catalog UI =====
local Placer = {}
function Placer.startPlacing(itemId: string) startPlacing(itemId) end
function Placer.cancel() setMode("IDLE") end
function Placer.getMode() return mode end
function Placer.getSelectedPiece(): Model? return selectedPiece end
function Placer.onSelectionChanged(): RBXScriptSignal return selectionChanged.Event end

_G.BlueprintPlacer = Placer
