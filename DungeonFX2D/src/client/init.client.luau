--!strict
-- init.client.luau
-- DungeonFX 2D 클라이언트 진입점: 3D 카메라 고정, CoreGui 정리, 원격 저장 연동, 메인 루프

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local StarterGui = game:GetService("StarterGui")
local Workspace = game:GetService("Workspace")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Config = require(Shared:WaitForChild("Config"))

local InputController = require(script:WaitForChild("InputController"))
local UIController = require(script:WaitForChild("UIController"))
local DungeonEngine = require(script:WaitForChild("DungeonEngine"))

local function lockBackgroundCamera()
	local camera = Workspace.CurrentCamera
	if camera then
		camera.CameraType = Enum.CameraType.Scriptable
		camera.CFrame = CFrame.new(0, 500, 0)
	end
end

lockBackgroundCamera()
Workspace:GetPropertyChangedSignal("CurrentCamera"):Connect(lockBackgroundCamera)

pcall(function()
	StarterGui:SetCoreGuiEnabled(Enum.CoreGuiType.Backpack, false)
	StarterGui:SetCoreGuiEnabled(Enum.CoreGuiType.Health, false)
	StarterGui:SetCoreGuiEnabled(Enum.CoreGuiType.EmotesMenu, false)
end)

local remotesFolder = ReplicatedStorage:WaitForChild(Config.REMOTE_FOLDER_NAME)
local getSaveFunc = remotesFolder:WaitForChild(Config.GET_SAVE_FUNC) :: RemoteFunction
local reportFloorEvent = remotesFolder:WaitForChild(Config.REPORT_FLOOR_EVENT) :: RemoteEvent

local input = InputController.new()
local currentFloorId = 1
local inFloor = false

local ui: UIController.UIController
local engine: DungeonEngine.DungeonEngine

local localSave: UIController.SaveData = {
	unlockedFloor = 1,
	totalGold = 0,
	highScore = 0,
	floorBestScores = {},
}

local function syncSaveFromServer()
	local ok, data = pcall(function()
		return getSaveFunc:InvokeServer()
	end)
	if ok and type(data) == "table" then
		localSave = data :: UIController.SaveData
		ui:setSaveData(localSave)
	end
end

local function startFloor(floorId: number)
	currentFloorId = math.clamp(floorId, 1, Config.MAX_FLOOR_COUNT)
	inFloor = true
	input:resetTransient()
	input:setGameplayActive(true)
	ui:showGameplay()
	engine:loadFloor(currentFloorId)
end

local function togglePause()
	if not inFloor or engine:isEnded() or engine:isAwaitingRelic() then
		return
	end
	if engine:isPaused() then
		engine:setPaused(false)
		input:setGameplayActive(true)
		ui:hideModal()
	else
		engine:setPaused(true)
		input:setGameplayActive(false)
		ui:showPauseModal()
	end
end

ui = UIController.new(input, {
	onStartFloor = function(floorId: number)
		startFloor(floorId)
	end,
	onResume = function()
		engine:setPaused(false)
		input:setGameplayActive(true)
	end,
	onPauseRequested = function()
		togglePause()
	end,
	onRestartFloor = function()
		startFloor(currentFloorId)
	end,
	onReturnToMenu = function()
		inFloor = false
		engine:setPaused(true)
		input:setGameplayActive(false)
	end,
	onPickRelic = function(relicId: string)
		engine:applyRelicUpgrade(relicId)
		input:setGameplayActive(true)
	end,
})

engine = DungeonEngine.new(ui:getWorldCanvas(), ui:getViewport(), input, {
	onHudChanged = function(snap)
		ui:updateHUD(snap)
	end,
	onRoomBanner = function(text)
		ui:showRoomBanner(text)
	end,
	onBossStart = function(bossName, hp, maxHp)
		ui:showBossBar(bossName, hp, maxHp)
	end,
	onBossHpChanged = function(hp, maxHp)
		ui:updateBossBar(hp, maxHp)
	end,
	onBossEnded = function()
		ui:hideBossBar()
	end,
	onLevelUp = function(newLevel, choices)
		input:setGameplayActive(false)
		ui:showLevelUp(newLevel, choices)
	end,
	onFloorClear = function(result)
		input:setGameplayActive(false)
		local key = tostring(result.floorId)
		localSave.totalGold += result.gold
		localSave.highScore = math.max(localSave.highScore, result.score)
		localSave.floorBestScores[key] = math.max(localSave.floorBestScores[key] or 0, result.score)
		if result.floorId >= localSave.unlockedFloor and result.floorId < Config.MAX_FLOOR_COUNT then
			localSave.unlockedFloor = result.floorId + 1
		end
		ui:setSaveData(localSave)
		ui:showFloorClearModal(result)

		reportFloorEvent:FireServer({
			floorId = result.floorId,
			cleared = true,
			gold = result.gold,
			score = result.score,
		})
		task.delay(0.5, syncSaveFromServer)
	end,
	onGameOver = function(result)
		input:setGameplayActive(false)
		ui:showGameOverModal(result)
		reportFloorEvent:FireServer({
			floorId = result.floorId,
			cleared = false,
			gold = result.gold,
			score = result.score,
		})
	end,
})

ui:setSaveData(localSave)
task.spawn(syncSaveFromServer)

RunService.RenderStepped:Connect(function(dt: number)
	if inFloor and engine:isAwaitingRelic() then
		local idx = input:consumeRelicChoice()
		if idx >= 1 and idx <= 3 then
			ui:tryPickRelicByIndex(idx)
		end
		return
	end

	if input:consumePause() then
		togglePause()
	end

	if inFloor then
		engine:update(dt)
	end
end)
