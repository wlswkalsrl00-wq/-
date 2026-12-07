# DungeonFX 2D — 탑다운 던전 액션 RPG (`patch-gg/pixelfx` + `0x72` CC0)

GitHub의 **`patch-gg/pixelfx`** (MIT) 프로시저럴 도트 VFX 19종과 **`0x72` DungeonTileset II / Kenney** (CC0 1.0) 도트 캐릭터·몬스터·던전 타일셋을 결합해 만든 **로블록스 순수 2D 탑다운 핵앤슬래시 던전 RPG**입니다.

---

## 1. 바로 실행하기 (`DungeonFX2D.rbxlx`)

1. [DungeonFX2D.rbxlx](DungeonFX2D.rbxlx) 파일을 **Roblox Studio에서 더블클릭**(또는 **File → Open from File**)으로 엽니다.
2. 11개의 Luau 스크립트와 `pixelfx` + `0x72` 아틀라스 픽셀 데이터(`EmbeddedSheets`)가 이미 내장되어 있으므로, 별도 설정 없이 바로 **Play (F5)**를 누르면 즉시 도트 그래픽으로 플레이됩니다!
3. Rojo 연동을 원하시면 `DungeonFX2D/` 폴더에서 `rojo serve default.project.json`으로 연결할 수 있습니다.
4. *(정식 배포 시)* Studio의 **Game Settings → Security**에서:
   - **Enable Studio Access to API Services** (DataStore 저장용)
   - **Allow Mesh / Image APIs** (EditableImage 아틀라스 사용 시, 또는 아래 `assets/spritesheets/*.png` 3장을 Creator Hub에 업로드해 `SpriteManifest.luau`에 `rbxassetid://` 입력)

---

## 2. 조작 방법 & 스킬

| 동작 | PC | 모바일 터치 | 게임패드 |
| :--- | :--- | :--- | :--- |
| **8방향 이동** | `W` `A` `S` `D` / 방향키 | 좌측 가상 조이스틱 | 좌 스틱 / D-Pad |
| **조준 & 3연타 검 콤보** | 마우스 조준 + 좌클릭 또는 `J` / `Z` | 우측 `ATK` 버튼 | `X` / `R2` |
| **블링크 대시 (무적 회피)** | `Space` / `LeftShift` / `K` | 우측 `DASH` 버튼 | `A` / `L1` |
| **Q — 회전 검기 (`SpinSlash`)** | `Q` (MP 15) | 하단 스킬바 탭 | `Y` |
| **E — 화염구 (`Fireball`)** | `E` (MP 20) | 하단 스킬바 탭 | `B` |
| **R — 빙결 폭발 (`FrostNova`)** | `R` (MP 28) | 하단 스킬바 탭 | `R1` |
| **F — 천벌 낙뢰 (`ThunderStrike`)** | `F` (MP 42) | 하단 스킬바 탭 | `L2` |
| **레벨업 유물 선택** | 마우스 클릭 또는 `1` `2` `3` | 카드 탭 | — |
| **일시 정지** | `P` / `Esc` / 상단 `II` | 상단 `II` | `Start` |

---

## 3. 적용된 `patch-gg/pixelfx` 19종 이펙트
- **전투/검기**: `melee/sword-slash`, `melee/double-slash`, `melee/spin-slash`
- **마법 스킬**: `fire/fireball` → `fire/flame-pillar`, `ice/frost-nova`, `lightning/lightning-strike`, `arcane/blink-out`
- **보스/던전 환경**: `shadow/black-hole`, `impacts/ground-slam`, `arcane/arcane-orb`, `fire/torch`, `arcane/portal`, `spawn/spawn-portal`, `holy/heal-aoe`
- **타격/드랍**: `impacts/hit-spark`, `impacts/crit-hit`, `spawn/poof`, `pickups/collect-burst`

> 상세 라이선스 및 에셋 재생성 스크립트는 [assets/CREDITS.md](assets/CREDITS.md), [tools/build_pixelfx_assets.mjs](tools/build_pixelfx_assets.mjs), [tools/pack_atlases.py](tools/pack_atlases.py)를 참고하세요.
