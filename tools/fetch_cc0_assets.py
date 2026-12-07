#!/usr/bin/env python3
"""
fetch_cc0_assets.py
직접 그린 도트나 네모 블록 없이, 검증된 공개 CC0(Public Domain) 오픈소스 도트 에셋 팩을 다운로드하여
1) assets/spritesheets/*.png (Roblox Creator Hub 업로드용 스프라이트 시트 5종)
2) src/shared/EmbeddedSheets.luau (Roblox EditableImage용 원본 RGBA 픽셀 데이터 모듈)
3) assets/CREDITS_CC0.md (출처 및 CC0 라이선스 명시)
를 자동으로 구성합니다.

사용된 CC0 원본 에셋 출처:
- Brackeys Platformer Bundle (CC0 1.0) — analogStudios_ (Camelot Knight, Dungeon Slimes, Platforms, Coin) & RottingPixels (Four Seasons World Tileset)
- 0x72 16x16 DungeonTileset II (CC0 1.0) — Big Demon Boss, Dungeon Column, Heart Icons
- Kenney Pixel Platformer & Tiny Dungeon (CC0 1.0) — Checkpoint Flags, Portcullis Gate, Sword & Lock Icons
- Pixel Frog Pixel Adventure 1 & 2, Tiny Swords (CC0 1.0) — Spikes, Trampoline, Bat, End Trophy, Fire, Explosion, Sword Slash Arcs, Dust/Spark Particles
"""

import base64
import urllib.request
from pathlib import Path
from PIL import Image

ROOT = Path(__file__).resolve().parent.parent
CACHE_DIR = ROOT / "assets" / "raw_cc0"
OUT_SHEET_DIR = ROOT / "assets" / "spritesheets"
OUT_EMBED_LUAU = ROOT / "src" / "shared" / "EmbeddedSheets.luau"
OUT_CREDITS = ROOT / "assets" / "CREDITS_CC0.md"

SOURCES = {
    # Brackeys Platformer Bundle (CC0)
    "brackeys_world_tileset.png": "https://raw.githubusercontent.com/fredsoe-io/jumpy-boi/main/sprites/world_tileset.png",
    "brackeys_platforms.png": "https://raw.githubusercontent.com/fredsoe-io/jumpy-boi/main/sprites/platforms.png",
    "brackeys_coin.png": "https://raw.githubusercontent.com/fredsoe-io/jumpy-boi/main/sprites/coin.png",
    "brackeys_knight.png": "https://raw.githubusercontent.com/fredsoe-io/jumpy-boi/main/sprites/knight.png",
    "brackeys_slime_green.png": "https://raw.githubusercontent.com/fredsoe-io/jumpy-boi/main/sprites/slime_green.png",
    "brackeys_slime_purple.png": "https://raw.githubusercontent.com/fredsoe-io/jumpy-boi/main/sprites/slime_purple.png",
    # 0x72 DungeonTileset II (CC0)
    "0x72_dungeon.png": "https://raw.githubusercontent.com/lungdart/cowardly_crawler/master/asset/0x72_DungeonTilesetII_v1.3.png",
    # Kenney Tiny Dungeon & Pixel Platformer (CC0)
    "kenney_tiny_dungeon.png": "https://raw.githubusercontent.com/camd67/mazer/main/tilemap_packed.png",
    "kenney_pixel_platformer.png": "https://raw.githubusercontent.com/balmeidaa/dino_platformer/master/Map/tilemap_packed.png",
    # Pixel Frog Pixel Adventure 1 & 2 & Tiny Swords (CC0)
    "pf_spikes.png": "https://raw.githubusercontent.com/JonathanGoveira/pixel_adventure_pixel_frog_godot4/main/assets/Pixel%20Adventure%201/Traps/Spikes/Idle.png",
    "pf_tramp_idle.png": "https://raw.githubusercontent.com/JonathanGoveira/pixel_adventure_pixel_frog_godot4/main/assets/Pixel%20Adventure%201/Traps/Trampoline/Idle.png",
    "pf_tramp_jump.png": "https://raw.githubusercontent.com/JonathanGoveira/pixel_adventure_pixel_frog_godot4/main/assets/Pixel%20Adventure%201/Traps/Trampoline/Jump%20(28x28).png",
    "pf_end.png": "https://raw.githubusercontent.com/JonathanGoveira/pixel_adventure_pixel_frog_godot4/main/assets/Pixel%20Adventure%201/Items/Checkpoints/End/End%20(Pressed)%20(64x64).png",
    "pf_bat_fly.png": "https://raw.githubusercontent.com/dunkerbunker/PixelAdventureProject/master/Art/Pixel%20Adventure%202/Enemies/Bat/Flying%20(46x30).png",
    "pf_bat_hit.png": "https://raw.githubusercontent.com/dunkerbunker/PixelAdventureProject/master/Art/Pixel%20Adventure%202/Enemies/Bat/Hit%20(46x30).png",
    "pf_collected.png": "https://raw.githubusercontent.com/JonathanGoveira/pixel_adventure_pixel_frog_godot4/main/assets/Pixel%20Adventure%201/Items/Fruits/Collected.png",
    "pf_dust.png": "https://raw.githubusercontent.com/JonathanGoveira/pixel_adventure_pixel_frog_godot4/main/assets/Pixel%20Adventure%201/Other/Dust%20Particle.png",
    "ts_warrior.png": "https://raw.githubusercontent.com/noejunior299/tiny-swords/main/addons/Tiny%20Swords/Factions/Knights/Troops/Warrior/Blue/Warrior_Blue.png",
    "ts_fire.png": "https://raw.githubusercontent.com/noejunior299/tiny-swords/main/addons/Tiny%20Swords/Effects/Fire/Fire.png",
    "ts_explosion.png": "https://raw.githubusercontent.com/noejunior299/tiny-swords/main/addons/Tiny%20Swords/Effects/Explosion/Explosions.png",
}


def download_sources() -> dict[str, Image.Image]:
    CACHE_DIR.mkdir(parents=True, exist_ok=True)
    loaded: dict[str, Image.Image] = {}
    for fname, url in SOURCES.items():
        dest = CACHE_DIR / fname
        if not dest.exists():
            print(f"Downloading CC0 asset: {fname} ...")
            urllib.request.urlretrieve(url, dest)
        loaded[fname] = Image.open(dest).convert("RGBA")
    return loaded


def crop_cell(im: Image.Image, cx: int, cy: int, step: int = 16) -> Image.Image:
    return im.crop((cx * step, cy * step, (cx + 1) * step, (cy + 1) * step))


def fit_into_cell(src: Image.Image, cw: int = 16, ch: int = 16, align_bottom: bool = False) -> Image.Image:
    bb = src.getbbox()
    if not bb:
        return Image.new("RGBA", (cw, ch), (0, 0, 0, 0))
    cropped = src.crop(bb)
    w, h = cropped.size
    scale = min(cw / w, ch / h, 1.0)
    nw = max(1, int(round(w * scale)))
    nh = max(1, int(round(h * scale)))
    if (nw, nh) != (w, h):
        cropped = cropped.resize((nw, nh), Image.NEAREST)
    out = Image.new("RGBA", (cw, ch), (0, 0, 0, 0))
    ox = (cw - nw) // 2
    oy = (ch - nh) if align_bottom else (ch - nh) // 2
    out.paste(cropped, (ox, oy), cropped)
    return out


def clear_transparent_background(cell: Image.Image) -> Image.Image:
    """Clears RGB values on alpha==0 pixels to prevent texture edge bleeding."""
    out = cell.copy()
    px = out.load()
    for y in range(out.height):
        for x in range(out.width):
            r, g, b, a = px[x, y]
            if a == 0:
                px[x, y] = (0, 0, 0, 0)
    return out


def pack_sheets(raw: dict[str, Image.Image]) -> dict[str, Image.Image]:
    wt = raw["brackeys_world_tileset.png"]
    plat = raw["brackeys_platforms.png"]
    coin = raw["brackeys_coin.png"]
    knight = raw["brackeys_knight.png"]
    slime_g = raw["brackeys_slime_green.png"]
    slime_p = raw["brackeys_slime_purple.png"]
    d72 = raw["0x72_dungeon.png"]
    ktd = raw["kenney_tiny_dungeon.png"]
    kpp = raw["kenney_pixel_platformer.png"]
    pf_spikes = raw["pf_spikes.png"]
    pf_tramp_idle = raw["pf_tramp_idle.png"]
    pf_tramp_jump = raw["pf_tramp_jump.png"]
    pf_end = raw["pf_end.png"]
    pf_bat_fly = raw["pf_bat_fly.png"]
    pf_bat_hit = raw["pf_bat_hit.png"]
    pf_col = raw["pf_collected.png"]
    pf_dust = raw["pf_dust.png"]
    ts_warrior = raw["ts_warrior.png"]
    ts_fire = raw["ts_fire.png"]
    ts_exp = raw["ts_explosion.png"]

    # 1. TILESET (128x64)
    tileset = Image.new("RGBA", (128, 64), (0, 0, 0, 0))
    tileset.paste(crop_cell(wt, 0, 0), (0, 0))    # meadow_top
    tileset.paste(crop_cell(wt, 0, 1), (16, 0))   # meadow_fill
    tileset.paste(crop_cell(wt, 6, 0), (32, 0))   # ruin_top
    tileset.paste(crop_cell(wt, 6, 1), (48, 0))   # ruin_fill
    tileset.paste(crop_cell(wt, 4, 0), (64, 0))   # magma_top
    tileset.paste(crop_cell(wt, 5, 1), (80, 0))   # magma_fill
    tileset.paste(crop_cell(wt, 7, 3), (96, 0))   # brick_block (Brackeys crate)
    # Kenney Tiny Dungeon portcullis gate (5,3) with transparent exterior corners
    gate_cell = crop_cell(ktd, 5, 3).copy()
    gpx = gate_cell.load()
    bg_brown = gpx[0, 0]
    for y in range(16):
        for x in range(16):
            if gpx[x, y] == bg_brown:
                gpx[x, y] = (0, 0, 0, 0)
    tileset.paste(gate_cell, (112, 0))            # arena_gate

    tileset.paste(crop_cell(plat, 1, 0), (0, 16))   # oneway_meadow
    tileset.paste(crop_cell(plat, 1, 3), (16, 16))  # oneway_cloud
    tileset.paste(crop_cell(plat, 1, 2), (32, 16))  # oneway_magma
    tileset.paste(pf_spikes, (48, 16))              # spike_up (Pixel Frog CC0)
    # Lava surface tile from Brackeys world_tileset (5,13) + (4,14)
    lava_cell = Image.new("RGBA", (16, 16), (0, 0, 0, 0))
    lava_body = crop_cell(wt, 4, 14)
    lava_wave = crop_cell(wt, 5, 13)
    lava_cell.paste(lava_body.crop((0, 0, 16, 10)), (0, 6))
    lava_cell.paste(lava_wave, (0, -6), lava_wave)
    tileset.paste(lava_cell, (64, 16))              # lava_top
    tileset.paste(fit_into_cell(pf_tramp_idle, 16, 16, align_bottom=True), (80, 16))
    tileset.paste(fit_into_cell(pf_tramp_jump.crop((28 * 2, 0, 28 * 3, 28)), 16, 16, align_bottom=True), (96, 16))
    tileset.paste(d72.crop((288, 256, 304, 272)), (112, 16))  # heart_pickup (0x72)

    tileset.paste(crop_cell(coin, 0, 0), (0, 32))   # coin_1
    tileset.paste(crop_cell(coin, 1, 0), (16, 32))  # coin_2
    tileset.paste(crop_cell(coin, 3, 0), (32, 32))  # coin_3
    tileset.paste(crop_cell(coin, 5, 0), (48, 32))  # coin_4
    tileset.paste(fit_into_cell(crop_cell(kpp, 11, 6, 18), 16, 16, align_bottom=True), (64, 32))  # flag_off
    tileset.paste(fit_into_cell(crop_cell(kpp, 11, 5, 18), 16, 16, align_bottom=True), (80, 32))  # flag_on_1
    tileset.paste(fit_into_cell(crop_cell(kpp, 12, 5, 18), 16, 16, align_bottom=True), (96, 32))  # flag_on_2
    tileset.paste(fit_into_cell(pf_end.crop((0, 0, 64, 64)), 16, 16, align_bottom=True), (112, 32))  # portal_1

    tileset.paste(fit_into_cell(pf_end.crop((64 * 3, 0, 64 * 4, 64)), 16, 16, align_bottom=True), (0, 48))  # portal_2
    tileset.paste(crop_cell(wt, 1, 6), (16, 48))          # deco_bush
    tileset.paste(d72.crop((80, 96, 96, 112)), (32, 48))  # deco_pillar
    tileset.paste(crop_cell(wt, 7, 5), (48, 48))          # deco_crystal

    # 2. PLAYER (128x64) - Brackeys Camelot Knight (CC0)
    def crop_knight(cx: int, cy: int, dy: int = 0) -> Image.Image:
        cell = knight.crop((cx * 32, cy * 32, (cx + 1) * 32, (cy + 1) * 32))
        return cell.crop((8, 12 + dy, 24, 28 + dy))

    player = Image.new("RGBA", (128, 64), (0, 0, 0, 0))
    player.paste(crop_knight(0, 0), (0, 0))          # player_idle_1
    player.paste(crop_knight(2, 0), (16, 0))         # player_idle_2
    player.paste(crop_knight(0, 2), (32, 0))         # player_run_1
    player.paste(crop_knight(2, 2), (48, 0))         # player_run_2
    player.paste(crop_knight(4, 2), (64, 0))         # player_run_3
    player.paste(crop_knight(6, 2), (80, 0))         # player_run_4
    player.paste(crop_knight(2, 2), (96, 0))         # player_jump
    player.paste(crop_knight(5, 2), (112, 0))        # player_fall
    player.paste(crop_knight(3, 5, dy=2), (0, 16))   # player_djump_1 (roll)
    player.paste(crop_knight(4, 5, dy=2), (16, 16))  # player_djump_2 (roll)
    player.paste(crop_knight(1, 5), (32, 16))        # player_slash_f
    player.paste(crop_knight(2, 5), (48, 16))        # player_slash_d
    player.paste(crop_knight(2, 6), (64, 16))        # player_hurt
    player.paste(crop_knight(0, 0), (80, 16))        # player_victory

    # 3. ENEMIES (128x64) - Brackeys Slimes, Pixel Frog Bat, Tiny Swords Fire
    def crop_slime(im_s: Image.Image, cx: int, cy: int) -> Image.Image:
        cell = im_s.crop((cx * 24, cy * 24, (cx + 1) * 24, (cy + 1) * 24))
        return cell.crop((4, 8, 20, 24))

    enemies = Image.new("RGBA", (128, 64), (0, 0, 0, 0))
    enemies.paste(crop_slime(slime_g, 0, 1), (0, 0))   # slime_1
    enemies.paste(crop_slime(slime_g, 2, 1), (16, 0))  # slime_2
    enemies.paste(crop_slime(slime_g, 2, 2), (32, 0))  # slime_hurt
    # Bat frames 0 and 1 (wide wing-up & wing-mid frames for clean silhouette at 16x16)
    enemies.paste(fit_into_cell(pf_bat_fly.crop((0, 0, 46, 30)), 16, 16), (48, 0))      # bat_1
    enemies.paste(fit_into_cell(pf_bat_fly.crop((46, 0, 92, 30)), 16, 16), (64, 0))     # bat_2
    enemies.paste(fit_into_cell(pf_bat_hit.crop((0, 0, 46, 30)), 16, 16), (80, 0))      # bat_hurt
    enemies.paste(crop_slime(slime_p, 0, 1), (0, 16))   # fireslime_1
    enemies.paste(crop_slime(slime_p, 2, 1), (16, 16))  # fireslime_2
    enemies.paste(crop_slime(slime_p, 2, 2), (32, 16))  # fireslime_hurt
    enemies.paste(fit_into_cell(ts_fire.crop((0, 0, 128, 128)), 16, 16), (48, 16))      # fireball_1
    enemies.paste(fit_into_cell(ts_fire.crop((256, 0, 384, 128)), 16, 16), (64, 16))    # fireball_2

    # 4. BOSS (128x64, 32x32 cells) - 0x72 Big Demon (CC0) + Tiny Swords Explosion
    boss = Image.new("RGBA", (128, 64), (0, 0, 0, 0))
    boss.paste(d72.crop((16 + 0 * 32, 368, 16 + 1 * 32, 400)), (0, 0))   # boss_idle_1
    boss.paste(d72.crop((16 + 1 * 32, 368, 16 + 2 * 32, 400)), (32, 0))  # boss_idle_2
    boss.paste(d72.crop((16 + 3 * 32, 368, 16 + 4 * 32, 400)), (64, 0))  # boss_charge
    boss.paste(d72.crop((16 + 5 * 32, 366, 16 + 6 * 32, 398)), (96, 0))  # boss_jump
    boss.paste(d72.crop((16 + 7 * 32, 368, 16 + 8 * 32, 400)), (0, 32))  # boss_slam
    boss.paste(d72.crop((16 + 2 * 32, 368, 16 + 3 * 32, 400)), (32, 32)) # boss_cast
    boss.paste(d72.crop((16 + 6 * 32, 368, 16 + 7 * 32, 400)), (64, 32)) # boss_hurt
    boss.paste(fit_into_cell(ts_exp.crop((192 * 4, 0, 192 * 5, 192)), 32, 32), (96, 32))  # boss_defeat

    # 5. EFFECTS & UI (128x64, 16x16 cells)
    effects = Image.new("RGBA", (128, 64), (0, 0, 0, 0))

    def extract_ts_arc(cx: int, cy: int, min_x: int = 0, min_y: int = 0) -> Image.Image:
        cell = ts_warrior.crop((cx * 192, cy * 192, (cx + 1) * 192, (cy + 1) * 192))
        out = Image.new("RGBA", cell.size, (0, 0, 0, 0))
        pin = cell.load()
        pout = out.load()
        slash_colors = {
            (213, 181, 131, 255),
            (255, 255, 255, 255),
            (237, 230, 172, 255),
            (239, 225, 171, 255),
        }
        for y in range(min_y, cell.height):
            for x in range(min_x, cell.width):
                if pin[x, y] in slash_colors:
                    pout[x, y] = pin[x, y]
        return fit_into_cell(out, 16, 16)

    effects.paste(extract_ts_arc(3, 2, min_x=114), (0, 0))   # slash_arc_f1
    effects.paste(extract_ts_arc(4, 2, min_x=114), (16, 0))  # slash_arc_f2
    effects.paste(extract_ts_arc(3, 4, min_y=118), (32, 0))  # slash_arc_d1
    effects.paste(extract_ts_arc(4, 4, min_y=118), (48, 0))  # slash_arc_d2
    effects.paste(fit_into_cell(pf_col.crop((32, 0, 64, 32)), 16, 16), (64, 0))    # hit_spark_1
    effects.paste(fit_into_cell(pf_col.crop((96, 0, 128, 32)), 16, 16), (80, 0))   # hit_spark_2
    effects.paste(pf_dust, (96, 0))                                                 # dust_1
    effects.paste(fit_into_cell(pf_col.crop((128, 0, 160, 32)), 16, 16), (112, 0)) # dust_2

    effects.paste(d72.crop((288, 256, 304, 272)), (0, 16))   # ui_heart_full
    effects.paste(d72.crop((320, 256, 336, 272)), (16, 16))  # ui_heart_empty
    effects.paste(crop_cell(coin, 0, 0), (32, 16))           # ui_coin
    effects.paste(crop_cell(ktd, 10, 8), (48, 16))           # ui_sword
    effects.paste(fit_into_cell(crop_cell(kpp, 8, 1, 18), 16, 16), (64, 16))        # ui_lock
    effects.paste(fit_into_cell(pf_end.crop((0, 0, 64, 64)), 16, 16), (80, 16))     # ui_crown

    return {
        "Tileset": clear_transparent_background(tileset),
        "Player": clear_transparent_background(player),
        "Enemies": clear_transparent_background(enemies),
        "Boss": clear_transparent_background(boss),
        "EffectsUI": clear_transparent_background(effects),
    }


def rle_encode_rgba(im: Image.Image) -> str:
    """
    RGBA 픽셀 데이터를 런-렝스(Run-Length) 압축 후 Base64 문자열로 직렬화합니다.
    포맷: [count_minus_1 (1 byte, 0..255 => 1..256 pixels), R, G, B, A (4 bytes)] 반복
    (완전 투명 픽셀은 R=G=B=A=0으로 통일되어 초고속 디코딩 및 작은 용량을 보장)
    """
    raw_bytes = im.tobytes()
    n_pixels = len(raw_bytes) // 4
    out = bytearray()
    i = 0
    while i < n_pixels:
        p = raw_bytes[i * 4 : (i + 1) * 4]
        run = 1
        while run < 256 and (i + run) < n_pixels and raw_bytes[(i + run) * 4 : (i + run + 1) * 4] == p:
            run += 1
        out.append(run - 1)
        out.extend(p)
        i += run
    return base64.b64encode(bytes(out)).decode("ascii")


def write_embedded_luau(sheets: dict[str, Image.Image]) -> None:
    lines = [
        "--!strict",
        "-- EmbeddedSheets.luau",
        "-- 공개 CC0 오픈소스 도트 에셋(Brackeys, 0x72, Kenney, Pixel Frog) 원본 PNG 픽셀 데이터",
        "-- tools/fetch_cc0_assets.py에 의해 자동 생성됨 (직접 그린 도트나 임시 네모 블록 없음)",
        "",
        "local EmbeddedSheets = {}",
        "",
        "export type EmbeddedSheetData = {",
        "\twidth: number,",
        "\theight: number,",
        "\trleBase64: string,",
        "}",
        "",
        "EmbeddedSheets.Data = {",
    ]

    for key, im in sheets.items():
        b64 = rle_encode_rgba(im)
        lines.append(f"\t{key} = {{")
        lines.append(f"\t\twidth = {im.width},")
        lines.append(f"\t\theight = {im.height},")
        # 100자 단위로 줄바꿈 없이 깔끔한 단일 문자열로 저장
        lines.append(f'\t\trleBase64 = "{b64}",')
        lines.append("\t},")

    lines.extend([
        "} :: { [string]: EmbeddedSheetData }",
        "",
        "local B64_CHARS = \"ABCDEFGHIJKLMNOPQRSTUVWXYZabcdefghijklmnopqrstuvwxyz0123456789+/\"",
        "local B64_LOOKUP: { [number]: number } = {}",
        "for i = 1, #B64_CHARS do",
        "\tB64_LOOKUP[string.byte(B64_CHARS, i)] = i - 1",
        "end",
        "",
        "function EmbeddedSheets.decodeRGBA(sheetName: string): (buffer?, number, number)",
        "\tlocal entry = EmbeddedSheets.Data[sheetName]",
        "\tif not entry then",
        "\t\treturn nil, 0, 0",
        "\tend",
        "",
        "\tlocal b64 = entry.rleBase64",
        "\tlocal b64Len = #b64",
        "\tlocal pad = 0",
        "\tif string.sub(b64, b64Len, b64Len) == \"=\" then pad += 1 end",
        "\tif string.sub(b64, b64Len - 1, b64Len - 1) == \"=\" then pad += 1 end",
        "\tlocal rawLen = math.floor((b64Len * 3) / 4) - pad",
        "\tlocal rleBuf = buffer.create(rawLen)",
        "",
        "\tlocal outIdx = 0",
        "\tfor i = 1, b64Len, 4 do",
        "\t\tlocal c1 = B64_LOOKUP[string.byte(b64, i)] or 0",
        "\t\tlocal c2 = B64_LOOKUP[string.byte(b64, i + 1)] or 0",
        "\t\tlocal c3 = B64_LOOKUP[string.byte(b64, i + 2)] or 0",
        "\t\tlocal c4 = B64_LOOKUP[string.byte(b64, i + 3)] or 0",
        "\t\tlocal n = bit32.bor(bit32.lshift(c1, 18), bit32.lshift(c2, 12), bit32.lshift(c3, 6), c4)",
        "\t\tbuffer.writeu8(rleBuf, outIdx, bit32.band(bit32.rshift(n, 16), 0xFF))",
        "\t\toutIdx += 1",
        "\t\tif outIdx < rawLen then",
        "\t\t\tbuffer.writeu8(rleBuf, outIdx, bit32.band(bit32.rshift(n, 8), 0xFF))",
        "\t\t\toutIdx += 1",
        "\t\tend",
        "\t\tif outIdx < rawLen then",
        "\t\t\tbuffer.writeu8(rleBuf, outIdx, bit32.band(n, 0xFF))",
        "\t\t\toutIdx += 1",
        "\t\tend",
        "\tend",
        "",
        "\tlocal totalBytes = entry.width * entry.height * 4",
        "\tlocal pixelBuf = buffer.create(totalBytes)",
        "\tlocal pOffset = 0",
        "\tlocal rIdx = 0",
        "\twhile rIdx + 4 < rawLen and pOffset < totalBytes do",
        "\t\tlocal count = buffer.readu8(rleBuf, rIdx) + 1",
        "\t\tlocal rgba = buffer.readu32(rleBuf, rIdx + 1)",
        "\t\trIdx += 5",
        "\t\tfor _ = 1, count do",
        "\t\t\tif pOffset >= totalBytes then break end",
        "\t\t\tbuffer.writeu32(pixelBuf, pOffset, rgba)",
        "\t\t\tpOffset += 4",
        "\t\tend",
        "\tend",
        "",
        "\treturn pixelBuf, entry.width, entry.height",
        "end",
        "",
        "return EmbeddedSheets",
        "",
    ])
    OUT_EMBED_LUAU.write_text("\n".join(lines), encoding="utf-8")
    print(f"Wrote {OUT_EMBED_LUAU} ({OUT_EMBED_LUAU.stat().st_size} bytes)")


def write_credits() -> None:
    text = """# CC0 Pixel Art Assets & Credits

이 프로젝트의 모든 도트 그래픽은 임시 도형이나 AI 자체 드로잉 없이 **100% 공개 CC0 1.0 Universal (Public Domain)** 게임 에셋 팩에서 가져왔습니다. 상업적/비상업적 용도 모두 무료로 자유롭게 사용할 수 있습니다.

1. **Brackeys' Platformer Bundle (CC0 1.0)**
   - Knight (`Camelot` by analogStudios_)
   - Green & Purple Slimes (`DungeonSprites` by analogStudios_)
   - One-Way Platforms & Animated Coin (`Four Seasons Platformer Sprites` by analogStudios_)
   - Grass / Ruins / Magma Terrain, Lava, Crates, Flowers & Mushrooms (`Four Seasons Platformer Tileset` by RottingPixels)

2. **0x72 — 16x16 DungeonTileset II (CC0 1.0)**
   - Stage 3 Boss (`Big Demon` 32x32 sprites), Stone Pillar, Full/Empty Heart Icons
   - Source: https://0x72.itch.io/dungeontileset-ii

3. **Kenney — Pixel Platformer & Tiny Dungeon (CC0 1.0)**
   - Checkpoint Flags, Boss Arena Iron Gate, Sword & Lock UI Icons
   - Source: https://kenney.nl/assets/pixel-platformer , https://kenney.nl/assets/tiny-dungeon

4. **Pixel Frog — Pixel Adventure 1 & 2, Tiny Swords (CC0 1.0)**
   - Metal Spikes, Trampoline/Spring, Flying Bat, End Trophy, Fireballs, Explosion, Sword Slash Arcs, Dust & Spark Particles
   - Source: https://pixelfrog-assets.itch.io/
"""
    OUT_CREDITS.write_text(text, encoding="utf-8")
    print(f"Wrote {OUT_CREDITS}")


def main() -> None:
    raw = download_sources()
    sheets = pack_sheets(raw)

    OUT_SHEET_DIR.mkdir(parents=True, exist_ok=True)
    file_map = {
        "Tileset": "tileset_16x16.png",
        "Player": "player_16x16.png",
        "Enemies": "enemies_16x16.png",
        "Boss": "boss_32x32.png",
        "EffectsUI": "effects_ui_16x16.png",
    }
    for key, fname in file_map.items():
        out_path = OUT_SHEET_DIR / fname
        sheets[key].save(out_path, "PNG")
        print(f"Saved CC0 sheet {out_path} ({sheets[key].size})")

    write_embedded_luau(sheets)
    write_credits()


if __name__ == "__main__":
    main()
