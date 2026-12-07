--!strict
-- init.server.luau
-- DungeonFX 2D 서버: 3D 캐릭터 스폰 비활성화, DataStore 저장/불러오기, 리더스탯, 결과 검증

local DataStoreService = game:GetService("DataStoreService")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Config = require(Shared:WaitForChild("Config"))

Players.CharacterAutoLoads = false

local remotesFolder = Instance.new("Folder")
remotesFolder.Name = Config.REMOTE_FOLDER_NAME
remotesFolder.Parent = ReplicatedStorage

local getSaveFunc = Instance.new("RemoteFunction")
getSaveFunc.Name = Config.GET_SAVE_FUNC
getSaveFunc.Parent = remotesFolder

local reportFloorEvent = Instance.new("RemoteEvent")
reportFloorEvent.Name = Config.REPORT_FLOOR_EVENT
reportFloorEvent.Parent = remotesFolder

type SaveData = {
	unlockedFloor: number,
	totalGold: number,
	highScore: number,
	floorBestScores: { [string]: number },
}

local saveStore: DataStore? = nil
do
	local ok, storeOrErr = pcall(function()
		return DataStoreService:GetDataStore(Config.DATASTORE_NAME)
	end)
	if ok then
		saveStore = storeOrErr
	else
		warn("[DungeonFX2D] DataStore 초기화 실패 (Studio에서는 Game Settings -> Security -> Enable Studio Access to API Services를 켜주세요):", storeOrErr)
	end
end

local sessionSaves: { [Player]: SaveData } = {}
local loadingFlags: { [Player]: boolean } = {}
local lastReportTimes: { [Player]: number } = {}

local function createDefaultSave(): SaveData
	return {
		unlockedFloor = 1,
		totalGold = 0,
		highScore = 0,
		floorBestScores = {},
	}
end

local function sanitizeSave(raw: any): SaveData
	local clean = createDefaultSave()
	if type(raw) ~= "table" then
		return clean
	end

	if type(raw.unlockedFloor) == "number" then
		clean.unlockedFloor = math.clamp(math.floor(raw.unlockedFloor), 1, Config.MAX_FLOOR_COUNT)
	end
	if type(raw.totalGold) == "number" and raw.totalGold >= 0 then
		clean.totalGold = math.floor(raw.totalGold)
	end
	if type(raw.highScore) == "number" and raw.highScore >= 0 then
		clean.highScore = math.floor(raw.highScore)
	end
	if type(raw.floorBestScores) == "table" then
		for k, v in pairs(raw.floorBestScores) do
			local idx = tonumber(k)
			if idx and idx >= 1 and idx <= Config.MAX_FLOOR_COUNT and type(v) == "number" and v >= 0 then
				clean.floorBestScores[tostring(idx)] = math.floor(v)
			end
		end
	end
	return clean
end

local function cloneSave(save: SaveData): SaveData
	local copy: { [string]: number } = {}
	for k, v in pairs(save.floorBestScores) do
		copy[k] = v
	end
	return {
		unlockedFloor = save.unlockedFloor,
		totalGold = save.totalGold,
		highScore = save.highScore,
		floorBestScores = copy,
	}
end

local function updateLeaderstats(player: Player, save: SaveData)
	local ls = player:FindFirstChild("leaderstats")
	if not ls then
		return
	end
	local fl = ls:FindFirstChild("Floor") :: IntValue?
	local hs = ls:FindFirstChild("HighScore") :: IntValue?
	local gd = ls:FindFirstChild("Gold") :: IntValue?
	if fl then fl.Value = save.unlockedFloor end
	if hs then hs.Value = save.highScore end
	if gd then gd.Value = save.totalGold end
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
		warn("[DungeonFX2D] DataStore 저장 실패:", player.Name, err)
	end
end

local function onPlayerAdded(player: Player)
	loadingFlags[player] = true

	local ls = Instance.new("Folder")
	ls.Name = "leaderstats"
	ls.Parent = player

	local fl = Instance.new("IntValue")
	fl.Name = "Floor"
	fl.Value = 1
	fl.Parent = ls

	local hs = Instance.new("IntValue")
	hs.Name = "HighScore"
	hs.Value = 0
	hs.Parent = ls

	local gd = Instance.new("IntValue")
	gd.Name = "Gold"
	gd.Value = 0
	gd.Parent = ls

	local loaded = createDefaultSave()
	if saveStore then
		local key = "player_" .. tostring(player.UserId)
		local ok, raw = pcall(function()
			return saveStore:GetAsync(key)
		end)
		if ok then
			loaded = sanitizeSave(raw)
		else
			warn("[DungeonFX2D] DataStore 불러오기 실패:", player.Name, raw)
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
for _, p in ipairs(Players:GetPlayers()) do
	task.spawn(onPlayerAdded, p)
end

game:BindToClose(function()
	for _, p in ipairs(Players:GetPlayers()) do
		savePlayerData(p)
	end
end)

getSaveFunc.OnServerInvoke = function(player: Player)
	local deadline = os.clock() + 5
	while loadingFlags[player] and os.clock() < deadline do
		task.wait(0.05)
	end
	return cloneSave(sessionSaves[player] or createDefaultSave())
end

reportFloorEvent.OnServerEvent:Connect(function(player: Player, payload: any)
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

	local floorId = tonumber(payload.floorId)
	local gold = tonumber(payload.gold)
	local score = tonumber(payload.score)
	local cleared = payload.cleared == true
	if not floorId or not gold or not score then
		return
	end

	floorId = math.floor(floorId)
	if floorId < 1 or floorId > Config.MAX_FLOOR_COUNT or floorId > save.unlockedFloor then
		return
	end

	gold = math.clamp(math.floor(gold), 0, 500)
	score = math.clamp(math.floor(score), 0, 100000)

	save.totalGold += gold
	save.highScore = math.max(save.highScore, score)

	if cleared then
		local key = tostring(floorId)
		save.floorBestScores[key] = math.max(save.floorBestScores[key] or 0, score)
		if floorId >= save.unlockedFloor and floorId < Config.MAX_FLOOR_COUNT then
			save.unlockedFloor = floorId + 1
		end
	end

	updateLeaderstats(player, save)
	if cleared then
		task.spawn(savePlayerData, player)
	end
end)
