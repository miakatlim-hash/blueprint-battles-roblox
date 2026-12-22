--!strict
-- FurnitureService.lua
-- Server authority for placing / moving / rotating / deleting furniture pieces
-- on player plots. Validates ownership, plot bounds, and game state.

local Players           = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local HttpService       = game:GetService("HttpService")
local ServerScriptService = game:GetService("ServerScriptService")
local Workspace         = game:GetService("Workspace")

local BB        = ReplicatedStorage:WaitForChild("BlueprintBattles")
local Shared    = BB:WaitForChild("Shared")
local Remotes   = BB:WaitForChild("Remotes")
local Constants = require(Shared:WaitForChild("Constants"))
local Catalog   = require(Shared:WaitForChild("FurnitureCatalog"))
local Options   = require(Shared:WaitForChild("CustomizationOptions"))
local PlotManager = require(ServerScriptService.BlueprintBattles.PlotManager)
local RankService = require(ServerScriptService.BlueprintBattles.RankService)
local VipService  = require(ServerScriptService.BlueprintBattles.VipService)

local RequestPlace     = Remotes:WaitForChild("RequestPlace")     :: RemoteEvent
local RequestDelete    = Remotes:WaitForChild("RequestDelete")    :: RemoteEvent
local RequestMove      = Remotes:WaitForChild("RequestMove")      :: RemoteEvent
local RequestRotate    = Remotes:WaitForChild("RequestRotate")    :: RemoteEvent
local RequestCustomize = Remotes:WaitForChild("RequestCustomize") :: RemoteEvent
local PiecePlaced   = Remotes:WaitForChild("PiecePlaced")   :: RemoteEvent
local PieceRemoved  = Remotes:WaitForChild("PieceRemoved")  :: RemoteEvent
local PieceUpdated  = Remotes:WaitForChild("PieceUpdated")  :: RemoteEvent

local FurnitureService = {}

-- ===== Helpers =====
local function isBuildPhase(): boolean
    return BB:GetAttribute("State") == "Build"
end

-- Returns the plot CFrame's world-aligned bounds (XZ rectangle)
local function plotBoundsXZ(plot: Model): (Vector3, number, number)
    -- Returns center, halfX, halfZ
    local floor = plot:FindFirstChild("Floor") :: BasePart
    if not floor then return Vector3.new(), 0, 0 end
    return floor.Position, floor.Size.X / 2, floor.Size.Z / 2
end

local function clampToPlot(plot: Model, worldCFrame: CFrame, footprint: Vector3): CFrame
    local center, halfX, halfZ = plotBoundsXZ(plot)
    local pos = worldCFrame.Position
    local marginX = math.max(0, halfX - footprint.X / 2)
    local marginZ = math.max(0, halfZ - footprint.Z / 2)
    local x = math.clamp(pos.X, center.X - marginX, center.X + marginX)
    local z = math.clamp(pos.Z, center.Z - marginZ, center.Z + marginZ)
    -- Y: snap to floor top
    local floor = plot:FindFirstChild("Floor") :: BasePart
    local floorTop = floor.Position.Y + floor.Size.Y / 2
    return CFrame.new(x, floorTop, z) * (worldCFrame - worldCFrame.Position)
end

local function findPiece(plot: Model, pieceId: string): Model?
    local furn = plot:FindFirstChild("Furniture") :: Folder
    if not furn then return nil end
    for _, m in ipairs(furn:GetChildren()) do
        if m:IsA("Model") and m:GetAttribute("PieceId") == pieceId then
            return m
        end
    end
    return nil
end

-- ===== Place =====
local function onRequestPlace(player: Player, itemId: string, cframe: CFrame)
    if typeof(itemId) ~= "string" or typeof(cframe) ~= "CFrame" then return end
    if not isBuildPhase() then return end

    local def = Catalog.items[itemId]
    if not def then return end

    -- VIP gate: refuse VIP items unless the player owns the gamepass
    if Catalog.isVip(itemId) then
        if not VipService.isVip(player) then return end
    else
        -- Standard rank gate (VIP items aren't in the rank unlock table)
        if not RankService.isUnlocked(player, itemId) then return end
    end

    local plot = PlotManager.getPlotOf(player)
    if not plot then return end

    local snapped = clampToPlot(plot, cframe, def.bounds)
    local model = Catalog.build(itemId, def.defaultColor, false)
    if not model then return end

    local pieceId = HttpService:GenerateGUID(false)
    model:SetAttribute("PieceId", pieceId)
    model:SetAttribute("OwnerUserId", player.UserId)
    model:SetAttribute("TintColor", def.defaultColor)
    model:SetAttribute("Scale", 1)
    model:SetAttribute("MaterialName", "") -- empty = use base material
    model.Parent = plot:FindFirstChild("Furniture")
    model:PivotTo(snapped)

    PiecePlaced:FireAllClients({
        plotPath = plot:GetFullName(),
        pieceId  = pieceId,
        itemId   = itemId,
        cframe   = snapped,
        color    = def.defaultColor,
    })
end

-- ===== Delete =====
local function onRequestDelete(player: Player, pieceId: string)
    if typeof(pieceId) ~= "string" then return end
    if not isBuildPhase() then return end

    local plot = PlotManager.getPlotOf(player)
    if not plot then return end
    local piece = findPiece(plot, pieceId)
    if not piece then return end
    if piece:GetAttribute("OwnerUserId") ~= player.UserId then return end

    piece:Destroy()
    PieceRemoved:FireAllClients({ plotPath = plot:GetFullName(), pieceId = pieceId })
end

-- ===== Move =====
local function onRequestMove(player: Player, pieceId: string, cframe: CFrame)
    if typeof(pieceId) ~= "string" or typeof(cframe) ~= "CFrame" then return end
    if not isBuildPhase() then return end

    local plot = PlotManager.getPlotOf(player)
    if not plot then return end
    local piece = findPiece(plot, pieceId)
    if not piece then return end
    if piece:GetAttribute("OwnerUserId") ~= player.UserId then return end

    local itemId = piece:GetAttribute("ItemId") :: string
    local def = Catalog.items[itemId]
    if not def then return end

    local snapped = clampToPlot(plot, cframe, def.bounds)
    piece:PivotTo(snapped)
    PieceUpdated:FireAllClients({
        plotPath = plot:GetFullName(),
        pieceId  = pieceId,
        cframe   = snapped,
    })
end

-- ===== Rotate =====
local function onRequestRotate(player: Player, pieceId: string, deltaY: number)
    if typeof(pieceId) ~= "string" or typeof(deltaY) ~= "number" then return end
    if not isBuildPhase() then return end

    local plot = PlotManager.getPlotOf(player)
    if not plot then return end
    local piece = findPiece(plot, pieceId)
    if not piece then return end
    if piece:GetAttribute("OwnerUserId") ~= player.UserId then return end

    local current = piece:GetPivot()
    local newCF = current * CFrame.Angles(0, math.rad(deltaY), 0)

    local itemId = piece:GetAttribute("ItemId") :: string
    local def = Catalog.items[itemId]
    if not def then return end
    -- Re-clamp to plot in case rotation pushed it out
    newCF = clampToPlot(plot, newCF, def.bounds)

    piece:PivotTo(newCF)
    PieceUpdated:FireAllClients({
        plotPath = plot:GetFullName(),
        pieceId  = pieceId,
        cframe   = newCF,
    })
end

-- ===== Customize (color / material / scale) =====
local function onRequestCustomize(player: Player, pieceId: string, payload: {color: Color3?, material: string?, scale: number?})
    if typeof(pieceId) ~= "string" or typeof(payload) ~= "table" then return end
    if not isBuildPhase() then return end

    local plot = PlotManager.getPlotOf(player)
    if not plot then return end
    local piece = findPiece(plot, pieceId)
    if not piece then return end
    if piece:GetAttribute("OwnerUserId") ~= player.UserId then return end

    local itemId = piece:GetAttribute("ItemId") :: string
    local def = Catalog.items[itemId]
    if not def then return end

    -- Color
    if payload.color and Options.isValidColor(payload.color) then
        piece:SetAttribute("TintColor", payload.color)
        for _, p in ipairs(piece:GetDescendants()) do
            if p:IsA("BasePart") and p:GetAttribute("Tinted") then
                p.Color = payload.color
            end
        end
    end

    -- Material (only applied to tinted parts so legs/frames keep their base)
    if payload.material and Options.isValidMaterialName(payload.material) then
        local mat = Options.MaterialByName[payload.material]
        piece:SetAttribute("MaterialName", payload.material)
        for _, p in ipairs(piece:GetDescendants()) do
            if p:IsA("BasePart") and p:GetAttribute("Tinted") then
                p.Material = mat
            end
        end
    end

    -- Scale (uniform)
    if payload.scale and Options.isValidScale(payload.scale) then
        piece:ScaleTo(payload.scale)
        piece:SetAttribute("Scale", payload.scale)
        -- After scale, re-clamp to plot in case the new footprint pushed it out
        local pivot = piece:GetPivot()
        local scaledBounds = def.bounds * payload.scale
        local snapped = clampToPlot(plot, pivot, scaledBounds)
        if (snapped.Position - pivot.Position).Magnitude > 0.05 then
            piece:PivotTo(snapped)
        end
    end

    PieceUpdated:FireAllClients({
        plotPath = plot:GetFullName(),
        pieceId  = pieceId,
        cframe   = piece:GetPivot(),
        color    = piece:GetAttribute("TintColor"),
        material = piece:GetAttribute("MaterialName"),
        scale    = piece:GetAttribute("Scale"),
    })
end

function FurnitureService.start()
    RequestPlace.OnServerEvent:Connect(onRequestPlace)
    RequestDelete.OnServerEvent:Connect(onRequestDelete)
    RequestMove.OnServerEvent:Connect(onRequestMove)
    RequestRotate.OnServerEvent:Connect(onRequestRotate)
    RequestCustomize.OnServerEvent:Connect(onRequestCustomize)
end

return FurnitureService
