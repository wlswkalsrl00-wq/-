--!strict
-- init.client.luau
-- PixelBlade 2D 클라이언트 진입점: CoreGui 정리, 3D 카메라 고정, 원격 저장 연동, 게임 루프 실행

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local StarterGui = game:GetService("StarterGui")
local Workspace = game:GetService("Workspace")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Config = require(Shared:WaitForChild("Config"))

local InputController = require(script:WaitForChild("InputController"))
local UIController = require(script:WaitForChild("UIController"))
local StageEngine = require(script:WaitForChild("StageEngine"))

-- 3D 기본 카메라를 정지시켜 2D UI 뒤쪽 렌더링 부하 최소화
local function lockBackgroundCamera()
	local camera = Workspace.CurrentCamera
	if camera then
		camera.CameraType = Enum.CameraType.Scriptable
		camera.CFrame = CFrame.new(0, 500, 0)
	end
end

lockBackgroundCamera()
Workspace:GetPropertyChangedSignal("CurrentCamera"):Connect(lockBackgroundCamera)

-- 순수 2D 게임을 위해 불필요한 기본 CoreGui(백팩, 체력바 등) 숨김
pcall(function()
	StarterGui:SetCoreGuiEnabled(Enum.CoreGuiType.Backpack, false)
	StarterGui:SetCoreGuiEnabled(Enum.CoreGuiType.Health, false)
	StarterGui:SetCoreGuiEnabled(Enum.CoreGuiType.EmotesMenu, false)
end)

-- 원격 저장 이벤트 연결
local remotesFolder = ReplicatedStorage:WaitForChild(Config.REMOTE_FOLDER_NAME)
local getSaveFunc = remotesFolder:WaitForChild(Config.GET_SAVE_FUNC) :: RemoteFunction
local reportStageEvent = remotesFolder:WaitForChild(Config.REPORT_STAGE_EVENT) :: RemoteEvent

local input = InputController.new()
local currentStageId = 1
local inStage = false

local ui: UIController.UIController
local engine: StageEngine.StageEngine

local localSave: UIController.SaveData = {
	unlockedStage = 1,
	totalCoins = 0,
	highScore = 0,
	stageBestScores = {},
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

local function startStage(stageId: number)
	currentStageId = math.clamp(stageId, 1, Config.MAX_STAGE_COUNT)
	inStage = true
	input:resetTransient()
	input:setGameplayActive(true)
	ui:showGameplay(currentStageId)
	engine:loadStage(currentStageId)
end

local function togglePause()
	if not inStage or engine:isEnded() then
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
	onStartStage = function(stageId: number)
		startStage(stageId)
	end,
	onResume = function()
		engine:setPaused(false)
		input:setGameplayActive(true)
	end,
	onPauseRequested = function()
		togglePause()
	end,
	onRestartStage = function()
		startStage(currentStageId)
	end,
	onReturnToMenu = function()
		inStage = false
		engine:setPaused(true)
		input:setGameplayActive(false)
	end,
})

engine = StageEngine.new(ui:getWorldCanvas(), input, {
	onStatsChanged = function(hearts, maxHearts, coins, score, stageName)
		ui:updateHUD(hearts, maxHearts, coins, score, stageName)
	end,
	onBossStart = function(_bossName, maxHp)
		ui:showBossBar(maxHp, maxHp)
	end,
	onBossHpChanged = function(hp, maxHp)
		ui:updateBossBar(hp, maxHp)
	end,
	onBossDefeated = function()
		ui:hideBossBar()
	end,
	onStageClear = function(result)
		input:setGameplayActive(false)
		-- 낙관적 로컬 갱신 후 서버에 검증 및 저장 요청
		local key = tostring(result.stageId)
		localSave.totalCoins += result.coins
		localSave.highScore = math.max(localSave.highScore, result.score)
		localSave.stageBestScores[key] = math.max(localSave.stageBestScores[key] or 0, result.score)
		if result.stageId >= localSave.unlockedStage and result.stageId < Config.MAX_STAGE_COUNT then
			localSave.unlockedStage = result.stageId + 1
		end
		ui:setSaveData(localSave)
		ui:showStageClearModal(result)

		reportStageEvent:FireServer({
			stageId = result.stageId,
			cleared = true,
			coins = result.coins,
			score = result.score,
		})
		task.delay(0.5, syncSaveFromServer)
	end,
	onGameOver = function(result)
		input:setGameplayActive(false)
		ui:showGameOverModal(result)
		reportStageEvent:FireServer({
			stageId = result.stageId,
			cleared = false,
			coins = result.coins,
			score = result.score,
		})
	end,
})

ui:setSaveData(localSave)
task.spawn(syncSaveFromServer)

RunService.RenderStepped:Connect(function(dt: number)
	if input:consumePausePressed() then
		togglePause()
	end
	if inStage then
		engine:update(dt)
	end
end)
