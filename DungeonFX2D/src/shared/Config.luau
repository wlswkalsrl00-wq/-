--!strict
-- Config.luau
-- DungeonFX 2D 탑다운 던전 액션 RPG의 해상도, 전투/스킬 수치, 몬스터/보스 밸런스, 데이터스토어 설정

local Config = {}

-- 가상 픽셀 해상도 (16:9 레트로 픽셀 아트)
Config.VIRTUAL_WIDTH = 320
Config.VIRTUAL_HEIGHT = 180
Config.TILE_SIZE = 16

-- 고정 타임스텝 물리 업데이트 (60Hz)
Config.FIXED_DT = 1 / 60
Config.MAX_FRAME_DT = 0.05

-- 영웅 스탯 & 히트박스 (발판 기준 10x10 히트박스로 벽/모서리 걸림 방지)
Config.HERO_SPRITE_W = 16
Config.HERO_SPRITE_H = 28
Config.HERO_HITBOX_W = 10
Config.HERO_HITBOX_H = 10

Config.HERO_MAX_HP = 100
Config.HERO_MAX_MP = 80
Config.MP_REGEN_PER_SEC = 7.5
Config.MP_ON_MELEE_HIT = 7
Config.MOVE_SPEED = 84
Config.INVINCIBLE_DURATION = 0.70

-- 대시 (Blink Dash)
Config.DASH_SPEED = 235
Config.DASH_DURATION = 0.18
Config.DASH_COOLDOWN = 0.90

-- 3연타 검 콤보 (pixelfx melee/sword-slash + melee/double-slash)
Config.COMBO_WINDOW = 0.75
Config.SLASH_COOLDOWN = 0.24
Config.SLASH_RANGE = 26
Config.SLASH_RADIUS = 19
Config.SLASH_DMG_1 = 15
Config.SLASH_DMG_2 = 17
Config.SLASH_DMG_3 = 28

-- 4종 pixelfx 액티브 스킬
Config.SKILLS = {
	SpinSlash = {
		key = "Q",
		name = "회전 검기",
		mp = 15,
		cooldown = 2.6,
		radius = 36,
		damage = 25,
	},
	Fireball = {
		key = "E",
		name = "화염구",
		mp = 20,
		cooldown = 3.2,
		speed = 155,
		explosionRadius = 32,
		damage = 35,
	},
	FrostNova = {
		key = "R",
		name = "빙결 폭발",
		mp = 28,
		cooldown = 5.5,
		radius = 54,
		damage = 26,
		slowDuration = 3.0,
		slowFactor = 0.35,
	},
	ThunderStrike = {
		key = "F",
		name = "천벌 낙뢰",
		mp = 42,
		cooldown = 8.0,
		range = 98,
		maxTargets = 4,
		damage = 48,
		stunDuration = 0.75,
	},
}

-- 몬스터 & 보스 밸런스
Config.ENEMIES = {
	goblin = { name = "고블린", hp = 32, speed = 46, dmg = 10, exp = 22, score = 120, w = 12, h = 12, spriteW = 16, spriteH = 16, range = 14, cd = 0.95 },
	imp = { name = "화염 임프", hp = 28, speed = 58, dmg = 12, exp = 26, score = 150, w = 12, h = 12, spriteW = 16, spriteH = 16, range = 14, cd = 0.80 },
	skelet = { name = "해골 전사", hp = 44, speed = 40, dmg = 13, exp = 30, score = 170, w = 12, h = 12, spriteW = 16, spriteH = 16, range = 15, cd = 1.05 },
	shaman = { name = "오크 주술사", hp = 38, speed = 34, dmg = 12, exp = 36, score = 220, w = 12, h = 14, spriteW = 16, spriteH = 20, range = 88, cd = 1.85 },
	chort = { name = "혈마수 코르트", hp = 70, speed = 44, dmg = 16, exp = 48, score = 300, w = 14, h = 14, spriteW = 16, spriteH = 24, range = 16, cd = 1.00 },
	ogre = { name = "강철 오우거", hp = 240, speed = 36, dmg = 20, exp = 160, score = 1200, w = 22, h = 20, spriteW = 32, spriteH = 32, range = 22, cd = 1.25, isBoss = true },
	demon = { name = "심연의 마왕 벨제록", hp = 460, speed = 40, dmg = 24, exp = 300, score = 2500, w = 24, h = 22, spriteW = 32, spriteH = 36, range = 24, cd = 1.15, isBoss = true },
}

-- 함정 / 경험치 / 보상
Config.SPIKE_CYCLE = 2.4
Config.SPIKE_DAMAGE = 12
Config.FOUNTAIN_HEAL_HP = 55
Config.FOUNTAIN_HEAL_MP = 50
Config.COIN_SCORE = 60
Config.FLOOR_CLEAR_BONUS = 600
Config.MAX_FLOOR_COUNT = 3

-- Remote & DataStore
Config.REMOTE_FOLDER_NAME = "DungeonFXRemotes"
Config.GET_SAVE_FUNC = "GetSaveData"
Config.REPORT_FLOOR_EVENT = "ReportFloorResult"
Config.DATASTORE_NAME = "DungeonFX2D_Save_v1"

return Config
