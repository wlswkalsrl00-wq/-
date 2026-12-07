--!strict
-- Config.luau
-- PixelBlade 2D 가상 해상도, 이동/점프/검격 물리, 적·보스·데이터스토어 상수

local Config = {}

-- 가상 픽셀 해상도 (16:9 레트로 픽셀 아트 비율)
Config.VIRTUAL_WIDTH = 320
Config.VIRTUAL_HEIGHT = 180
Config.TILE_SIZE = 16

-- 고정 타임스텝 물리 업데이트 (60Hz)
Config.FIXED_DT = 1 / 60
Config.MAX_FRAME_DT = 0.05

-- 플레이어 크기 (가상 픽셀 기준, 히트박스는 스프라이트보다 약간 작게 설정해 조작감 향상)
Config.PLAYER_SPRITE_W = 16
Config.PLAYER_SPRITE_H = 16
Config.PLAYER_HITBOX_W = 10
Config.PLAYER_HITBOX_H = 14

-- 이동 및 점프 물리
Config.MOVE_SPEED = 92              -- px/sec
Config.GROUND_ACCEL = 800           -- px/sec^2
Config.GROUND_DECEL = 850           -- px/sec^2
Config.AIR_ACCEL = 560              -- px/sec^2
Config.AIR_DECEL = 300              -- px/sec^2

Config.GRAVITY = 500                -- px/sec^2
Config.MAX_FALL_SPEED = 240         -- px/sec
Config.JUMP_VELOCITY = -192         -- px/sec
Config.DOUBLE_JUMP_VELOCITY = -176  -- px/sec (2단 점프)
Config.JUMP_CUT_MULTIPLIER = 0.45   -- 점프 키를 일찍 떼면 상승 속도 감쇄
Config.MAX_JUMPS = 2                -- 지상 1회 + 공중 1회
Config.SPRING_VELOCITY = -290       -- 스프링 반발 속도

-- 조작감 보정 (코요테 타임 & 점프 버퍼링)
Config.COYOTE_TIME = 0.10           -- 발판 끝을 떠난 뒤 점프 허용 시간(초)
Config.JUMP_BUFFER_TIME = 0.11      -- 착지 직전 점프 선입력 허용 시간(초)

-- 도트 검 휘두르기 & 공중 하단 베기(포고 점프)
Config.ATTACK_DURATION = 0.16       -- 검격 판정 유지 시간(초)
Config.ATTACK_COOLDOWN = 0.24       -- 공격 쿨타임(초)
Config.FORWARD_SLASH_W = 18
Config.FORWARD_SLASH_H = 14
Config.FORWARD_SLASH_OFFSET_X = 12
Config.POGO_SLASH_W = 16
Config.POGO_SLASH_H = 16
Config.POGO_SLASH_OFFSET_Y = 13
Config.POGO_BOUNCE_VELOCITY = -205  -- 포고 성공 시 위로 튀어오르는 속도
Config.SWORD_DAMAGE = 1
Config.KNOCKBACK_X = 110            -- 적 피격 시 넉백 속도
Config.HURT_KNOCKBACK_X = 95        -- 플레이어 피격 시 넉백 X
Config.HURT_KNOCKBACK_Y = -135      -- 플레이어 피격 시 넉백 Y

-- 체력 및 무적
Config.MAX_HEARTS = 3
Config.INVINCIBLE_DURATION = 1.2
Config.HURT_FLASH_DURATION = 0.22

-- 적 & 보스 설정
Config.SLIME_HP = 2
Config.SLIME_SPEED = 32
Config.SLIME_W = 12
Config.SLIME_H = 10

Config.BAT_HP = 1
Config.BAT_SPEED = 42
Config.BAT_AMPLITUDE = 14
Config.BAT_W = 12
Config.BAT_H = 10

Config.FIRE_SLIME_HP = 3
Config.FIRE_SLIME_SPEED = 44

Config.BOSS_NAME = "화염왕 마그마 골렘"
Config.BOSS_MAX_HP = 14
Config.BOSS_W = 28
Config.BOSS_H = 28
Config.BOSS_SPRITE_SIZE = 32

-- 점수 & 보상
Config.COIN_SCORE = 100
Config.ENEMY_SCORE = 200
Config.STAGE_CLEAR_BONUS = 500
Config.BOSS_DEFEAT_BONUS = 1500
Config.MAX_STAGE_COUNT = 3

-- Remote & DataStore 이름
Config.REMOTE_FOLDER_NAME = "PixelBladeRemotes"
Config.GET_SAVE_FUNC = "GetSaveData"
Config.REPORT_STAGE_EVENT = "ReportStageResult"
Config.DATASTORE_NAME = "PixelBlade2D_Save_v1"

return Config
