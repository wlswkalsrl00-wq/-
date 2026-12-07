--!strict
-- StageEngine.luau
-- 320x180 가상 해상도 기반의 순수 2D 고정 타임스텝(60Hz) 플랫포머 게임 엔진

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Config = require(Shared:WaitForChild("Config"))
local Stages = require(Shared:WaitForChild("Stages"))

local SpriteRenderer = require(script.Parent:WaitForChild("SpriteRenderer"))
local InputController = require(script.Parent:WaitForChild("InputController"))

local StageEngine = {}
StageEngine.__index = StageEngine

export type EngineCallbacks = {
	onStatsChanged: (hearts: number, maxHearts: number, coins: number, score: number, stageName: string) -> (),
	onBossStart: (bossName: string, maxHp: number) -> (),
	onBossHpChanged: (hp: number, maxHp: number) -> (),
	onBossDefeated: () -> (),
	onStageClear: (result: { stageId: number, coins: number, score: number, timeSec: number }) -> (),
	onGameOver: (result: { stageId: number, coins: number, score: number }) -> (),
}

type TileVisual = {
	col: number,
	row: number,
	x: number,
	y: number,
	handle: SpriteRenderer.SpriteHandle,
	kind: string,
}

type CoinEntity = {
	x: number,
	y: number,
	collected: boolean,
	handle: SpriteRenderer.SpriteHandle,
}

type HeartEntity = {
	x: number,
	y: number,
	collected: boolean,
	handle: SpriteRenderer.SpriteHandle,
}

type SpringEntity = {
	x: number,
	y: number,
	animTimer: number,
	handle: SpriteRenderer.SpriteHandle,
}

type CheckpointEntity = {
	x: number,
	y: number,
	active: boolean,
	handle: SpriteRenderer.SpriteHandle,
}

type EnemyEntity = {
	kind: string, -- "slime" | "bat" | "fireslime"
	x: number,
	y: number,
	w: number,
	h: number,
	vx: number,
	vy: number,
	baseY: number,
	homeX: number,
	facing: number,
	hp: number,
	hurtTimer: number,
	knockbackTimer: number,
	alive: boolean,
	phase: number,
	handle: SpriteRenderer.SpriteHandle,
}

type FireballEntity = {
	x: number,
	y: number,
	w: number,
	h: number,
	vx: number,
	vy: number,
	life: number,
	handle: SpriteRenderer.SpriteHandle,
}

type EffectEntity = {
	x: number,
	y: number,
	w: number,
	h: number,
	timer: number,
	duration: number,
	key1: string,
	key2: string,
	handle: SpriteRenderer.SpriteHandle,
}

type BossState = {
	active: boolean,
	defeated: boolean,
	x: number,
	y: number,
	w: number,
	h: number,
	vx: number,
	vy: number,
	facing: number,
	hp: number,
	maxHp: number,
	state: string, -- "dormant" | "idle" | "charge" | "leap" | "slam" | "cast" | "defeated"
	stateTimer: number,
	nextAttack: string,
	hurtTimer: number,
	castShotsLeft: number,
	castCooldown: number,
	grounded: boolean,
	handle: SpriteRenderer.SpriteHandle,
}

local function aabbOverlap(ax: number, ay: number, aw: number, ah: number, bx: number, by: number, bw: number, bh: number): boolean
	return ax < bx + bw and ax + aw > bx and ay < by + bh and ay + ah > by
end

local function moveToward(current: number, target: number, maxDelta: number): number
	if current < target then
		return math.min(current + maxDelta, target)
	elseif current > target then
		return math.max(current - maxDelta, target)
	end
	return target
end

function StageEngine.new(worldCanvas: Frame, input: InputController.InputController, callbacks: EngineCallbacks)
	local bgLayer = Instance.new("Frame")
	bgLayer.Name = "BgLayer"
	bgLayer.Size = UDim2.fromScale(1, 1)
	bgLayer.BorderSizePixel = 0
	bgLayer.ZIndex = 1
	bgLayer.Parent = worldCanvas

	local skyGradient = Instance.new("UIGradient")
	skyGradient.Rotation = 90
	skyGradient.Parent = bgLayer

	local hillBackFrame = Instance.new("Frame")
	hillBackFrame.Name = "HillBack"
	hillBackFrame.BorderSizePixel = 0
	hillBackFrame.ZIndex = 2
	hillBackFrame.Parent = bgLayer

	local hillFrontFrame = Instance.new("Frame")
	hillFrontFrame.Name = "HillFront"
	hillFrontFrame.BorderSizePixel = 0
	hillFrontFrame.ZIndex = 3
	hillFrontFrame.Parent = bgLayer

	local tileLayer = Instance.new("Frame")
	tileLayer.Name = "TileLayer"
	tileLayer.Size = UDim2.fromScale(1, 1)
	tileLayer.BackgroundTransparency = 1
	tileLayer.ZIndex = 5
	tileLayer.Parent = worldCanvas

	local entityLayer = Instance.new("Frame")
	entityLayer.Name = "EntityLayer"
	entityLayer.Size = UDim2.fromScale(1, 1)
	entityLayer.BackgroundTransparency = 1
	entityLayer.ZIndex = 10
	entityLayer.Parent = worldCanvas

	local effectLayer = Instance.new("Frame")
	effectLayer.Name = "EffectLayer"
	effectLayer.Size = UDim2.fromScale(1, 1)
	effectLayer.BackgroundTransparency = 1
	effectLayer.ZIndex = 20
	effectLayer.Parent = worldCanvas

	local self = setmetatable({
		_worldCanvas = worldCanvas,
		_input = input,
		_callbacks = callbacks,
		_bgLayer = bgLayer,
		_skyGradient = skyGradient,
		_hillBack = hillBackFrame,
		_hillFront = hillFrontFrame,
		_tileLayer = tileLayer,
		_entityLayer = entityLayer,
		_effectLayer = effectLayer,

		_stage = Stages.List[1],
		_grid = {} :: { { string } },
		_widthTiles = 0,
		_heightTiles = 0,
		_worldWidth = 0,
		_worldHeight = 0,

		_tileVisuals = {} :: { TileVisual },
		_gates = {} :: { TileVisual },
		_spikes = {} :: { { x: number, y: number, w: number, h: number } },
		_lavas = {} :: { { x: number, y: number, w: number, h: number } },
		_coins = {} :: { CoinEntity },
		_hearts = {} :: { HeartEntity },
		_springs = {} :: { SpringEntity },
		_checkpoints = {} :: { CheckpointEntity },
		_enemies = {} :: { EnemyEntity },
		_fireballs = {} :: { FireballEntity },
		_effects = {} :: { EffectEntity },

		_goal = nil :: { x: number, y: number, active: boolean, handle: SpriteRenderer.SpriteHandle }?,
		_boss = nil :: BossState?,
		_gateCol = nil :: number?,
		_gateClosed = false,
		_arenaMinX = 0,
		_arenaMaxX = 0,

		_player = {
			x = 32,
			y = 64,
			vx = 0,
			vy = 0,
			w = Config.PLAYER_HITBOX_W,
			h = Config.PLAYER_HITBOX_H,
			facing = 1,
			grounded = false,
			jumpsRemaining = Config.MAX_JUMPS,
			coyoteTimer = 0,
			jumpBufferTimer = 0,
			attackTimer = 0,
			attackCooldown = 0,
			attackDir = "forward",
			pogoBounced = false,
			hitSet = {} :: { [any]: boolean },
			hurtTimer = 0,
			invincibleTimer = 0,
			hearts = Config.MAX_HEARTS,
			checkpointX = 32,
			checkpointY = 64,
			animTimer = 0,
			fromPogoOrSpring = false,
			handle = nil :: SpriteRenderer.SpriteHandle?,
			slashHandle = nil :: SpriteRenderer.SpriteHandle?,
		},

		_camX = 0,
		_camY = 0,
		_shakeTimer = 0,
		_shakeMag = 0,

		_coinsCollected = 0,
		_score = 0,
		_elapsedTime = 0,
		_paused = false,
		_ended = false,
		_accumulator = 0,
		_globalAnim = 0,
	}, StageEngine)

	return self
end

function StageEngine:_clearStage()
	for _, tv in ipairs(self._tileVisuals) do
		SpriteRenderer.destroy(tv.handle)
	end
	table.clear(self._tileVisuals)
	table.clear(self._gates)
	table.clear(self._spikes)
	table.clear(self._lavas)

	for _, c in ipairs(self._coins) do
		SpriteRenderer.destroy(c.handle)
	end
	table.clear(self._coins)

	for _, h in ipairs(self._hearts) do
		SpriteRenderer.destroy(h.handle)
	end
	table.clear(self._hearts)

	for _, s in ipairs(self._springs) do
		SpriteRenderer.destroy(s.handle)
	end
	table.clear(self._springs)

	for _, k in ipairs(self._checkpoints) do
		SpriteRenderer.destroy(k.handle)
	end
	table.clear(self._checkpoints)

	for _, e in ipairs(self._enemies) do
		SpriteRenderer.destroy(e.handle)
	end
	table.clear(self._enemies)

	for _, fb in ipairs(self._fireballs) do
		SpriteRenderer.destroy(fb.handle)
	end
	table.clear(self._fireballs)

	for _, fx in ipairs(self._effects) do
		SpriteRenderer.destroy(fx.handle)
	end
	table.clear(self._effects)

	if self._goal then
		SpriteRenderer.destroy(self._goal.handle)
		self._goal = nil
	end

	if self._boss then
		SpriteRenderer.destroy(self._boss.handle)
		self._boss = nil
	end

	if self._player.handle then
		SpriteRenderer.destroy(self._player.handle)
		self._player.handle = nil
	end
	if self._player.slashHandle then
		SpriteRenderer.destroy(self._player.slashHandle)
		self._player.slashHandle = nil
	end
end

function StageEngine:loadStage(stageId: number)
	self:_clearStage()

	local stage = Stages.getById(stageId)
	self._stage = stage
	self._paused = false
	self._ended = false
	self._accumulator = 0
	self._globalAnim = 0
	self._coinsCollected = 0
	self._score = 0
	self._elapsedTime = 0
	self._shakeTimer = 0
	self._shakeMag = 0
	self._gateCol = nil
	self._gateClosed = false

	-- 테마 배경 색상 적용
	local theme = stage.theme
	self._skyGradient.Color = ColorSequence.new(theme.skyTop, theme.skyBottom)
	self._hillBack.BackgroundColor3 = theme.hillBack
	self._hillFront.BackgroundColor3 = theme.hillFront

	local rows = stage.rows
	self._heightTiles = #rows
	self._widthTiles = #rows[1]
	self._worldWidth = self._widthTiles * Config.TILE_SIZE
	self._worldHeight = self._heightTiles * Config.TILE_SIZE

	self._grid = {}
	for r = 1, self._heightTiles do
		local rowStr = rows[r]
		local rowArr: { string } = {}
		for c = 1, self._widthTiles do
			rowArr[c] = string.sub(rowStr, c, c)
		end
		self._grid[r] = rowArr
	end

	local ts = Config.TILE_SIZE
	local spawnX = 32
	local spawnY = 64

	for r = 1, self._heightTiles do
		for c = 1, self._widthTiles do
			local ch = self._grid[r][c]
			local wx = (c - 1) * ts
			local wy = (r - 1) * ts

			if ch == "#" then
				local above = if r > 1 then self._grid[r - 1][c] else "#"
				local isTop = (above ~= "#" and above ~= "=")
				local key = if isTop then theme.topTile else theme.fillTile
				local h = SpriteRenderer.createSprite(self._tileLayer, key, 5)
				table.insert(self._tileVisuals, { col = c, row = r, x = wx, y = wy, handle = h, kind = "solid" })
			elseif ch == "=" then
				local h = SpriteRenderer.createSprite(self._tileLayer, "brick_block", 5)
				table.insert(self._tileVisuals, { col = c, row = r, x = wx, y = wy, handle = h, kind = "solid" })
			elseif ch == "-" then
				local h = SpriteRenderer.createSprite(self._tileLayer, theme.onewayTile, 5)
				table.insert(self._tileVisuals, { col = c, row = r, x = wx, y = wy, handle = h, kind = "oneway" })
			elseif ch == "d" then
				local h = SpriteRenderer.createSprite(self._tileLayer, theme.decoTile, 4)
				table.insert(self._tileVisuals, { col = c, row = r, x = wx, y = wy, handle = h, kind = "deco" })
			elseif ch == "^" then
				local h = SpriteRenderer.createSprite(self._tileLayer, "spike_up", 6)
				table.insert(self._tileVisuals, { col = c, row = r, x = wx, y = wy, handle = h, kind = "spike" })
				table.insert(self._spikes, { x = wx, y = wy, w = ts, h = ts })
			elseif ch == "~" then
				local h = SpriteRenderer.createSprite(self._tileLayer, "lava_top", 6)
				table.insert(self._tileVisuals, { col = c, row = r, x = wx, y = wy, handle = h, kind = "lava" })
				table.insert(self._lavas, { x = wx, y = wy + 4, w = ts, h = ts - 4 })
			elseif ch == "|" then
				self._gateCol = c
				local h = SpriteRenderer.createSprite(self._tileLayer, "arena_gate", 7)
				SpriteRenderer.setVisible(h, false)
				local gateVis: TileVisual = { col = c, row = r, x = wx, y = wy, handle = h, kind = "gate" }
				table.insert(self._tileVisuals, gateVis)
				table.insert(self._gates, gateVis)
			elseif ch == "S" then
				local h = SpriteRenderer.createSprite(self._entityLayer, "spring_idle", 9)
				table.insert(self._springs, { x = wx, y = wy, animTimer = 0, handle = h })
			elseif ch == "C" then
				local h = SpriteRenderer.createSprite(self._entityLayer, "coin_1", 9)
				table.insert(self._coins, { x = wx, y = wy, collected = false, handle = h })
			elseif ch == "H" then
				local h = SpriteRenderer.createSprite(self._entityLayer, "heart_pickup", 9)
				table.insert(self._hearts, { x = wx, y = wy, collected = false, handle = h })
			elseif ch == "K" then
				local h = SpriteRenderer.createSprite(self._entityLayer, "flag_off", 8)
				table.insert(self._checkpoints, { x = wx, y = wy, active = false, handle = h })
			elseif ch == "G" then
				local h = SpriteRenderer.createSprite(self._entityLayer, "portal_1", 9)
				local startsActive = not stage.hasBoss
				SpriteRenderer.setVisible(h, startsActive)
				self._goal = { x = wx, y = wy, active = startsActive, handle = h }
			elseif ch == "P" then
				spawnX = wx + (ts - Config.PLAYER_HITBOX_W) / 2
				spawnY = wy + (ts - Config.PLAYER_HITBOX_H)
			elseif ch == "E" then
				local h = SpriteRenderer.createSprite(self._entityLayer, "slime_1", 11)
				table.insert(self._enemies, {
					kind = "slime",
					x = wx + 2,
					y = wy + (ts - Config.SLIME_H),
					w = Config.SLIME_W,
					h = Config.SLIME_H,
					vx = -Config.SLIME_SPEED,
					vy = 0,
					baseY = wy + (ts - Config.SLIME_H),
					homeX = wx + 2,
					facing = -1,
					hp = Config.SLIME_HP,
					hurtTimer = 0,
					knockbackTimer = 0,
					alive = true,
					phase = c * 0.7,
					handle = h,
				})
			elseif ch == "F" then
				local h = SpriteRenderer.createSprite(self._entityLayer, "fireslime_1", 11)
				table.insert(self._enemies, {
					kind = "fireslime",
					x = wx + 2,
					y = wy + (ts - Config.SLIME_H),
					w = Config.SLIME_W,
					h = Config.SLIME_H,
					vx = -Config.FIRE_SLIME_SPEED,
					vy = 0,
					baseY = wy + (ts - Config.SLIME_H),
					homeX = wx + 2,
					facing = -1,
					hp = Config.FIRE_SLIME_HP,
					hurtTimer = 0,
					knockbackTimer = 0,
					alive = true,
					phase = c * 0.7,
					handle = h,
				})
			elseif ch == "B" then
				local h = SpriteRenderer.createSprite(self._entityLayer, "bat_1", 11)
				local by = wy + 2
				table.insert(self._enemies, {
					kind = "bat",
					x = wx + 2,
					y = by,
					w = Config.BAT_W,
					h = Config.BAT_H,
					vx = Config.BAT_SPEED,
					vy = 0,
					baseY = by,
					homeX = wx + 2,
					facing = 1,
					hp = Config.BAT_HP,
					hurtTimer = 0,
					knockbackTimer = 0,
					alive = true,
					phase = c * 0.9,
					handle = h,
				})
			elseif ch == "M" then
				local h = SpriteRenderer.createSprite(self._entityLayer, "boss_idle_1", 12)
				local bossY = (r * ts) - Config.BOSS_H
				self._boss = {
					active = false,
					defeated = false,
					x = wx - 6,
					y = bossY,
					w = Config.BOSS_W,
					h = Config.BOSS_H,
					vx = 0,
					vy = 0,
					facing = -1,
					hp = Config.BOSS_MAX_HP,
					maxHp = Config.BOSS_MAX_HP,
					state = "dormant",
					stateTimer = 0.8,
					nextAttack = "leap",
					hurtTimer = 0,
					castShotsLeft = 0,
					castCooldown = 0,
					grounded = true,
					handle = h,
				}
			end
		end
	end

	-- 보스 아레나 경계 설정
	if stage.hasBoss and self._gateCol then
		self._arenaMinX = (self._gateCol - 1) * ts
		self._arenaMaxX = self._worldWidth - Config.VIRTUAL_WIDTH
	else
		self._arenaMinX = 0
		self._arenaMaxX = math.max(0, self._worldWidth - Config.VIRTUAL_WIDTH)
	end

	-- 플레이어 초기화
	local p = self._player
	p.x = spawnX
	p.y = spawnY
	p.vx = 0
	p.vy = 0
	p.facing = 1
	p.grounded = false
	p.jumpsRemaining = Config.MAX_JUMPS
	p.coyoteTimer = 0
	p.jumpBufferTimer = 0
	p.attackTimer = 0
	p.attackCooldown = 0
	p.attackDir = "forward"
	p.pogoBounced = false
	table.clear(p.hitSet)
	p.hurtTimer = 0
	p.invincibleTimer = 0
	p.hearts = Config.MAX_HEARTS
	p.checkpointX = spawnX
	p.checkpointY = spawnY
	p.animTimer = 0
	p.fromPogoOrSpring = false

	p.handle = SpriteRenderer.createSprite(self._entityLayer, "player_idle_1", 15)
	p.slashHandle = SpriteRenderer.createSprite(self._effectLayer, "slash_arc_f1", 22)
	if p.slashHandle then
		SpriteRenderer.setVisible(p.slashHandle, false)
	end

	self:_updateCamera(1)
	self:_syncVisuals()
	self:_notifyStats()
end

function StageEngine:setPaused(paused: boolean)
	self._paused = paused
end

function StageEngine:isPaused(): boolean
	return self._paused
end

function StageEngine:isEnded(): boolean
	return self._ended
end

function StageEngine:_notifyStats()
	local p = self._player
	self._callbacks.onStatsChanged(p.hearts, Config.MAX_HEARTS, self._coinsCollected, self._score, self._stage.name)
end

function StageEngine:_addShake(magnitude: number, duration: number)
	self._shakeMag = math.max(self._shakeMag, magnitude)
	self._shakeTimer = math.max(self._shakeTimer, duration)
end

function StageEngine:_spawnEffect(x: number, y: number, w: number, h: number, key1: string, key2: string, duration: number)
	local handle = SpriteRenderer.createSprite(self._effectLayer, key1, 21)
	table.insert(self._effects, {
		x = x,
		y = y,
		w = w,
		h = h,
		timer = duration,
		duration = duration,
		key1 = key1,
		key2 = key2,
		handle = handle,
	})
end

function StageEngine:_isSolidTile(col: number, row: number): boolean
	if row < 1 then
		return false
	end
	if row > self._heightTiles then
		return false
	end
	if col < 1 or col > self._widthTiles then
		return true
	end
	local ch = self._grid[row][col]
	if ch == "#" or ch == "=" then
		return true
	end
	if ch == "|" and self._gateClosed then
		return true
	end
	return false
end

function StageEngine:_isOneWayTile(col: number, row: number): boolean
	if row < 1 or row > self._heightTiles or col < 1 or col > self._widthTiles then
		return false
	end
	return self._grid[row][col] == "-"
end

function StageEngine:_resolveEntityBox(entity: { x: number, y: number, w: number, h: number, vx: number, vy: number }, dt: number, useOneWay: boolean): boolean
	local ts = Config.TILE_SIZE

	-- 1. X축 이동 및 충돌 해결
	entity.x += entity.vx * dt
	local topRow = math.floor((entity.y + 0.01) / ts) + 1
	local bottomRow = math.floor((entity.y + entity.h - 0.01) / ts) + 1

	if entity.vx > 0 then
		local rightCol = math.floor((entity.x + entity.w - 0.01) / ts) + 1
		for r = topRow, bottomRow do
			if self:_isSolidTile(rightCol, r) then
				entity.x = (rightCol - 1) * ts - entity.w
				entity.vx = 0
				break
			end
		end
	elseif entity.vx < 0 then
		local leftCol = math.floor((entity.x + 0.01) / ts) + 1
		for r = topRow, bottomRow do
			if self:_isSolidTile(leftCol, r) then
				entity.x = leftCol * ts
				entity.vx = 0
				break
			end
		end
	end

	-- 2. Y축 이동 및 충돌 해결
	local prevBottom = entity.y + entity.h
	entity.y += entity.vy * dt
	local grounded = false

	local leftCol = math.floor((entity.x + 0.01) / ts) + 1
	local rightCol = math.floor((entity.x + entity.w - 0.01) / ts) + 1

	if entity.vy >= 0 then
		local bRow = math.floor((entity.y + entity.h - 0.01) / ts) + 1
		for c = leftCol, rightCol do
			local solid = self:_isSolidTile(c, bRow)
			local oneway = useOneWay and self:_isOneWayTile(c, bRow) and (prevBottom <= (bRow - 1) * ts + 2.5)
			if solid or oneway then
				entity.y = (bRow - 1) * ts - entity.h
				entity.vy = 0
				grounded = true
				break
			end
		end
	elseif entity.vy < 0 then
		local tRow = math.floor((entity.y + 0.01) / ts) + 1
		for c = leftCol, rightCol do
			if self:_isSolidTile(c, tRow) then
				entity.y = tRow * ts
				entity.vy = 0
				break
			end
		end
	end

	return grounded
end

function StageEngine:_damagePlayer(amount: number, knockFromX: number?, respawnOnCheckpoint: boolean)
	local p = self._player
	if self._ended then
		return
	end
	if p.invincibleTimer > 0 and not respawnOnCheckpoint then
		return
	end

	p.hearts = math.max(0, p.hearts - amount)
	p.invincibleTimer = Config.INVINCIBLE_DURATION
	p.hurtTimer = Config.HURT_FLASH_DURATION
	self:_addShake(2.5, 0.20)
	self:_notifyStats()

	if p.hearts <= 0 then
		self._ended = true
		self._callbacks.onGameOver({
			stageId = self._stage.id,
			coins = self._coinsCollected,
			score = self._score,
		})
		return
	end

	if respawnOnCheckpoint then
		p.x = p.checkpointX
		p.y = p.checkpointY
		p.vx = 0
		p.vy = 0
		p.jumpsRemaining = Config.MAX_JUMPS
		p.fromPogoOrSpring = false
	else
		local center = p.x + p.w / 2
		local pushDir = if knockFromX and center < knockFromX then -1 else 1
		p.vx = pushDir * Config.HURT_KNOCKBACK_X
		p.vy = Config.HURT_KNOCKBACK_Y
		p.grounded = false
		p.fromPogoOrSpring = true
	end
end

function StageEngine:_triggerPogoBounce()
	local p = self._player
	p.vy = Config.POGO_BOUNCE_VELOCITY
	p.grounded = false
	p.jumpsRemaining = math.max(p.jumpsRemaining, 1)
	p.pogoBounced = true
	p.fromPogoOrSpring = true
	self:_addShake(1.0, 0.08)
end

function StageEngine:_startBossFight()
	local boss = self._boss
	if not boss or boss.active or boss.defeated then
		return
	end
	boss.active = true
	boss.state = "idle"
	boss.stateTimer = 0.85
	self._gateClosed = true
	for _, g in ipairs(self._gates) do
		SpriteRenderer.setVisible(g.handle, true)
	end
	self:_addShake(2.0, 0.25)
	self._callbacks.onBossStart(Config.BOSS_NAME, boss.maxHp)
end

function StageEngine:_defeatBoss()
	local boss = self._boss
	if not boss or boss.defeated then
		return
	end
	boss.defeated = true
	boss.active = false
	boss.state = "defeated"
	boss.vx = 0
	boss.vy = 0
	for _, fb in ipairs(self._fireballs) do
		SpriteRenderer.destroy(fb.handle)
	end
	table.clear(self._fireballs)

	self._score += Config.BOSS_DEFEAT_BONUS
	self:_addShake(3.5, 0.45)
	self:_spawnEffect(boss.x + 2, boss.y + 2, 24, 24, "hit_spark_1", "hit_spark_2", 0.35)
	self:_notifyStats()
	self._callbacks.onBossDefeated()

	if self._goal then
		self._goal.active = true
		SpriteRenderer.setVisible(self._goal.handle, true)
	end
end

function StageEngine:_spawnFireball(x: number, y: number, vx: number, vy: number)
	local h = SpriteRenderer.createSprite(self._entityLayer, "fireball_1", 13)
	table.insert(self._fireballs, {
		x = x,
		y = y,
		w = 10,
		h = 10,
		vx = vx,
		vy = vy,
		life = 4.5,
		handle = h,
	})
end

function StageEngine:_stepPlayer(dt: number)
	local p = self._player
	local input = self._input

	-- 타이머 갱신
	if p.invincibleTimer > 0 then
		p.invincibleTimer = math.max(0, p.invincibleTimer - dt)
	end
	if p.hurtTimer > 0 then
		p.hurtTimer = math.max(0, p.hurtTimer - dt)
	end
	if p.attackCooldown > 0 then
		p.attackCooldown = math.max(0, p.attackCooldown - dt)
	end
	if p.attackTimer > 0 then
		p.attackTimer = math.max(0, p.attackTimer - dt)
	end

	-- 1. 좌우 이동 가속/감속
	local moveX = input:getMoveX()
	if moveX ~= 0 and p.hurtTimer <= 0.08 then
		p.facing = if moveX > 0 then 1 else -1
	end

	local targetVx = moveX * Config.MOVE_SPEED
	local accel = if p.grounded
		then (if moveX ~= 0 then Config.GROUND_ACCEL else Config.GROUND_DECEL)
		else (if moveX ~= 0 then Config.AIR_ACCEL else Config.AIR_DECEL)

	if p.hurtTimer <= 0.10 then
		p.vx = moveToward(p.vx, targetVx, accel * dt)
	end

	-- 2. 코요테 타임 & 점프 버퍼링
	if p.grounded then
		p.coyoteTimer = Config.COYOTE_TIME
		p.jumpsRemaining = Config.MAX_JUMPS
	else
		p.coyoteTimer = math.max(0, p.coyoteTimer - dt)
	end

	if input:consumeJumpPressed() then
		p.jumpBufferTimer = Config.JUMP_BUFFER_TIME
	else
		p.jumpBufferTimer = math.max(0, p.jumpBufferTimer - dt)
	end

	-- 3. 점프 & 2단 점프 실행
	if p.jumpBufferTimer > 0 then
		if p.coyoteTimer > 0 then
			p.vy = Config.JUMP_VELOCITY
			p.grounded = false
			p.coyoteTimer = 0
			p.jumpBufferTimer = 0
			p.jumpsRemaining = Config.MAX_JUMPS - 1
			p.fromPogoOrSpring = false
			self:_spawnEffect(p.x - 2, p.y + p.h - 10, 14, 14, "dust_1", "dust_2", 0.22)
		elseif p.jumpsRemaining > 0 then
			p.vy = Config.DOUBLE_JUMP_VELOCITY
			p.grounded = false
			p.jumpBufferTimer = 0
			p.jumpsRemaining -= 1
			p.fromPogoOrSpring = false
			self:_spawnEffect(p.x - 2, p.y + p.h - 8, 14, 14, "dust_1", "dust_2", 0.22)
		end
	end

	-- 가변 점프 높이 (점프 키를 빨리 떼면 상승 속도 감쇄; 포고/스프링 반발은 최대 높이 유지)
	if not input:isJumpHeld() and p.vy < -20 and not p.fromPogoOrSpring then
		p.vy = math.max(p.vy, p.vy * (1 - Config.JUMP_CUT_MULTIPLIER * 10 * dt))
	end

	-- 4. 중력 적용 및 지형 충돌
	p.vy = math.min(Config.MAX_FALL_SPEED, p.vy + Config.GRAVITY * dt)
	p.grounded = self:_resolveEntityBox(p, dt, true)
	if p.grounded then
		p.fromPogoOrSpring = false
	end

	-- 스테이지 좌우 경계 보정
	if p.x < 0 then
		p.x = 0
		p.vx = 0
	elseif p.x + p.w > self._worldWidth then
		p.x = self._worldWidth - p.w
		p.vx = 0
	end

	-- 5. 검 공격 & 공중 하단 베기(포고 점프)
	local pogoPressed = input:consumePogoPressed()
	local attackPressed = input:consumeAttackPressed()
	if (attackPressed or pogoPressed) and p.attackCooldown <= 0 then
		local useDown = (not p.grounded) and (pogoPressed or input:isDownHeld())
		p.attackDir = if useDown then "down" else "forward"
		p.attackTimer = Config.ATTACK_DURATION
		p.attackCooldown = Config.ATTACK_COOLDOWN
		p.pogoBounced = false
		table.clear(p.hitSet)
	end

	if p.attackTimer > 0 then
		self:_processSwordHitbox()
	end

	-- 6. 오브젝트 상호작용 (스프링, 코인, 하트, 체크포인트, 가시, 용암, 포탈, 보스문)
	for _, spr in ipairs(self._springs) do
		if spr.animTimer > 0 then
			spr.animTimer = math.max(0, spr.animTimer - dt)
		end
		if aabbOverlap(p.x, p.y, p.w, p.h, spr.x + 2, spr.y + 6, 12, 10) and p.vy >= -20 then
			p.vy = Config.SPRING_VELOCITY
			p.grounded = false
			p.jumpsRemaining = Config.MAX_JUMPS - 1
			p.fromPogoOrSpring = true
			spr.animTimer = 0.25
			self:_spawnEffect(spr.x + 1, spr.y + 2, 14, 14, "dust_1", "dust_2", 0.22)
		end
	end

	for _, c in ipairs(self._coins) do
		if not c.collected and aabbOverlap(p.x, p.y, p.w, p.h, c.x + 2, c.y + 2, 12, 12) then
			c.collected = true
			SpriteRenderer.setVisible(c.handle, false)
			self._coinsCollected += 1
			self._score += Config.COIN_SCORE
			self:_spawnEffect(c.x + 2, c.y + 2, 12, 12, "hit_spark_1", "hit_spark_2", 0.18)
			self:_notifyStats()
		end
	end

	for _, ht in ipairs(self._hearts) do
		if not ht.collected and aabbOverlap(p.x, p.y, p.w, p.h, ht.x + 2, ht.y + 2, 12, 12) then
			ht.collected = true
			SpriteRenderer.setVisible(ht.handle, false)
			if p.hearts < Config.MAX_HEARTS then
				p.hearts += 1
			else
				self._score += 150
			end
			self:_spawnEffect(ht.x + 2, ht.y + 2, 12, 12, "hit_spark_1", "hit_spark_2", 0.22)
			self:_notifyStats()
		end
	end

	for _, cp in ipairs(self._checkpoints) do
		if not cp.active and aabbOverlap(p.x, p.y, p.w, p.h, cp.x + 2, cp.y, 12, 16) then
			cp.active = true
			p.checkpointX = cp.x + (Config.TILE_SIZE - p.w) / 2
			p.checkpointY = cp.y + (Config.TILE_SIZE - p.h)
			if p.hearts < Config.MAX_HEARTS then
				p.hearts += 1
			end
			self:_spawnEffect(cp.x + 1, cp.y - 2, 14, 14, "hit_spark_1", "hit_spark_2", 0.26)
			self:_notifyStats()
		end
	end

	-- 가시 피해 판정 (스치기 판정은 약간 좁게)
	for _, sp in ipairs(self._spikes) do
		if aabbOverlap(p.x, p.y, p.w, p.h, sp.x + 3, sp.y + 7, sp.w - 6, sp.h - 7) then
			self:_damagePlayer(1, sp.x + sp.w / 2, false)
			break
		end
	end

	-- 용암 또는 맵 낙하 판정
	local fellOut = p.y > self._worldHeight + 12
	local hitLava = false
	for _, lv in ipairs(self._lavas) do
		if aabbOverlap(p.x, p.y, p.w, p.h, lv.x + 1, lv.y + 2, lv.w - 2, lv.h - 2) then
			hitLava = true
			break
		end
	end
	if fellOut or hitLava then
		self:_damagePlayer(1, nil, true)
	end

	-- 보스 아레나 문 통과 감지
	if self._stage.hasBoss and self._gateCol and not self._gateClosed then
		local gateRightX = self._gateCol * Config.TILE_SIZE
		if p.x > gateRightX + 4 then
			self:_startBossFight()
		end
	end

	-- 클리어 포탈 도달
	if self._goal and self._goal.active then
		if aabbOverlap(p.x, p.y, p.w, p.h, self._goal.x + 2, self._goal.y + 2, 12, 12) then
			self._ended = true
			self._score += Config.STAGE_CLEAR_BONUS + (p.hearts * 100)
			self:_notifyStats()
			self._callbacks.onStageClear({
				stageId = self._stage.id,
				coins = self._coinsCollected,
				score = self._score,
				timeSec = math.floor(self._elapsedTime * 10) / 10,
			})
		end
	end

	p.animTimer += dt
end

function StageEngine:_getSlashRect(): (number, number, number, number)
	local p = self._player
	local cx = p.x + p.w / 2
	local cy = p.y + p.h / 2
	if p.attackDir == "down" then
		local sw = Config.POGO_SLASH_W
		local sh = Config.POGO_SLASH_H
		return cx - sw / 2, p.y + p.h - 3, sw, sh
	else
		local sw = Config.FORWARD_SLASH_W
		local sh = Config.FORWARD_SLASH_H
		local sx = if p.facing == 1 then (p.x + p.w - 2) else (p.x - sw + 2)
		return sx, cy - sh / 2, sw, sh
	end
end

function StageEngine:_processSwordHitbox()
	local p = self._player
	local sx, sy, sw, sh = self:_getSlashRect()

	-- 1. 일반 적 타격
	for _, enemy in ipairs(self._enemies) do
		if enemy.alive and not p.hitSet[enemy] then
			if aabbOverlap(sx, sy, sw, sh, enemy.x, enemy.y, enemy.w, enemy.h) then
				p.hitSet[enemy] = true
				enemy.hp -= Config.SWORD_DAMAGE
				enemy.hurtTimer = 0.16
				if enemy.kind ~= "bat" then
					enemy.knockbackTimer = 0.15
					enemy.vx = p.facing * Config.KNOCKBACK_X
				end
				self:_spawnEffect(enemy.x, enemy.y - 2, 14, 14, "hit_spark_1", "hit_spark_2", 0.18)
				self:_addShake(1.2, 0.10)

				if enemy.hp <= 0 then
					enemy.alive = false
					SpriteRenderer.setVisible(enemy.handle, false)
					self._score += Config.ENEMY_SCORE
					self:_spawnEffect(enemy.x - 2, enemy.y - 2, 16, 16, "hit_spark_1", "hit_spark_2", 0.24)
					self:_notifyStats()
				end

				if p.attackDir == "down" and not p.pogoBounced then
					self:_triggerPogoBounce()
				end
			end
		end
	end

	-- 2. 보스 타격
	local boss = self._boss
	if boss and boss.active and not boss.defeated and not p.hitSet[boss] then
		if aabbOverlap(sx, sy, sw, sh, boss.x, boss.y, boss.w, boss.h) then
			p.hitSet[boss] = true
			boss.hp = math.max(0, boss.hp - Config.SWORD_DAMAGE)
			boss.hurtTimer = 0.14
			self:_spawnEffect(sx + sw / 2 - 7, sy + sh / 2 - 7, 14, 14, "hit_spark_1", "hit_spark_2", 0.18)
			self:_addShake(1.5, 0.10)
			self._callbacks.onBossHpChanged(boss.hp, boss.maxHp)

			if p.attackDir == "down" and not p.pogoBounced then
				self:_triggerPogoBounce()
			end

			if boss.hp <= 0 then
				self:_defeatBoss()
			end
		end
	end

	-- 3. 화염구 베어내기
	for i = #self._fireballs, 1, -1 do
		local fb = self._fireballs[i]
		if aabbOverlap(sx, sy, sw, sh, fb.x, fb.y, fb.w, fb.h) then
			self:_spawnEffect(fb.x - 2, fb.y - 2, 14, 14, "hit_spark_1", "hit_spark_2", 0.18)
			SpriteRenderer.destroy(fb.handle)
			table.remove(self._fireballs, i)
			self._score += 50
			self:_notifyStats()
			if p.attackDir == "down" and not p.pogoBounced then
				self:_triggerPogoBounce()
			end
		end
	end

	-- 4. 가시 포고 점프 (공중 하단 베기 전용)
	if p.attackDir == "down" and not p.pogoBounced then
		for _, sp in ipairs(self._spikes) do
			if aabbOverlap(sx, sy, sw, sh, sp.x + 1, sp.y + 3, sp.w - 2, sp.h - 3) then
				self:_triggerPogoBounce()
				self:_spawnEffect(sp.x + 1, sp.y - 2, 14, 14, "hit_spark_1", "hit_spark_2", 0.16)
				break
			end
		end
	end
end

function StageEngine:_stepEnemies(dt: number)
	local ts = Config.TILE_SIZE
	local p = self._player

	for _, enemy in ipairs(self._enemies) do
		if enemy.alive then
			if enemy.hurtTimer > 0 then
				enemy.hurtTimer = math.max(0, enemy.hurtTimer - dt)
			end

			if enemy.kind == "bat" then
				enemy.phase += dt * 3.8
				enemy.x += enemy.vx * dt
				enemy.y = enemy.baseY + math.sin(enemy.phase) * Config.BAT_AMPLITUDE
				if enemy.x > enemy.homeX + 36 then
					enemy.vx = -Config.BAT_SPEED
					enemy.facing = -1
				elseif enemy.x < enemy.homeX - 36 then
					enemy.vx = Config.BAT_SPEED
					enemy.facing = 1
				else
					enemy.facing = if enemy.vx >= 0 then 1 else -1
				end
			else
				local patrolSpeed = if enemy.kind == "fireslime" then Config.FIRE_SLIME_SPEED else Config.SLIME_SPEED
				if enemy.knockbackTimer > 0 then
					enemy.knockbackTimer = math.max(0, enemy.knockbackTimer - dt)
					enemy.vx = moveToward(enemy.vx, 0, 420 * dt)
					if enemy.knockbackTimer <= 0 then
						enemy.vx = enemy.facing * patrolSpeed
					end
				else
					-- 앞쪽 벽 또는 낭떠러지 감지하여 방향 전환
					local dir = if enemy.vx >= 0 then 1 else -1
					enemy.facing = dir
					local aheadX = if dir == 1 then (enemy.x + enemy.w + 2) else (enemy.x - 2)
					local aheadCol = math.floor(aheadX / ts) + 1
					local bodyRow = math.floor((enemy.y + enemy.h * 0.5) / ts) + 1
					local floorRow = math.floor((enemy.y + enemy.h + 3) / ts) + 1
					local hasWall = self:_isSolidTile(aheadCol, bodyRow)
					local hasFloor = self:_isSolidTile(aheadCol, floorRow) or self:_isOneWayTile(aheadCol, floorRow)
					if hasWall or not hasFloor then
						enemy.vx = -dir * patrolSpeed
						enemy.facing = -dir
					end
				end

				enemy.vy = math.min(Config.MAX_FALL_SPEED, enemy.vy + Config.GRAVITY * dt)
				self:_resolveEntityBox(enemy, dt, true)
			end

			-- 플레이어와 접촉 피해
			if aabbOverlap(p.x, p.y, p.w, p.h, enemy.x + 1, enemy.y + 1, enemy.w - 2, enemy.h - 2) then
				self:_damagePlayer(1, enemy.x + enemy.w / 2, false)
			end
		end
	end
end

function StageEngine:_stepBoss(dt: number)
	local boss = self._boss
	if not boss or not boss.active or boss.defeated then
		return
	end

	local p = self._player
	local bossCx = boss.x + boss.w / 2
	local playerCx = p.x + p.w / 2
	local phase2 = boss.hp <= math.floor(boss.maxHp / 2)

	if boss.hurtTimer > 0 then
		boss.hurtTimer = math.max(0, boss.hurtTimer - dt)
	end

	boss.stateTimer -= dt

	if boss.state == "idle" then
		boss.vx = 0
		boss.facing = if playerCx >= bossCx then 1 else -1
		if boss.stateTimer <= 0 then
			if boss.nextAttack == "leap" then
				boss.state = "charge"
				boss.stateTimer = if phase2 then 0.40 else 0.52
				boss.nextAttack = "cast"
			else
				boss.state = "cast"
				boss.stateTimer = if phase2 then 0.85 else 0.65
				boss.castShotsLeft = if phase2 then 2 else 1
				boss.castCooldown = 0.18
				boss.nextAttack = "leap"
			end
		end
	elseif boss.state == "charge" then
		boss.vx = 0
		boss.facing = if playerCx >= bossCx then 1 else -1
		if boss.stateTimer <= 0 then
			boss.state = "leap"
			boss.stateTimer = 2.0
			boss.vy = if phase2 then -260 else -240
			local dist = math.clamp(playerCx - bossCx, -160, 160)
			boss.vx = dist * 1.15
			boss.grounded = false
		end
	elseif boss.state == "leap" then
		-- 착지 시 충격파(바닥 화염구 좌우 발사)
		if boss.grounded and boss.vy >= 0 then
			boss.state = "slam"
			boss.stateTimer = if phase2 then 0.28 else 0.38
			boss.vx = 0
			self:_addShake(3.0, 0.22)
			local speed = if phase2 then 86 else 72
			self:_spawnFireball(boss.x - 4, boss.y + boss.h - 11, -speed, 0)
			self:_spawnFireball(boss.x + boss.w - 4, boss.y + boss.h - 11, speed, 0)
		end
	elseif boss.state == "slam" then
		boss.vx = 0
		if boss.stateTimer <= 0 then
			boss.state = "idle"
			boss.stateTimer = if phase2 then 0.65 else 0.95
		end
	elseif boss.state == "cast" then
		boss.vx = 0
		boss.facing = if playerCx >= bossCx then 1 else -1
		if boss.castShotsLeft > 0 then
			boss.castCooldown -= dt
			if boss.castCooldown <= 0 then
				boss.castShotsLeft -= 1
				boss.castCooldown = 0.28
				local speed = if phase2 then 98 else 82
				local dir = boss.facing
				local spawnFx = if dir == 1 then (boss.x + boss.w - 2) else (boss.x - 8)
				local spawnFy = boss.y + boss.h - 16
				self:_spawnFireball(spawnFx, spawnFy, dir * speed, 0)
			end
		end
		if boss.stateTimer <= 0 then
			boss.state = "idle"
			boss.stateTimer = if phase2 then 0.65 else 0.95
		end
	end

	boss.vy = math.min(Config.MAX_FALL_SPEED, boss.vy + Config.GRAVITY * dt)
	boss.grounded = self:_resolveEntityBox(boss, dt, false)

	-- 플레이어 접촉 피해
	if aabbOverlap(p.x, p.y, p.w, p.h, boss.x + 2, boss.y + 3, boss.w - 4, boss.h - 3) then
		self:_damagePlayer(1, boss.x + boss.w / 2, false)
	end
end

function StageEngine:_stepFireballs(dt: number)
	local ts = Config.TILE_SIZE
	local p = self._player

	for i = #self._fireballs, 1, -1 do
		local fb = self._fireballs[i]
		fb.life -= dt
		fb.x += fb.vx * dt
		fb.y += fb.vy * dt

		local col = math.floor((fb.x + fb.w / 2) / ts) + 1
		local row = math.floor((fb.y + fb.h / 2) / ts) + 1
		local hitWall = self:_isSolidTile(col, row)

		if fb.life <= 0 or hitWall then
			SpriteRenderer.destroy(fb.handle)
			table.remove(self._fireballs, i)
		elseif aabbOverlap(p.x, p.y, p.w, p.h, fb.x + 1, fb.y + 1, fb.w - 2, fb.h - 2) then
			self:_damagePlayer(1, fb.x + fb.w / 2, false)
			SpriteRenderer.destroy(fb.handle)
			table.remove(self._fireballs, i)
		end
	end
end

function StageEngine:_stepEffects(dt: number)
	for i = #self._effects, 1, -1 do
		local fx = self._effects[i]
		fx.timer -= dt
		if fx.timer <= 0 then
			SpriteRenderer.destroy(fx.handle)
			table.remove(self._effects, i)
		end
	end
end

function StageEngine:_updateCamera(dt: number)
	local p = self._player
	local targetCamX = (p.x + p.w / 2) - Config.VIRTUAL_WIDTH * 0.42
	local minX = if self._gateClosed then self._arenaMinX else 0
	local maxX = math.max(minX, self._worldWidth - Config.VIRTUAL_WIDTH)
	targetCamX = math.clamp(targetCamX, minX, maxX)

	local targetCamY = (p.y + p.h / 2) - Config.VIRTUAL_HEIGHT * 0.56
	local maxY = math.max(0, self._worldHeight - Config.VIRTUAL_HEIGHT)
	targetCamY = math.clamp(targetCamY, 0, maxY)

	local lerpAlpha = math.min(1, dt * 10)
	self._camX += (targetCamX - self._camX) * lerpAlpha
	self._camY += (targetCamY - self._camY) * lerpAlpha

	if self._shakeTimer > 0 then
		self._shakeTimer = math.max(0, self._shakeTimer - dt)
		if self._shakeTimer <= 0 then
			self._shakeMag = 0
		end
	end
end

function StageEngine:_syncVisuals()
	local shakeX = 0
	local shakeY = 0
	if self._shakeTimer > 0 and self._shakeMag > 0 then
		shakeX = math.round((math.random() * 2 - 1) * self._shakeMag)
		shakeY = math.round((math.random() * 2 - 1) * self._shakeMag)
	end

	local camX = math.round(self._camX) - shakeX
	local camY = math.round(self._camY) - shakeY
	local ts = Config.TILE_SIZE

	-- 배경 언덕 패럴랙스
	local backOffset = -((camX * 0.25) % 80)
	self._hillBack.Position = UDim2.fromScale(backOffset / Config.VIRTUAL_WIDTH, 0.56)
	self._hillBack.Size = UDim2.fromScale(1.6, 0.44)

	local frontOffset = -((camX * 0.45) % 80)
	self._hillFront.Position = UDim2.fromScale(frontOffset / Config.VIRTUAL_WIDTH, 0.72)
	self._hillFront.Size = UDim2.fromScale(1.6, 0.28)

	-- 화면 안쪽 타일만 위치 업데이트 (오프스크린 컬링)
	for _, tv in ipairs(self._tileVisuals) do
		local sx = tv.x - camX
		local sy = tv.y - camY
		if sx + ts < -16 or sx > Config.VIRTUAL_WIDTH + 16 or sy + ts < -16 or sy > Config.VIRTUAL_HEIGHT + 16 then
			SpriteRenderer.setVisible(tv.handle, false)
		else
			if tv.kind ~= "gate" or self._gateClosed then
				SpriteRenderer.setVisible(tv.handle, true)
				SpriteRenderer.setVirtualRect(tv.handle, sx, sy, ts, ts)
			end
		end
	end

	-- 코인 애니메이션
	local coinFrame = math.floor(self._globalAnim * 7) % 4 + 1
	local coinKey = "coin_" .. tostring(coinFrame)
	for _, c in ipairs(self._coins) do
		if not c.collected then
			local bob = math.round(math.sin(self._globalAnim * 4 + c.x * 0.1) * 1.2)
			SpriteRenderer.setSprite(c.handle, coinKey, 1)
			SpriteRenderer.setVirtualRect(c.handle, c.x - camX, c.y + bob - camY, ts, ts)
		end
	end

	for _, ht in ipairs(self._hearts) do
		if not ht.collected then
			local bob = math.round(math.sin(self._globalAnim * 4 + ht.x * 0.1) * 1.2)
			SpriteRenderer.setVirtualRect(ht.handle, ht.x - camX, ht.y + bob - camY, ts, ts)
		end
	end

	for _, spr in ipairs(self._springs) do
		local sk = if spr.animTimer > 0 then "spring_active" else "spring_idle"
		SpriteRenderer.setSprite(spr.handle, sk, 1)
		SpriteRenderer.setVirtualRect(spr.handle, spr.x - camX, spr.y - camY, ts, ts)
	end

	local flagFrame = if (math.floor(self._globalAnim * 5) % 2 == 0) then "flag_on_1" else "flag_on_2"
	for _, cp in ipairs(self._checkpoints) do
		SpriteRenderer.setSprite(cp.handle, if cp.active then flagFrame else "flag_off", 1)
		SpriteRenderer.setVirtualRect(cp.handle, cp.x - camX, cp.y - camY, ts, ts)
	end

	if self._goal and self._goal.active then
		local portalKey = if (math.floor(self._globalAnim * 6) % 2 == 0) then "portal_1" else "portal_2"
		SpriteRenderer.setSprite(self._goal.handle, portalKey, 1)
		SpriteRenderer.setVirtualRect(self._goal.handle, self._goal.x - camX, self._goal.y - camY, ts, ts)
	end

	-- 적 렌더링
	local anim2 = math.floor(self._globalAnim * 6) % 2 == 0
	for _, enemy in ipairs(self._enemies) do
		if enemy.alive then
			local key = "slime_1"
			if enemy.kind == "slime" then
				key = if enemy.hurtTimer > 0 then "slime_hurt" elseif anim2 then "slime_1" else "slime_2"
			elseif enemy.kind == "fireslime" then
				key = if enemy.hurtTimer > 0 then "fireslime_hurt" elseif anim2 then "fireslime_1" else "fireslime_2"
			elseif enemy.kind == "bat" then
				key = if enemy.hurtTimer > 0 then "bat_hurt" elseif anim2 then "bat_1" else "bat_2"
			end
			SpriteRenderer.setSprite(enemy.handle, key, enemy.facing)
			local drawX = enemy.x - (ts - enemy.w) / 2 - camX
			local drawY = enemy.y - (ts - enemy.h) - camY
			SpriteRenderer.setVirtualRect(enemy.handle, drawX, drawY, ts, ts)
		end
	end

	-- 보스 렌더링
	local boss = self._boss
	if boss then
		local bKey = "boss_idle_1"
		if boss.defeated then
			bKey = "boss_defeat"
		elseif boss.hurtTimer > 0 then
			bKey = "boss_hurt"
		elseif boss.state == "charge" then
			bKey = "boss_charge"
		elseif boss.state == "leap" then
			bKey = "boss_jump"
		elseif boss.state == "slam" then
			bKey = "boss_slam"
		elseif boss.state == "cast" then
			bKey = "boss_cast"
		else
			bKey = if anim2 then "boss_idle_1" else "boss_idle_2"
		end
		SpriteRenderer.setSprite(boss.handle, bKey, boss.facing)
		local bSize = Config.BOSS_SPRITE_SIZE
		local bx = boss.x - (bSize - boss.w) / 2 - camX
		local by = boss.y - (bSize - boss.h) - camY
		SpriteRenderer.setVirtualRect(boss.handle, bx, by, bSize, bSize)
	end

	-- 화염구 렌더링
	local fbKey = if math.floor(self._globalAnim * 12) % 2 == 0 then "fireball_1" else "fireball_2"
	for _, fb in ipairs(self._fireballs) do
		SpriteRenderer.setSprite(fb.handle, fbKey, if fb.vx >= 0 then 1 else -1)
		SpriteRenderer.setVirtualRect(fb.handle, fb.x - 3 - camX, fb.y - 3 - camY, ts, ts)
	end

	-- 플레이어 렌더링 (히트박스 하단 정렬)
	local p = self._player
	if p.handle then
		local pKey = "player_idle_1"
		if p.hurtTimer > 0 then
			pKey = "player_hurt"
		elseif p.attackTimer > 0 then
			pKey = if p.attackDir == "down" then "player_slash_d" else "player_slash_f"
		elseif not p.grounded then
			if p.jumpsRemaining == 0 and p.vy < 0 then
				pKey = if math.floor(p.animTimer * 16) % 2 == 0 then "player_djump_1" else "player_djump_2"
			elseif p.vy < 0 then
				pKey = "player_jump"
			else
				pKey = "player_fall"
			end
		elseif math.abs(p.vx) > 8 then
			local runFrame = math.floor(p.animTimer * 10) % 4 + 1
			pKey = "player_run_" .. tostring(runFrame)
		else
			pKey = if math.floor(p.animTimer * 2.5) % 2 == 0 then "player_idle_1" else "player_idle_2"
		end

		local blinkHide = p.invincibleTimer > 0 and (math.floor(self._globalAnim * 20) % 2 == 1)
		SpriteRenderer.setVisible(p.handle, not blinkHide)
		SpriteRenderer.setSprite(p.handle, pKey, p.facing)
		local pxDraw = p.x - (Config.PLAYER_SPRITE_W - p.w) / 2 - camX
		local pyDraw = p.y - (Config.PLAYER_SPRITE_H - p.h) - camY
		SpriteRenderer.setVirtualRect(p.handle, pxDraw, pyDraw, Config.PLAYER_SPRITE_W, Config.PLAYER_SPRITE_H)
	end

	-- 검격 이펙트 렌더링
	if p.slashHandle then
		if p.attackTimer > 0 then
			local half = Config.ATTACK_DURATION * 0.5
			local isFirst = p.attackTimer > half
			local sKey = if p.attackDir == "down"
				then (if isFirst then "slash_arc_d1" else "slash_arc_d2")
				else (if isFirst then "slash_arc_f1" else "slash_arc_f2")
			local sx, sy, sw, sh = self:_getSlashRect()
			SpriteRenderer.setVisible(p.slashHandle, true)
			SpriteRenderer.setSprite(p.slashHandle, sKey, p.facing)
			SpriteRenderer.setVirtualRect(p.slashHandle, sx - camX, sy - camY, sw, sh)
		else
			SpriteRenderer.setVisible(p.slashHandle, false)
		end
	end

	-- 파티클 이펙트 렌더링
	for _, fx in ipairs(self._effects) do
		local ratio = fx.timer / fx.duration
		local fKey = if ratio > 0.5 then fx.key1 else fx.key2
		SpriteRenderer.setSprite(fx.handle, fKey, 1)
		SpriteRenderer.setVirtualRect(fx.handle, fx.x - camX, fx.y - camY, fx.w, fx.h)
	end
end

function StageEngine:update(rawDt: number)
	if self._paused or self._ended then
		return
	end

	local dt = math.min(rawDt, Config.MAX_FRAME_DT)
	self._accumulator += dt

	while self._accumulator >= Config.FIXED_DT do
		self._accumulator -= Config.FIXED_DT
		self._globalAnim += Config.FIXED_DT
		self._elapsedTime += Config.FIXED_DT

		self:_stepPlayer(Config.FIXED_DT)
		if self._ended then
			break
		end
		self:_stepEnemies(Config.FIXED_DT)
		if self._ended then
			break
		end
		self:_stepBoss(Config.FIXED_DT)
		if self._ended then
			break
		end
		self:_stepFireballs(Config.FIXED_DT)
		if self._ended then
			break
		end
		self:_stepEffects(Config.FIXED_DT)
		self:_updateCamera(Config.FIXED_DT)
	end

	self:_syncVisuals()
end

function StageEngine:destroy()
	self:_clearStage()
end

return StageEngine
