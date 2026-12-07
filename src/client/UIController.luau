--!strict
-- UIController.luau
-- 16:9 레터박스 2D 뷰포트, 타이틀, 스테이지 선택, HUD, 보스 체력바, 모바일 터치 버튼, 결과창을 관리합니다.

local Players = game:GetService("Players")
local UserInputService = game:GetService("UserInputService")

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Shared = ReplicatedStorage:WaitForChild("Shared")
local Config = require(Shared:WaitForChild("Config"))
local Stages = require(Shared:WaitForChild("Stages"))

local SpriteRenderer = require(script.Parent:WaitForChild("SpriteRenderer"))
local InputController = require(script.Parent:WaitForChild("InputController"))

local UIController = {}
UIController.__index = UIController

export type SaveData = {
	unlockedStage: number,
	totalCoins: number,
	highScore: number,
	stageBestScores: { [string]: number },
}

export type UICallbacks = {
	onStartStage: (stageId: number) -> (),
	onResume: () -> (),
	onPauseRequested: () -> (),
	onRestartStage: () -> (),
	onReturnToMenu: () -> (),
}

local FONT = Enum.Font.Code
local COL_PANEL = Color3.fromRGB(22, 26, 42)
local COL_PANEL_DARK = Color3.fromRGB(14, 16, 28)
local COL_BORDER = Color3.fromRGB(232, 236, 248)
local COL_ACCENT = Color3.fromRGB(72, 168, 255)
local COL_GOLD = Color3.fromRGB(252, 206, 56)
local COL_GREEN = Color3.fromRGB(78, 212, 112)
local COL_RED = Color3.fromRGB(236, 72, 82)
local COL_TEXT = Color3.fromRGB(246, 248, 255)
local COL_MUTED = Color3.fromRGB(168, 178, 204)

local function addStroke(gui: GuiObject, color: Color3, thickness: number?)
	local stroke = Instance.new("UIStroke")
	stroke.Color = color
	stroke.Thickness = thickness or 2
	stroke.ApplyStrokeMode = Enum.ApplyStrokeMode.Border
	stroke.Parent = gui
	return stroke
end

local function makeLabel(parent: GuiObject, text: string, size: UDim2, pos: UDim2, textColor: Color3?, alignX: Enum.TextXAlignment?, zIndex: number?): TextLabel
	local lbl = Instance.new("TextLabel")
	lbl.Size = size
	lbl.Position = pos
	lbl.BackgroundTransparency = 1
	lbl.Font = FONT
	lbl.Text = text
	lbl.TextColor3 = textColor or COL_TEXT
	lbl.TextScaled = true
	lbl.TextXAlignment = alignX or Enum.TextXAlignment.Center
	lbl.ZIndex = zIndex or 51
	lbl.Parent = parent

	local constraint = Instance.new("UITextSizeConstraint")
	constraint.MaxTextSize = 24
	constraint.MinTextSize = 8
	constraint.Parent = lbl
	return lbl
end

local function makeButton(parent: GuiObject, text: string, size: UDim2, pos: UDim2, bgColor: Color3, onClick: () -> (), zIndex: number?): TextButton
	local btn = Instance.new("TextButton")
	btn.Size = size
	btn.Position = pos
	btn.BackgroundColor3 = bgColor
	btn.BorderSizePixel = 0
	btn.Font = FONT
	btn.Text = text
	btn.TextColor3 = COL_TEXT
	btn.TextScaled = true
	btn.AutoButtonColor = true
	btn.ZIndex = zIndex or 52
	btn.Parent = parent
	addStroke(btn, COL_BORDER, 2)

	local constraint = Instance.new("UITextSizeConstraint")
	constraint.MaxTextSize = 20
	constraint.MinTextSize = 8
	constraint.Parent = btn

	btn.Activated:Connect(onClick)
	return btn
end

function UIController.new(input: InputController.InputController, callbacks: UICallbacks)
	local player = Players.LocalPlayer
	local playerGui = player:WaitForChild("PlayerGui")

	local screenGui = Instance.new("ScreenGui")
	screenGui.Name = "PixelBlade2DGui"
	screenGui.IgnoreGuiInset = true
	screenGui.ResetOnSpawn = false
	screenGui.ZIndexBehavior = Enum.ZIndexBehavior.Sibling
	screenGui.Parent = playerGui

	local backdrop = Instance.new("Frame")
	backdrop.Name = "Backdrop"
	backdrop.Size = UDim2.fromScale(1, 1)
	backdrop.BackgroundColor3 = Color3.fromRGB(10, 12, 20)
	backdrop.BorderSizePixel = 0
	backdrop.Parent = screenGui

	local viewport = Instance.new("Frame")
	viewport.Name = "Viewport16x9"
	viewport.Size = UDim2.fromScale(1, 1)
	viewport.AnchorPoint = Vector2.new(0.5, 0.5)
	viewport.Position = UDim2.fromScale(0.5, 0.5)
	viewport.BackgroundColor3 = Color3.fromRGB(16, 20, 32)
	viewport.BorderSizePixel = 0
	viewport.ClipsDescendants = true
	viewport.Parent = backdrop

	local aspect = Instance.new("UIAspectRatioConstraint")
	aspect.AspectRatio = Config.VIRTUAL_WIDTH / Config.VIRTUAL_HEIGHT
	aspect.AspectType = Enum.AspectType.FitWithinMaxSize
	aspect.DominantAxis = Enum.DominantAxis.Width
	aspect.Parent = viewport

	local worldCanvas = Instance.new("Frame")
	worldCanvas.Name = "WorldCanvas"
	worldCanvas.Size = UDim2.fromScale(1, 1)
	worldCanvas.BackgroundTransparency = 1
	worldCanvas.ZIndex = 1
	worldCanvas.Parent = viewport

	local self = setmetatable({
		_input = input,
		_callbacks = callbacks,
		_screenGui = screenGui,
		_viewport = viewport,
		_worldCanvas = worldCanvas,
		_saveData = {
			unlockedStage = 1,
			totalCoins = 0,
			highScore = 0,
			stageBestScores = {},
		} :: SaveData,
		_currentStageId = 1,
		_inGameplay = false,
		_touchOverride = nil :: boolean?,
		_connections = {} :: { RBXScriptConnection },

		_hud = nil :: Frame?,
		_heartIcons = {} :: { SpriteRenderer.SpriteHandle },
		_stageTitleLbl = nil :: TextLabel?,
		_coinLbl = nil :: TextLabel?,
		_scoreLbl = nil :: TextLabel?,
		_bossBar = nil :: Frame?,
		_bossFill = nil :: Frame?,
		_bossHpLbl = nil :: TextLabel?,
		_touchLayer = nil :: Frame?,
		_titleScreen = nil :: Frame?,
		_titleStatsLbl = nil :: TextLabel?,
		_stageSelect = nil :: Frame?,
		_stageCards = {} :: { { card: Frame, lockText: TextLabel, bestText: TextLabel, playBtn: TextButton, lockIcon: SpriteRenderer.SpriteHandle, crownIcon: SpriteRenderer.SpriteHandle } },
		_modalOverlay = nil :: Frame?,
		_modalTitle = nil :: TextLabel?,
		_modalBody = nil :: TextLabel?,
		_modalButtons = nil :: Frame?,
	}, UIController)

	self:_buildHUD()
	self:_buildTouchControls()
	self:_buildTitleScreen()
	self:_buildStageSelect()
	self:_buildModalOverlay()

	self:showTitle()
	return self
end

function UIController:getWorldCanvas(): Frame
	return self._worldCanvas
end

function UIController:setSaveData(save: SaveData)
	self._saveData = save
	if self._titleStatsLbl then
		self._titleStatsLbl.Text = string.format(
			"최고 점수: %d   |   총 코인: %d   |   해금 스테이지: %d / %d",
			save.highScore or 0,
			save.totalCoins or 0,
			save.unlockedStage or 1,
			Config.MAX_STAGE_COUNT
		)
	end
	self:_refreshStageSelect()
end

function UIController:_isTouchVisible(): boolean
	if not self._inGameplay then
		return false
	end
	if self._touchOverride ~= nil then
		return self._touchOverride
	end
	return UserInputService.TouchEnabled
end

function UIController:_updateTouchVisibility()
	if self._touchLayer then
		self._touchLayer.Visible = self:_isTouchVisible()
	end
end

function UIController:_buildHUD()
	local hud = Instance.new("Frame")
	hud.Name = "HUD"
	hud.Size = UDim2.fromScale(1, 1)
	hud.BackgroundTransparency = 1
	hud.ZIndex = 40
	hud.Visible = false
	hud.Parent = self._viewport
	self._hud = hud

	-- 상단 바 좌측: 하트 3개 + 스테이지 이름
	local topLeft = Instance.new("Frame")
	topLeft.Size = UDim2.fromScale(0.46, 0.14)
	topLeft.Position = UDim2.fromScale(0.02, 0.02)
	topLeft.BackgroundColor3 = Color3.fromRGB(14, 16, 28)
	topLeft.BackgroundTransparency = 0.25
	topLeft.BorderSizePixel = 0
	topLeft.ZIndex = 41
	topLeft.Parent = hud
	addStroke(topLeft, Color3.fromRGB(64, 74, 102), 1)

	for i = 1, Config.MAX_HEARTS do
		local hIcon = SpriteRenderer.createSprite(topLeft, "ui_heart_full", 42)
		SpriteRenderer.setScaleRect(hIcon, 0.02 + (i - 1) * 0.12, 0.15, 0.10, 0.70)
		table.insert(self._heartIcons, hIcon)
	end

	self._stageTitleLbl = makeLabel(
		topLeft,
		"1. 에메랄드 초원",
		UDim2.fromScale(0.58, 0.8),
		UDim2.fromScale(0.40, 0.1),
		COL_TEXT,
		Enum.TextXAlignment.Left,
		42
	)

	-- 상단 바 우측: 코인 + 점수 + 터치패드 토글 + 일시정지
	local topRight = Instance.new("Frame")
	topRight.Size = UDim2.fromScale(0.46, 0.14)
	topRight.Position = UDim2.fromScale(0.52, 0.02)
	topRight.BackgroundColor3 = Color3.fromRGB(14, 16, 28)
	topRight.BackgroundTransparency = 0.25
	topRight.BorderSizePixel = 0
	topRight.ZIndex = 41
	topRight.Parent = hud
	addStroke(topRight, Color3.fromRGB(64, 74, 102), 1)

	local coinIcon = SpriteRenderer.createSprite(topRight, "ui_coin", 42)
	SpriteRenderer.setScaleRect(coinIcon, 0.02, 0.18, 0.09, 0.64)

	self._coinLbl = makeLabel(
		topRight,
		"x0",
		UDim2.fromScale(0.18, 0.8),
		UDim2.fromScale(0.12, 0.1),
		COL_GOLD,
		Enum.TextXAlignment.Left,
		42
	)

	self._scoreLbl = makeLabel(
		topRight,
		"SCORE 0",
		UDim2.fromScale(0.38, 0.8),
		UDim2.fromScale(0.30, 0.1),
		COL_TEXT,
		Enum.TextXAlignment.Right,
		42
	)

	makeButton(topRight, "PAD", UDim2.fromScale(0.13, 0.74), UDim2.fromScale(0.70, 0.13), Color3.fromRGB(48, 56, 86), function()
		if self._touchOverride == nil then
			self._touchOverride = not UserInputService.TouchEnabled
		else
			self._touchOverride = not self._touchOverride
		end
		self:_updateTouchVisibility()
	end, 43)

	makeButton(topRight, "II", UDim2.fromScale(0.13, 0.74), UDim2.fromScale(0.85, 0.13), Color3.fromRGB(68, 52, 82), function()
		self._callbacks.onPauseRequested()
	end, 43)

	-- 보스 체력 바 (스테이지 3 보스전 진입 시 표시)
	local bossBar = Instance.new("Frame")
	bossBar.Name = "BossBar"
	bossBar.Size = UDim2.fromScale(0.56, 0.11)
	bossBar.Position = UDim2.fromScale(0.22, 0.86)
	bossBar.BackgroundColor3 = COL_PANEL_DARK
	bossBar.BackgroundTransparency = 0.15
	bossBar.BorderSizePixel = 0
	bossBar.ZIndex = 42
	bossBar.Visible = false
	bossBar.Parent = hud
	addStroke(bossBar, COL_GOLD, 2)
	self._bossBar = bossBar

	makeLabel(bossBar, Config.BOSS_NAME, UDim2.fromScale(0.60, 0.44), UDim2.fromScale(0.03, 0.04), COL_GOLD, Enum.TextXAlignment.Left, 43)
	self._bossHpLbl = makeLabel(bossBar, "14 / 14", UDim2.fromScale(0.34, 0.44), UDim2.fromScale(0.63, 0.04), COL_TEXT, Enum.TextXAlignment.Right, 43)

	local track = Instance.new("Frame")
	track.Size = UDim2.fromScale(0.94, 0.36)
	track.Position = UDim2.fromScale(0.03, 0.54)
	track.BackgroundColor3 = Color3.fromRGB(48, 18, 22)
	track.BorderSizePixel = 0
	track.ZIndex = 43
	track.Parent = bossBar

	local fill = Instance.new("Frame")
	fill.Size = UDim2.fromScale(1, 1)
	fill.BackgroundColor3 = COL_RED
	fill.BorderSizePixel = 0
	fill.ZIndex = 44
	fill.Parent = track
	self._bossFill = fill
end

function UIController:_bindTouchBtn(btn: TextButton, name: string)
	local activeInput: InputObject? = nil

	local function press(inputObj: InputObject)
		if activeInput ~= nil then
			return
		end
		activeInput = inputObj
		btn.BackgroundTransparency = 0.1
		self._input:setTouchButton(name, true)
	end

	local function release()
		if activeInput == nil then
			return
		end
		activeInput = nil
		btn.BackgroundTransparency = 0.35
		self._input:setTouchButton(name, false)
	end

	btn.InputBegan:Connect(function(inputObj: InputObject)
		if inputObj.UserInputType == Enum.UserInputType.Touch or inputObj.UserInputType == Enum.UserInputType.MouseButton1 then
			press(inputObj)
		end
	end)

	local endedConn = UserInputService.InputEnded:Connect(function(inputObj: InputObject)
		if inputObj == activeInput then
			release()
		end
	end)
	table.insert(self._connections, endedConn)

	btn.MouseLeave:Connect(function()
		if not UserInputService.TouchEnabled then
			release()
		end
	end)
end

function UIController:_buildTouchControls()
	local layer = Instance.new("Frame")
	layer.Name = "TouchControls"
	layer.Size = UDim2.fromScale(1, 1)
	layer.BackgroundTransparency = 1
	layer.ZIndex = 45
	layer.Visible = false
	layer.Parent = self._viewport
	self._touchLayer = layer

	local function createPadBtn(text: string, size: UDim2, pos: UDim2, color: Color3, name: string)
		local b = Instance.new("TextButton")
		b.Size = size
		b.Position = pos
		b.BackgroundColor3 = color
		b.BackgroundTransparency = 0.35
		b.BorderSizePixel = 0
		b.Font = FONT
		b.Text = text
		b.TextColor3 = COL_TEXT
		b.TextScaled = true
		b.AutoButtonColor = false
		b.ZIndex = 46
		b.Parent = layer
		addStroke(b, COL_BORDER, 1)

		local tc = Instance.new("UITextSizeConstraint")
		tc.MaxTextSize = 18
		tc.MinTextSize = 8
		tc.Parent = b

		self:_bindTouchBtn(b, name)
	end

	-- 좌측 방향 버튼 (◀, ▼, ▶)
	createPadBtn("◀", UDim2.fromScale(0.095, 0.16), UDim2.fromScale(0.025, 0.78), Color3.fromRGB(48, 62, 92), "left")
	createPadBtn("▼", UDim2.fromScale(0.085, 0.14), UDim2.fromScale(0.13, 0.80), Color3.fromRGB(58, 72, 104), "down")
	createPadBtn("▶", UDim2.fromScale(0.095, 0.16), UDim2.fromScale(0.225, 0.78), Color3.fromRGB(48, 62, 92), "right")

	-- 우측 액션 버튼 (POGO 하단 베기, ATK 전방 베기, JUMP 점프)
	createPadBtn("POGO", UDim2.fromScale(0.095, 0.14), UDim2.fromScale(0.75, 0.62), Color3.fromRGB(168, 92, 42), "pogo")
	createPadBtn("ATK", UDim2.fromScale(0.105, 0.16), UDim2.fromScale(0.73, 0.79), Color3.fromRGB(204, 62, 72), "attack")
	createPadBtn("JUMP", UDim2.fromScale(0.115, 0.18), UDim2.fromScale(0.855, 0.77), Color3.fromRGB(52, 146, 224), "jump")
end

function UIController:_buildTitleScreen()
	local frame = Instance.new("Frame")
	frame.Name = "TitleScreen"
	frame.Size = UDim2.fromScale(1, 1)
	frame.BackgroundColor3 = Color3.fromRGB(18, 24, 42)
	frame.BorderSizePixel = 0
	frame.ZIndex = 50
	frame.Parent = self._viewport
	self._titleScreen = frame

	local grad = Instance.new("UIGradient")
	grad.Color = ColorSequence.new(Color3.fromRGB(28, 42, 78), Color3.fromRGB(16, 18, 32))
	grad.Rotation = 90
	grad.Parent = frame

	local box = Instance.new("Frame")
	box.Size = UDim2.fromScale(0.84, 0.84)
	box.Position = UDim2.fromScale(0.08, 0.08)
	box.BackgroundColor3 = COL_PANEL
	box.BackgroundTransparency = 0.1
	box.BorderSizePixel = 0
	box.ZIndex = 51
	box.Parent = frame
	addStroke(box, COL_GOLD, 2)

	local swordIcon = SpriteRenderer.createSprite(box, "ui_sword", 52)
	SpriteRenderer.setScaleRect(swordIcon, 0.45, 0.06, 0.10, 0.16)

	makeLabel(box, "PIXEL BLADE 2D", UDim2.fromScale(0.9, 0.16), UDim2.fromScale(0.05, 0.22), COL_GOLD, Enum.TextXAlignment.Center, 52)
	makeLabel(box, "16-BIT 레트로 횡스크롤 액션 플랫포머", UDim2.fromScale(0.9, 0.09), UDim2.fromScale(0.05, 0.37), COL_MUTED, Enum.TextXAlignment.Center, 52)

	self._titleStatsLbl = makeLabel(
		box,
		"최고 점수: 0   |   총 코인: 0   |   해금 스테이지: 1 / 3",
		UDim2.fromScale(0.9, 0.08),
		UDim2.fromScale(0.05, 0.47),
		COL_GREEN,
		Enum.TextXAlignment.Center,
		52
	)

	makeButton(box, "▶  게임 시작", UDim2.fromScale(0.36, 0.14), UDim2.fromScale(0.12, 0.59), COL_ACCENT, function()
		local targetStage = math.clamp(self._saveData.unlockedStage or 1, 1, Config.MAX_STAGE_COUNT)
		self._callbacks.onStartStage(targetStage)
	end, 52)

	makeButton(box, "스테이지 선택", UDim2.fromScale(0.36, 0.14), UDim2.fromScale(0.52, 0.59), Color3.fromRGB(76, 88, 134), function()
		self:showStageSelect()
	end, 52)

	makeLabel(
		box,
		"[조작] 이동: A/D, ◀▶ | 점프/2단점프: Space, Z | 검 베기: J, X, 클릭 | 가시 포고: 공중 S+공격",
		UDim2.fromScale(0.94, 0.14),
		UDim2.fromScale(0.03, 0.80),
		COL_MUTED,
		Enum.TextXAlignment.Center,
		52
	)
end

function UIController:_buildStageSelect()
	local frame = Instance.new("Frame")
	frame.Name = "StageSelectScreen"
	frame.Size = UDim2.fromScale(1, 1)
	frame.BackgroundColor3 = Color3.fromRGB(16, 20, 36)
	frame.BorderSizePixel = 0
	frame.ZIndex = 50
	frame.Visible = false
	frame.Parent = self._viewport
	self._stageSelect = frame

	makeLabel(frame, "스테이지 선택", UDim2.fromScale(0.6, 0.11), UDim2.fromScale(0.2, 0.04), COL_GOLD, Enum.TextXAlignment.Center, 51)

	makeButton(frame, "◀ 타이틀", UDim2.fromScale(0.16, 0.10), UDim2.fromScale(0.03, 0.04), Color3.fromRGB(64, 72, 102), function()
		self:showTitle()
	end, 52)

	for idx, stage in ipairs(Stages.List) do
		local card = Instance.new("Frame")
		card.Size = UDim2.fromScale(0.29, 0.72)
		card.Position = UDim2.fromScale(0.035 + (idx - 1) * 0.32, 0.20)
		card.BackgroundColor3 = COL_PANEL
		card.BorderSizePixel = 0
		card.ZIndex = 51
		card.Parent = frame
		addStroke(card, stage.theme.skyTop, 2)

		local header = Instance.new("Frame")
		header.Size = UDim2.fromScale(1, 0.22)
		header.BackgroundColor3 = stage.theme.skyTop
		header.BorderSizePixel = 0
		header.ZIndex = 52
		header.Parent = card

		local crownIcon = SpriteRenderer.createSprite(header, "ui_crown", 53)
		SpriteRenderer.setScaleRect(crownIcon, 0.80, 0.15, 0.15, 0.70)

		local lockIcon = SpriteRenderer.createSprite(header, "ui_lock", 53)
		SpriteRenderer.setScaleRect(lockIcon, 0.80, 0.15, 0.15, 0.70)

		makeLabel(card, stage.name, UDim2.fromScale(0.92, 0.14), UDim2.fromScale(0.04, 0.25), COL_TEXT, Enum.TextXAlignment.Center, 52)
		makeLabel(card, stage.subtitle, UDim2.fromScale(0.90, 0.18), UDim2.fromScale(0.05, 0.40), COL_MUTED, Enum.TextXAlignment.Center, 52)

		local bestLbl = makeLabel(card, "최고 점수: 0", UDim2.fromScale(0.90, 0.10), UDim2.fromScale(0.05, 0.62), COL_GOLD, Enum.TextXAlignment.Center, 52)
		local lockLbl = makeLabel(card, "도전 가능", UDim2.fromScale(0.90, 0.08), UDim2.fromScale(0.05, 0.72), COL_GREEN, Enum.TextXAlignment.Center, 52)

		local playBtn = makeButton(card, "플레이", UDim2.fromScale(0.76, 0.14), UDim2.fromScale(0.12, 0.82), COL_ACCENT, function()
			if stage.id <= (self._saveData.unlockedStage or 1) then
				self._callbacks.onStartStage(stage.id)
			end
		end, 53)

		table.insert(self._stageCards, {
			card = card,
			lockText = lockLbl,
			bestText = bestLbl,
			playBtn = playBtn,
			lockIcon = lockIcon,
			crownIcon = crownIcon,
		})
	end

	self:_refreshStageSelect()
end

function UIController:_refreshStageSelect()
	local unlocked = self._saveData.unlockedStage or 1
	local bestMap = self._saveData.stageBestScores or {}

	for idx, entry in ipairs(self._stageCards) do
		local best = bestMap[tostring(idx)] or 0
		local isUnlocked = idx <= unlocked
		local isCleared = best > 0

		entry.bestText.Text = string.format("최고 점수: %d", best)
		SpriteRenderer.setVisible(entry.lockIcon, not isUnlocked)
		SpriteRenderer.setVisible(entry.crownIcon, isCleared)

		if isUnlocked then
			entry.lockText.Text = if isCleared then "클리어 완료!" else "도전 가능"
			entry.lockText.TextColor3 = if isCleared then COL_GOLD else COL_GREEN
			entry.playBtn.Text = "플레이"
			entry.playBtn.BackgroundColor3 = COL_ACCENT
			entry.playBtn.Active = true
		else
			entry.lockText.Text = "이전 스테이지 클리어 필요"
			entry.lockText.TextColor3 = COL_RED
			entry.playBtn.Text = "잠김"
			entry.playBtn.BackgroundColor3 = Color3.fromRGB(64, 68, 84)
			entry.playBtn.Active = false
		end
	end
end

function UIController:_buildModalOverlay()
	local overlay = Instance.new("Frame")
	overlay.Name = "ModalOverlay"
	overlay.Size = UDim2.fromScale(1, 1)
	overlay.BackgroundColor3 = Color3.fromRGB(8, 10, 18)
	overlay.BackgroundTransparency = 0.30
	overlay.BorderSizePixel = 0
	overlay.ZIndex = 60
	overlay.Visible = false
	overlay.Parent = self._viewport
	self._modalOverlay = overlay

	local box = Instance.new("Frame")
	box.Size = UDim2.fromScale(0.64, 0.64)
	box.Position = UDim2.fromScale(0.18, 0.18)
	box.BackgroundColor3 = COL_PANEL
	box.BorderSizePixel = 0
	box.ZIndex = 61
	box.Parent = overlay
	addStroke(box, COL_BORDER, 2)

	self._modalTitle = makeLabel(box, "PAUSED", UDim2.fromScale(0.90, 0.18), UDim2.fromScale(0.05, 0.08), COL_GOLD, Enum.TextXAlignment.Center, 62)
	self._modalBody = makeLabel(box, "", UDim2.fromScale(0.88, 0.34), UDim2.fromScale(0.06, 0.28), COL_TEXT, Enum.TextXAlignment.Center, 62)

	local btns = Instance.new("Frame")
	btns.Size = UDim2.fromScale(0.90, 0.32)
	btns.Position = UDim2.fromScale(0.05, 0.63)
	btns.BackgroundTransparency = 1
	btns.ZIndex = 62
	btns.Parent = box
	self._modalButtons = btns
end

function UIController:_clearModalButtons()
	if not self._modalButtons then
		return
	end
	for _, child in ipairs(self._modalButtons:GetChildren()) do
		child:Destroy()
	end
end

function UIController:showTitle()
	self._inGameplay = false
	self:_updateTouchVisibility()
	if self._hud then
		self._hud.Visible = false
	end
	if self._bossBar then
		self._bossBar.Visible = false
	end
	if self._modalOverlay then
		self._modalOverlay.Visible = false
	end
	if self._stageSelect then
		self._stageSelect.Visible = false
	end
	if self._titleScreen then
		self._titleScreen.Visible = true
	end
end

function UIController:showStageSelect()
	self._inGameplay = false
	self:_updateTouchVisibility()
	self:_refreshStageSelect()
	if self._hud then
		self._hud.Visible = false
	end
	if self._modalOverlay then
		self._modalOverlay.Visible = false
	end
	if self._titleScreen then
		self._titleScreen.Visible = false
	end
	if self._stageSelect then
		self._stageSelect.Visible = true
	end
end

function UIController:showGameplay(stageId: number)
	self._currentStageId = stageId
	self._inGameplay = true
	self:_updateTouchVisibility()
	if self._titleScreen then
		self._titleScreen.Visible = false
	end
	if self._stageSelect then
		self._stageSelect.Visible = false
	end
	if self._modalOverlay then
		self._modalOverlay.Visible = false
	end
	if self._bossBar then
		self._bossBar.Visible = false
	end
	if self._hud then
		self._hud.Visible = true
	end
end

function UIController:updateHUD(hearts: number, _maxHearts: number, coins: number, score: number, stageName: string)
	for i, icon in ipairs(self._heartIcons) do
		SpriteRenderer.setSprite(icon, if i <= hearts then "ui_heart_full" else "ui_heart_empty", 1)
	end
	if self._stageTitleLbl then
		self._stageTitleLbl.Text = stageName
	end
	if self._coinLbl then
		self._coinLbl.Text = "x" .. tostring(coins)
	end
	if self._scoreLbl then
		self._scoreLbl.Text = "SCORE " .. tostring(score)
	end
end

function UIController:showBossBar(hp: number, maxHp: number)
	if self._bossBar then
		self._bossBar.Visible = true
	end
	self:updateBossBar(hp, maxHp)
end

function UIController:updateBossBar(hp: number, maxHp: number)
	if self._bossFill then
		local ratio = math.clamp(hp / math.max(1, maxHp), 0, 1)
		self._bossFill.Size = UDim2.fromScale(ratio, 1)
	end
	if self._bossHpLbl then
		self._bossHpLbl.Text = string.format("%d / %d", math.max(0, hp), maxHp)
	end
end

function UIController:hideBossBar()
	if self._bossBar then
		self._bossBar.Visible = false
	end
end

function UIController:hideModal()
	if self._modalOverlay then
		self._modalOverlay.Visible = false
	end
end

function UIController:showPauseModal()
	self:_clearModalButtons()
	if self._modalTitle then
		self._modalTitle.Text = "일시 정지"
		self._modalTitle.TextColor3 = COL_GOLD
	end
	if self._modalBody then
		self._modalBody.Text = "공중에서 아래(S) + 공격으로\n가시와 적을 밟고 튀어오를 수 있어요!"
	end
	if self._modalButtons then
		makeButton(self._modalButtons, "계속하기", UDim2.fromScale(0.30, 0.72), UDim2.fromScale(0.02, 0.14), COL_GREEN, function()
			self:hideModal()
			self._callbacks.onResume()
		end, 63)
		makeButton(self._modalButtons, "다시 시작", UDim2.fromScale(0.30, 0.72), UDim2.fromScale(0.35, 0.14), COL_ACCENT, function()
			self:hideModal()
			self._callbacks.onRestartStage()
		end, 63)
		makeButton(self._modalButtons, "스테이지", UDim2.fromScale(0.30, 0.72), UDim2.fromScale(0.68, 0.14), Color3.fromRGB(78, 86, 122), function()
			self._callbacks.onReturnToMenu()
			self:showStageSelect()
		end, 63)
	end
	if self._modalOverlay then
		self._modalOverlay.Visible = true
	end
end

function UIController:showStageClearModal(result: { stageId: number, coins: number, score: number, timeSec: number })
	self:_clearModalButtons()
	local isFinalStage = result.stageId >= Config.MAX_STAGE_COUNT

	if self._modalTitle then
		self._modalTitle.Text = if isFinalStage then "ALL CLEAR! 승리!" else "STAGE CLEAR!"
		self._modalTitle.TextColor3 = COL_GOLD
	end
	if self._modalBody then
		local extra = if isFinalStage then "\n화염왕 마그마 골렘을 물리쳤습니다!" else ""
		self._modalBody.Text = string.format(
			"점수: %d점   |   코인: %d개   |   시간: %.1f초%s",
			result.score,
			result.coins,
			result.timeSec,
			extra
		)
	end
	if self._modalButtons then
		if not isFinalStage then
			makeButton(self._modalButtons, "다음 스테이지", UDim2.fromScale(0.32, 0.72), UDim2.fromScale(0.01, 0.14), COL_GREEN, function()
				self._callbacks.onStartStage(result.stageId + 1)
			end, 63)
			makeButton(self._modalButtons, "다시 도전", UDim2.fromScale(0.30, 0.72), UDim2.fromScale(0.35, 0.14), COL_ACCENT, function()
				self._callbacks.onRestartStage()
			end, 63)
			makeButton(self._modalButtons, "스테이지", UDim2.fromScale(0.30, 0.72), UDim2.fromScale(0.68, 0.14), Color3.fromRGB(78, 86, 122), function()
				self._callbacks.onReturnToMenu()
				self:showStageSelect()
			end, 63)
		else
			makeButton(self._modalButtons, "다시 도전", UDim2.fromScale(0.45, 0.72), UDim2.fromScale(0.03, 0.14), COL_ACCENT, function()
				self._callbacks.onRestartStage()
			end, 63)
			makeButton(self._modalButtons, "스테이지 선택", UDim2.fromScale(0.45, 0.72), UDim2.fromScale(0.52, 0.14), COL_GOLD, function()
				self._callbacks.onReturnToMenu()
				self:showStageSelect()
			end, 63)
		end
	end
	if self._modalOverlay then
		self._modalOverlay.Visible = true
	end
end

function UIController:showGameOverModal(result: { stageId: number, coins: number, score: number })
	self:_clearModalButtons()
	if self._modalTitle then
		self._modalTitle.Text = "GAME OVER"
		self._modalTitle.TextColor3 = COL_RED
	end
	if self._modalBody then
		self._modalBody.Text = string.format("아쉽네요! 이번 점수: %d점  |  코인: %d개", result.score, result.coins)
	end
	if self._modalButtons then
		makeButton(self._modalButtons, "다시 도전", UDim2.fromScale(0.45, 0.72), UDim2.fromScale(0.03, 0.14), COL_ACCENT, function()
			self._callbacks.onRestartStage()
		end, 63)
		makeButton(self._modalButtons, "스테이지 선택", UDim2.fromScale(0.45, 0.72), UDim2.fromScale(0.52, 0.14), Color3.fromRGB(78, 86, 122), function()
			self._callbacks.onReturnToMenu()
			self:showStageSelect()
		end, 63)
	end
	if self._modalOverlay then
		self._modalOverlay.Visible = true
	end
end

function UIController:destroy()
	for _, c in ipairs(self._connections) do
		c:Disconnect()
	end
	table.clear(self._connections)
	self._screenGui:Destroy()
end

return UIController
