--!strict
-- init.server.luau
-- PixelBlade 2D 서버: 3D 캐릭터 스폰 비활성화, DataStore 저장/불러오기, 리더스탯, 결과 검증

local DataStoreService = game:GetService("DataStoreService")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Config = require(Shared:WaitForChild("Config"))

-- 순수 2D UI 게임이므로 기본 3D 아바타 스폰을 끕니다.
Players.CharacterAutoLoads = false

-- Remote 폴더 및 통신 객체 생성
local remotesFolder = Instance.new("Folder")
remotesFolder.Name = Config.REMOTE_FOLDER_NAME
remotesFolder.Parent = ReplicatedStorage

local getSaveFunc = Instance.new("RemoteFunction")
getSaveFunc.Name = Config.GET_SAVE_FUNC
getSaveFunc.Parent = remotesFolder

local reportStageEvent = Instance.new("RemoteEvent")
reportStageEvent.Name = Config.REPORT_STAGE_EVENT
reportStageEvent.Parent = remotesFolder

type SaveData = {
	unlockedStage: number,
	totalCoins: number,
	highScore: number,
	stageBestScores: { [string]: number },
}

local saveStore: DataStore? = nil
do
	local ok, storeOrErr = pcall(function()
		return DataStoreService:GetDataStore(Config.DATASTORE_NAME)
	end)
	if ok then
		saveStore = storeOrErr
	else
		warn("[PixelBlade2D] DataStore 초기화 실패 (Studio에서는 Game Settings -> Security -> Enable Studio Access to API Services를 켜주세요):", storeOrErr)
	end
end

local sessionSaves: { [Player]: SaveData } = {}
local loadingFlags: { [Player]: boolean } = {}
local lastReportTimes: { [Player]: number } = {}

local function createDefaultSave(): SaveData
	return {
		unlockedStage = 1,
		totalCoins = 0,
		highScore = 0,
		stageBestScores = {},
	}
end

local function sanitizeSave(raw: any): SaveData
	local clean = createDefaultSave()
	if type(raw) ~= "table" then
		return clean
	end

	if type(raw.unlockedStage) == "number" then
		clean.unlockedStage = math.clamp(math.floor(raw.unlockedStage), 1, Config.MAX_STAGE_COUNT)
	end
	if type(raw.totalCoins) == "number" and raw.totalCoins >= 0 then
		clean.totalCoins = math.floor(raw.totalCoins)
	end
	if type(raw.highScore) == "number" and raw.highScore >= 0 then
		clean.highScore = math.floor(raw.highScore)
	end
	if type(raw.stageBestScores) == "table" then
		for k, v in pairs(raw.stageBestScores) do
			local idx = tonumber(k)
			if idx and idx >= 1 and idx <= Config.MAX_STAGE_COUNT and type(v) == "number" and v >= 0 then
				clean.stageBestScores[tostring(idx)] = math.floor(v)
			end
		end
	end

	return clean
end

local function cloneSave(save: SaveData): SaveData
	local bestCopy: { [string]: number } = {}
	for k, v in pairs(save.stageBestScores) do
		bestCopy[k] = v
	end
	return {
		unlockedStage = save.unlockedStage,
		totalCoins = save.totalCoins,
		highScore = save.highScore,
		stageBestScores = bestCopy,
	}
end

local function updateLeaderstats(player: Player, save: SaveData)
	local ls = player:FindFirstChild("leaderstats")
	if not ls then
		return
	end
	local stageVal = ls:FindFirstChild("Stage") :: IntValue?
	local scoreVal = ls:FindFirstChild("HighScore") :: IntValue?
	local coinsVal = ls:FindFirstChild("Coins") :: IntValue?
	if stageVal then
		stageVal.Value = save.unlockedStage
	end
	if scoreVal then
		scoreVal.Value = save.highScore
	end
	if coinsVal then
		coinsVal.Value = save.totalCoins
	end
end

local function savePlayerData(player: Player)
	local data = sessionSaves[player]
	if not data or not saveStore then
		return
	end
	local key = "player_" .. tostring(player.UserId)
	local ok, err = pcall(function()
		saveStore:SetAsync(key, data)
	end)
	if not ok then
		warn("[PixelBlade2D] DataStore 저장 실패:", player.Name, err)
	end
end

local function onPlayerAdded(player: Player)
	loadingFlags[player] = true

	local ls = Instance.new("Folder")
	ls.Name = "leaderstats"
	ls.Parent = player

	local stageVal = Instance.new("IntValue")
	stageVal.Name = "Stage"
	stageVal.Value = 1
	stageVal.Parent = ls

	local scoreVal = Instance.new("IntValue")
	scoreVal.Name = "HighScore"
	scoreVal.Value = 0
	scoreVal.Parent = ls

	local coinsVal = Instance.new("IntValue")
	coinsVal.Name = "Coins"
	coinsVal.Value = 0
	coinsVal.Parent = ls

	local loaded = createDefaultSave()
	if saveStore then
		local key = "player_" .. tostring(player.UserId)
		local ok, raw = pcall(function()
			return saveStore:GetAsync(key)
		end)
		if ok then
			loaded = sanitizeSave(raw)
		else
			warn("[PixelBlade2D] DataStore 불러오기 실패 (세션 임시 저장으로 진행):", player.Name, raw)
		end
	end

	sessionSaves[player] = loaded
	loadingFlags[player] = nil
	updateLeaderstats(player, loaded)
end

local function onPlayerRemoving(player: Player)
	savePlayerData(player)
	sessionSaves[player] = nil
	loadingFlags[player] = nil
	lastReportTimes[player] = nil
end

Players.PlayerAdded:Connect(onPlayerAdded)
Players.PlayerRemoving:Connect(onPlayerRemoving)
for _, existing in ipairs(Players:GetPlayers()) do
	task.spawn(onPlayerAdded, existing)
end

game:BindToClose(function()
	for _, player in ipairs(Players:GetPlayers()) do
		savePlayerData(player)
	end
end)

getSaveFunc.OnServerInvoke = function(player: Player)
	local deadline = os.clock() + 5
	while loadingFlags[player] and os.clock() < deadline do
		task.wait(0.05)
	end
	local save = sessionSaves[player] or createDefaultSave()
	return cloneSave(save)
end

reportStageEvent.OnServerEvent:Connect(function(player: Player, payload: any)
	if type(payload) ~= "table" then
		return
	end
	local now = os.clock()
	local last = lastReportTimes[player] or 0
	if now - last < 0.4 then
		return
	end
	lastReportTimes[player] = now

	local save = sessionSaves[player]
	if not save then
		return
	end

	local stageId = tonumber(payload.stageId)
	local coins = tonumber(payload.coins)
	local score = tonumber(payload.score)
	local cleared = payload.cleared == true

	if not stageId or not coins or not score then
		return
	end
	stageId = math.floor(stageId)
	if stageId < 1 or stageId > Config.MAX_STAGE_COUNT then
		return
	end
	if stageId > save.unlockedStage then
		return
	end

	coins = math.clamp(math.floor(coins), 0, 120)
	score = math.clamp(math.floor(score), 0, 50000)

	save.totalCoins += coins
	save.highScore = math.max(save.highScore, score)

	if cleared then
		local key = tostring(stageId)
		save.stageBestScores[key] = math.max(save.stageBestScores[key] or 0, score)
		if stageId >= save.unlockedStage and stageId < Config.MAX_STAGE_COUNT then
			save.unlockedStage = stageId + 1
		end
	end

	updateLeaderstats(player, save)
	if cleared then
		task.spawn(savePlayerData, player)
	end
end)
