--!strict
-- UIController.luau
-- DungeonFX 2D UI: 타이틀, 3층 선택, RPG HUD(HP/MP/EXP/스킬바/보스바), 레벨업 유물 선택창, 모바일 가상 조이스틱

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local UserInputService = game:GetService("UserInputService")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Config = require(Shared:WaitForChild("Config"))
local Dungeons = require(Shared:WaitForChild("Dungeons"))

local SpriteRenderer = require(script.Parent:WaitForChild("SpriteRenderer"))
local InputController = require(script.Parent:WaitForChild("InputController"))
local DungeonEngine = require(script.Parent:WaitForChild("DungeonEngine"))

local UIController = {}
UIController.__index = UIController

export type SaveData = {
	unlockedFloor: number,
	totalGold: number,
	highScore: number,
	floorBestScores: { [string]: number },
}

export type UICallbacks = {
	onStartFloor: (floorId: number) -> (),
	onResume: () -> (),
	onPauseRequested: () -> (),
	onRestartFloor: () -> (),
	onReturnToMenu: () -> (),
	onPickRelic: (relicId: string) -> (),
}

local FONT = Enum.Font.Code
local COL_PANEL = Color3.fromRGB(20, 22, 36)
local COL_DARK = Color3.fromRGB(12, 13, 22)
local COL_BORDER = Color3.fromRGB(224, 228, 244)
local COL_GOLD = Color3.fromRGB(252, 204, 56)
local COL_RED = Color3.fromRGB(226, 62, 74)
local COL_BLUE = Color3.fromRGB(64, 152, 246)
local COL_GREEN = Color3.fromRGB(78, 214, 118)
local COL_PURPLE = Color3.fromRGB(172, 92, 244)
local COL_TEXT = Color3.fromRGB(246, 248, 255)
local COL_MUTED = Color3.fromRGB(164, 174, 202)

local function addStroke(gui: GuiObject, color: Color3, thickness: number?)
	local s = Instance.new("UIStroke")
	s.Color = color
	s.Thickness = thickness or 2
	s.ApplyStrokeMode = Enum.ApplyStrokeMode.Border
	s.Parent = gui
	return s
end

local function makeLabel(parent: GuiObject, text: string, size: UDim2, pos: UDim2, color: Color3?, alignX: Enum.TextXAlignment?, zIndex: number?): TextLabel
	local lbl = Instance.new("TextLabel")
	lbl.Size = size
	lbl.Position = pos
	lbl.BackgroundTransparency = 1
	lbl.Font = FONT
	lbl.Text = text
	lbl.TextColor3 = color or COL_TEXT
	lbl.TextScaled = true
	lbl.TextXAlignment = alignX or Enum.TextXAlignment.Center
	lbl.ZIndex = zIndex or 51
	lbl.Parent = parent

	local tc = Instance.new("UITextSizeConstraint")
	tc.MaxTextSize = 22
	tc.MinTextSize = 8
	tc.Parent = lbl
	return lbl
end

local function makeButton(parent: GuiObject, text: string, size: UDim2, pos: UDim2, bg: Color3, onClick: () -> (), zIndex: number?): TextButton
	local btn = Instance.new("TextButton")
	btn.Size = size
	btn.Position = pos
	btn.BackgroundColor3 = bg
	btn.BorderSizePixel = 0
	btn.Font = FONT
	btn.Text = text
	btn.TextColor3 = COL_TEXT
	btn.TextScaled = true
	btn.AutoButtonColor = true
	btn.ZIndex = zIndex or 52
	btn.Parent = parent
	addStroke(btn, COL_BORDER, 2)

	local tc = Instance.new("UITextSizeConstraint")
	tc.MaxTextSize = 18
	tc.MinTextSize = 8
	tc.Parent = btn

	btn.Activated:Connect(onClick)
	return btn
end

function UIController.new(input: InputController.InputController, callbacks: UICallbacks)
	local player = Players.LocalPlayer
	local playerGui = player:WaitForChild("PlayerGui")

	local screenGui = Instance.new("ScreenGui")
	screenGui.Name = "DungeonFX2DGui"
	screenGui.IgnoreGuiInset = true
	screenGui.ResetOnSpawn = false
	screenGui.ZIndexBehavior = Enum.ZIndexBehavior.Sibling
	screenGui.Parent = playerGui

	local backdrop = Instance.new("Frame")
	backdrop.Name = "Backdrop"
	backdrop.Size = UDim2.fromScale(1, 1)
	backdrop.BackgroundColor3 = Color3.fromRGB(8, 10, 16)
	backdrop.BorderSizePixel = 0
	backdrop.Parent = screenGui

	local viewport = Instance.new("Frame")
	viewport.Name = "Viewport16x9"
	viewport.Size = UDim2.fromScale(1, 1)
	viewport.AnchorPoint = Vector2.new(0.5, 0.5)
	viewport.Position = UDim2.fromScale(0.5, 0.5)
	viewport.BackgroundColor3 = Color3.fromRGB(16, 14, 24)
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
			unlockedFloor = 1,
			totalGold = 0,
			highScore = 0,
			floorBestScores = {},
		} :: SaveData,
		_inGameplay = false,
		_touchOverride = nil :: boolean?,
		_bannerToken = 0,
		_connections = {} :: { RBXScriptConnection },

		_hud = nil :: Frame?,
		_hpFill = nil :: Frame?,
		_hpLbl = nil :: TextLabel?,
		_mpFill = nil :: Frame?,
		_mpLbl = nil :: TextLabel?,
		_expFill = nil :: Frame?,
		_lvLbl = nil :: TextLabel?,
		_goldLbl = nil :: TextLabel?,
		_scoreLbl = nil :: TextLabel?,
		_floorLbl = nil :: TextLabel?,
		_bannerLbl = nil :: TextLabel?,
		_bossBar = nil :: Frame?,
		_bossNameLbl = nil :: TextLabel?,
		_bossFill = nil :: Frame?,
		_bossHpLbl = nil :: TextLabel?,
		_skillSlots = {} :: { { overlay: Frame, cdLbl: TextLabel, btn: TextButton } },

		_touchLayer = nil :: Frame?,
		_titleScreen = nil :: Frame?,
		_titleStatsLbl = nil :: TextLabel?,
		_floorSelect = nil :: Frame?,
		_floorCards = {} :: { { bestLbl: TextLabel, stateLbl: TextLabel, playBtn: TextButton, lockIcon: SpriteRenderer.SpriteHandle } },
		_relicOverlay = nil :: Frame?,
		_relicContainer = nil :: Frame?,
		_activeRelics = {} :: { Dungeons.RelicUpgrade },
		_modalOverlay = nil :: Frame?,
		_modalTitle = nil :: TextLabel?,
		_modalBody = nil :: TextLabel?,
		_modalButtons = nil :: Frame?,
	}, UIController)

	self:_buildHUD()
	self:_buildTouchControls()
	self:_buildTitleScreen()
	self:_buildFloorSelect()
	self:_buildRelicOverlay()
	self:_buildModalOverlay()

	self:showTitle()
	return self
end

function UIController:getWorldCanvas(): Frame
	return self._worldCanvas
end

function UIController:getViewport(): Frame
	return self._viewport
end

function UIController:setSaveData(save: SaveData)
	self._saveData = save
	if self._titleStatsLbl then
		self._titleStatsLbl.Text = string.format(
			"최고 점수: %d   |   총 골드: %d   |   해금 던전: %d / %d",
			save.highScore or 0,
			save.totalGold or 0,
			save.unlockedFloor or 1,
			Config.MAX_FLOOR_COUNT
		)
	end
	self:_refreshFloorSelect()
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

	-- 좌상단: HP / MP / LV & EXP
	local topLeft = Instance.new("Frame")
	topLeft.Size = UDim2.fromScale(0.32, 0.19)
	topLeft.Position = UDim2.fromScale(0.015, 0.02)
	topLeft.BackgroundColor3 = COL_DARK
	topLeft.BackgroundTransparency = 0.2
	topLeft.BorderSizePixel = 0
	topLeft.ZIndex = 41
	topLeft.Parent = hud
	addStroke(topLeft, Color3.fromRGB(70, 78, 112), 1)

	local heart = SpriteRenderer.createSprite(topLeft, "ui_heart_full", 42)
	SpriteRenderer.setScaleRect(heart, 0.03, 0.08, 0.12, 0.30)

	local hpTrack = Instance.new("Frame")
	hpTrack.Size = UDim2.fromScale(0.79, 0.25)
	hpTrack.Position = UDim2.fromScale(0.17, 0.10)
	hpTrack.BackgroundColor3 = Color3.fromRGB(52, 18, 24)
	hpTrack.BorderSizePixel = 0
	hpTrack.ZIndex = 42
	hpTrack.Parent = topLeft

	local hpFill = Instance.new("Frame")
	hpFill.Size = UDim2.fromScale(1, 1)
	hpFill.BackgroundColor3 = COL_RED
	hpFill.BorderSizePixel = 0
	hpFill.ZIndex = 43
	hpFill.Parent = hpTrack
	self._hpFill = hpFill
	self._hpLbl = makeLabel(hpTrack, "100/100", UDim2.fromScale(1, 1), UDim2.fromScale(0, 0), COL_TEXT, Enum.TextXAlignment.Center, 44)

	local mpIcon = SpriteRenderer.createSprite(topLeft, "potion_mp", 42)
	SpriteRenderer.setScaleRect(mpIcon, 0.03, 0.40, 0.12, 0.30)

	local mpTrack = Instance.new("Frame")
	mpTrack.Size = UDim2.fromScale(0.79, 0.24)
	mpTrack.Position = UDim2.fromScale(0.17, 0.42)
	mpTrack.BackgroundColor3 = Color3.fromRGB(18, 28, 56)
	mpTrack.BorderSizePixel = 0
	mpTrack.ZIndex = 42
	mpTrack.Parent = topLeft

	local mpFill = Instance.new("Frame")
	mpFill.Size = UDim2.fromScale(1, 1)
	mpFill.BackgroundColor3 = COL_BLUE
	mpFill.BorderSizePixel = 0
	mpFill.ZIndex = 43
	mpFill.Parent = mpTrack
	self._mpFill = mpFill
	self._mpLbl = makeLabel(mpTrack, "80/80", UDim2.fromScale(1, 1), UDim2.fromScale(0, 0), COL_TEXT, Enum.TextXAlignment.Center, 44)

	self._lvLbl = makeLabel(topLeft, "LV.1", UDim2.fromScale(0.26, 0.24), UDim2.fromScale(0.03, 0.72), COL_GOLD, Enum.TextXAlignment.Left, 43)

	local expTrack = Instance.new("Frame")
	expTrack.Size = UDim2.fromScale(0.66, 0.16)
	expTrack.Position = UDim2.fromScale(0.30, 0.76)
	expTrack.BackgroundColor3 = Color3.fromRGB(32, 34, 48)
	expTrack.BorderSizePixel = 0
	expTrack.ZIndex = 42
	expTrack.Parent = topLeft

	local expFill = Instance.new("Frame")
	expFill.Size = UDim2.fromScale(0, 1)
	expFill.BackgroundColor3 = COL_GREEN
	expFill.BorderSizePixel = 0
	expFill.ZIndex = 43
	expFill.Parent = expTrack
	self._expFill = expFill

	-- 우상단: 층 이름, 골드, 점수, PAD, 일시정지
	local topRight = Instance.new("Frame")
	topRight.Size = UDim2.fromScale(0.42, 0.13)
	topRight.Position = UDim2.fromScale(0.565, 0.02)
	topRight.BackgroundColor3 = COL_DARK
	topRight.BackgroundTransparency = 0.2
	topRight.BorderSizePixel = 0
	topRight.ZIndex = 41
	topRight.Parent = hud
	addStroke(topRight, Color3.fromRGB(70, 78, 112), 1)

	local coinIcon = SpriteRenderer.createSprite(topRight, "coin_1", 42)
	SpriteRenderer.setScaleRect(coinIcon, 0.02, 0.22, 0.07, 0.56)

	self._goldLbl = makeLabel(topRight, "0", UDim2.fromScale(0.14, 0.8), UDim2.fromScale(0.10, 0.1), COL_GOLD, Enum.TextXAlignment.Left, 42)
	self._scoreLbl = makeLabel(topRight, "0점", UDim2.fromScale(0.24, 0.8), UDim2.fromScale(0.24, 0.1), COL_TEXT, Enum.TextXAlignment.Center, 42)
	self._floorLbl = makeLabel(topRight, "1층", UDim2.fromScale(0.22, 0.8), UDim2.fromScale(0.48, 0.1), COL_MUTED, Enum.TextXAlignment.Right, 42)

	makeButton(topRight, "PAD", UDim2.fromScale(0.12, 0.74), UDim2.fromScale(0.73, 0.13), Color3.fromRGB(48, 56, 86), function()
		if self._touchOverride == nil then
			self._touchOverride = not UserInputService.TouchEnabled
		else
			self._touchOverride = not self._touchOverride
		end
		self:_updateTouchVisibility()
	end, 43)

	makeButton(topRight, "II", UDim2.fromScale(0.12, 0.74), UDim2.fromScale(0.865, 0.13), Color3.fromRGB(74, 52, 86), function()
		self._callbacks.onPauseRequested()
	end, 43)

	-- 상단 중앙: 방 배너 토스트 & 보스 체력 바
	self._bannerLbl = makeLabel(hud, "", UDim2.fromScale(0.56, 0.09), UDim2.fromScale(0.22, 0.16), COL_GOLD, Enum.TextXAlignment.Center, 45)
	self._bannerLbl.Visible = false

	local bossBar = Instance.new("Frame")
	bossBar.Size = UDim2.fromScale(0.46, 0.10)
	bossBar.Position = UDim2.fromScale(0.27, 0.02)
	bossBar.BackgroundColor3 = COL_DARK
	bossBar.BackgroundTransparency = 0.15
	bossBar.BorderSizePixel = 0
	bossBar.ZIndex = 44
	bossBar.Visible = false
	bossBar.Parent = hud
	addStroke(bossBar, COL_GOLD, 2)
	self._bossBar = bossBar

	self._bossNameLbl = makeLabel(bossBar, "BOSS", UDim2.fromScale(0.65, 0.45), UDim2.fromScale(0.03, 0.04), COL_GOLD, Enum.TextXAlignment.Left, 45)
	self._bossHpLbl = makeLabel(bossBar, "100/100", UDim2.fromScale(0.30, 0.45), UDim2.fromScale(0.67, 0.04), COL_TEXT, Enum.TextXAlignment.Right, 45)

	local bossTrack = Instance.new("Frame")
	bossTrack.Size = UDim2.fromScale(0.94, 0.36)
	bossTrack.Position = UDim2.fromScale(0.03, 0.54)
	bossTrack.BackgroundColor3 = Color3.fromRGB(48, 16, 20)
	bossTrack.BorderSizePixel = 0
	bossTrack.ZIndex = 45
	bossTrack.Parent = bossBar

	local bossFill = Instance.new("Frame")
	bossFill.Size = UDim2.fromScale(1, 1)
	bossFill.BackgroundColor3 = COL_RED
	bossFill.BorderSizePixel = 0
	bossFill.ZIndex = 46
	bossFill.Parent = bossTrack
	self._bossFill = bossFill

	-- 하단 중앙: 4종 스킬 + 대시 핫바
	local hotbar = Instance.new("Frame")
	hotbar.Size = UDim2.fromScale(0.44, 0.13)
	hotbar.Position = UDim2.fromScale(0.28, 0.855)
	hotbar.BackgroundColor3 = COL_DARK
	hotbar.BackgroundTransparency = 0.25
	hotbar.BorderSizePixel = 0
	hotbar.ZIndex = 42
	hotbar.Parent = hud
	addStroke(hotbar, Color3.fromRGB(70, 78, 112), 1)

	local slotDefs = {
		{ key = "Q", label = "회전검기", mp = "15", color = Color3.fromRGB(58, 128, 212), action = "skill1" },
		{ key = "E", label = "화염구", mp = "20", color = Color3.fromRGB(204, 86, 42), action = "skill2" },
		{ key = "R", label = "빙결폭발", mp = "28", color = Color3.fromRGB(64, 168, 214), action = "skill3" },
		{ key = "F", label = "천벌낙뢰", mp = "42", color = Color3.fromRGB(142, 86, 214), action = "skill4" },
		{ key = "SPC", label = "대시", mp = "0", color = Color3.fromRGB(68, 152, 112), action = "dash" },
	}

	for idx, def in ipairs(slotDefs) do
		local slotBtn = Instance.new("TextButton")
		slotBtn.Size = UDim2.fromScale(0.184, 0.86)
		slotBtn.Position = UDim2.fromScale(0.015 + (idx - 1) * 0.196, 0.07)
		slotBtn.BackgroundColor3 = def.color
		slotBtn.BackgroundTransparency = 0.2
		slotBtn.BorderSizePixel = 0
		slotBtn.Text = ""
		slotBtn.ZIndex = 43
		slotBtn.Parent = hotbar
		addStroke(slotBtn, COL_BORDER, 1)

		makeLabel(slotBtn, def.key, UDim2.fromScale(0.55, 0.36), UDim2.fromScale(0.06, 0.04), COL_GOLD, Enum.TextXAlignment.Left, 44)
		if def.mp ~= "0" then
			makeLabel(slotBtn, def.mp, UDim2.fromScale(0.45, 0.34), UDim2.fromScale(0.50, 0.04), Color3.fromRGB(162, 224, 255), Enum.TextXAlignment.Right, 44)
		end
		makeLabel(slotBtn, def.label, UDim2.fromScale(0.94, 0.44), UDim2.fromScale(0.03, 0.52), COL_TEXT, Enum.TextXAlignment.Center, 44)

		local overlay = Instance.new("Frame")
		overlay.Size = UDim2.fromScale(1, 0)
		overlay.AnchorPoint = Vector2.new(0, 1)
		overlay.Position = UDim2.fromScale(0, 1)
		overlay.BackgroundColor3 = Color3.fromRGB(10, 10, 16)
		overlay.BackgroundTransparency = 0.25
		overlay.BorderSizePixel = 0
		overlay.ZIndex = 45
		overlay.Visible = false
		overlay.Parent = slotBtn

		local cdLbl = makeLabel(slotBtn, "", UDim2.fromScale(1, 1), UDim2.fromScale(0, 0), COL_GOLD, Enum.TextXAlignment.Center, 46)
		cdLbl.Visible = false

		slotBtn.Activated:Connect(function()
			self._input:triggerTouchAction(def.action, true)
			self._input:triggerTouchAction(def.action, false)
		end)

		table.insert(self._skillSlots, { overlay = overlay, cdLbl = cdLbl, btn = slotBtn })
	end
end

function UIController:_buildTouchControls()
	local layer = Instance.new("Frame")
	layer.Name = "TouchControls"
	layer.Size = UDim2.fromScale(1, 1)
	layer.BackgroundTransparency = 1
	layer.ZIndex = 47
	layer.Visible = false
	layer.Parent = self._viewport
	self._touchLayer = layer

	-- 좌측 가상 조이스틱
	local joyBase = Instance.new("Frame")
	joyBase.Size = UDim2.fromScale(0.16, 0.28)
	joyBase.Position = UDim2.fromScale(0.03, 0.67)
	joyBase.BackgroundColor3 = Color3.fromRGB(36, 42, 64)
	joyBase.BackgroundTransparency = 0.45
	joyBase.BorderSizePixel = 0
	joyBase.ZIndex = 48
	joyBase.Parent = layer
	addStroke(joyBase, COL_BORDER, 1)

	local joyCorner = Instance.new("UICorner")
	joyCorner.CornerRadius = UDim.new(1, 0)
	joyCorner.Parent = joyBase

	local joyKnob = Instance.new("Frame")
	joyKnob.Size = UDim2.fromScale(0.45, 0.45)
	joyKnob.AnchorPoint = Vector2.new(0.5, 0.5)
	joyKnob.Position = UDim2.fromScale(0.5, 0.5)
	joyKnob.BackgroundColor3 = COL_GOLD
	joyKnob.BackgroundTransparency = 0.25
	joyKnob.BorderSizePixel = 0
	joyKnob.ZIndex = 49
	joyKnob.Parent = joyBase

	local knobCorner = Instance.new("UICorner")
	knobCorner.CornerRadius = UDim.new(1, 0)
	knobCorner.Parent = joyKnob

	local activeJoyInput: InputObject? = nil

	local function updateJoystick(pos: Vector3)
		local absPos = joyBase.AbsolutePosition
		local absSize = joyBase.AbsoluteSize
		local cx = absPos.X + absSize.X * 0.5
		local cy = absPos.Y + absSize.Y * 0.5
		local maxR = math.max(10, absSize.X * 0.42)
		local dx = pos.X - cx
		local dy = pos.Y - cy
		local dist = math.sqrt(dx * dx + dy * dy)
		if dist > maxR then
			dx = (dx / dist) * maxR
			dy = (dy / dist) * maxR
			dist = maxR
		end
		joyKnob.Position = UDim2.fromScale(0.5 + (dx / absSize.X), 0.5 + (dy / absSize.Y))
		if dist > 4 then
			self._input:setTouchJoystick(dx / dist, dy / dist)
		else
			self._input:setTouchJoystick(0, 0)
		end
	end

	joyBase.InputBegan:Connect(function(inp: InputObject)
		if (inp.UserInputType == Enum.UserInputType.Touch or inp.UserInputType == Enum.UserInputType.MouseButton1) and activeJoyInput == nil then
			activeJoyInput = inp
			updateJoystick(inp.Position)
		end
	end)

	table.insert(self._connections, UserInputService.InputChanged:Connect(function(inp: InputObject)
		if inp == activeJoyInput then
			updateJoystick(inp.Position)
		end
	end))

	table.insert(self._connections, UserInputService.InputEnded:Connect(function(inp: InputObject)
		if inp == activeJoyInput then
			activeJoyInput = nil
			joyKnob.Position = UDim2.fromScale(0.5, 0.5)
			self._input:setTouchJoystick(0, 0)
		end
	end))

	-- 우측 ATK + DASH 버튼
	local function makeActionPad(text: string, size: UDim2, pos: UDim2, bg: Color3, action: string)
		local btn = Instance.new("TextButton")
		btn.Size = size
		btn.Position = pos
		btn.BackgroundColor3 = bg
		btn.BackgroundTransparency = 0.30
		btn.BorderSizePixel = 0
		btn.Font = FONT
		btn.Text = text
		btn.TextColor3 = COL_TEXT
		btn.TextScaled = true
		btn.AutoButtonColor = false
		btn.ZIndex = 48
		btn.Parent = layer
		addStroke(btn, COL_BORDER, 2)

		local tc = Instance.new("UITextSizeConstraint")
		tc.MaxTextSize = 18
		tc.MinTextSize = 8
		tc.Parent = btn

		local activeBtnInput: InputObject? = nil
		btn.InputBegan:Connect(function(inp: InputObject)
			if (inp.UserInputType == Enum.UserInputType.Touch or inp.UserInputType == Enum.UserInputType.MouseButton1) and activeBtnInput == nil then
				activeBtnInput = inp
				btn.BackgroundTransparency = 0.08
				self._input:triggerTouchAction(action, true)
			end
		end)
		table.insert(self._connections, UserInputService.InputEnded:Connect(function(inp: InputObject)
			if inp == activeBtnInput then
				activeBtnInput = nil
				btn.BackgroundTransparency = 0.30
				self._input:triggerTouchAction(action, false)
			end
		end))
	end

	makeActionPad("DASH", UDim2.fromScale(0.11, 0.16), UDim2.fromScale(0.75, 0.77), Color3.fromRGB(58, 152, 118), "dash")
	makeActionPad("ATK", UDim2.fromScale(0.125, 0.21), UDim2.fromScale(0.855, 0.72), Color3.fromRGB(214, 62, 74), "attack")
end

function UIController:_buildTitleScreen()
	local frame = Instance.new("Frame")
	frame.Name = "TitleScreen"
	frame.Size = UDim2.fromScale(1, 1)
	frame.BackgroundColor3 = Color3.fromRGB(16, 14, 24)
	frame.BorderSizePixel = 0
	frame.ZIndex = 50
	frame.Parent = self._viewport
	self._titleScreen = frame

	local grad = Instance.new("UIGradient")
	grad.Color = ColorSequence.new(Color3.fromRGB(32, 22, 48), Color3.fromRGB(12, 12, 20))
	grad.Rotation = 90
	grad.Parent = frame

	local box = Instance.new("Frame")
	box.Size = UDim2.fromScale(0.86, 0.86)
	box.Position = UDim2.fromScale(0.07, 0.07)
	box.BackgroundColor3 = COL_PANEL
	box.BackgroundTransparency = 0.08
	box.BorderSizePixel = 0
	box.ZIndex = 51
	box.Parent = frame
	addStroke(box, COL_GOLD, 2)

	local heroPreview = SpriteRenderer.createSprite(box, "hero_idle_1", 52)
	SpriteRenderer.setScaleRect(heroPreview, 0.37, 0.04, 0.08, 0.22)

	local bossPreview = SpriteRenderer.createSprite(box, "demon_idle_1", 52)
	SpriteRenderer.setScaleRect(bossPreview, 0.52, 0.02, 0.12, 0.26)
	SpriteRenderer.setSprite(bossPreview, "demon_idle_1", -1)

	makeLabel(box, "DUNGEON FX 2D", UDim2.fromScale(0.9, 0.14), UDim2.fromScale(0.05, 0.26), COL_GOLD, Enum.TextXAlignment.Center, 52)
	makeLabel(box, "pixelfx 도트 이펙트 × 0x72 탑다운 핵앤슬래시 RPG", UDim2.fromScale(0.9, 0.08), UDim2.fromScale(0.05, 0.40), COL_MUTED, Enum.TextXAlignment.Center, 52)

	self._titleStatsLbl = makeLabel(
		box,
		"최고 점수: 0   |   총 골드: 0   |   해금 던전: 1 / 3",
		UDim2.fromScale(0.9, 0.08),
		UDim2.fromScale(0.05, 0.49),
		COL_GREEN,
		Enum.TextXAlignment.Center,
		52
	)

	makeButton(box, "▶  던전 입장", UDim2.fromScale(0.36, 0.14), UDim2.fromScale(0.12, 0.60), COL_RED, function()
		local targetFloor = math.clamp(self._saveData.unlockedFloor or 1, 1, Config.MAX_FLOOR_COUNT)
		self._callbacks.onStartFloor(targetFloor)
	end, 52)

	makeButton(box, "층 선택", UDim2.fromScale(0.36, 0.14), UDim2.fromScale(0.52, 0.60), Color3.fromRGB(68, 76, 118), function()
		self:showFloorSelect()
	end, 52)

	makeLabel(
		box,
		"[조작] 이동: WASD | 검 3연타: 좌클릭/J | 대시: Space | 스킬: Q(회전검기) E(화염구) R(빙결) F(낙뢰)",
		UDim2.fromScale(0.94, 0.14),
		UDim2.fromScale(0.03, 0.80),
		COL_MUTED,
		Enum.TextXAlignment.Center,
		52
	)
end

function UIController:_buildFloorSelect()
	local frame = Instance.new("Frame")
	frame.Name = "FloorSelectScreen"
	frame.Size = UDim2.fromScale(1, 1)
	frame.BackgroundColor3 = Color3.fromRGB(16, 16, 28)
	frame.BorderSizePixel = 0
	frame.ZIndex = 50
	frame.Visible = false
	frame.Parent = self._viewport
	self._floorSelect = frame

	makeLabel(frame, "던전 층 선택", UDim2.fromScale(0.6, 0.11), UDim2.fromScale(0.2, 0.04), COL_GOLD, Enum.TextXAlignment.Center, 51)

	makeButton(frame, "◀ 타이틀", UDim2.fromScale(0.16, 0.10), UDim2.fromScale(0.03, 0.04), Color3.fromRGB(64, 72, 102), function()
		self:showTitle()
	end, 52)

	local previews = { "ogre_idle_1", "shaman_idle_1", "demon_idle_1" }
	for idx, floor in ipairs(Dungeons.Floors) do
		local card = Instance.new("Frame")
		card.Size = UDim2.fromScale(0.29, 0.72)
		card.Position = UDim2.fromScale(0.035 + (idx - 1) * 0.32, 0.20)
		card.BackgroundColor3 = COL_PANEL
		card.BorderSizePixel = 0
		card.ZIndex = 51
		card.Parent = frame
		addStroke(card, COL_PURPLE, 2)

		local header = Instance.new("Frame")
		header.Size = UDim2.fromScale(1, 0.25)
		header.BackgroundColor3 = Color3.fromRGB(36, 28, 56)
		header.BorderSizePixel = 0
		header.ZIndex = 52
		header.Parent = card

		local monsterIcon = SpriteRenderer.createSprite(header, previews[idx] or "goblin_idle_1", 53)
		SpriteRenderer.setScaleRect(monsterIcon, 0.38, 0.08, 0.24, 0.84)

		local lockIcon = SpriteRenderer.createSprite(header, "icon_lock", 54)
		SpriteRenderer.setScaleRect(lockIcon, 0.78, 0.12, 0.18, 0.72)

		makeLabel(card, floor.name, UDim2.fromScale(0.92, 0.14), UDim2.fromScale(0.04, 0.28), COL_TEXT, Enum.TextXAlignment.Center, 52)
		makeLabel(card, floor.subtitle, UDim2.fromScale(0.90, 0.17), UDim2.fromScale(0.05, 0.43), COL_MUTED, Enum.TextXAlignment.Center, 52)

		local bestLbl = makeLabel(card, "최고 점수: 0", UDim2.fromScale(0.90, 0.10), UDim2.fromScale(0.05, 0.62), COL_GOLD, Enum.TextXAlignment.Center, 52)
		local stateLbl = makeLabel(card, "도전 가능", UDim2.fromScale(0.90, 0.08), UDim2.fromScale(0.05, 0.72), COL_GREEN, Enum.TextXAlignment.Center, 52)

		local playBtn = makeButton(card, "입장", UDim2.fromScale(0.76, 0.14), UDim2.fromScale(0.12, 0.82), COL_RED, function()
			if floor.id <= (self._saveData.unlockedFloor or 1) then
				self._callbacks.onStartFloor(floor.id)
			end
		end, 53)

		table.insert(self._floorCards, {
			bestLbl = bestLbl,
			stateLbl = stateLbl,
			playBtn = playBtn,
			lockIcon = lockIcon,
		})
	end

	self:_refreshFloorSelect()
end

function UIController:_refreshFloorSelect()
	local unlocked = self._saveData.unlockedFloor or 1
	local bestMap = self._saveData.floorBestScores or {}
	for idx, entry in ipairs(self._floorCards) do
		local best = bestMap[tostring(idx)] or 0
		local isUnlocked = idx <= unlocked
		local isCleared = best > 0

		entry.bestLbl.Text = string.format("최고 점수: %d", best)
		SpriteRenderer.setVisible(entry.lockIcon, not isUnlocked)
		if isUnlocked then
			entry.stateLbl.Text = if isCleared then "클리어 완료!" else "도전 가능"
			entry.stateLbl.TextColor3 = if isCleared then COL_GOLD else COL_GREEN
			entry.playBtn.Text = "입장"
			entry.playBtn.BackgroundColor3 = COL_RED
			entry.playBtn.Active = true
		else
			entry.stateLbl.Text = "이전 층 클리어 필요"
			entry.stateLbl.TextColor3 = COL_RED
			entry.playBtn.Text = "잠김"
			entry.playBtn.BackgroundColor3 = Color3.fromRGB(64, 68, 84)
			entry.playBtn.Active = false
		end
	end
end

function UIController:_buildRelicOverlay()
	local overlay = Instance.new("Frame")
	overlay.Name = "RelicOverlay"
	overlay.Size = UDim2.fromScale(1, 1)
	overlay.BackgroundColor3 = Color3.fromRGB(8, 8, 16)
	overlay.BackgroundTransparency = 0.25
	overlay.BorderSizePixel = 0
	overlay.ZIndex = 65
	overlay.Visible = false
	overlay.Parent = self._viewport
	self._relicOverlay = overlay

	makeLabel(overlay, "LEVEL UP! 고대 유물을 선택하세요", UDim2.fromScale(0.86, 0.12), UDim2.fromScale(0.07, 0.08), COL_GOLD, Enum.TextXAlignment.Center, 66)

	local container = Instance.new("Frame")
	container.Size = UDim2.fromScale(0.92, 0.64)
	container.Position = UDim2.fromScale(0.04, 0.24)
	container.BackgroundTransparency = 1
	container.ZIndex = 66
	container.Parent = overlay
	self._relicContainer = container
end

function UIController:showLevelUp(newLevel: number, choices: { Dungeons.RelicUpgrade })
	if not self._relicOverlay or not self._relicContainer then
		return
	end
	for _, child in ipairs(self._relicContainer:GetChildren()) do
		child:Destroy()
	end
	self._activeRelics = choices

	for idx, relic in ipairs(choices) do
		local card = Instance.new("TextButton")
		card.Size = UDim2.fromScale(0.30, 0.94)
		card.Position = UDim2.fromScale(0.02 + (idx - 1) * 0.33, 0.03)
		card.BackgroundColor3 = COL_PANEL
		card.BorderSizePixel = 0
		card.Text = ""
		card.ZIndex = 67
		card.Parent = self._relicContainer
		addStroke(card, COL_GOLD, 2)

		local icon = SpriteRenderer.createSprite(card, relic.icon, 68)
		SpriteRenderer.setScaleRect(icon, 0.36, 0.08, 0.28, 0.28)

		makeLabel(card, string.format("[%d] %s", idx, relic.title), UDim2.fromScale(0.90, 0.16), UDim2.fromScale(0.05, 0.40), COL_GOLD, Enum.TextXAlignment.Center, 68)
		makeLabel(card, relic.desc, UDim2.fromScale(0.88, 0.34), UDim2.fromScale(0.06, 0.58), COL_TEXT, Enum.TextXAlignment.Center, 68)

		card.Activated:Connect(function()
			self:hideLevelUp()
			self._callbacks.onPickRelic(relic.id)
		end)
	end

	self._relicOverlay.Visible = true
end

function UIController:tryPickRelicByIndex(idx: number)
	if self._relicOverlay and self._relicOverlay.Visible and self._activeRelics[idx] then
		local id = self._activeRelics[idx].id
		self:hideLevelUp()
		self._callbacks.onPickRelic(id)
	end
end

function UIController:hideLevelUp()
	if self._relicOverlay then
		self._relicOverlay.Visible = false
	end
	table.clear(self._activeRelics)
end

function UIController:_buildModalOverlay()
	local overlay = Instance.new("Frame")
	overlay.Name = "ModalOverlay"
	overlay.Size = UDim2.fromScale(1, 1)
	overlay.BackgroundColor3 = Color3.fromRGB(8, 10, 18)
	overlay.BackgroundTransparency = 0.28
	overlay.BorderSizePixel = 0
	overlay.ZIndex = 70
	overlay.Visible = false
	overlay.Parent = self._viewport
	self._modalOverlay = overlay

	local box = Instance.new("Frame")
	box.Size = UDim2.fromScale(0.64, 0.62)
	box.Position = UDim2.fromScale(0.18, 0.19)
	box.BackgroundColor3 = COL_PANEL
	box.BorderSizePixel = 0
	box.ZIndex = 71
	box.Parent = overlay
	addStroke(box, COL_BORDER, 2)

	self._modalTitle = makeLabel(box, "PAUSED", UDim2.fromScale(0.90, 0.18), UDim2.fromScale(0.05, 0.08), COL_GOLD, Enum.TextXAlignment.Center, 72)
	self._modalBody = makeLabel(box, "", UDim2.fromScale(0.88, 0.34), UDim2.fromScale(0.06, 0.28), COL_TEXT, Enum.TextXAlignment.Center, 72)

	local btns = Instance.new("Frame")
	btns.Size = UDim2.fromScale(0.90, 0.32)
	btns.Position = UDim2.fromScale(0.05, 0.63)
	btns.BackgroundTransparency = 1
	btns.ZIndex = 72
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
	if self._hud then self._hud.Visible = false end
	if self._bossBar then self._bossBar.Visible = false end
	if self._modalOverlay then self._modalOverlay.Visible = false end
	if self._relicOverlay then self._relicOverlay.Visible = false end
	if self._floorSelect then self._floorSelect.Visible = false end
	if self._titleScreen then self._titleScreen.Visible = true end
end

function UIController:showFloorSelect()
	self._inGameplay = false
	self:_updateTouchVisibility()
	self:_refreshFloorSelect()
	if self._hud then self._hud.Visible = false end
	if self._modalOverlay then self._modalOverlay.Visible = false end
	if self._relicOverlay then self._relicOverlay.Visible = false end
	if self._titleScreen then self._titleScreen.Visible = false end
	if self._floorSelect then self._floorSelect.Visible = true end
end

function UIController:showGameplay()
	self._inGameplay = true
	self:_updateTouchVisibility()
	if self._titleScreen then self._titleScreen.Visible = false end
	if self._floorSelect then self._floorSelect.Visible = false end
	if self._modalOverlay then self._modalOverlay.Visible = false end
	if self._relicOverlay then self._relicOverlay.Visible = false end
	if self._bossBar then self._bossBar.Visible = false end
	if self._hud then self._hud.Visible = true end
end

function UIController:showRoomBanner(text: string)
	if not self._bannerLbl then
		return
	end
	self._bannerToken += 1
	local token = self._bannerToken
	self._bannerLbl.Text = text
	self._bannerLbl.Visible = true
	task.delay(2.2, function()
		if self._bannerToken == token and self._bannerLbl then
			self._bannerLbl.Visible = false
		end
	end)
end

function UIController:updateHUD(snap: DungeonEngine.HudSnapshot)
	if self._hpFill then
		self._hpFill.Size = UDim2.fromScale(math.clamp(snap.hp / math.max(1, snap.maxHp), 0, 1), 1)
	end
	if self._hpLbl then
		self._hpLbl.Text = string.format("%d/%d", snap.hp, snap.maxHp)
	end
	if self._mpFill then
		self._mpFill.Size = UDim2.fromScale(math.clamp(snap.mp / math.max(1, snap.maxMp), 0, 1), 1)
	end
	if self._mpLbl then
		self._mpLbl.Text = string.format("%d/%d", snap.mp, snap.maxMp)
	end
	if self._expFill then
		self._expFill.Size = UDim2.fromScale(math.clamp(snap.exp / math.max(1, snap.expNext), 0, 1), 1)
	end
	if self._lvLbl then
		self._lvLbl.Text = "LV." .. tostring(snap.level)
	end
	if self._goldLbl then
		self._goldLbl.Text = tostring(snap.gold)
	end
	if self._scoreLbl then
		self._scoreLbl.Text = tostring(snap.score) .. "점"
	end
	if self._floorLbl then
		self._floorLbl.Text = snap.floorName
	end

	for i, slot in ipairs(self._skillSlots) do
		local cd = snap.skillCooldowns[i] or 0
		local maxCd = math.max(0.1, snap.skillMaxCooldowns[i] or 1)
		local cost = snap.skillMpCosts[i] or 0
		if cd > 0.05 then
			slot.overlay.Visible = true
			slot.overlay.Size = UDim2.fromScale(1, math.clamp(cd / maxCd, 0, 1))
			slot.cdLbl.Visible = true
			slot.cdLbl.Text = string.format("%.1f", cd)
		else
			slot.overlay.Visible = false
			slot.cdLbl.Visible = false
		end
		slot.btn.BackgroundTransparency = if snap.mp < cost then 0.65 else 0.18
	end
end

function UIController:showBossBar(bossName: string, hp: number, maxHp: number)
	if self._bossBar then
		self._bossBar.Visible = true
	end
	if self._bossNameLbl then
		self._bossNameLbl.Text = bossName
	end
	self:updateBossBar(hp, maxHp)
end

function UIController:updateBossBar(hp: number, maxHp: number)
	if self._bossFill then
		self._bossFill.Size = UDim2.fromScale(math.clamp(hp / math.max(1, maxHp), 0, 1), 1)
	end
	if self._bossHpLbl then
		self._bossHpLbl.Text = string.format("%d/%d", math.max(0, math.ceil(hp)), maxHp)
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
		self._modalBody.Text = "방마다 문이 닫히고 pixelfx 스킬로\n적을 물리치면 보물 상자가 등장합니다!"
	end
	if self._modalButtons then
		makeButton(self._modalButtons, "계속하기", UDim2.fromScale(0.30, 0.72), UDim2.fromScale(0.02, 0.14), COL_GREEN, function()
			self:hideModal()
			self._callbacks.onResume()
		end, 73)
		makeButton(self._modalButtons, "다시 도전", UDim2.fromScale(0.30, 0.72), UDim2.fromScale(0.35, 0.14), COL_BLUE, function()
			self:hideModal()
			self._callbacks.onRestartFloor()
		end, 73)
		makeButton(self._modalButtons, "층 선택", UDim2.fromScale(0.30, 0.72), UDim2.fromScale(0.68, 0.14), Color3.fromRGB(78, 86, 122), function()
			self._callbacks.onReturnToMenu()
			self:showFloorSelect()
		end, 73)
	end
	if self._modalOverlay then
		self._modalOverlay.Visible = true
	end
end

function UIController:showFloorClearModal(result: { floorId: number, gold: number, score: number, timeSec: number })
	self:_clearModalButtons()
	local isFinal = result.floorId >= Config.MAX_FLOOR_COUNT
	if self._modalTitle then
		self._modalTitle.Text = if isFinal then "마왕 토벌 완료! VICTORY!" else "FLOOR CLEAR!"
		self._modalTitle.TextColor3 = COL_GOLD
	end
	if self._modalBody then
		local extra = if isFinal then "\n심연의 마왕 벨제록을 물리쳤습니다!" else ""
		self._modalBody.Text = string.format(
			"점수: %d점   |   골드: %d   |   시간: %.1f초%s",
			result.score,
			result.gold,
			result.timeSec,
			extra
		)
	end
	if self._modalButtons then
		if not isFinal then
			makeButton(self._modalButtons, "다음 층 입장", UDim2.fromScale(0.32, 0.72), UDim2.fromScale(0.01, 0.14), COL_GREEN, function()
				self._callbacks.onStartFloor(result.floorId + 1)
			end, 73)
			makeButton(self._modalButtons, "다시 도전", UDim2.fromScale(0.30, 0.72), UDim2.fromScale(0.35, 0.14), COL_BLUE, function()
				self._callbacks.onRestartFloor()
			end, 73)
			makeButton(self._modalButtons, "층 선택", UDim2.fromScale(0.30, 0.72), UDim2.fromScale(0.68, 0.14), Color3.fromRGB(78, 86, 122), function()
				self._callbacks.onReturnToMenu()
				self:showFloorSelect()
			end, 73)
		else
			makeButton(self._modalButtons, "다시 도전", UDim2.fromScale(0.45, 0.72), UDim2.fromScale(0.03, 0.14), COL_BLUE, function()
				self._callbacks.onRestartFloor()
			end, 73)
			makeButton(self._modalButtons, "층 선택", UDim2.fromScale(0.45, 0.72), UDim2.fromScale(0.52, 0.14), COL_GOLD, function()
				self._callbacks.onReturnToMenu()
				self:showFloorSelect()
			end, 73)
		end
	end
	if self._modalOverlay then
		self._modalOverlay.Visible = true
	end
end

function UIController:showGameOverModal(result: { floorId: number, gold: number, score: number })
	self:_clearModalButtons()
	if self._modalTitle then
		self._modalTitle.Text = "YOU DIED"
		self._modalTitle.TextColor3 = COL_RED
	end
	if self._modalBody then
		self._modalBody.Text = string.format("던전에서 쓰러졌습니다...  점수: %d점  |  골드: %d", result.score, result.gold)
	end
	if self._modalButtons then
		makeButton(self._modalButtons, "다시 도전", UDim2.fromScale(0.45, 0.72), UDim2.fromScale(0.03, 0.14), COL_RED, function()
			self._callbacks.onRestartFloor()
		end, 73)
		makeButton(self._modalButtons, "층 선택", UDim2.fromScale(0.45, 0.72), UDim2.fromScale(0.52, 0.14), Color3.fromRGB(78, 86, 122), function()
			self._callbacks.onReturnToMenu()
			self:showFloorSelect()
		end, 73)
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
