--!strict
-- SpriteManifest.luau
-- 공개 CC0 오픈소스 도트 에셋 팩(Brackeys, 0x72, Kenney, Pixel Frog)의 스프라이트 시트 매니페스트.
-- 임시 네모 블록(Fallback)을 사용하지 않으며:
-- 1) 기본값("rbxassetid://0")일 때는 EmbeddedSheets의 CC0 원본 PNG 픽셀을 AssetService:CreateEditableImage로 즉시 로드하고,
-- 2) Roblox Creator Hub에 assets/spritesheets/*.png 업로드 후 rbxassetid://숫자를 입력하면 정적 클라우드 텍스처로 동작합니다.

local SpriteManifest = {}

SpriteManifest.Sheets = {
	Tileset = "rbxassetid://0",   -- assets/spritesheets/tileset_16x16.png (128x64)
	Player = "rbxassetid://0",    -- assets/spritesheets/player_16x16.png (128x64)
	Enemies = "rbxassetid://0",   -- assets/spritesheets/enemies_16x16.png (128x64)
	Boss = "rbxassetid://0",      -- assets/spritesheets/boss_32x32.png (128x64)
	EffectsUI = "rbxassetid://0", -- assets/spritesheets/effects_ui_16x16.png (128x64)
}

export type SpriteEntry = {
	sheet: string,
	x: number,
	y: number,
	w: number,
	h: number,
}

local function makeEntry(sheet: string, x: number, y: number, w: number, h: number): SpriteEntry
	return {
		sheet = sheet,
		x = x,
		y = y,
		w = w,
		h = h,
	}
end

SpriteManifest.Sprites = {
	-- =========================================================================
	-- Tileset (128x64, 16x16 grid) — Brackeys, Kenney, Pixel Frog, 0x72 CC0
	-- =========================================================================
	meadow_top = makeEntry("Tileset", 0, 0, 16, 16),
	meadow_fill = makeEntry("Tileset", 16, 0, 16, 16),
	ruin_top = makeEntry("Tileset", 32, 0, 16, 16),
	ruin_fill = makeEntry("Tileset", 48, 0, 16, 16),
	magma_top = makeEntry("Tileset", 64, 0, 16, 16),
	magma_fill = makeEntry("Tileset", 80, 0, 16, 16),
	brick_block = makeEntry("Tileset", 96, 0, 16, 16),
	arena_gate = makeEntry("Tileset", 112, 0, 16, 16),

	oneway_meadow = makeEntry("Tileset", 0, 16, 16, 16),
	oneway_cloud = makeEntry("Tileset", 16, 16, 16, 16),
	oneway_magma = makeEntry("Tileset", 32, 16, 16, 16),
	spike_up = makeEntry("Tileset", 48, 16, 16, 16),
	lava_top = makeEntry("Tileset", 64, 16, 16, 16),
	spring_idle = makeEntry("Tileset", 80, 16, 16, 16),
	spring_active = makeEntry("Tileset", 96, 16, 16, 16),
	heart_pickup = makeEntry("Tileset", 112, 16, 16, 16),

	coin_1 = makeEntry("Tileset", 0, 32, 16, 16),
	coin_2 = makeEntry("Tileset", 16, 32, 16, 16),
	coin_3 = makeEntry("Tileset", 32, 32, 16, 16),
	coin_4 = makeEntry("Tileset", 48, 32, 16, 16),
	flag_off = makeEntry("Tileset", 64, 32, 16, 16),
	flag_on_1 = makeEntry("Tileset", 80, 32, 16, 16),
	flag_on_2 = makeEntry("Tileset", 96, 32, 16, 16),
	portal_1 = makeEntry("Tileset", 112, 32, 16, 16),

	portal_2 = makeEntry("Tileset", 0, 48, 16, 16),
	deco_bush = makeEntry("Tileset", 16, 48, 16, 16),
	deco_pillar = makeEntry("Tileset", 32, 48, 16, 16),
	deco_crystal = makeEntry("Tileset", 48, 48, 16, 16),

	-- =========================================================================
	-- Player (128x64, 16x16 grid) — Brackeys Camelot Knight CC0
	-- =========================================================================
	player_idle_1 = makeEntry("Player", 0, 0, 16, 16),
	player_idle_2 = makeEntry("Player", 16, 0, 16, 16),
	player_run_1 = makeEntry("Player", 32, 0, 16, 16),
	player_run_2 = makeEntry("Player", 48, 0, 16, 16),
	player_run_3 = makeEntry("Player", 64, 0, 16, 16),
	player_run_4 = makeEntry("Player", 80, 0, 16, 16),
	player_jump = makeEntry("Player", 96, 0, 16, 16),
	player_fall = makeEntry("Player", 112, 0, 16, 16),

	player_djump_1 = makeEntry("Player", 0, 16, 16, 16),
	player_djump_2 = makeEntry("Player", 16, 16, 16, 16),
	player_slash_f = makeEntry("Player", 32, 16, 16, 16),
	player_slash_d = makeEntry("Player", 48, 16, 16, 16),
	player_hurt = makeEntry("Player", 64, 16, 16, 16),
	player_victory = makeEntry("Player", 80, 16, 16, 16),

	-- =========================================================================
	-- Enemies (128x64, 16x16 grid) — Brackeys Slimes, Pixel Frog Bat, Tiny Swords Fire
	-- =========================================================================
	slime_1 = makeEntry("Enemies", 0, 0, 16, 16),
	slime_2 = makeEntry("Enemies", 16, 0, 16, 16),
	slime_hurt = makeEntry("Enemies", 32, 0, 16, 16),
	bat_1 = makeEntry("Enemies", 48, 0, 16, 16),
	bat_2 = makeEntry("Enemies", 64, 0, 16, 16),
	bat_hurt = makeEntry("Enemies", 80, 0, 16, 16),

	fireslime_1 = makeEntry("Enemies", 0, 16, 16, 16),
	fireslime_2 = makeEntry("Enemies", 16, 16, 16, 16),
	fireslime_hurt = makeEntry("Enemies", 32, 16, 16, 16),
	fireball_1 = makeEntry("Enemies", 48, 16, 16, 16),
	fireball_2 = makeEntry("Enemies", 64, 16, 16, 16),

	-- =========================================================================
	-- Boss (128x64, 32x32 grid) — 0x72 Big Demon CC0 + Tiny Swords Explosion
	-- =========================================================================
	boss_idle_1 = makeEntry("Boss", 0, 0, 32, 32),
	boss_idle_2 = makeEntry("Boss", 32, 0, 32, 32),
	boss_charge = makeEntry("Boss", 64, 0, 32, 32),
	boss_jump = makeEntry("Boss", 96, 0, 32, 32),
	boss_slam = makeEntry("Boss", 0, 32, 32, 32),
	boss_cast = makeEntry("Boss", 32, 32, 32, 32),
	boss_hurt = makeEntry("Boss", 64, 32, 32, 32),
	boss_defeat = makeEntry("Boss", 96, 32, 32, 32),

	-- =========================================================================
	-- Effects & UI (128x64, 16x16 grid) — Tiny Swords, Pixel Frog, 0x72, Kenney CC0
	-- =========================================================================
	slash_arc_f1 = makeEntry("EffectsUI", 0, 0, 16, 16),
	slash_arc_f2 = makeEntry("EffectsUI", 16, 0, 16, 16),
	slash_arc_d1 = makeEntry("EffectsUI", 32, 0, 16, 16),
	slash_arc_d2 = makeEntry("EffectsUI", 48, 0, 16, 16),
	hit_spark_1 = makeEntry("EffectsUI", 64, 0, 16, 16),
	hit_spark_2 = makeEntry("EffectsUI", 80, 0, 16, 16),
	dust_1 = makeEntry("EffectsUI", 96, 0, 16, 16),
	dust_2 = makeEntry("EffectsUI", 112, 0, 16, 16),

	ui_heart_full = makeEntry("EffectsUI", 0, 16, 16, 16),
	ui_heart_empty = makeEntry("EffectsUI", 16, 16, 16, 16),
	ui_coin = makeEntry("EffectsUI", 32, 16, 16, 16),
	ui_sword = makeEntry("EffectsUI", 48, 16, 16, 16),
	ui_lock = makeEntry("EffectsUI", 64, 16, 16, 16),
	ui_crown = makeEntry("EffectsUI", 80, 16, 16, 16),
}

function SpriteManifest.hasUploadedSheet(sheetName: string): boolean
	local id = SpriteManifest.Sheets[sheetName]
	return type(id) == "string" and id ~= "" and id ~= "rbxassetid://0"
end

return SpriteManifest
