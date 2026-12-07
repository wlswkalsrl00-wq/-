--!strict
-- DungeonEngine.luau
-- 320x180 가상 해상도 탑다운 2D 던전 액션 RPG 엔진
-- 0x72 CC0 캐릭터/던전 + patch-gg/pixelfx 19종 VFX + 방 인카운터 + 보스 패턴 + 레벨업 유물

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Config = require(Shared:WaitForChild("Config"))
local Dungeons = require(Shared:WaitForChild("Dungeons"))

local SpriteRenderer = require(script.Parent:WaitForChild("SpriteRenderer"))
local FxPlayer = require(script.Parent:WaitForChild("FxPlayer"))
local InputController = require(script.Parent:WaitForChild("InputController"))

local DungeonEngine = {}
DungeonEngine.__index = DungeonEngine

export type HudSnapshot = {
	hp: number,
	maxHp: number,
	mp: number,
	maxMp: number,
	level: number,
	exp: number,
	expNext: number,
	gold: number,
	score: number,
	floorName: string,
	skillCooldowns: { number }, -- [1..5] = Q, E, R, F, Dash 남은 쿨타임
	skillMaxCooldowns: { number },
	skillMpCosts: { number },
}

export type EngineCallbacks = {
	onHudChanged: (snap: HudSnapshot) -> (),
	onRoomBanner: (text: string) -> (),
	onBossStart: (bossName: string, hp: number, maxHp: number) -> (),
	onBossHpChanged: (hp: number, maxHp: number) -> (),
	onBossEnded: () -> (),
	onLevelUp: (newLevel: number, choices: { Dungeons.RelicUpgrade }) -> (),
	onFloorClear: (result: { floorId: number, gold: number, score: number, timeSec: number }) -> (),
	onGameOver: (result: { floorId: number, gold: number, score: number }) -> (),
}

type TileVisual = {
	col: number,
	row: number,
	x: number,
	y: number,
	kind: string,
	handle: SpriteRenderer.SpriteHandle,
}

type GateEntity = {
	col: number,
	row: number,
	x: number,
	y: number,
	closed: boolean,
	handle: SpriteRenderer.SpriteHandle,
}

type SpikeEntity = {
	x: number,
	y: number,
	phase: number,
	handle: SpriteRenderer.SpriteHandle,
}

type CrateEntity = {
	x: number,
	y: number,
	w: number,
	h: number,
	alive: boolean,
	handle: SpriteRenderer.SpriteHandle,
}

type FountainEntity = {
	x: number,
	y: number,
	used: boolean,
	handle: SpriteRenderer.SpriteHandle,
}

type ChestEntity = {
	x: number,
	y: number,
	opened: boolean,
	openTimer: number,
	handle: SpriteRenderer.SpriteHandle,
}

type DropEntity = {
	kind: string, -- "coin" | "hp" | "mp"
	x: number,
	y: number,
	vx: number,
	vy: number,
	life: number,
	handle: SpriteRenderer.SpriteHandle,
}

type EnemyEntity = {
	kind: string,
	name: string,
	isBoss: boolean,
	x: number,
	y: number,
	w: number,
	h: number,
	spriteW: number,
	spriteH: number,
	vx: number,
	vy: number,
	facing: number,
	hp: number,
	maxHp: number,
	speed: number,
	dmg: number,
	exp: number,
	score: number,
	range: number,
	attackCd: number,
	attackTimer: number,
	hurtTimer: number,
	slowTimer: number,
	stunTimer: number,
	aiState: string,
	aiTimer: number,
	aiStep: number,
	alive: boolean,
	handle: SpriteRenderer.SpriteHandle,
}

type ProjectileEntity = {
	friendly: boolean,
	kind: string, -- "fireball" | "arcane_orb"
	x: number,
	y: number,
	vx: number,
	vy: number,
	radius: number,
	dmg: number,
	explosionRadius: number,
	life: number,
	fxLoop: FxPlayer.LoopHandle,
}

type HazardZone = {
	kind: string, -- "pillar_warn" | "black_hole"
	x: number,
	y: number,
	radius: number,
	timer: number,
	dmg: number,
	loopHandle: FxPlayer.LoopHandle?,
	shotTimer: number,
}

type RoomRuntime = {
	def: Dungeons.RoomDef,
	started: boolean,
	cleared: boolean,
	waveIndex: number,
	spawningWave: boolean,
	spawnTimer: number,
	pendingWave: { Dungeons.WaveEnemy }?,
}

local function distSq(ax: number, ay: number, bx: number, by: number): number
	local dx = ax - bx
	local dy = ay - by
	return dx * dx + dy * dy
end

local function boxOverlap(ax: number, ay: number, aw: number, ah: number, bx: number, by: number, bw: number, bh: number): boolean
	return ax < bx + bw and ax + aw > bx and ay < by + bh and ay + ah > by
end

function DungeonEngine.new(worldCanvas: Frame, viewportFrame: Frame, input: InputController.InputController, callbacks: EngineCallbacks)
	local bgLayer = Instance.new("Frame")
	bgLayer.Name = "BgLayer"
	bgLayer.Size = UDim2.fromScale(1, 1)
	bgLayer.BorderSizePixel = 0
	bgLayer.ZIndex = 1
	bgLayer.Parent = worldCanvas

	local floorLayer = Instance.new("Frame")
	floorLayer.Name = "FloorLayer"
	floorLayer.Size = UDim2.fromScale(1, 1)
	floorLayer.BackgroundTransparency = 1
	floorLayer.ZIndex = 2
	floorLayer.Parent = worldCanvas

	local floorFxLayer = Instance.new("Frame")
	floorFxLayer.Name = "FloorFxLayer"
	floorFxLayer.Size = UDim2.fromScale(1, 1)
	floorFxLayer.BackgroundTransparency = 1
	floorFxLayer.ZIndex = 6
	floorFxLayer.Parent = worldCanvas

	local wallLayer = Instance.new("Frame")
	wallLayer.Name = "WallLayer"
	wallLayer.Size = UDim2.fromScale(1, 1)
	wallLayer.BackgroundTransparency = 1
	wallLayer.ZIndex = 10
	wallLayer.Parent = worldCanvas

	local entityLayer = Instance.new("Frame")
	entityLayer.Name = "EntityLayer"
	entityLayer.Size = UDim2.fromScale(1, 1)
	entityLayer.BackgroundTransparency = 1
	entityLayer.ZIndex = 15
	entityLayer.Parent = worldCanvas

	local topFxLayer = Instance.new("Frame")
	topFxLayer.Name = "TopFxLayer"
	topFxLayer.Size = UDim2.fromScale(1, 1)
	topFxLayer.BackgroundTransparency = 1
	topFxLayer.ZIndex = 25
	topFxLayer.Parent = worldCanvas

	local fx = FxPlayer.new(floorFxLayer, topFxLayer)

	local self = setmetatable({
		_worldCanvas = worldCanvas,
		_viewportFrame = viewportFrame,
		_input = input,
		_callbacks = callbacks,
		_bgLayer = bgLayer,
		_floorLayer = floorLayer,
		_wallLayer = wallLayer,
		_entityLayer = entityLayer,
		_fx = fx,

		_floor = Dungeons.Floors[1],
		_grid = {} :: { { string } },
		_widthTiles = 0,
		_heightTiles = 0,
		_worldWidth = 0,
		_worldHeight = 0,

		_tileVisuals = {} :: { TileVisual },
		_gatesByKey = {} :: { [string]: GateEntity },
		_gates = {} :: { GateEntity },
		_spikes = {} :: { SpikeEntity },
		_crates = {} :: { CrateEntity },
		_fountains = {} :: { FountainEntity },
		_chests = {} :: { ChestEntity },
		_drops = {} :: { DropEntity },
		_enemies = {} :: { EnemyEntity },
		_projectiles = {} :: { ProjectileEntity },
		_hazards = {} :: { HazardZone },
		_torches = {} :: { FxPlayer.LoopHandle },
		_rooms = {} :: { RoomRuntime },
		_activeRoom = nil :: RoomRuntime?,

		_goalPos = nil :: { x: number, y: number }?,
		_goalActive = false,
		_goalLoop = nil :: FxPlayer.LoopHandle?,

		_hero = {
			x = 64,
			y = 64,
			w = Config.HERO_HITBOX_W,
			h = Config.HERO_HITBOX_H,
			vx = 0,
			vy = 0,
			facing = 1,
			aimX = 1,
			aimY = 0,
			hp = Config.HERO_MAX_HP,
			maxHp = Config.HERO_MAX_HP,
			mp = Config.HERO_MAX_MP,
			maxMp = Config.HERO_MAX_MP,
			level = 1,
			exp = 0,
			expNext = 50,
			invincibleTimer = 0,
			hurtTimer = 0,
			dashTimer = 0,
			dashCd = 0,
			dashDirX = 1,
			dashDirY = 0,
			slashCd = 0,
			comboStep = 0,
			comboWindowTimer = 0,
			swingAnimTimer = 0,
			skillCds = { 0, 0, 0, 0 },
			animTimer = 0,
			swordMult = 1.0,
			magicMult = 1.0,
			speedMult = 1.0,
			dashCdMult = 1.0,
			critChance = 0.08,
			handle = nil :: SpriteRenderer.SpriteHandle?,
			swordHandle = nil :: SpriteRenderer.SpriteHandle?,
		},

		_camX = 0,
		_camY = 0,
		_shakeTimer = 0,
		_shakeMag = 0,
		_hitstopTimer = 0,

		_gold = 0,
		_score = 0,
		_elapsedTime = 0,
		_globalAnim = 0,
		_paused = false,
		_ended = false,
		_awaitingRelic = false,
		_accumulator = 0,
		_hudThrottle = 0,
	}, DungeonEngine)

	return self
end

function DungeonEngine:_clearFloor()
	self._fx:clearAll()
	table.clear(self._torches)

	for _, tv in ipairs(self._tileVisuals) do
		SpriteRenderer.destroy(tv.handle)
	end
	table.clear(self._tileVisuals)

	for _, g in ipairs(self._gates) do
		SpriteRenderer.destroy(g.handle)
	end
	table.clear(self._gates)
	table.clear(self._gatesByKey)

	for _, sp in ipairs(self._spikes) do
		SpriteRenderer.destroy(sp.handle)
	end
	table.clear(self._spikes)

	for _, cr in ipairs(self._crates) do
		SpriteRenderer.destroy(cr.handle)
	end
	table.clear(self._crates)

	for _, fn in ipairs(self._fountains) do
		SpriteRenderer.destroy(fn.handle)
	end
	table.clear(self._fountains)

	for _, ch in ipairs(self._chests) do
		SpriteRenderer.destroy(ch.handle)
	end
	table.clear(self._chests)

	for _, dr in ipairs(self._drops) do
		SpriteRenderer.destroy(dr.handle)
	end
	table.clear(self._drops)

	for _, en in ipairs(self._enemies) do
		SpriteRenderer.destroy(en.handle)
	end
	table.clear(self._enemies)

	table.clear(self._projectiles)
	table.clear(self._hazards)
	table.clear(self._rooms)
	self._activeRoom = nil
	self._goalPos = nil
	self._goalActive = false
	self._goalLoop = nil

	if self._hero.handle then
		SpriteRenderer.destroy(self._hero.handle)
		self._hero.handle = nil
	end
	if self._hero.swordHandle then
		SpriteRenderer.destroy(self._hero.swordHandle)
		self._hero.swordHandle = nil
	end
end

function DungeonEngine:loadFloor(floorId: number)
	self:_clearFloor()

	local floor = Dungeons.getFloor(floorId)
	self._floor = floor
	self._bgLayer.BackgroundColor3 = floor.bgColor

	self._paused = false
	self._ended = false
	self._awaitingRelic = false
	self._accumulator = 0
	self._hitstopTimer = 0
	self._shakeTimer = 0
	self._shakeMag = 0
	self._gold = 0
	self._score = 0
	self._elapsedTime = 0
	self._globalAnim = 0
	self._hudThrottle = 0

	local rows = floor.rows
	self._heightTiles = #rows
	self._widthTiles = #rows[1]
	self._worldWidth = self._widthTiles * Config.TILE_SIZE
	self._worldHeight = self._heightTiles * Config.TILE_SIZE

	self._grid = {}
	for r = 1, self._heightTiles do
		local rowStr = rows[r]
		local arr: { string } = {}
		for c = 1, self._widthTiles do
			arr[c] = string.sub(rowStr, c, c)
		end
		self._grid[r] = arr
	end

	local ts = Config.TILE_SIZE
	local spawnX = 48
	local spawnY = 64

	for r = 1, self._heightTiles do
		for c = 1, self._widthTiles do
			local ch = self._grid[r][c]
			local wx = (c - 1) * ts
			local wy = (r - 1) * ts

			if ch == "#" then
				local below = if r < self._heightTiles then self._grid[r + 1][c] else " "
				local hasFloorBelow = (below ~= "#" and below ~= " ")
				local wallKey = "wall_mid"
				if hasFloorBelow then
					local hash = (c * 7 + r * 13) % 11
					if hash == 0 then
						wallKey = "wall_banner_red"
					elseif hash == 4 then
						wallKey = "wall_banner_blue"
					elseif hash == 8 then
						wallKey = "wall_banner_green"
					end
				end
				local h = SpriteRenderer.createSprite(self._wallLayer, wallKey, 10)
				table.insert(self._tileVisuals, { col = c, row = r, x = wx, y = wy, kind = "wall", handle = h })
			elseif ch ~= " " then
				-- 모든 내부 타일 아래에 바닥 타일 배치
				local fHash = (c * 17 + r * 31) % 24
				local fKey = "floor_1"
				if fHash == 2 then fKey = "floor_2"
				elseif fHash == 5 then fKey = "floor_3"
				elseif fHash == 9 then fKey = "floor_4"
				elseif fHash == 13 then fKey = "floor_5"
				elseif fHash == 17 then fKey = "floor_6"
				elseif fHash == 20 then fKey = "floor_7"
				elseif fHash == 23 then fKey = "floor_8"
				end
				local fh = SpriteRenderer.createSprite(self._floorLayer, fKey, 2)
				table.insert(self._tileVisuals, { col = c, row = r, x = wx, y = wy, kind = "floor", handle = fh })

				if ch == "P" then
					spawnX = wx + (ts - Config.HERO_HITBOX_W) / 2
					spawnY = wy + (ts - Config.HERO_HITBOX_H) / 2
				elseif ch == "|" then
					local gh = SpriteRenderer.createSprite(self._wallLayer, "gate_closed", 11)
					SpriteRenderer.setVisible(gh, false)
					local gate: GateEntity = { col = c, row = r, x = wx, y = wy, closed = false, handle = gh }
					table.insert(self._gates, gate)
					self._gatesByKey[tostring(c) .. "," .. tostring(r)] = gate
				elseif ch == "^" then
					local sh = SpriteRenderer.createSprite(self._floorLayer, "spike_1", 4)
					table.insert(self._spikes, { x = wx, y = wy, phase = (c + r) * 0.25, handle = sh })
				elseif ch == "B" then
					local bh = SpriteRenderer.createSprite(self._entityLayer, "crate", 100 + wy + 16)
					table.insert(self._crates, { x = wx + 2, y = wy + 2, w = 12, h = 12, alive = true, handle = bh })
				elseif ch == "T" then
					local torchLoop = self._fx:spawnLoop("torch", wx + 8, wy + 13, { layer = "top", scale = 0.62, zIndex = 22 })
					table.insert(self._torches, torchLoop)
				elseif ch == "H" then
					local fnh = SpriteRenderer.createSprite(self._entityLayer, "fountain_blue_1", 100 + wy + 16)
					table.insert(self._fountains, { x = wx, y = wy, used = false, handle = fnh })
				elseif ch == "G" then
					self._goalPos = { x = wx + 8, y = wy + 10 }
				end
			end
		end
	end

	-- 방 인카운터 초기화
	for _, rdef in ipairs(floor.rooms) do
		table.insert(self._rooms, {
			def = rdef,
			started = false,
			cleared = false,
			waveIndex = 0,
			spawningWave = false,
			spawnTimer = 0,
			pendingWave = nil,
		})
	end

	-- 영웅 초기화
	local h = self._hero
	h.x = spawnX
	h.y = spawnY
	h.vx = 0
	h.vy = 0
	h.facing = 1
	h.aimX = 1
	h.aimY = 0
	h.hp = Config.HERO_MAX_HP
	h.maxHp = Config.HERO_MAX_HP
	h.mp = Config.HERO_MAX_MP
	h.maxMp = Config.HERO_MAX_MP
	h.level = 1
	h.exp = 0
	h.expNext = 50
	h.invincibleTimer = 0
	h.hurtTimer = 0
	h.dashTimer = 0
	h.dashCd = 0
	h.dashDirX = 1
	h.dashDirY = 0
	h.slashCd = 0
	h.comboStep = 0
	h.comboWindowTimer = 0
	h.swingAnimTimer = 0
	h.skillCds = { 0, 0, 0, 0 }
	h.animTimer = 0
	h.swordMult = 1.0
	h.magicMult = 1.0
	h.speedMult = 1.0
	h.dashCdMult = 1.0
	h.critChance = 0.08

	h.handle = SpriteRenderer.createSprite(self._entityLayer, "hero_idle_1", 120)
	h.swordHandle = SpriteRenderer.createSprite(self._entityLayer, "hero_sword", 121)

	self:_updateCamera(1)
	self:_syncVisuals()
	self._fx:syncPositions(math.round(self._camX), math.round(self._camY))
	self:_emitHud()
	self._callbacks.onRoomBanner(floor.name)
end

function DungeonEngine:setPaused(paused: boolean)
	self._paused = paused
end

function DungeonEngine:isPaused(): boolean
	return self._paused
end

function DungeonEngine:isEnded(): boolean
	return self._ended
end

function DungeonEngine:isAwaitingRelic(): boolean
	return self._awaitingRelic
end

function DungeonEngine:applyRelicUpgrade(relicId: string)
	local h = self._hero
	if relicId == "sword_power" then
		h.swordMult += 0.25
	elseif relicId == "arcane_flow" then
		h.magicMult += 0.25
		h.maxMp += 20
		h.mp = math.min(h.maxMp, h.mp + 25)
	elseif relicId == "vital_heart" then
		h.maxHp += 30
		h.hp = math.min(h.maxHp, h.hp + 50)
	elseif relicId == "phantom_step" then
		h.speedMult += 0.16
		h.dashCdMult *= 0.75
	elseif relicId == "crit_edge" then
		h.critChance = math.min(0.85, h.critChance + 0.25)
	end
	self._awaitingRelic = false
	self._fx:spawnOneShot("collect_burst", h.x + h.w / 2, h.y + h.h / 2, { layer = "top" })
	self:_emitHud()
end

function DungeonEngine:_emitHud()
	local h = self._hero
	self._callbacks.onHudChanged({
		hp = math.ceil(h.hp),
		maxHp = h.maxHp,
		mp = math.floor(h.mp),
		maxMp = h.maxMp,
		level = h.level,
		exp = h.exp,
		expNext = h.expNext,
		gold = self._gold,
		score = self._score,
		floorName = self._floor.name,
		skillCooldowns = { h.skillCds[1], h.skillCds[2], h.skillCds[3], h.skillCds[4], h.dashCd },
		skillMaxCooldowns = {
			Config.SKILLS.SpinSlash.cooldown,
			Config.SKILLS.Fireball.cooldown,
			Config.SKILLS.FrostNova.cooldown,
			Config.SKILLS.ThunderStrike.cooldown,
			Config.DASH_COOLDOWN * h.dashCdMult,
		},
		skillMpCosts = {
			Config.SKILLS.SpinSlash.mp,
			Config.SKILLS.Fireball.mp,
			Config.SKILLS.FrostNova.mp,
			Config.SKILLS.ThunderStrike.mp,
			0,
		},
	})
end

function DungeonEngine:_addShake(mag: number, duration: number)
	self._shakeMag = math.max(self._shakeMag, mag)
	self._shakeTimer = math.max(self._shakeTimer, duration)
end

function DungeonEngine:_isSolidTile(col: number, row: number): boolean
	if col < 1 or col > self._widthTiles or row < 1 or row > self._heightTiles then
		return true
	end
	local ch = self._grid[row][col]
	if ch == "#" or ch == " " then
		return true
	end
	if ch == "|" then
		local gate = self._gatesByKey[tostring(col) .. "," .. tostring(row)]
		if gate and gate.closed then
			return true
		end
	end
	return false
end

function DungeonEngine:_moveTopDownBox(ent: { x: number, y: number, w: number, h: number }, dx: number, dy: number): boolean
	local ts = Config.TILE_SIZE
	local hitWall = false

	-- X축 이동 & 슬라이드
	ent.x += dx
	local topRow = math.floor((ent.y + 0.01) / ts) + 1
	local botRow = math.floor((ent.y + ent.h - 0.01) / ts) + 1
	if dx > 0 then
		local rightCol = math.floor((ent.x + ent.w - 0.01) / ts) + 1
		for r = topRow, botRow do
			if self:_isSolidTile(rightCol, r) then
				ent.x = (rightCol - 1) * ts - ent.w
				hitWall = true
				break
			end
		end
	elseif dx < 0 then
		local leftCol = math.floor((ent.x + 0.01) / ts) + 1
		for r = topRow, botRow do
			if self:_isSolidTile(leftCol, r) then
				ent.x = leftCol * ts
				hitWall = true
				break
			end
		end
	end

	-- Y축 이동 & 슬라이드
	ent.y += dy
	local leftCol = math.floor((ent.x + 0.01) / ts) + 1
	local rightCol = math.floor((ent.x + ent.w - 0.01) / ts) + 1
	if dy > 0 then
		local botRow2 = math.floor((ent.y + ent.h - 0.01) / ts) + 1
		for c = leftCol, rightCol do
			if self:_isSolidTile(c, botRow2) then
				ent.y = (botRow2 - 1) * ts - ent.h
				hitWall = true
				break
			end
		end
	elseif dy < 0 then
		local topRow2 = math.floor((ent.y + 0.01) / ts) + 1
		for c = leftCol, rightCol do
			if self:_isSolidTile(c, topRow2) then
				ent.y = topRow2 * ts
				hitWall = true
				break
			end
		end
	end

	return hitWall
end

function DungeonEngine:_spawnDrop(kind: string, x: number, y: number)
	local key = if kind == "hp" then "potion_hp" elseif kind == "mp" then "potion_mp" else "coin_1"
	local handle = SpriteRenderer.createSprite(self._entityLayer, key, 100 + math.floor(y))
	local angle = math.random() * math.pi * 2
	local spd = 25 + math.random() * 25
	table.insert(self._drops, {
		kind = kind,
		x = x,
		y = y,
		vx = math.cos(angle) * spd,
		vy = math.sin(angle) * spd,
		life = 25,
		handle = handle,
	})
end

function DungeonEngine:_grantExp(amount: number)
	local h = self._hero
	h.exp += amount
	if h.exp >= h.expNext then
		h.exp -= h.expNext
		h.level += 1
		h.expNext = 50 + (h.level - 1) * 38
		h.hp = math.min(h.maxHp, h.hp + 20)
		h.mp = h.maxMp
		self._fx:spawnOneShot("heal", h.x + h.w / 2, h.y + h.h / 2, { layer = "floor" })

		-- 유물 카드 3개 무작위 추출
		local pool = table.clone(Dungeons.Relics)
		local picks: { Dungeons.RelicUpgrade } = {}
		for _ = 1, 3 do
			if #pool == 0 then break end
			local idx = math.random(1, #pool)
			table.insert(picks, pool[idx])
			table.remove(pool, idx)
		end
		self._awaitingRelic = true
		self:_emitHud()
		self._callbacks.onLevelUp(h.level, picks)
	end
end

function DungeonEngine:_damageHero(amount: number)
	local h = self._hero
	if self._ended or h.invincibleTimer > 0 or h.dashTimer > 0 then
		return
	end
	h.hp = math.max(0, h.hp - amount)
	h.invincibleTimer = Config.INVINCIBLE_DURATION
	h.hurtTimer = 0.18
	self:_addShake(2.8, 0.20)
	self._fx:spawnOneShot("hit_spark", h.x + h.w / 2, h.y + h.h / 2, { layer = "top" })
	self:_emitHud()

	if h.hp <= 0 then
		self._ended = true
		self._callbacks.onGameOver({
			floorId = self._floor.id,
			gold = self._gold,
			score = self._score,
		})
	end
end

function DungeonEngine:_damageEnemy(en: EnemyEntity, rawDmg: number, knockX: number, knockY: number, isCritForce: boolean?)
	if not en.alive then
		return
	end
	local h = self._hero
	local isCrit = isCritForce or (math.random() < h.critChance)
	local dmg = math.round(rawDmg * (if isCrit then 1.75 else 1.0))

	en.hp = math.max(0, en.hp - dmg)
	en.hurtTimer = 0.14
	local kbMult = if en.isBoss then 0.22 else 1.0
	self:_moveTopDownBox(en, knockX * kbMult, knockY * kbMult)

	local ecx = en.x + en.w / 2
	local ecy = en.y + en.h / 2
	if isCrit then
		self._fx:spawnOneShot("crit_hit", ecx, ecy, { layer = "top" })
		self:_addShake(2.0, 0.12)
	else
		self._fx:spawnOneShot("hit_spark", ecx, ecy, { layer = "top" })
	end

	if en.isBoss then
		self._callbacks.onBossHpChanged(en.hp, en.maxHp)
	end

	if en.hp <= 0 then
		en.alive = false
		SpriteRenderer.setVisible(en.handle, false)
		self._fx:spawnOneShot("poof", ecx, ecy, { layer = "top" })
		self._score += en.score
		self:_grantExp(en.exp)

		local dropRoll = math.random()
		if en.isBoss then
			for _ = 1, 6 do
				self:_spawnDrop("coin", ecx, ecy)
			end
			self:_spawnDrop("hp", ecx - 6, ecy)
			self:_spawnDrop("mp", ecx + 6, ecy)
		elseif dropRoll < 0.65 then
			self:_spawnDrop("coin", ecx, ecy)
		elseif dropRoll < 0.80 then
			self:_spawnDrop("hp", ecx, ecy)
		elseif dropRoll < 0.90 then
			self:_spawnDrop("mp", ecx, ecy)
		end
	end
end

function DungeonEngine:_smashCratesInCircle(cx: number, cy: number, radius: number)
	local r2 = radius * radius
	for _, cr in ipairs(self._crates) do
		if cr.alive then
			local ccx = cr.x + cr.w / 2
			local ccy = cr.y + cr.h / 2
			if distSq(cx, cy, ccx, ccy) <= r2 then
				cr.alive = false
				SpriteRenderer.setVisible(cr.handle, false)
				self._fx:spawnOneShot("poof", ccx, ccy, { layer = "top" })
				local roll = math.random()
				if roll < 0.55 then
					self:_spawnDrop("coin", ccx, ccy)
				elseif roll < 0.72 then
					self:_spawnDrop("hp", ccx, ccy)
				elseif roll < 0.86 then
					self:_spawnDrop("mp", ccx, ccy)
				end
			end
		end
	end
end

function DungeonEngine:_triggerRoom(room: RoomRuntime)
	room.started = true
	room.waveIndex = 0
	self._activeRoom = room
	for _, gt in ipairs(room.def.gateTiles) do
		local g = self._gatesByKey[tostring(gt.col) .. "," .. tostring(gt.row)]
		if g then
			g.closed = true
			SpriteRenderer.setVisible(g.handle, true)
		end
	end
	self._callbacks.onRoomBanner(room.def.title)
	self:_queueNextWave(room)
end

function DungeonEngine:_queueNextWave(room: RoomRuntime)
	room.waveIndex += 1
	local wave = room.def.waves[room.waveIndex]
	if not wave then
		-- 방 클리어!
		room.cleared = true
		self._activeRoom = nil
		for _, gt in ipairs(room.def.gateTiles) do
			local g = self._gatesByKey[tostring(gt.col) .. "," .. tostring(gt.row)]
			if g then
				g.closed = false
				SpriteRenderer.setVisible(g.handle, false)
			end
		end

		local ts = Config.TILE_SIZE
		if room.def.chestCol and room.def.chestRow then
			local cx = (room.def.chestCol - 1) * ts
			local cy = (room.def.chestRow - 1) * ts
			local ch = SpriteRenderer.createSprite(self._entityLayer, "chest_1", 100 + cy + 16)
			table.insert(self._chests, { x = cx, y = cy, opened = false, openTimer = 0, handle = ch })
			self._fx:spawnOneShot("collect_burst", cx + 8, cy + 8, { layer = "top" })
		end

		if room.def.isBossRoom then
			self._callbacks.onBossEnded()
			if self._goalPos and not self._goalActive then
				self._goalActive = true
				self._goalLoop = self._fx:spawnLoop("portal", self._goalPos.x, self._goalPos.y, { layer = "floor", scale = 0.85 })
			end
			self._callbacks.onRoomBanner("보스 격파! 비전 포탈이 열렸습니다!")
		else
			self._callbacks.onRoomBanner("방 클리어!")
		end
		return
	end

	room.spawningWave = true
	room.spawnTimer = 0.62
	room.pendingWave = wave
	local ts = Config.TILE_SIZE
	for _, we in ipairs(wave) do
		local sx = (we.col - 1) * ts + 8
		local sy = (we.row - 1) * ts + 10
		self._fx:spawnOneShot("spawn_portal", sx, sy, { layer = "floor", scale = 0.72 })
	end
end

function DungeonEngine:_spawnEnemy(kind: string, col: number, row: number)
	local def = Config.ENEMIES[kind] or Config.ENEMIES.goblin
	local ts = Config.TILE_SIZE
	local wx = (col - 1) * ts + (ts - def.w) / 2
	local wy = (row - 1) * ts + (ts - def.h) / 2
	local handle = SpriteRenderer.createSprite(self._entityLayer, kind .. "_idle_1", 100 + math.floor(wy + def.h))

	local en: EnemyEntity = {
		kind = kind,
		name = def.name,
		isBoss = def.isBoss == true,
		x = wx,
		y = wy,
		w = def.w,
		h = def.h,
		spriteW = def.spriteW,
		spriteH = def.spriteH,
		vx = 0,
		vy = 0,
		facing = -1,
		hp = def.hp,
		maxHp = def.hp,
		speed = def.speed,
		dmg = def.dmg,
		exp = def.exp,
		score = def.score,
		range = def.range,
		attackCd = def.cd,
		attackTimer = 0.4,
		hurtTimer = 0,
		slowTimer = 0,
		stunTimer = 0,
		aiState = "chase",
		aiTimer = 1.6,
		aiStep = 0,
		alive = true,
		handle = handle,
	}
	table.insert(self._enemies, en)

	if en.isBoss then
		self._callbacks.onBossStart(en.name, en.hp, en.maxHp)
	end
end

function DungeonEngine:_performHeroAttack()
	local h = self._hero
	h.slashCd = Config.SLASH_COOLDOWN
	h.swingAnimTimer = 0.16

	if h.comboWindowTimer > 0 then
		h.comboStep = (h.comboStep % 3) + 1
	else
		h.comboStep = 1
	end
	h.comboWindowTimer = Config.COMBO_WINDOW

	local cx = h.x + h.w / 2
	local cy = h.y + h.h / 2
	local deg = math.deg(math.atan2(h.aimY, h.aimX))

	local isCombo3 = (h.comboStep == 3)
	local baseDmg = if isCombo3 then Config.SLASH_DMG_3 elseif h.comboStep == 2 then Config.SLASH_DMG_2 else Config.SLASH_DMG_1
	local dmg = baseDmg * h.swordMult
	local reach = if isCombo3 then (Config.SLASH_RANGE + 5) else Config.SLASH_RANGE
	local radius = if isCombo3 then (Config.SLASH_RADIUS + 4) else Config.SLASH_RADIUS

	local animKey = if isCombo3 then "slash_combo" else "slash_1"
	local swingTilt = if h.comboStep == 2 then -18 elseif h.comboStep == 1 then 12 else 0
	self._fx:spawnOneShot(animKey, cx + h.aimX * 6, cy + h.aimY * 6, {
		layer = "top",
		rotation = deg + swingTilt,
		facing = 1,
		scale = 0.72,
	})

	local hitCenterX = cx + h.aimX * (reach * 0.65)
	local hitCenterY = cy + h.aimY * (reach * 0.65)
	self:_smashCratesInCircle(hitCenterX, hitCenterY, radius)

	local hitAny = false
	for _, en in ipairs(self._enemies) do
		if en.alive then
			local ecx = en.x + en.w / 2
			local ecy = en.y + en.h / 2
			if distSq(hitCenterX, hitCenterY, ecx, ecy) <= (radius + en.w * 0.5) ^ 2 then
				hitAny = true
				self:_damageEnemy(en, dmg, h.aimX * 10, h.aimY * 10, isCombo3)
			end
		end
	end

	if hitAny then
		h.mp = math.min(h.maxMp, h.mp + Config.MP_ON_MELEE_HIT)
		if isCombo3 then
			self._hitstopTimer = 0.035
		end
	end
end

function DungeonEngine:_tryCastSkill(slot: number)
	local h = self._hero
	if h.skillCds[slot] > 0 then
		return
	end

	local cx = h.x + h.w / 2
	local cy = h.y + h.h / 2

	if slot == 1 then
		-- Q: 회전 검기 (Spin Slash)
		local sk = Config.SKILLS.SpinSlash
		if h.mp < sk.mp then return end
		h.mp -= sk.mp
		h.skillCds[1] = sk.cooldown

		self._fx:spawnOneShot("spin_slash", cx, cy, {
			layer = "top",
			scale = 0.95,
			followFn = function()
				return self._hero.x + self._hero.w / 2, self._hero.y + self._hero.h / 2
			end,
		})
		self:_smashCratesInCircle(cx, cy, sk.radius)
		local dmg = sk.damage * h.swordMult
		for _, en in ipairs(self._enemies) do
			if en.alive then
				local ecx, ecy = en.x + en.w / 2, en.y + en.h / 2
				local dx, dy = ecx - cx, ecy - cy
				local d = math.sqrt(dx * dx + dy * dy)
				if d <= sk.radius + en.w * 0.5 then
					local nx, ny = if d > 0.1 then dx / d else h.aimX, if d > 0.1 then dy / d else h.aimY
					self:_damageEnemy(en, dmg, nx * 14, ny * 14, false)
				end
			end
		end
	elseif slot == 2 then
		-- E: 화염구 발사 (Fireball -> Flame Pillar 폭발)
		local sk = Config.SKILLS.Fireball
		if h.mp < sk.mp then return end
		h.mp -= sk.mp
		h.skillCds[2] = sk.cooldown

		local deg = math.deg(math.atan2(h.aimY, h.aimX))
		local fxLoop = self._fx:spawnLoop("fireball", cx + h.aimX * 8, cy + h.aimY * 8, {
			layer = "top",
			rotation = deg,
			scale = 0.72,
		})
		table.insert(self._projectiles, {
			friendly = true,
			kind = "fireball",
			x = cx + h.aimX * 8,
			y = cy + h.aimY * 8,
			vx = h.aimX * sk.speed,
			vy = h.aimY * sk.speed,
			radius = 6,
			dmg = sk.damage * h.magicMult,
			explosionRadius = sk.explosionRadius,
			life = 1.4,
			fxLoop = fxLoop,
		})
	elseif slot == 3 then
		-- R: 빙결 폭발 (Frost Nova)
		local sk = Config.SKILLS.FrostNova
		if h.mp < sk.mp then return end
		h.mp -= sk.mp
		h.skillCds[3] = sk.cooldown

		self._fx:spawnOneShot("frost_nova", cx, cy + 4, { layer = "floor", scale = 1.15 })
		self:_addShake(2.0, 0.16)
		self:_smashCratesInCircle(cx, cy, sk.radius)
		local dmg = sk.damage * h.magicMult
		for _, en in ipairs(self._enemies) do
			if en.alive then
				local ecx, ecy = en.x + en.w / 2, en.y + en.h / 2
				if distSq(cx, cy, ecx, ecy) <= (sk.radius + en.w * 0.5) ^ 2 then
					en.slowTimer = math.max(en.slowTimer, sk.slowDuration)
					self:_damageEnemy(en, dmg, 0, 0, false)
				end
			end
		end
	elseif slot == 4 then
		-- F: 천벌 낙뢰 (Thunder Strike)
		local sk = Config.SKILLS.ThunderStrike
		if h.mp < sk.mp then return end
		h.mp -= sk.mp
		h.skillCds[4] = sk.cooldown

		local targets: { EnemyEntity } = {}
		for _, en in ipairs(self._enemies) do
			if en.alive then
				local ecx, ecy = en.x + en.w / 2, en.y + en.h / 2
				if distSq(cx, cy, ecx, ecy) <= sk.range * sk.range then
					table.insert(targets, en)
				end
			end
		end
		table.sort(targets, function(a, b)
			return distSq(cx, cy, a.x + a.w / 2, a.y + a.h / 2) < distSq(cx, cy, b.x + b.w / 2, b.y + b.h / 2)
		end)

		self:_addShake(3.2, 0.25)
		local dmg = sk.damage * h.magicMult
		if #targets == 0 then
			self._fx:spawnOneShot("lightning_strike", cx + h.aimX * 48, cy + h.aimY * 48, { layer = "top", scale = 0.85 })
			self:_smashCratesInCircle(cx + h.aimX * 48, cy + h.aimY * 48, 24)
		else
			for i = 1, math.min(sk.maxTargets, #targets) do
				local t = targets[i]
				local tcx, tcy = t.x + t.w / 2, t.y + t.h / 2
				self._fx:spawnOneShot("lightning_strike", tcx, tcy + 6, { layer = "top", scale = 0.85 })
				t.stunTimer = math.max(t.stunTimer, sk.stunDuration)
				self:_damageEnemy(t, dmg, 0, 0, true)
			end
		end
	end
	self:_emitHud()
end

function DungeonEngine:_stepHero(dt: number)
	local h = self._hero
	local input = self._input

	-- 쿨타임 & 마나 회복
	h.mp = math.min(h.maxMp, h.mp + (Config.MP_REGEN_PER_SEC * (0.8 + 0.2 * h.magicMult)) * dt)
	if h.invincibleTimer > 0 then h.invincibleTimer = math.max(0, h.invincibleTimer - dt) end
	if h.hurtTimer > 0 then h.hurtTimer = math.max(0, h.hurtTimer - dt) end
	if h.dashCd > 0 then h.dashCd = math.max(0, h.dashCd - dt) end
	if h.slashCd > 0 then h.slashCd = math.max(0, h.slashCd - dt) end
	if h.comboWindowTimer > 0 then h.comboWindowTimer = math.max(0, h.comboWindowTimer - dt) end
	if h.swingAnimTimer > 0 then h.swingAnimTimer = math.max(0, h.swingAnimTimer - dt) end
	for i = 1, 4 do
		if h.skillCds[i] > 0 then
			h.skillCds[i] = math.max(0, h.skillCds[i] - dt)
		end
	end

	local mx, my = input:getMoveVector()
	if mx ~= 0 or my ~= 0 then
		h.dashDirX = mx
		h.dashDirY = my
		h.aimX = mx
		h.aimY = my
	end

	-- 마우스 커서 조준 우선 적용
	local hasMouse, mvx, mvy = input:getMouseVirtualPos(self._viewportFrame)
	if hasMouse then
		local hScreenX = (h.x + h.w / 2) - math.round(self._camX)
		local hScreenY = (h.y + h.h / 2) - math.round(self._camY)
		local dx = mvx - hScreenX
		local dy = mvy - hScreenY
		local len = math.sqrt(dx * dx + dy * dy)
		if len > 2 then
			h.aimX = dx / len
			h.aimY = dy / len
		end
	end
	if math.abs(h.aimX) > 0.15 then
		h.facing = if h.aimX >= 0 then 1 else -1
	end

	-- 대시 (Blink Dash)
	if input:consumeDash() and h.dashCd <= 0 and h.dashTimer <= 0 then
		h.dashTimer = Config.DASH_DURATION
		h.dashCd = Config.DASH_COOLDOWN * h.dashCdMult
		self._fx:spawnOneShot("blink_out", h.x + h.w / 2, h.y + h.h / 2, { layer = "top", scale = 0.72 })
	end

	-- 이동 적용
	if h.dashTimer > 0 then
		h.dashTimer = math.max(0, h.dashTimer - dt)
		h.vx = h.dashDirX * Config.DASH_SPEED
		h.vy = h.dashDirY * Config.DASH_SPEED
	else
		local spd = Config.MOVE_SPEED * h.speedMult
		h.vx = mx * spd
		h.vy = my * spd
	end

	self:_moveTopDownBox(h, h.vx * dt, h.vy * dt)

	-- 공격 & 스킬 입력 처리
	if input:consumeAttack() and h.slashCd <= 0 then
		self:_performHeroAttack()
	end
	for slot = 1, 4 do
		if input:consumeSkill(slot) then
			self:_tryCastSkill(slot)
		end
	end

	-- 방 진입 트리거 확인
	local ts = Config.TILE_SIZE
	local heroCol = math.floor((h.x + h.w / 2) / ts) + 1
	local heroRow = math.floor((h.y + h.h / 2) / ts) + 1
	for _, rm in ipairs(self._rooms) do
		if not rm.started and not rm.cleared then
			local d = rm.def
			if heroCol >= d.triggerX1 and heroCol <= d.triggerX2 and heroRow >= d.triggerY1 and heroRow <= d.triggerY2 then
				self:_triggerRoom(rm)
				break
			end
		end
	end

	-- 가시 함정 피해
	for _, sp in ipairs(self._spikes) do
		local t = (self._globalAnim + sp.phase) % Config.SPIKE_CYCLE
		local active = (t >= 1.25 and t <= 2.05)
		if active and boxOverlap(h.x, h.y, h.w, h.h, sp.x + 2, sp.y + 2, 12, 12) then
			self:_damageHero(Config.SPIKE_DAMAGE)
		end
	end

	-- 치유의 샘 (1회 사용)
	for _, fn in ipairs(self._fountains) do
		if not fn.used and boxOverlap(h.x, h.y, h.w, h.h, fn.x + 1, fn.y + 1, 14, 14) then
			fn.used = true
			h.hp = math.min(h.maxHp, h.hp + Config.FOUNTAIN_HEAL_HP)
			h.mp = math.min(h.maxMp, h.mp + Config.FOUNTAIN_HEAL_MP)
			self._fx:spawnOneShot("heal", fn.x + 8, fn.y + 8, { layer = "floor" })
			self._callbacks.onRoomBanner("치유의 샘! 체력과 마나가 회복되었습니다.")
			self:_emitHud()
		end
	end

	-- 보물 상자 열기
	for _, ch in ipairs(self._chests) do
		if not ch.opened and boxOverlap(h.x, h.y, h.w, h.h, ch.x, ch.y, 16, 16) then
			ch.opened = true
			ch.openTimer = 0.30
			self._fx:spawnOneShot("collect_burst", ch.x + 8, ch.y + 8, { layer = "top" })
			for _ = 1, 4 do
				self:_spawnDrop("coin", ch.x + 8, ch.y + 8)
			end
			self:_spawnDrop(if h.hp < h.maxHp * 0.7 then "hp" else "mp", ch.x + 8, ch.y + 8)
			self:_grantExp(25)
		elseif ch.opened and ch.openTimer > 0 then
			ch.openTimer = math.max(0, ch.openTimer - dt)
		end
	end

	-- 드랍 아이템 자석 & 획득
	for i = #self._drops, 1, -1 do
		local dr = self._drops[i]
		dr.life -= dt
		dr.vx *= (1 - math.min(1, dt * 8))
		dr.vy *= (1 - math.min(1, dt * 8))

		local ddx = (h.x + h.w / 2) - dr.x
		local ddy = (h.y + h.h / 2) - dr.y
		local d2 = ddx * ddx + ddy * ddy
		if d2 < 32 * 32 then
			local d = math.max(1, math.sqrt(d2))
			dr.vx = (ddx / d) * 125
			dr.vy = (ddy / d) * 125
		end
		dr.x += dr.vx * dt
		dr.y += dr.vy * dt

		if d2 < 9 * 9 then
			if dr.kind == "coin" then
				self._gold += 1
				self._score += Config.COIN_SCORE
			elseif dr.kind == "hp" then
				h.hp = math.min(h.maxHp, h.hp + 25)
				self._fx:spawnOneShot("heal", h.x + h.w / 2, h.y + h.h / 2, { layer = "floor", scale = 0.7 })
			elseif dr.kind == "mp" then
				h.mp = math.min(h.maxMp, h.mp + 25)
				self._fx:spawnOneShot("collect_burst", h.x + h.w / 2, h.y + h.h / 2, { layer = "top", scale = 0.7 })
			end
			SpriteRenderer.destroy(dr.handle)
			table.remove(self._drops, i)
			self:_emitHud()
		elseif dr.life <= 0 then
			SpriteRenderer.destroy(dr.handle)
			table.remove(self._drops, i)
		end
	end

	-- 출구 비전 포탈 도달
	if self._goalActive and self._goalPos then
		if distSq(h.x + h.w / 2, h.y + h.h / 2, self._goalPos.x, self._goalPos.y) <= 14 * 14 then
			self._ended = true
			self._score += Config.FLOOR_CLEAR_BONUS + math.floor(h.hp * 3)
			self:_emitHud()
			self._callbacks.onFloorClear({
				floorId = self._floor.id,
				gold = self._gold,
				score = self._score,
				timeSec = math.floor(self._elapsedTime * 10) / 10,
			})
		end
	end

	h.animTimer += dt
end

function DungeonEngine:_spawnEnemyOrb(x: number, y: number, vx: number, vy: number, dmg: number)
	local fxLoop = self._fx:spawnLoop("arcane_orb", x, y, { layer = "top", scale = 0.55 })
	table.insert(self._projectiles, {
		friendly = false,
		kind = "arcane_orb",
		x = x,
		y = y,
		vx = vx,
		vy = vy,
		radius = 5,
		dmg = dmg,
		explosionRadius = 0,
		life = 2.8,
		fxLoop = fxLoop,
	})
end

function DungeonEngine:_stepRoomAndEnemies(dt: number)
	local rm = self._activeRoom
	if rm and not rm.cleared then
		if rm.spawningWave then
			rm.spawnTimer -= dt
			if rm.spawnTimer <= 0 then
				rm.spawningWave = false
				if rm.pendingWave then
					for _, we in ipairs(rm.pendingWave) do
						self:_spawnEnemy(we.kind, we.col, we.row)
					end
					rm.pendingWave = nil
				end
			end
		else
			local anyAlive = false
			for _, en in ipairs(self._enemies) do
				if en.alive then
					anyAlive = true
					break
				end
			end
			if not anyAlive then
				self:_queueNextWave(rm)
			end
		end
	end

	local h = self._hero
	local hcx, hcy = h.x + h.w / 2, h.y + h.h / 2

	for i, en in ipairs(self._enemies) do
		if not en.alive then
			continue
		end
		if en.hurtTimer > 0 then en.hurtTimer = math.max(0, en.hurtTimer - dt) end
		if en.slowTimer > 0 then en.slowTimer = math.max(0, en.slowTimer - dt) end
		if en.stunTimer > 0 then
			en.stunTimer = math.max(0, en.stunTimer - dt)
			continue
		end
		if en.attackTimer > 0 then en.attackTimer = math.max(0, en.attackTimer - dt) end

		local ecx, ecy = en.x + en.w / 2, en.y + en.h / 2
		local dx, dy = hcx - ecx, hcy - ecy
		local dist = math.max(1, math.sqrt(dx * dx + dy * dy))
		local dirX, dirY = dx / dist, dy / dist
		en.facing = if dx >= 0 then 1 else -1

		local slowMult = if en.slowTimer > 0 then Config.SKILLS.FrostNova.slowFactor else 1.0
		local moveSpeed = en.speed * slowMult

		-- 몬스터 겹침 방지 분리 힘
		local sepX, sepY = 0, 0
		for j, other in ipairs(self._enemies) do
			if i ~= j and other.alive then
				local odx = ecx - (other.x + other.w / 2)
				local ody = ecy - (other.y + other.h / 2)
				local od2 = odx * odx + ody * ody
				if od2 > 0.01 and od2 < 16 * 16 then
					local od = math.sqrt(od2)
					sepX += (odx / od) * 28
					sepY += (ody / od) * 28
				end
			end
		end

		if en.kind == "demon" then
			-- 최종 보스 '심연의 마왕 벨제록' 멀티 패턴
			en.aiTimer -= dt
			local phase2 = en.hp <= en.maxHp * 0.5
			if en.aiState == "chase" then
				en.vx = dirX * moveSpeed + sepX * 0.3
				en.vy = dirY * moveSpeed + sepY * 0.3
				self:_moveTopDownBox(en, en.vx * dt, en.vy * dt)

				if dist <= en.range and en.attackTimer <= 0 then
					en.attackTimer = en.attackCd
					self:_damageHero(en.dmg)
				end

				if en.aiTimer <= 0 then
					en.aiStep = (en.aiStep % 3) + 1
					if en.aiStep == 1 then
						-- 패턴 1: 화염 기둥 3연발 예고
						en.aiState = "cast_pillars"
						en.aiTimer = 0.85
						for p = 1, 3 do
							local px = hcx + (p - 2) * 24 + math.random(-8, 8)
							local py = hcy + math.random(-14, 14)
							self._fx:spawnOneShot("spawn_portal", px, py, { layer = "floor", scale = 0.60 })
							table.insert(self._hazards, {
								kind = "pillar_warn",
								x = px,
								y = py,
								radius = 20,
								timer = 0.72,
								dmg = 22,
								loopHandle = nil,
								shotTimer = 0,
							})
						end
					elseif en.aiStep == 2 then
						-- 패턴 2: 심연 블랙홀 소환 + 탄막
						en.aiState = "void_cast"
						en.aiTimer = 1.4
						local bhLoop = self._fx:spawnLoop("black_hole", ecx, ecy, { layer = "floor", scale = 0.95 })
						table.insert(self._hazards, {
							kind = "black_hole",
							x = ecx,
							y = ecy,
							radius = 78,
							timer = 3.2,
							dmg = 0,
							loopHandle = bhLoop,
							shotTimer = 0.45,
						})
						local orbCount = if phase2 then 8 else 6
						for k = 1, orbCount do
							local a = (k / orbCount) * math.pi * 2
							self:_spawnEnemyOrb(ecx, ecy, math.cos(a) * 76, math.sin(a) * 76, 15)
						end
					else
						-- 패턴 3: 돌진 후 강타(Ground Slam)
						en.aiState = "dash_slam"
						en.aiTimer = 0.48
						en.vx = dirX * 145
						en.vy = dirY * 145
					end
				end
			elseif en.aiState == "dash_slam" then
				self:_moveTopDownBox(en, en.vx * dt, en.vy * dt)
				if en.aiTimer <= 0 then
					en.aiState = "chase"
					en.aiTimer = if phase2 then 1.45 else 2.0
					self._fx:spawnOneShot("ground_slam", ecx, ecy + 4, { layer = "floor", scale = 0.95 })
					self:_addShake(3.4, 0.24)
					if distSq(ecx, ecy, hcx, hcy) <= 44 * 44 then
						self:_damageHero(en.dmg)
					end
				end
			else
				en.vx = 0
				en.vy = 0
				if en.aiTimer <= 0 then
					en.aiState = "chase"
					en.aiTimer = if phase2 then 1.55 else 2.1
				end
			end
		elseif en.kind == "ogre" then
			-- 미니 보스 '강철 오우거' 돌진 + Ground Slam
			en.aiTimer -= dt
			if en.aiState == "chase" then
				en.vx = dirX * moveSpeed + sepX * 0.3
				en.vy = dirY * moveSpeed + sepY * 0.3
				self:_moveTopDownBox(en, en.vx * dt, en.vy * dt)
				if dist <= en.range and en.attackTimer <= 0 then
					en.attackTimer = en.attackCd
					self:_damageHero(en.dmg)
				end
				if en.aiTimer <= 0 and dist < 110 then
					en.aiState = "charge_windup"
					en.aiTimer = 0.48
					en.vx = dirX * 135
					en.vy = dirY * 135
				end
			elseif en.aiState == "charge_windup" then
				if en.aiTimer <= 0 then
					en.aiState = "charging"
					en.aiTimer = 0.42
				end
			elseif en.aiState == "charging" then
				self:_moveTopDownBox(en, en.vx * dt, en.vy * dt)
				if en.aiTimer <= 0 then
					en.aiState = "chase"
					en.aiTimer = 2.1
					self._fx:spawnOneShot("ground_slam", ecx, ecy + 4, { layer = "floor", scale = 0.80 })
					self:_addShake(2.6, 0.20)
					if distSq(ecx, ecy, hcx, hcy) <= 38 * 38 then
						self:_damageHero(en.dmg)
					end
				end
			end
		elseif en.kind == "shaman" then
			-- 원거리 마법 몬스터
			local desiredVx, desiredVy = 0, 0
			if dist > en.range then
				desiredVx, desiredVy = dirX * moveSpeed, dirY * moveSpeed
			elseif dist < 44 then
				desiredVx, desiredVy = -dirX * moveSpeed * 0.7, -dirY * moveSpeed * 0.7
			end
			en.vx = desiredVx + sepX
			en.vy = desiredVy + sepY
			self:_moveTopDownBox(en, en.vx * dt, en.vy * dt)

			if dist <= en.range + 20 and en.attackTimer <= 0 then
				en.attackTimer = en.attackCd
				self:_spawnEnemyOrb(ecx, ecy, dirX * 82, dirY * 82, en.dmg)
			end
		else
			-- 근접 몬스터 (goblin, imp, skelet, chort)
			en.vx = dirX * moveSpeed + sepX
			en.vy = dirY * moveSpeed + sepY
			self:_moveTopDownBox(en, en.vx * dt, en.vy * dt)
			if dist <= en.range and en.attackTimer <= 0 then
				en.attackTimer = en.attackCd
				self:_damageHero(en.dmg)
			end
		end
	end
end

function DungeonEngine:_stepProjectilesAndHazards(dt: number)
	local ts = Config.TILE_SIZE
	local h = self._hero
	local hcx, hcy = h.x + h.w / 2, h.y + h.h / 2

	for i = #self._projectiles, 1, -1 do
		local pr = self._projectiles[i]
		pr.life -= dt
		pr.x += pr.vx * dt
		pr.y += pr.vy * dt
		pr.fxLoop.setWorldPos(pr.x, pr.y)

		local col = math.floor(pr.x / ts) + 1
		local row = math.floor(pr.y / ts) + 1
		local hit = (pr.life <= 0) or self:_isSolidTile(col, row)

		if pr.friendly then
			if not hit then
				for _, en in ipairs(self._enemies) do
					if en.alive and distSq(pr.x, pr.y, en.x + en.w / 2, en.y + en.h / 2) <= (pr.radius + en.w * 0.5) ^ 2 then
						hit = true
						break
					end
				end
			end
			if not hit then
				for _, cr in ipairs(self._crates) do
					if cr.alive and distSq(pr.x, pr.y, cr.x + cr.w / 2, cr.y + cr.h / 2) <= (pr.radius + 7) ^ 2 then
						hit = true
						break
					end
				end
			end
			if hit then
				-- 화염 폭발 (flame_pillar)
				self._fx:spawnOneShot("flame_pillar", pr.x, pr.y + 8, { layer = "top", scale = 0.85 })
				self:_addShake(2.0, 0.14)
				self:_smashCratesInCircle(pr.x, pr.y, pr.explosionRadius)
				for _, en in ipairs(self._enemies) do
					if en.alive then
						local ecx, ecy = en.x + en.w / 2, en.y + en.h / 2
						if distSq(pr.x, pr.y, ecx, ecy) <= (pr.explosionRadius + en.w * 0.4) ^ 2 then
							self:_damageEnemy(en, pr.dmg, 0, 0, false)
						end
					end
				end
				pr.fxLoop.destroy()
				table.remove(self._projectiles, i)
			end
		else
			if not hit and distSq(pr.x, pr.y, hcx, hcy) <= (pr.radius + h.w * 0.45) ^ 2 then
				hit = true
				self:_damageHero(pr.dmg)
			end
			if hit then
				self._fx:spawnOneShot("hit_spark", pr.x, pr.y, { layer = "top", scale = 0.6 })
				pr.fxLoop.destroy()
				table.remove(self._projectiles, i)
			end
		end
	end

	-- 장판 & 보스 블랙홀/화염기둥
	for i = #self._hazards, 1, -1 do
		local hz = self._hazards[i]
		hz.timer -= dt
		if hz.kind == "black_hole" then
			local dx, dy = hz.x - hcx, hz.y - hcy
			local d = math.sqrt(dx * dx + dy * dy)
			if d > 8 and d <= hz.radius then
				self:_moveTopDownBox(h, (dx / d) * 28 * dt, (dy / d) * 28 * dt)
			end
			if hz.timer <= 0 then
				if hz.loopHandle then
					hz.loopHandle.destroy()
				end
				table.remove(self._hazards, i)
			end
		elseif hz.kind == "pillar_warn" then
			if hz.timer <= 0 then
				self._fx:spawnOneShot("flame_pillar", hz.x, hz.y + 8, { layer = "top", scale = 0.90 })
				self:_addShake(2.2, 0.16)
				if distSq(hz.x, hz.y, hcx, hcy) <= hz.radius * hz.radius then
					self:_damageHero(hz.dmg)
				end
				table.remove(self._hazards, i)
			end
		end
	end
end

function DungeonEngine:_updateCamera(dt: number)
	local h = self._hero
	local targetX = (h.x + h.w / 2) - Config.VIRTUAL_WIDTH * 0.5
	local targetY = (h.y + h.h / 2) - Config.VIRTUAL_HEIGHT * 0.5
	targetX = math.clamp(targetX, 0, math.max(0, self._worldWidth - Config.VIRTUAL_WIDTH))
	targetY = math.clamp(targetY, 0, math.max(0, self._worldHeight - Config.VIRTUAL_HEIGHT))

	local alpha = math.min(1, dt * 11)
	self._camX += (targetX - self._camX) * alpha
	self._camY += (targetY - self._camY) * alpha

	if self._shakeTimer > 0 then
		self._shakeTimer = math.max(0, self._shakeTimer - dt)
		if self._shakeTimer <= 0 then
			self._shakeMag = 0
		end
	end
end

function DungeonEngine:_syncVisuals()
	local sx = 0
	local sy = 0
	if self._shakeTimer > 0 and self._shakeMag > 0 then
		sx = math.round((math.random() * 2 - 1) * self._shakeMag)
		sy = math.round((math.random() * 2 - 1) * self._shakeMag)
	end
	local camX = math.round(self._camX) - sx
	local camY = math.round(self._camY) - sy
	local ts = Config.TILE_SIZE

	-- 오프스크린 컬링된 타일 배치
	for _, tv in ipairs(self._tileVisuals) do
		local px = tv.x - camX
		local py = tv.y - camY
		if px + ts < -16 or px > Config.VIRTUAL_WIDTH + 16 or py + ts < -16 or py > Config.VIRTUAL_HEIGHT + 16 then
			SpriteRenderer.setVisible(tv.handle, false)
		else
			SpriteRenderer.setVisible(tv.handle, true)
			SpriteRenderer.setVirtualRect(tv.handle, px, py, ts, ts)
		end
	end

	for _, g in ipairs(self._gates) do
		if g.closed then
			SpriteRenderer.setVisible(g.handle, true)
			SpriteRenderer.setVirtualRect(g.handle, g.x - camX, g.y - camY, ts, ts)
		else
			SpriteRenderer.setVisible(g.handle, false)
		end
	end

	-- 가시 애니메이션
	for _, sp in ipairs(self._spikes) do
		local t = (self._globalAnim + sp.phase) % Config.SPIKE_CYCLE
		local key = "spike_1"
		if t >= 1.25 and t <= 2.05 then
			key = "spike_4"
		elseif t >= 1.00 and t < 1.25 then
			key = "spike_3"
		elseif t >= 2.05 and t < 2.25 then
			key = "spike_2"
		end
		SpriteRenderer.setSprite(sp.handle, key, 1)
		SpriteRenderer.setVirtualRect(sp.handle, sp.x - camX, sp.y - camY, ts, ts)
	end

	-- 상자, 분수, 보물상자 (Y정렬)
	for _, cr in ipairs(self._crates) do
		if cr.alive then
			SpriteRenderer.setZIndex(cr.handle, 100 + math.floor(cr.y + cr.h))
			SpriteRenderer.setVirtualRect(cr.handle, cr.x - 2 - camX, cr.y - 8 - camY, 16, 22)
		end
	end

	local fFrame = (math.floor(self._globalAnim * 6) % 3) + 1
	for _, fn in ipairs(self._fountains) do
		local fKey = if fn.used then ("fountain_red_" .. tostring(fFrame)) else ("fountain_blue_" .. tostring(fFrame))
		SpriteRenderer.setSprite(fn.handle, fKey, 1)
		SpriteRenderer.setZIndex(fn.handle, 100 + math.floor(fn.y + 16))
		SpriteRenderer.setVirtualRect(fn.handle, fn.x - camX, fn.y - camY, ts, ts)
	end

	for _, ch in ipairs(self._chests) do
		local cKey = if not ch.opened then "chest_1" elseif ch.openTimer > 0 then "chest_2" else "chest_3"
		SpriteRenderer.setSprite(ch.handle, cKey, 1)
		SpriteRenderer.setZIndex(ch.handle, 100 + math.floor(ch.y + 16))
		SpriteRenderer.setVirtualRect(ch.handle, ch.x - camX, ch.y - camY, ts, ts)
	end

	-- 드랍 아이템
	local coinFrame = (math.floor(self._globalAnim * 8) % 4) + 1
	for _, dr in ipairs(self._drops) do
		local bob = math.round(math.sin(self._globalAnim * 6 + dr.x * 0.1) * 1.4)
		if dr.kind == "coin" then
			SpriteRenderer.setSprite(dr.handle, "coin_" .. tostring(coinFrame), 1)
			SpriteRenderer.setZIndex(dr.handle, 100 + math.floor(dr.y + 4))
			SpriteRenderer.setVirtualRect(dr.handle, dr.x - 4 - camX, dr.y - 4 + bob - camY, 8, 8)
		else
			SpriteRenderer.setZIndex(dr.handle, 100 + math.floor(dr.y + 6))
			SpriteRenderer.setVirtualRect(dr.handle, dr.x - 6 - camX, dr.y - 8 + bob - camY, 12, 12)
		end
	end

	-- 몬스터 & 보스 렌더링
	local anim4 = (math.floor(self._globalAnim * 8) % 4) + 1
	for _, en in ipairs(self._enemies) do
		if en.alive then
			local moving = (math.abs(en.vx) + math.abs(en.vy)) > 4
			local key = en.kind .. (if moving then "_run_" else "_idle_") .. tostring(anim4)
			SpriteRenderer.setSprite(en.handle, key, en.facing)
			if en.hurtTimer > 0 then
				SpriteRenderer.setTint(en.handle, Color3.fromRGB(255, 110, 110))
			elseif en.slowTimer > 0 then
				SpriteRenderer.setTint(en.handle, Color3.fromRGB(130, 220, 255))
			elseif en.aiState == "charge_windup" then
				SpriteRenderer.setTint(en.handle, Color3.fromRGB(255, 220, 110))
			else
				SpriteRenderer.setTint(en.handle, Color3.new(1, 1, 1))
			end
			SpriteRenderer.setZIndex(en.handle, 100 + math.floor(en.y + en.h))
			local drawX = en.x - (en.spriteW - en.w) / 2 - camX
			local drawY = en.y - (en.spriteH - en.h) - camY
			SpriteRenderer.setVirtualRect(en.handle, drawX, drawY, en.spriteW, en.spriteH)
		end
	end

	-- 영웅 + 보석검 렌더링
	local h = self._hero
	if h.handle and h.swordHandle then
		local moving = (math.abs(h.vx) + math.abs(h.vy)) > 4
		local hKey = if h.hurtTimer > 0 then "hero_hit"
			elseif moving then ("hero_run_" .. tostring((math.floor(h.animTimer * 10) % 4) + 1))
			else ("hero_idle_" .. tostring((math.floor(h.animTimer * 5) % 4) + 1))

		local blink = h.invincibleTimer > 0 and (math.floor(self._globalAnim * 22) % 2 == 1)
		SpriteRenderer.setVisible(h.handle, not blink)
		SpriteRenderer.setVisible(h.swordHandle, not blink)
		SpriteRenderer.setSprite(h.handle, hKey, h.facing)
		local hyBottom = math.floor(h.y + h.h)
		SpriteRenderer.setZIndex(h.handle, 100 + hyBottom)

		local hxDraw = h.x - (Config.HERO_SPRITE_W - h.w) / 2 - camX
		local hyDraw = h.y - (Config.HERO_SPRITE_H - h.h) - camY
		SpriteRenderer.setVirtualRect(h.handle, hxDraw, hyDraw, Config.HERO_SPRITE_W, Config.HERO_SPRITE_H)

		local aimDeg = math.deg(math.atan2(h.aimY, h.aimX))
		local swingOffset = if h.swingAnimTimer > 0 then (if h.comboStep == 2 then -55 else 55) else -28
		SpriteRenderer.setZIndex(h.swordHandle, 101 + hyBottom)
		SpriteRenderer.setRotation(h.swordHandle, aimDeg + 90 + swingOffset)
		SpriteRenderer.setVirtualPivot(
			h.swordHandle,
			h.x + h.w / 2 + h.facing * 5 - camX,
			h.y + h.h / 2 - 3 - camY,
			8,
			16,
			0.5,
			0.85
		)
	end

	self._fx:syncPositions(camX, camY)
end

function DungeonEngine:update(rawDt: number)
	if self._paused or self._ended or self._awaitingRelic then
		return
	end

	local dt = math.min(rawDt, Config.MAX_FRAME_DT)
	if self._hitstopTimer > 0 then
		self._hitstopTimer = math.max(0, self._hitstopTimer - dt)
		self:_syncVisuals()
		return
	end

	self._accumulator += dt
	while self._accumulator >= Config.FIXED_DT do
		self._accumulator -= Config.FIXED_DT
		self._globalAnim += Config.FIXED_DT
		self._elapsedTime += Config.FIXED_DT
		self._hudThrottle += Config.FIXED_DT

		self:_stepHero(Config.FIXED_DT)
		if self._ended or self._awaitingRelic then
			break
		end
		self:_stepRoomAndEnemies(Config.FIXED_DT)
		if self._ended or self._awaitingRelic then
			break
		end
		self:_stepProjectilesAndHazards(Config.FIXED_DT)
		if self._ended then
			break
		end
		self:_updateCamera(Config.FIXED_DT)
		self._fx:update(Config.FIXED_DT, math.round(self._camX), math.round(self._camY))
	end

	if self._hudThrottle >= 0.08 then
		self._hudThrottle = 0
		self:_emitHud()
	end

	self:_syncVisuals()
end

function DungeonEngine:destroy()
	self:_clearFloor()
end

return DungeonEngine
