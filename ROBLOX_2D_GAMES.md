# Roblox 2D 도트 게임 모음 (`PixelBlade 2D` & `DungeonFX 2D`)

이 저장소에는 Roblox Studio에서 바로 실행 가능한 **2개의 순수 2D 도트 게임**이 들어 있습니다.
1. **PixelBlade 2D** (루트 · [PixelBlade2D.rbxlx](PixelBlade2D.rbxlx)): 횡스크롤 도트 액션 플랫포머 (Brackeys + 0x72 + Kenney + Pixel Frog CC0)
2. **DungeonFX 2D** ([DungeonFX2D/](DungeonFX2D/README.md) · [DungeonFX2D.rbxlx](DungeonFX2D/DungeonFX2D.rbxlx)): **`patch-gg/pixelfx`** 19종 도트 VFX + **`0x72` DungeonTileset II** 탑다운 핵앤슬래시 던전 RPG

---

# 1. PixelBlade 2D (로블록스 16비트 순수 2D 도트 액션 플랫포머)

Roblox `ScreenGui` + `ResamplerMode.Pixelated` 기반의 **순수 2D 횡스크롤 도트 액션 플랫포머** 프로젝트입니다.  
`320x180` 가상 해상도(16:9 레터박스), 2단 점프, 도트 검 전방 베기 & **공중 하단 베기(포고 점프)**, 3개 테마 스테이지(초원 → 하늘 유적 → 용암 동굴 & **화염왕 마그마 골렘 보스전**), DataStore 자동 저장, PC/모바일/게임패드 입력을 지원합니다.

---

## 1. 조작 방법

| 플랫폼 | 좌우 이동 | 점프 / 2단 점프 | 전방 검 베기 | 공중 하단 베기 (포고 점프) | 일시 정지 |
| :--- | :--- | :--- | :--- | :--- | :--- |
| **PC** | `A` / `D` 또는 `◀` / `▶` | `Space` / `Z` / `K` / `W` | `J` / `X` / `마우스 좌클릭` | 공중에서 `S` 또는 `▼` 누른 채 공격 | `P` / `Esc` / `II` 버튼 |
| **모바일 터치** | 화면 좌측 `◀` `▶` 버튼 | 화면 우측 `JUMP` 버튼 | 화면 우측 `ATK` 버튼 | 화면 우측 `POGO` 버튼 (또는 `▼`+`ATK`) | 상단 우측 `II` 버튼 |
| **게임패드** | 좌 스틱 / D-Pad | `A` 버튼 | `X` / `R2` 버튼 | 공중에서 아래 입력 + 공격 | `Start` 버튼 |

> **포고 점프 팁:** 공중에서 가시(`^`), 몬스터, 보스, 화염구를 향해 아래로 베면 위로 튕겨 오르며 **공중 2단 점프 횟수도 다시 회복**됩니다!

---

## 2. 실행 방법

### 방법 A. `PixelBlade2D.rbxlx` 바로 열기 (가장 쉬움 · Rojo 불필요)
1. 프로젝트 루트의 `PixelBlade2D.rbxlx` 파일을 **Roblox Studio에서 바로 더블클릭(또는 File → Open from File)**으로 엽니다.
2. 모든 스크립트(10개)와 **실제 공개 CC0 도트 에셋 픽셀 데이터(`EmbeddedSheets`)**가 이미 내장되어 있으므로, 이미지 업로드 없이 **Play (F5)**를 누르는 즉시 진짜 16비트 도트 그래픽으로 실행됩니다!
   - *(참고: 나중에 Roblox 서버에 게임을 정식 Publish할 때는 Studio의 **Game Settings → Security → Allow Mesh / Image APIs**를 켜거나, 아래 3번처럼 PNG 5장을 업로드해 `rbxassetid`를 넣으면 됩니다.)*
3. 추후 `src/` 코드를 수정한 뒤 `.rbxlx`를 다시 묶고 싶을 때는 `python3 tools/build_rbxlx.py`를 실행하면 됩니다.

### 방법 B. Rojo로 실행하기 (Git/VS Code 연동 시 권장)
1. [Rojo](https://rojo.space/) CLI 및 Roblox Studio Rojo 플러그인을 설치합니다.
2. 프로젝트 루트에서 아래 명령을 실행합니다.
   ```bash
   rojo serve default.project.json
   ```
3. Roblox Studio에서 빈 Baseplate 프로젝트를 열고 Rojo 플러그인에서 **Connect**를 누릅니다.
4. DataStore 저장을 테스트하려면 Studio 상단 **Home → Game Settings → Security → Enable Studio Access to API Services**를 켜주세요 (꺼져 있어도 세션 임시 저장으로 오류 없이 작동합니다).
5. **Play (F5)**를 누르면 즉시 CC0 도트 그래픽 화면으로 시작합니다!

### 방법 C. Roblox Studio에 직접 붙여넣기
Rojo를 쓰지 않는 경우, Studio의 Explorer에 아래 구조로 스크립트를 생성해 복사해 넣으면 됩니다.
- `ReplicatedStorage/Shared` (`Folder`):
  - `Config` (`ModuleScript`) ← `src/shared/Config.luau`
  - `EmbeddedSheets` (`ModuleScript`) ← `src/shared/EmbeddedSheets.luau`
  - `SpriteManifest` (`ModuleScript`) ← `src/shared/SpriteManifest.luau`
  - `Stages` (`ModuleScript`) ← `src/shared/Stages.luau`
- `ServerScriptService/Server` (`Script`) ← `src/server/init.server.luau`
- `StarterPlayer/StarterPlayerScripts/Client` (`LocalScript`) ← `src/client/init.client.luau`
  - `Client` 하위에 `ModuleScript` 4개 추가:
    - `InputController` ← `src/client/InputController.luau`
    - `SpriteRenderer` ← `src/client/SpriteRenderer.luau`
    - `StageEngine` ← `src/client/StageEngine.luau`
    - `UIController` ← `src/client/UIController.luau`

---

## 3. 사용된 실제 공개 CC0 도트 에셋 & 정적 이미지 업로드 안내

네모 색깔 블록이나 자체 제작 임시 도트를 완전히 제거하고, 전 세계 인디 게임 개발에서 검증된 **100% CC0 1.0 (Public Domain, 상업적 이용 가능)** 오픈소스 도트 에셋 팩만 가져와 구성했습니다. (상세 출처: `assets/CREDITS_CC0.md`, 자동 다운로드/패킹 스크립트: `tools/fetch_cc0_assets.py`)

- **Brackeys' Platformer Bundle (CC0)**: 기사 캐릭터(`Camelot`), 초록·보라 슬라임(`DungeonSprites`), 계절별 지형·용암·발판·코인(`Four Seasons`)
- **0x72 DungeonTileset II (CC0)**: 3스테이지 보스(`Big Demon` 32×32), 유적 기둥, 하트 UI
- **Kenney Pixel Platformer & Tiny Dungeon (CC0)**: 체크포인트 깃발, 보스 아레나 철창문, 검/자물쇠 아이콘
- **Pixel Frog Pixel Adventure 1·2 & Tiny Swords (CC0)**: 금속 가시, 트램펄린 스프링, 박쥐, 골 트로피, 화염구, 폭발, 검기 이펙트, 먼지/스파크 파티클

### (선택) Roblox Creator Hub 정적 이미지 ID 연결
기본 상태(`"rbxassetid://0"`)에서도 `AssetService:CreateEditableImage`를 통해 위 CC0 도트가 즉시 렌더링됩니다. 정식 배포 시 정적 클라우드 텍스처로 전환하고 싶다면:
1. Roblox Creator Hub(또는 Studio의 Asset Manager → Images)에 아래 5개 CC0 스프라이트 시트 PNG를 업로드합니다.
   - `assets/spritesheets/tileset_16x16.png` (`128x64`, 16x16 그리드)
   - `assets/spritesheets/player_16x16.png` (`128x64`, 16x16 그리드, **오른쪽 방향 기준**)
   - `assets/spritesheets/enemies_16x16.png` (`128x64`, 16x16 그리드, **오른쪽 방향 기준**)
   - `assets/spritesheets/boss_32x32.png` (`128x64`, 32x32 그리드, **오른쪽 방향 기준**)
   - `assets/spritesheets/effects_ui_16x16.png` (`128x64`, 16x16 그리드)
2. 업로드된 각 이미지의 숫자 ID를 복사해 `src/shared/SpriteManifest.luau` 상단의 `SpriteManifest.Sheets`에 입력합니다.
   ```luau
   SpriteManifest.Sheets = {
       Tileset = "rbxassetid://1234567890",
       Player = "rbxassetid://1234567891",
       Enemies = "rbxassetid://1234567892",
       Boss = "rbxassetid://1234567893",
       EffectsUI = "rbxassetid://1234567894",
   }
   ```
3. **좌우 반전 처리:** 캐릭터·적·보스는 모두 오른쪽을 바라보는 도트 기준이며, 왼쪽 이동 시 `SpriteRenderer`가 `ImageRectOffset`/`ImageRectSize`로 자동 좌우 반전합니다.

### 스프라이트 시트 셀 배치표 (`128x64`)

- **`tileset_16x16.png` (8열 × 4행, 16×16)**
  - Row 0 (`y=0`): `(0,0) meadow_top`, `(16,0) meadow_fill`, `(32,0) ruin_top`, `(48,0) ruin_fill`, `(64,0) magma_top`, `(80,0) magma_fill`, `(96,0) brick_block`, `(112,0) arena_gate`
  - Row 1 (`y=16`): `(0,16) oneway_meadow`, `(16,16) oneway_cloud`, `(32,16) oneway_magma`, `(48,16) spike_up`, `(64,16) lava_top`, `(80,16) spring_idle`, `(96,16) spring_active`, `(112,16) heart_pickup`
  - Row 2 (`y=32`): `(0..48,32) coin_1..4`, `(64,32) flag_off`, `(80..96,32) flag_on_1..2`, `(112,32) portal_1`
  - Row 3 (`y=48`): `(0,48) portal_2`, `(16,48) deco_bush`, `(32,48) deco_pillar`, `(48,48) deco_crystal`

- **`player_16x16.png` (8열 × 4행, 16×16)**
  - Row 0 (`y=0`): `idle_1`, `idle_2`, `run_1`, `run_2`, `run_3`, `run_4`, `jump`, `fall`
  - Row 1 (`y=16`): `djump_1`, `djump_2`, `slash_f`, `slash_d`, `hurt`, `victory`

- **`enemies_16x16.png` (8열 × 4행, 16×16)**
  - Row 0 (`y=0`): `slime_1`, `slime_2`, `slime_hurt`, `bat_1`, `bat_2`, `bat_hurt`
  - Row 1 (`y=16`): `fireslime_1`, `fireslime_2`, `fireslime_hurt`, `fireball_1`, `fireball_2`

- **`boss_32x32.png` (4열 × 2행, 32×32)**
  - Row 0 (`y=0`): `(0,0) boss_idle_1`, `(32,0) boss_idle_2`, `(64,0) boss_charge`, `(96,0) boss_jump`
  - Row 1 (`y=32`): `(0,32) boss_slam`, `(32,32) boss_cast`, `(64,32) boss_hurt`, `(96,32) boss_defeat`

- **`effects_ui_16x16.png` (8열 × 4행, 16×16)**
  - Row 0 (`y=0`): `slash_arc_f1`, `slash_arc_f2`, `slash_arc_d1`, `slash_arc_d2`, `hit_spark_1`, `hit_spark_2`, `dust_1`, `dust_2`
  - Row 1 (`y=16`): `ui_heart_full`, `ui_heart_empty`, `ui_coin`, `ui_sword`, `ui_lock`, `ui_crown`

---

## 4. 스테이지 커스터마이징
`src/shared/Stages.luau`의 ASCII 문자열 지도를 수정해 자신만의 스테이지를 쉽게 만들 수 있습니다. (단, 한 스테이지 내 모든 행의 글자 수는 동일해야 합니다.)
- `.` 빈 공간 / `#` 지형 / `=` 벽돌 / `-` 일방통행 발판 / `^` 가시(포고 가능) / `~` 용암
- `S` 스프링 / `C` 코인 / `H` 하트 / `K` 체크포인트 / `P` 시작 / `G` 골 포탈
- `E` 슬라임 / `B` 박쥐 / `F` 화염 슬라임 / `M` 보스 / `|` 보스 아레나 문 / `d` 장식
