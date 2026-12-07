--!strict
-- Dungeons.luau
-- 3개 층의 연결형 탑다운 던전 맵, 방별 몬스터 웨이브/보스 인카운터, 레벨업 유물 카드 정의

local Dungeons = {}

export type WaveEnemy = {
	kind: string,
	col: number,
	row: number,
}

export type RoomDef = {
	id: string,
	title: string,
	isBossRoom: boolean,
	bossName: string?,
	triggerX1: number,
	triggerY1: number,
	triggerX2: number,
	triggerY2: number,
	gateTiles: { { col: number, row: number } },
	waves: { { WaveEnemy } },
	chestCol: number?,
	chestRow: number?,
}

export type FloorData = {
	id: number,
	name: string,
	subtitle: string,
	bgColor: Color3,
	rows: { string },
	rooms: { RoomDef },
}

export type RelicUpgrade = {
	id: string,
	title: string,
	desc: string,
	icon: string,
}

-- 타일 범례:
-- ' ' = 던전 바깥 공허
-- '#' = 던전 석재 벽 (바로 아래가 바닥이면 벽면 정면/배너, 위면 상단 테두리)
-- '.' = 던전 바닥 (좌표 기반 0x72 8종 타일 랜덤 변형)
-- 'P' = 플레이어 시작 지점
-- '|' = 방 입구/출구 철창 게이트 (전투 시작 시 닫히고 방 클리어 시 열림)
-- '^' = 주기적으로 솟아오르는 바닥 가시 함정
-- 'B' = 부술 수 있는 나무 상자 (코인/물약 드랍)
-- 'T' = pixelfx 횃불 (벽 아래 바닥에 배치)
-- 'H' = 치유의 샘 (체력/마나 1회 대량 회복)
-- 'G' = 층 클리어 비전 포탈 (최종 방/보스 클리어 시 활성화)

Dungeons.Relics = {
	{
		id = "sword_power",
		title = "예리한 룬 칼날",
		desc = "기본 검 공격력과 회전 검기 피해가 +25% 증가합니다.",
		icon = "icon_sword",
	},
	{
		id = "arcane_flow",
		title = "비전 마나 흐름",
		desc = "스킬 피해 +25%, 최대 마나 +20, 초당 마나 회복량 증가!",
		icon = "icon_staff",
	},
	{
		id = "vital_heart",
		title = "불멸의 성배",
		desc = "최대 체력 +30 증가 및 즉시 체력 50 회복!",
		icon = "ui_heart_full",
	},
	{
		id = "phantom_step",
		title = "질풍의 장화",
		desc = "이동 속도 +16%, 대시 쿨타임 25% 단축!",
		icon = "potion_mp",
	},
	{
		id = "crit_edge",
		title = "치명타 각인",
		desc = "모든 공격에 25% 확률로 1.75배 치명타(pixelfx 크리티컬) 발동!",
		icon = "potion_gold",
	},
} :: { RelicUpgrade }

-- 모든 층은 52열 x 28행 (타일 16px -> 832x448px)
Dungeons.Floors = {
	{
		id = 1,
		name = "1층. 잊혀진 지하 묘지",
		subtitle = "고블린, 해골 전사 & 강철 오우거 보스",
		bgColor = Color3.fromRGB(22, 18, 28),
		rows = {
			"####################################################", -- 1
			"#.......#.............#........#...................#", -- 2
			"#.T...T.#.T.........T.#.T....T.#.T...............T.#", -- 3
			"#.......#.............#........#...................#", -- 4
			"#..P....|.............|...^^...|...................#", -- 5
			"#.......|......B......|...^^...|..............G....#", -- 6
			"#.......#.............#........#...................#", -- 7
			"#..B..B.#.B.........B.#...H....#...................#", -- 8
			"#########.............#####..###...................#", -- 9
			"        #.............#   #..# #...................#", -- 10
			"        ######|||######   #..# #...................#", -- 11
			"             #...#        #..# #######|||###########", -- 12
			"             #...#        #..#       #...#          ", -- 13
			"             #...#        #..#       #...#          ", -- 14
			"       #######...##########..#########...#          ", -- 15
			"       #T...........T.#   #..#       #...#          ", -- 16
			"       #..............#   #..#########...#          ", -- 17
			"       #...B......B...#   |..............#          ", -- 18
			"       #..............|...|..............#          ", -- 19
			"       #..............|...|......B.......#          ", -- 20
			"       #..............#   #..............#          ", -- 21
			"       #..B........B..#   #..B........B..#          ", -- 22
			"       ################   ################          ", -- 23
		},
		rooms = {
			{
				id = "f1_room1",
				title = "묘지 입구 회랑",
				isBossRoom = false,
				triggerX1 = 10, triggerY1 = 2, triggerX2 = 21, triggerY2 = 9,
				gateTiles = {
					{ col = 9, row = 5 }, { col = 9, row = 6 },
					{ col = 23, row = 5 }, { col = 23, row = 6 },
					{ col = 15, row = 11 }, { col = 16, row = 11 }, { col = 17, row = 11 },
				},
				waves = {
					{
						{ kind = "goblin", col = 14, row = 4 },
						{ kind = "goblin", col = 18, row = 7 },
						{ kind = "goblin", col = 12, row = 8 },
					},
					{
						{ kind = "goblin", col = 13, row = 4 },
						{ kind = "skelet", col = 19, row = 5 },
						{ kind = "goblin", col = 16, row = 8 },
					},
				},
				chestCol = 16,
				chestRow = 5,
			},
			{
				id = "f1_room2",
				title = "망자의 납골당",
				isBossRoom = false,
				triggerX1 = 9, triggerY1 = 16, triggerX2 = 21, triggerY2 = 21,
				gateTiles = {
					{ col = 15, row = 11 }, { col = 16, row = 11 }, { col = 17, row = 11 },
					{ col = 23, row = 19 }, { col = 23, row = 20 },
				},
				waves = {
					{
						{ kind = "skelet", col = 14, row = 18 },
						{ kind = "skelet", col = 17, row = 18 },
						{ kind = "goblin", col = 15, row = 20 },
					},
					{
						{ kind = "skelet", col = 11, row = 17 },
						{ kind = "shaman", col = 19, row = 20 },
						{ kind = "goblin", col = 14, row = 21 },
					},
				},
				chestCol = 15,
				chestRow = 18,
			},
			{
				id = "f1_room3",
				title = "지하 투기장 (전초전)",
				isBossRoom = false,
				triggerX1 = 28, triggerY1 = 18, triggerX2 = 41, triggerY2 = 21,
				gateTiles = {
					{ col = 27, row = 18 }, { col = 27, row = 19 }, { col = 27, row = 20 },
					{ col = 39, row = 12 }, { col = 40, row = 12 }, { col = 41, row = 12 },
				},
				waves = {
					{
						{ kind = "goblin", col = 32, row = 19 },
						{ kind = "skelet", col = 36, row = 18 },
						{ kind = "skelet", col = 36, row = 21 },
					},
				},
				chestCol = 34,
				chestRow = 19,
			},
			{
				id = "f1_boss",
				title = "강철 오우거의 방",
				isBossRoom = true,
				bossName = "강철 오우거",
				triggerX1 = 33, triggerY1 = 3, triggerX2 = 50, triggerY2 = 10,
				gateTiles = {
					{ col = 32, row = 5 }, { col = 32, row = 6 },
					{ col = 39, row = 12 }, { col = 40, row = 12 }, { col = 41, row = 12 },
				},
				waves = {
					{
						{ kind = "ogre", col = 44, row = 6 },
						{ kind = "goblin", col = 40, row = 4 },
						{ kind = "goblin", col = 40, row = 9 },
					},
				},
				chestCol = 41,
				chestRow = 6,
			},
		},
	},
	{
		id = 2,
		name = "2층. 비전 마탑의 폐허",
		subtitle = "오크 주술사, 화염 임프 & 혈마수 군단",
		bgColor = Color3.fromRGB(18, 22, 36),
		rows = {
			"####################################################", -- 1
			"#.......#...............#......#...................#", -- 2
			"#.T...T.#.T...........T.#.T..T.#.T...............T.#", -- 3
			"#.......#...............#......#...................#", -- 4
			"#..P....|...............|..^^..|...................#", -- 5
			"#.......|......B........|..^^..|..........G........#", -- 6
			"#.......#...............#......#...................#", -- 7
			"#..B..B.#.B...........B.#..H...#...................#", -- 8
			"#########...............###..###...................#", -- 9
			"        #...............# #..# #...................#", -- 10
			"        ######|||######## #..# #...................#", -- 11
			"             #...#        #..# #######|||###########", -- 12
			"             #...#        #..#       #...#          ", -- 13
			"       #######...##########..#########...#          ", -- 14
			"       #T.............T.# #..#       #...#          ", -- 15
			"       #................# #..#########...#          ", -- 16
			"       #....B......B....|.|..............#          ", -- 17
			"       #................|.|......^^......#          ", -- 18
			"       #....^^..........# #......^^......#          ", -- 19
			"       #..........B.....# #..B........B..#          ", -- 20
			"       ################## ################          ", -- 21
		},
		rooms = {
			{
				id = "f2_room1",
				title = "마탑 서고",
				isBossRoom = false,
				triggerX1 = 10, triggerY1 = 2, triggerX2 = 23, triggerY2 = 9,
				gateTiles = {
					{ col = 9, row = 5 }, { col = 9, row = 6 },
					{ col = 25, row = 5 }, { col = 25, row = 6 },
					{ col = 15, row = 11 }, { col = 16, row = 11 }, { col = 17, row = 11 },
				},
				waves = {
					{
						{ kind = "skelet", col = 14, row = 5 },
						{ kind = "shaman", col = 20, row = 4 },
						{ kind = "imp", col = 18, row = 8 },
					},
					{
						{ kind = "imp", col = 13, row = 4 },
						{ kind = "imp", col = 13, row = 8 },
						{ kind = "shaman", col = 21, row = 6 },
					},
				},
				chestCol = 16,
				chestRow = 5,
			},
			{
				id = "f2_room2",
				title = "연금술 실험실",
				isBossRoom = false,
				triggerX1 = 9, triggerY1 = 15, triggerX2 = 23, triggerY2 = 19,
				gateTiles = {
					{ col = 15, row = 11 }, { col = 16, row = 11 }, { col = 17, row = 11 },
					{ col = 25, row = 17 }, { col = 25, row = 18 },
				},
				waves = {
					{
						{ kind = "imp", col = 13, row = 16 },
						{ kind = "chort", col = 19, row = 17 },
						{ kind = "shaman", col = 21, row = 15 },
					},
					{
						{ kind = "skelet", col = 11, row = 16 },
						{ kind = "imp", col = 16, row = 18 },
						{ kind = "chort", col = 20, row = 16 },
					},
				},
				chestCol = 17,
				chestRow = 17,
			},
			{
				id = "f2_boss",
				title = "마탑 지배자의 성소",
				isBossRoom = true,
				bossName = "마탑 수호자 오우거 로드",
				triggerX1 = 33, triggerY1 = 3, triggerX2 = 50, triggerY2 = 10,
				gateTiles = {
					{ col = 32, row = 5 }, { col = 32, row = 6 },
					{ col = 39, row = 12 }, { col = 40, row = 12 }, { col = 41, row = 12 },
				},
				waves = {
					{
						{ kind = "ogre", col = 44, row = 6 },
						{ kind = "shaman", col = 42, row = 3 },
						{ kind = "shaman", col = 42, row = 9 },
					},
					{
						{ kind = "chort", col = 38, row = 4 },
						{ kind = "chort", col = 38, row = 8 },
						{ kind = "imp", col = 45, row = 6 },
					},
				},
				chestCol = 40,
				chestRow = 6,
			},
		},
	},
	{
		id = 3,
		name = "3층. 심연의 마왕성",
		subtitle = "최종 보스 '심연의 마왕 벨제록' 결전!",
		bgColor = Color3.fromRGB(28, 12, 22),
		rows = {
			"####################################################", -- 1
			"#.......#.............#........#...................#", -- 2
			"#.T...T.#.T.........T.#.T....T.#.T...............T.#", -- 3
			"#.......#.............#........#...................#", -- 4
			"#..P....|.............|...^^...|...................#", -- 5
			"#.......|......B......|...H....|..........G........#", -- 6
			"#.......#.............#........#...................#", -- 7
			"#..B..B.#.B.........B.#...B....#...................#", -- 8
			"#########.............#####..###...................#", -- 9
			"        #.............#   #..# #...................#", -- 10
			"        ######|||######   #..# #...................#", -- 11
			"             #...#        #..# #######|||###########", -- 12
			"             #...#        #..#       #...#          ", -- 13
			"       #######...##########..#########...#          ", -- 14
			"       #T...........T.#   #..#       #...#          ", -- 15
			"       #..............|...|..|.......|...#          ", -- 16
			"       #...^^.........|...|..|..^^...|...#          ", -- 17
			"       #...B......B...#   #..#..B....#...#          ", -- 18
			"       #..............#   #..#########...#          ", -- 19
			"       #..............#   #..............#          ", -- 20
			"       ################   ################          ", -- 21
		},
		rooms = {
			{
				id = "f3_room1",
				title = "마왕성 외곽 성문",
				isBossRoom = false,
				triggerX1 = 10, triggerY1 = 2, triggerX2 = 21, triggerY2 = 9,
				gateTiles = {
					{ col = 9, row = 5 }, { col = 9, row = 6 },
					{ col = 23, row = 5 }, { col = 23, row = 6 },
					{ col = 15, row = 11 }, { col = 16, row = 11 }, { col = 17, row = 11 },
				},
				waves = {
					{
						{ kind = "imp", col = 13, row = 4 },
						{ kind = "chort", col = 18, row = 6 },
						{ kind = "shaman", col = 19, row = 8 },
					},
					{
						{ kind = "chort", col = 12, row = 8 },
						{ kind = "skelet", col = 18, row = 4 },
						{ kind = "imp", col = 16, row = 8 },
					},
				},
				chestCol = 16,
				chestRow = 5,
			},
			{
				id = "f3_room2",
				title = "피의 의식실",
				isBossRoom = false,
				triggerX1 = 9, triggerY1 = 15, triggerX2 = 21, triggerY2 = 19,
				gateTiles = {
					{ col = 15, row = 11 }, { col = 16, row = 11 }, { col = 17, row = 11 },
					{ col = 23, row = 16 }, { col = 23, row = 17 },
				},
				waves = {
					{
						{ kind = "chort", col = 12, row = 16 },
						{ kind = "chort", col = 19, row = 16 },
						{ kind = "shaman", col = 16, row = 19 },
					},
					{
						{ kind = "imp", col = 11, row = 18 },
						{ kind = "shaman", col = 19, row = 19 },
						{ kind = "chort", col = 16, row = 16 },
					},
				},
				chestCol = 15,
				chestRow = 17,
			},
			{
				id = "f3_boss",
				title = "심연의 알현실 (최종 보스)",
				isBossRoom = true,
				bossName = "심연의 마왕 벨제록",
				triggerX1 = 33, triggerY1 = 3, triggerX2 = 50, triggerY2 = 10,
				gateTiles = {
					{ col = 32, row = 5 }, { col = 32, row = 6 },
					{ col = 39, row = 12 }, { col = 40, row = 12 }, { col = 41, row = 12 },
				},
				waves = {
					{
						{ kind = "demon", col = 44, row = 6 },
						{ kind = "imp", col = 39, row = 3 },
						{ kind = "imp", col = 39, row = 9 },
					},
				},
				chestCol = 41,
				chestRow = 6,
			},
		},
	},
} :: { FloorData }

function Dungeons.getFloor(floorId: number): FloorData
	for _, f in ipairs(Dungeons.Floors) do
		if f.id == floorId then
			return f
		end
	end
	return Dungeons.Floors[1]
end

return Dungeons
