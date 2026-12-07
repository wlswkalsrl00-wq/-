#!/usr/bin/env python3
"""
pack_atlases.py
1) 0x72 DungeonTileset II + Kenney CC0 원본에서 캐릭터/몬스터/보스/던전 타일을 픽셀 무손실로 추출해
   DungeonFX2D/assets/spritesheets/dungeon_cc0.png (256x256) 생성
2) /tmp/pixelfx_export/ 의 19종 pixelfx 애니메이션 프레임을 크롭/다운샘플링(선명한 최댓값 박스 샘플러)해
   pixelfx_sheet1.png (512x512), pixelfx_sheet2.png (512x512) 생성
3) DungeonFX2D/src/shared/SpriteManifest.luau, EmbeddedSheets.luau, DungeonFX2D/assets/CREDITS.md 자동 생성
"""

import base64
import json
import urllib.request
from pathlib import Path
from PIL import Image

ROOT = Path(__file__).resolve().parent.parent
WORKSPACE_ROOT = ROOT.parent
RAW_CC0_DIR = WORKSPACE_ROOT / "assets" / "raw_cc0"
PIXELFX_EXPORT_DIR = Path("/tmp/pixelfx_export")

OUT_SHEETS_DIR = ROOT / "assets" / "spritesheets"
OUT_MANIFEST = ROOT / "src" / "shared" / "SpriteManifest.luau"
OUT_EMBED = ROOT / "src" / "shared" / "EmbeddedSheets.luau"
OUT_CREDITS = ROOT / "assets" / "CREDITS.md"

CC0_URLS = {
    "0x72_dungeon.png": "https://raw.githubusercontent.com/lungdart/cowardly_crawler/master/asset/0x72_DungeonTilesetII_v1.3.png",
    "kenney_tiny_dungeon.png": "https://raw.githubusercontent.com/camd67/mazer/main/tilemap_packed.png",
    "kenney_pixel_platformer.png": "https://raw.githubusercontent.com/balmeidaa/dino_platformer/master/Map/tilemap_packed.png",
}


def load_cc0() -> dict[str, Image.Image]:
    RAW_CC0_DIR.mkdir(parents=True, exist_ok=True)
    imgs: dict[str, Image.Image] = {}
    for fname, url in CC0_URLS.items():
        path = RAW_CC0_DIR / fname
        if not path.exists():
            print(f"Downloading {fname} ...")
            urllib.request.urlretrieve(url, path)
        imgs[fname] = Image.open(path).convert("RGBA")
    return imgs


def clear_transparent_rgb(im: Image.Image) -> Image.Image:
    out = im.copy()
    px = out.load()
    for y in range(out.height):
        for x in range(out.width):
            if px[x, y][3] == 0:
                px[x, y] = (0, 0, 0, 0)
    return out


def fit_square(src: Image.Image, size: int = 16) -> Image.Image:
    bb = src.getbbox()
    if not bb:
        return Image.new("RGBA", (size, size), (0, 0, 0, 0))
    c = src.crop(bb)
    w, h = c.size
    scale = min(size / w, size / h, 1.0)
    nw = max(1, int(round(w * scale)))
    nh = max(1, int(round(h * scale)))
    if (nw, nh) != (w, h):
        c = c.resize((nw, nh), Image.NEAREST)
    out = Image.new("RGBA", (size, size), (0, 0, 0, 0))
    out.paste(c, ((size - nw) // 2, (size - nh) // 2), c)
    return out


def crisp_downsample(src: Image.Image, tw: int, th: int) -> Image.Image:
    """
    픽셀 아트/VFX의 1px 불꽃·번개·윤곽선이 흐려지거나 사라지지 않도록
    각 타깃 셀의 소스 영역에서 alpha * (0.4 + 0.6 * maxRGB/255) 점수가 가장 높은 픽셀을 선택합니다.
    """
    sw, sh = src.size
    if (sw, sh) == (tw, th):
        return src
    spx = src.load()
    out = Image.new("RGBA", (tw, th), (0, 0, 0, 0))
    opx = out.load()

    for ty in range(th):
        sy0 = int(ty * sh / th)
        sy1 = max(sy0 + 1, int((ty + 1) * sh / th))
        sy1 = min(sh, sy1)
        for tx in range(tw):
            sx0 = int(tx * sw / tw)
            sx1 = max(sx0 + 1, int((tx + 1) * sw / tw))
            sx1 = min(sw, sx1)

            best_score = -1.0
            best_rgba = (0, 0, 0, 0)
            for sy in range(sy0, sy1):
                for sx in range(sx0, sx1):
                    r, g, b, a = spx[sx, sy]
                    if a <= 10:
                        continue
                    score = a * (0.4 + 0.6 * max(r, g, b) / 255.0)
                    if score > best_score:
                        best_score = score
                        best_rgba = (r, g, b, a)
            if best_score > 0:
                opx[tx, ty] = best_rgba
    return out


class AtlasPacker:
    def __init__(self, width: int, height: int, padding: int = 2):
        self.width = width
        self.height = height
        self.padding = padding
        self.img = Image.new("RGBA", (width, height), (0, 0, 0, 0))
        self.x = padding
        self.y = padding
        self.row_h = 0

    def can_place_all(self, sizes: list[tuple[int, int]]) -> bool:
        x, y, row_h = self.x, self.y, self.row_h
        for w, h in sizes:
            if x + w + self.padding > self.width:
                x = self.padding
                y += row_h + self.padding
                row_h = 0
            if y + h + self.padding > self.height:
                return False
            x += w + self.padding
            row_h = max(row_h, h)
        return True

    def try_place(self, sub: Image.Image) -> tuple[int, int, int, int] | None:
        w, h = sub.size
        if self.x + w + self.padding > self.width:
            self.x = self.padding
            self.y += self.row_h + self.padding
            self.row_h = 0
        if self.y + h + self.padding > self.height:
            return None
        px, py = self.x, self.y
        self.img.paste(sub, (px, py))
        self.x += w + self.padding
        self.row_h = max(self.row_h, h)
        return (px, py, w, h)


def build_dungeon_cc0(raw: dict[str, Image.Image]) -> tuple[Image.Image, dict[str, dict]]:
    d72 = raw["0x72_dungeon.png"]
    ktd = raw["kenney_tiny_dungeon.png"]
    kpp = raw["kenney_pixel_platformer.png"]

    packer = AtlasPacker(256, 256, padding=1)
    sprites: dict[str, dict] = {}

    def add(name: str, sub: Image.Image):
        rect = packer.try_place(clear_transparent_rgb(sub))
        if rect is None:
            raise RuntimeError(f"dungeon_cc0 atlas overflow when adding {name}")
        x, y, w, h = rect
        sprites[name] = {"sheet": "DungeonCC0", "x": x, "y": y, "w": w, "h": h}

    # Floors (8 variations + ladder)
    floor_coords = [
        (16, 64), (32, 64), (48, 64),
        (16, 80), (32, 80), (48, 80),
        (16, 96), (32, 96),
    ]
    for i, (fx, fy) in enumerate(floor_coords, 1):
        add(f"floor_{i}", d72.crop((fx, fy, fx + 16, fy + 16)))
    add("floor_ladder", d72.crop((48, 96, 64, 112)))

    # Walls & Props
    add("wall_top", d72.crop((32, 0, 48, 16)))
    add("wall_mid", d72.crop((32, 16, 48, 32)))
    add("wall_banner_red", d72.crop((16, 32, 32, 48)))
    add("wall_banner_blue", d72.crop((32, 32, 48, 48)))
    add("wall_banner_green", d72.crop((16, 48, 32, 64)))
    for i in range(3):
        add(f"fountain_red_{i+1}", d72.crop((64 + i * 16, 32, 80 + i * 16, 48)))
        add(f"fountain_blue_{i+1}", d72.crop((64 + i * 16, 64, 80 + i * 16, 80)))
    add("column_top", d72.crop((80, 80, 96, 96)))
    add("column_mid", d72.crop((80, 96, 96, 112)))
    add("skull", d72.crop((288, 320, 304, 336)))
    add("crate", d72.crop((288, 298, 304, 320)))

    # Iron Portcullis Gate from Kenney Tiny Dungeon (5,3 -> x=80, y=48)
    gate = ktd.crop((80, 48, 96, 64)).copy()
    gpx = gate.load()
    bg_col = gpx[0, 0]
    for y in range(16):
        for x in range(16):
            if gpx[x, y] == bg_col:
                gpx[x, y] = (0, 0, 0, 0)
    add("gate_closed", gate)

    # Spikes (4 frames: retracted, half, warning, full)
    for i in range(4):
        add(f"spike_{i+1}", d72.crop((16 + i * 16, 176, 32 + i * 16, 192)))

    # Treasure chest (3 frames: closed, half, open)
    for i in range(3):
        add(f"chest_{i+1}", d72.crop((304 + i * 16, 304, 320 + i * 16, 320)))

    # Hero: 0x72 knight_m (16x28) + sword (10x21)
    for i in range(4):
        add(f"hero_idle_{i+1}", d72.crop((128 + i * 16, 100, 144 + i * 16, 128)))
        add(f"hero_run_{i+1}", d72.crop((192 + i * 16, 100, 208 + i * 16, 128)))
    add("hero_hit", d72.crop((256, 100, 272, 128)))
    add("hero_sword", d72.crop((339, 26, 349, 47)))

    # Monsters
    monster_defs = [
        ("goblin", 32, 16),
        ("imp", 48, 16),
        ("skelet", 80, 16),
        ("shaman", 236, 20),
        ("chort", 328, 24),
    ]
    for m_name, my, mh in monster_defs:
        for i in range(4):
            add(f"{m_name}_idle_{i+1}", d72.crop((368 + i * 16, my, 384 + i * 16, my + mh)))
            add(f"{m_name}_run_{i+1}", d72.crop((432 + i * 16, my, 448 + i * 16, my + mh)))

    # Bosses: Ogre (32x32) & Big Demon (32x36)
    for i in range(4):
        add(f"ogre_idle_{i+1}", d72.crop((16 + i * 32, 320, 48 + i * 32, 352)))
        add(f"ogre_run_{i+1}", d72.crop((144 + i * 32, 320, 176 + i * 32, 352)))
        add(f"demon_idle_{i+1}", d72.crop((16 + i * 32, 364, 48 + i * 32, 400)))
        add(f"demon_run_{i+1}", d72.crop((144 + i * 32, 364, 176 + i * 32, 400)))

    # Drops & UI Icons
    add("ui_heart_full", d72.crop((288, 256, 304, 272)))
    add("ui_heart_half", d72.crop((304, 256, 320, 272)))
    add("ui_heart_empty", d72.crop((320, 256, 336, 272)))
    add("potion_hp", d72.crop((288, 224, 304, 240)))
    add("potion_mp", d72.crop((304, 224, 320, 240)))
    add("potion_gold", d72.crop((336, 224, 352, 240)))
    for i in range(4):
        add(f"coin_{i+1}", d72.crop((288 + i * 8, 272, 296 + i * 8, 280)))
    add("icon_sword", ktd.crop((160, 128, 176, 144)))
    add("icon_lock", fit_square(kpp.crop((8 * 18, 1 * 18, 9 * 18, 2 * 18)), 16))
    add("icon_staff", fit_square(d72.crop((324, 145, 332, 175)), 16))

    print(f"Packed {len(sprites)} CC0 sprites into dungeon_cc0.png (used y up to {packer.y + packer.row_h}px)")
    return clear_transparent_rgb(packer.img), sprites


def build_pixelfx_sheets() -> tuple[dict[str, Image.Image], dict[str, dict]]:
    manifest = json.loads((PIXELFX_EXPORT_DIR / "manifest.json").read_text(encoding="utf-8"))

    # Sort tallest animations first for clean shelf packing across 2 512x512 atlases
    items = []
    for key, info in manifest.items():
        rw, rh = info["rawW"], info["rawH"]
        mw, mh = info["maxW"], info["maxH"]
        scale = min(mw / rw, mh / rh, 1.0)
        tw = max(4, int(round(rw * scale)))
        th = max(4, int(round(rh * scale)))
        items.append((th, key, info, tw, th))
    items.sort(key=lambda t: (-t[0], t[1]))

    packers = [
        ("PixelFX1", AtlasPacker(512, 512, padding=2)),
        ("PixelFX2", AtlasPacker(512, 512, padding=2)),
    ]

    anims: dict[str, dict] = {}
    for _, key, info, tw, th in items:
        fx_dir = PIXELFX_EXPORT_DIR / key
        frames_img = []
        for idx in range(info["frameCount"]):
            raw_im = Image.open(fx_dir / f"frame_{idx:02d}.png").convert("RGBA")
            frames_img.append(clear_transparent_rgb(crisp_downsample(raw_im, tw, th)))

        placed_sheet = None
        placed_rects = None
        sizes = [fim.size for fim in frames_img]
        for sheet_name, packer in packers:
            if packer.can_place_all(sizes):
                rects = []
                for fim in frames_img:
                    r = packer.try_place(fim)
                    assert r is not None
                    rects.append(r)
                placed_sheet = sheet_name
                placed_rects = rects
                break

        if placed_sheet is None or placed_rects is None:
            raise RuntimeError(f"PixelFX atlases overflowed while placing {key} ({len(frames_img)}x {tw}x{th})")

        anims[key] = {
            "sheet": placed_sheet,
            "frames": [{"x": r[0], "y": r[1], "w": r[2], "h": r[3]} for r in placed_rects],
            "fps": info["fps"],
            "loop": info["loop"],
            "pivotX": round(info["pivotX"], 4),
            "pivotY": round(info["pivotY"], 4),
            "w": tw,
            "h": th,
        }
        print(f"  [atlas] {key.padEnd(18) if hasattr(key, 'padEnd') else key:<18} -> {placed_sheet} ({tw}x{th} x{len(placed_rects)})")

    sheets = {name: clear_transparent_rgb(p.img) for name, p in packers}
    return sheets, anims


def rle_encode_rgba(im: Image.Image) -> str:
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


def write_sprite_manifest(sprites: dict[str, dict], anims: dict[str, dict]) -> None:
    lines = [
        "--!strict",
        "-- SpriteManifest.luau",
        "-- tools/pack_atlases.py에 의해 자동 생성됨.",
        "-- patch-gg/pixelfx (MIT) + 0x72 DungeonTileset II (CC0) + Kenney (CC0) 아틀라스 좌표 매니페스트.",
        "",
        "local SpriteManifest = {}",
        "",
        "SpriteManifest.Sheets = {",
        '\tDungeonCC0 = "rbxassetid://0", -- assets/spritesheets/dungeon_cc0.png (256x256)',
        '\tPixelFX1 = "rbxassetid://0",   -- assets/spritesheets/pixelfx_sheet1.png (512x512)',
        '\tPixelFX2 = "rbxassetid://0",   -- assets/spritesheets/pixelfx_sheet2.png (512x512)',
        "}",
        "",
        "export type SpriteEntry = {",
        "\tsheet: string,",
        "\tx: number,",
        "\ty: number,",
        "\tw: number,",
        "\th: number,",
        "}",
        "",
        "export type AnimFrame = {",
        "\tx: number,",
        "\ty: number,",
        "\tw: number,",
        "\th: number,",
        "}",
        "",
        "export type AnimEntry = {",
        "\tsheet: string,",
        "\tfps: number,",
        "\tloop: boolean,",
        "\tpivotX: number,",
        "\tpivotY: number,",
        "\tw: number,",
        "\th: number,",
        "\tframes: { AnimFrame },",
        "}",
        "",
        "SpriteManifest.Sprites = {",
    ]
    for k in sorted(sprites.keys()):
        s = sprites[k]
        lines.append(f'\t{k} = {{ sheet = "{s["sheet"]}", x = {s["x"]}, y = {s["y"]}, w = {s["w"]}, h = {s["h"]} }},')
    lines.append("} :: { [string]: SpriteEntry }")
    lines.append("")
    lines.append("SpriteManifest.Animations = {")
    for k in sorted(anims.keys()):
        a = anims[k]
        loop_str = "true" if a["loop"] else "false"
        lines.append(f"\t{k} = {{")
        lines.append(f'\t\tsheet = "{a["sheet"]}",')
        lines.append(f'\t\tfps = {a["fps"]},')
        lines.append(f"\t\tloop = {loop_str},")
        lines.append(f'\t\tpivotX = {a["pivotX"]},')
        lines.append(f'\t\tpivotY = {a["pivotY"]},')
        lines.append(f'\t\tw = {a["w"]},')
        lines.append(f'\t\th = {a["h"]},')
        lines.append("\t\tframes = {")
        for f in a["frames"]:
            lines.append(f'\t\t\t{{ x = {f["x"]}, y = {f["y"]}, w = {f["w"]}, h = {f["h"]} }},')
        lines.append("\t\t},")
        lines.append("\t},")
    lines.extend([
        "} :: { [string]: AnimEntry }",
        "",
        "function SpriteManifest.hasUploadedSheet(sheetName: string): boolean",
        "\tlocal id = SpriteManifest.Sheets[sheetName]",
        '\treturn type(id) == "string" and id ~= "" and id ~= "rbxassetid://0"',
        "end",
        "",
        "return SpriteManifest",
        "",
    ])
    OUT_MANIFEST.parent.mkdir(parents=True, exist_ok=True)
    OUT_MANIFEST.write_text("\n".join(lines), encoding="utf-8")
    print(f"Wrote {OUT_MANIFEST}")


def write_embedded_sheets(all_sheets: dict[str, Image.Image]) -> None:
    lines = [
        "--!strict",
        "-- EmbeddedSheets.luau",
        "-- patch-gg/pixelfx (MIT) + 0x72 DungeonTileset II (CC0) + Kenney (CC0) 아틀라스 픽셀 데이터",
        "-- tools/pack_atlases.py에 의해 자동 생성됨",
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
    for key, im in all_sheets.items():
        b64 = rle_encode_rgba(im)
        lines.append(f"\t{key} = {{")
        lines.append(f"\t\twidth = {im.width},")
        lines.append(f"\t\theight = {im.height},")
        lines.append(f'\t\trleBase64 = "{b64}",')
        lines.append("\t},")
    lines.extend([
        "} :: { [string]: EmbeddedSheetData }",
        "",
        'local B64_CHARS = "ABCDEFGHIJKLMNOPQRSTUVWXYZabcdefghijklmnopqrstuvwxyz0123456789+/"',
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
        '\tif string.sub(b64, b64Len, b64Len) == "=" then pad += 1 end',
        '\tif string.sub(b64, b64Len - 1, b64Len - 1) == "=" then pad += 1 end',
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
    OUT_EMBED.write_text("\n".join(lines), encoding="utf-8")
    print(f"Wrote {OUT_EMBED} ({OUT_EMBED.stat().st_size} bytes)")


def write_credits() -> None:
    text = """# DungeonFX 2D — 에셋 출처 및 라이선스 (MIT & CC0)

이 게임의 모든 그래픽은 직접 그린 임시 도형 없이 아래의 검증된 오픈소스 GitHub/CC0 에셋으로만 구성되었습니다.

## 1. Visual Effects (VFX) — `patch-gg/pixelfx` (MIT License)
- Repository: https://github.com/patch-gg/pixelfx
- Copyright (c) 2026 Patch
- Copyright (c) 2026 Hugo Duprez (Sprite Fusion open-source pixel art VFX, https://www.spritefusion.com/pixel-art-vfx, MIT License)
- Hollow Crown skill timing inspiration (Copyright (c) 2026 rehan-remade, MIT License)
- 사용된 19종 이펙트:
  `melee/sword-slash`, `melee/double-slash`, `melee/spin-slash`, `fire/fireball`, `fire/flame-pillar`, `fire/torch`, `ice/frost-nova`, `lightning/lightning-strike`, `arcane/arcane-orb`, `arcane/blink-out`, `arcane/portal`, `shadow/black-hole`, `holy/heal`, `impacts/hit-spark`, `impacts/crit-hit`, `impacts/ground-slam`, `spawn/spawn-portal`, `spawn/poof`, `pickups/collect-burst`

## 2. Characters, Monsters, Bosses & Dungeon Tileset — CC0 1.0 Public Domain
- **0x72 — 16x16 DungeonTileset II**: https://0x72.itch.io/dungeontileset-ii (CC0 1.0)
  - 던전 바닥/벽/배너/분수/기둥/가시/상자/상자크레이트, 영웅(`knight_m`) & 보석검, 몬스터(`goblin`, `imp`, `skelet`, `orc_shaman`, `chort`), 미니보스(`ogre`), 최종보스(`big_demon`), 하트/물약/코인
- **Kenney — Tiny Dungeon & Pixel Platformer**: https://kenney.nl/ (CC0 1.0)
  - 방 입구 철창 게이트, UI 검/자물쇠 아이콘
"""
    OUT_CREDITS.parent.mkdir(parents=True, exist_ok=True)
    OUT_CREDITS.write_text(text, encoding="utf-8")
    print(f"Wrote {OUT_CREDITS}")


def main() -> None:
    raw = load_cc0()
    cc0_img, sprites = build_dungeon_cc0(raw)
    pfx_sheets, anims = build_pixelfx_sheets()

    all_sheets = {
        "DungeonCC0": cc0_img,
        "PixelFX1": pfx_sheets["PixelFX1"],
        "PixelFX2": pfx_sheets["PixelFX2"],
    }

    OUT_SHEETS_DIR.mkdir(parents=True, exist_ok=True)
    cc0_img.save(OUT_SHEETS_DIR / "dungeon_cc0.png", "PNG")
    pfx_sheets["PixelFX1"].save(OUT_SHEETS_DIR / "pixelfx_sheet1.png", "PNG")
    pfx_sheets["PixelFX2"].save(OUT_SHEETS_DIR / "pixelfx_sheet2.png", "PNG")

    write_sprite_manifest(sprites, anims)
    write_embedded_sheets(all_sheets)
    write_credits()


if __name__ == "__main__":
    main()
