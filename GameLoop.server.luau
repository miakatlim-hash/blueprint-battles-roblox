--!strict
-- GameLoop.server.lua
-- The main state machine for Blueprint Battles.
-- States: Lobby -> ThemeReveal -> Build -> Showcase -> Voting -> Results -> (loop)

local Players           = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local ServerScriptService = game:GetService("ServerScriptService")
local Workspace         = game:GetService("Workspace")

local BB        = ReplicatedStorage:WaitForChild("BlueprintBattles")
local Shared    = BB:WaitForChild("Shared")
local Remotes   = BB:WaitForChild("Remotes")
local Constants = require(Shared:WaitForChild("Constants"))
local Themes    = require(Shared:WaitForChild("Themes"))

local PlotManager      = require(ServerScriptService.BlueprintBattles.PlotManager)
local VotingService    = require(ServerScriptService.BlueprintBattles.VotingService)
local MykeaHub         = require(ServerScriptService.BlueprintBattles.MykeaHub)
local NatureLandscape  = require(ServerScriptService.BlueprintBattles.NatureLandscape)
local ChestService     = require(ServerScriptService.BlueprintBattles.ChestService)
local RankService      = require(ServerScriptService.BlueprintBattles.RankService)

local GameStateChanged = Remotes:WaitForChild("GameStateChanged") :: RemoteEvent
local PlotAssigned     = Remotes:WaitForChild("PlotAssigned") :: RemoteEvent
local VoteResults      = Remotes:WaitForChild("VoteResults") :: RemoteEvent

-- ===== Build the world up front =====
MykeaHub.build()
NatureLandscape.build()
ChestService.build()
PlotManager.init()

-- ===== State =====
local currentState   = "Lobby"
local currentTheme: { style: string, room: string, label: string }? = nil
local phaseEndTime   = 0
local rng            = Random.new()

local function broadcastState()
    GameStateChanged:FireAllClients({
        state       = currentState,
        endTime     = phaseEndTime,        -- workspace:GetServerTimeNow() target
        theme       = currentTheme,
        playerCount = #Players:GetPlayers(),
    })
end

local function setState(newState: string, duration: number)
    currentState = newState
    phaseEndTime = workspace:GetServerTimeNow() + duration
    -- Expose state via attribute so other server modules (FurnitureService etc.) can gate behavior
    BB:SetAttribute("State", newState)
    broadcastState()
    print(string.format("[GameLoop] -> %s (%.0fs)", newState, duration))
end

-- Send the current state to a player who just joined / requests it.
local function sendStateTo(player: Player)
    GameStateChanged:FireClient(player, {
        state       = currentState,
        endTime     = phaseEndTime,
        theme       = currentTheme,
        playerCount = #Players:GetPlayers(),
    })
end

Players.PlayerAdded:Connect(function(player)
    player.CharacterAdded:Connect(function(char)
        -- if mid-build, drop them onto their plot if they have one
        local plot = PlotManager.getPlotOf(player)
        if plot and currentState == "Build" then
            task.wait(0.2)
            local hrp = char:FindFirstChild("HumanoidRootPart")
            if hrp and plot.PrimaryPart then
                hrp.CFrame = plot.PrimaryPart.CFrame + Vector3.new(0, 5, 0)
            end
        end
    end)
    -- delay one frame so client scripts can hook up
    task.delay(1, sendStateTo, player)
end)

Players.PlayerRemoving:Connect(function(player)
    PlotManager.release(player)
end)

-- ===== Phase implementations =====

local function teleportToPlot(player: Player, plot: Model)
    local char = player.Character or player.CharacterAdded:Wait()
    local hrp  = char:WaitForChild("HumanoidRootPart", 5)
    if hrp and plot.PrimaryPart then
        hrp.CFrame = plot.PrimaryPart.CFrame + Vector3.new(0, 5, 0)
    end
end

local function startBuildPhase()
    currentTheme = Themes.random(rng)
    -- Assign plots
    PlotManager.releaseAll()
    for _, p in ipairs(Players:GetPlayers()) do
        local plot = PlotManager.assign(p)
        if plot then
            PlotAssigned:FireClient(p, plot:GetFullName())
            teleportToPlot(p, plot)
        end
    end
end

local function endBuildPhase()
    -- Lock plots from edits in Phase 3+. For now nothing to do.
end

-- ===== Main loop =====
task.spawn(function()
    while true do
        -- Lobby: wait for enough players
        setState("Lobby", Constants.PHASE_DURATIONS.Lobby)
        local lobbyEnd = phaseEndTime
        while workspace:GetServerTimeNow() < lobbyEnd do
            if #Players:GetPlayers() >= Constants.MIN_PLAYERS_TO_START then
                task.wait(1)
            else
                -- not enough players, hold the lobby
                phaseEndTime = workspace:GetServerTimeNow() + 5
                broadcastState()
                task.wait(2)
                lobbyEnd = phaseEndTime
            end
        end

        if #Players:GetPlayers() < Constants.MIN_PLAYERS_TO_START then
            -- skip the round, restart lobby
            continue
        end

        -- Theme reveal
        currentTheme = Themes.random(rng)
        setState("ThemeReveal", Constants.PHASE_DURATIONS.ThemeReveal)
        task.wait(Constants.PHASE_DURATIONS.ThemeReveal)

        -- Build
        startBuildPhase()
        setState("Build", Constants.PHASE_DURATIONS.Build)
        task.wait(Constants.PHASE_DURATIONS.Build)
        endBuildPhase()

        -- Showcase
        setState("Showcase", Constants.PHASE_DURATIONS.Showcase)
        task.wait(Constants.PHASE_DURATIONS.Showcase)

        -- Voting
        VotingService.clear()
        setState("Voting", Constants.PHASE_DURATIONS.Voting)
        task.wait(Constants.PHASE_DURATIONS.Voting)

        -- Results: tally, award XP, and broadcast
        local results = VotingService.tally()
        results.theme = currentTheme
        RankService.awardForRound(results)
        VoteResults:FireAllClients(results)
        setState("Results", Constants.PHASE_DURATIONS.Results)
        task.wait(Constants.PHASE_DURATIONS.Results)

        -- Loop back: clear plots
        PlotManager.releaseAll()
    end
end)

print("[GameLoop] online, plots built.")
