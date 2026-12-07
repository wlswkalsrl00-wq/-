#!/usr/bin/env python3
"""
verify_dungeonfx.py
DungeonFX2D의 Rojo 구조, PNG 아틀라스와 EmbeddedSheets RLE 바이트 일치,
SpriteManifest / Animations 키 참조 무결성, 3개 층 던전 BFS 연결성,
Luau 구문 균형 및 DungeonFX2D.rbxlx XML 무결성을 검증합니다.
"""

import base64
import json
import re
import sys
import xml.etree.ElementTree as ET
from collections import deque
from pathlib import Path
from PIL import Image

ROOT = Path(__file__).resolve().parent.parent


def check_rojo() -> list[str]:
    errs = []
    p = ROOT / "default.project.json"
    if not p.exists():
        return ["Missing default.project.json"]
    data = json.loads(p.read_text(encoding="utf-8"))
    tree = data.get("tree", {})
    for path in (
        tree.get("ReplicatedStorage", {}).get("Shared", {}).get("$path"),
        tree.get("ServerScriptService", {}).get("Server", {}).get("$path"),
        tree.get("StarterPlayer", {}).get("StarterPlayerScripts", {}).get("Client", {}).get("$path"),
    ):
        if not path or not (ROOT / path).is_dir():
            errs.append(f"Invalid Rojo $path: {path}")
    return errs


def check_atlases_and_rle() -> list[str]:
    errs = []
    sheet_files = {
        "DungeonCC0": ("dungeon_cc0.png", (256, 256)),
        "PixelFX1": ("pixelfx_sheet1.png", (512, 512)),
        "PixelFX2": ("pixelfx_sheet2.png", (512, 512)),
    }
    embed_txt = (ROOT / "src" / "shared" / "EmbeddedSheets.luau").read_text(encoding="utf-8")

    for sheet_key, (fname, expected_size) in sheet_files.items():
        img_path = ROOT / "assets" / "spritesheets" / fname
        if not img_path.exists():
            errs.append(f"Missing spritesheet: {img_path}")
            continue
        im = Image.open(img_path).convert("RGBA")
        if im.size != expected_size:
            errs.append(f"{fname} size {im.size} != {expected_size}")
            continue

        m = re.search(rf'{sheet_key}\s*=\s*\{{\s*width\s*=\s*(\d+),\s*height\s*=\s*(\d+),\s*rleBase64\s*=\s*"([^"]+)"', embed_txt)
        if not m:
            errs.append(f"Missing {sheet_key} in EmbeddedSheets.luau")
            continue
        w, h, b64 = int(m.group(1)), int(m.group(2)), m.group(3)
        if (w, h) != expected_size:
            errs.append(f"EmbeddedSheets {sheet_key} size {(w, h)} != {expected_size}")
            continue
        rle = base64.b64decode(b64)
        out = bytearray()
        idx = 0
        while idx + 4 < len(rle):
            cnt = rle[idx] + 1
            rgba = rle[idx + 1 : idx + 5]
            idx += 5
            out.extend(rgba * cnt)
        if bytes(out) != im.tobytes():
            errs.append(f"RLE byte mismatch for {sheet_key} ({len(out)} vs {len(im.tobytes())})")
    return errs


def check_manifest_refs() -> list[str]:
    errs = []
    man_txt = (ROOT / "src" / "shared" / "SpriteManifest.luau").read_text(encoding="utf-8")
    defined_sprites = set(re.findall(r'^\s*([a-z0-9_]+)\s*=\s*\{\s*sheet\s*=', man_txt, re.M))
    defined_anims = set(re.findall(r'^\s*([a-z0-9_]+)\s*=\s*\{\s*$', man_txt, re.M))

    # Check static sprite calls across client + shared
    for fpath in [
        ROOT / "src" / "client" / "DungeonEngine.luau",
        ROOT / "src" / "client" / "UIController.luau",
        ROOT / "src" / "shared" / "Dungeons.luau",
    ]:
        txt = fpath.read_text(encoding="utf-8")
        for key in re.findall(r'(?:createSprite|setSprite)\([^,]+,\s*"([a-z0-9_]+)"\s*[,)]', txt):
            if key not in defined_sprites:
                errs.append(f"Undefined sprite '{key}' in {fpath.name}")
        for key in re.findall(r'icon\s*=\s*"([a-z0-9_]+)"', txt):
            if key not in defined_sprites:
                errs.append(f"Undefined relic icon '{key}' in {fpath.name}")

    # Verify dynamic sprite families exist in SpriteManifest
    dynamic_families = [
        ("coin_", 4), ("floor_", 8), ("spike_", 4), ("chest_", 3),
        ("fountain_blue_", 3), ("fountain_red_", 3), ("hero_idle_", 4), ("hero_run_", 4),
    ]
    for prefix, count in dynamic_families:
        for i in range(1, count + 1):
            if f"{prefix}{i}" not in defined_sprites:
                errs.append(f"Missing dynamic sprite '{prefix}{i}'")

    # Check pixelfx animations referenced in DungeonEngine
    eng_txt = (ROOT / "src" / "client" / "DungeonEngine.luau").read_text(encoding="utf-8")
    for anim in re.findall(r'(?:spawnOneShot|spawnLoop)\(\s*"([a-z0-9_]+)"', eng_txt):
        if anim not in defined_anims:
            errs.append(f"Undefined pixelfx anim '{anim}' in DungeonEngine.luau")

    # Check enemy sprites exist for all enemies in Config.luau
    cfg_txt = (ROOT / "src" / "shared" / "Config.luau").read_text(encoding="utf-8")
    en_block = re.search(r'Config\.ENEMIES\s*=\s*\{(.*?)\n\}', cfg_txt, re.S)
    if en_block:
        for ek in re.findall(r'^\s*([a-z]+)\s*=\s*\{', en_block.group(1), re.M):
            for st in ("idle", "run"):
                for fr in range(1, 5):
                    k = f"{ek}_{st}_{fr}"
                    if k not in defined_sprites:
                        errs.append(f"Missing enemy sprite '{k}'")
    return errs


def check_dungeons() -> list[str]:
    errs = []
    txt = (ROOT / "src" / "shared" / "Dungeons.luau").read_text(encoding="utf-8")
    floors = re.split(r'\n\t\{\n\t\tid\s*=\s*\d,', txt)[1:]
    if len(floors) != 3:
        return [f"Expected 3 dungeon floors, found {len(floors)}"]
    valid_chars = set(" #.|^BTHG") | {"P"}
    for idx, fb in enumerate(floors, 1):
        rows_m = re.search(r'rows\s*=\s*\{(.*?)\}', fb, re.S)
        rows = re.findall(r'"([^"]+)"', rows_m.group(1))
        lens = set(len(r) for r in rows)
        if len(lens) != 1:
            errs.append(f"Floor {idx} uneven row lengths: {lens}")
            continue
        h, w = len(rows), len(rows[0])
        p_pos = g_pos = None
        for r, row in enumerate(rows, 1):
            bad = set(row) - valid_chars
            if bad:
                errs.append(f"Floor {idx} row {r} unknown tiles: {bad}")
            for c, ch in enumerate(row, 1):
                if ch == "P": p_pos = (c, r)
                if ch == "G": g_pos = (c, r)
        if not p_pos or not g_pos:
            errs.append(f"Floor {idx} missing P or G")
            continue
        walkable = set(".P|^HGTB")
        vis = {p_pos}
        q = deque([p_pos])
        while q:
            c, r = q.popleft()
            for dc, dr in ((1, 0), (-1, 0), (0, 1), (0, -1)):
                nc, nr = c + dc, r + dr
                if 1 <= nc <= w and 1 <= nr <= h and (nc, nr) not in vis and rows[nr - 1][nc - 1] in walkable:
                    vis.add((nc, nr))
                    q.append((nc, nr))
        if g_pos not in vis:
            errs.append(f"Floor {idx} goal G unreachable from P")
    return errs


def check_luau_and_rbxlx() -> list[str]:
    errs = []
    for fpath in sorted((ROOT / "src").rglob("*.luau")):
        txt = fpath.read_text(encoding="utf-8")
        cleaned = re.sub(r'--.*', '', txt)
        cleaned = re.sub(r'"[^"\n]*"', '""', cleaned)
        for op, cl in (("(", ")"), ("{", "}")):
            if cleaned.count(op) != cleaned.count(cl):
                errs.append(f"Unbalanced {op}{cl} in {fpath.name}: {cleaned.count(op)} vs {cleaned.count(cl)}")

    rbxlx = ROOT / "DungeonFX2D.rbxlx"
    if not rbxlx.exists():
        errs.append("Missing DungeonFX2D.rbxlx")
    else:
        tree = ET.parse(rbxlx)
        scripts = tree.getroot().findall(".//Item[@class='Script']") + tree.getroot().findall(".//Item[@class='LocalScript']") + tree.getroot().findall(".//Item[@class='ModuleScript']")
        if len(scripts) != 11:
            errs.append(f"Expected 11 scripts in DungeonFX2D.rbxlx, found {len(scripts)}")
    return errs


def main() -> int:
    checks = [
        ("Rojo Config", check_rojo),
        ("Atlases & Embedded RLE", check_atlases_and_rle),
        ("SpriteManifest & PixelFX Refs", check_manifest_refs),
        ("Dungeon Maps & BFS", check_dungeons),
        ("Luau Delimiters & RBXLX XML", check_luau_and_rbxlx),
    ]
    failed = False
    for label, fn in checks:
        errs = fn()
        if errs:
            failed = True
            print(f"[FAIL] {label}:")
            for e in errs:
                print(f"  - {e}")
        else:
            print(f"[PASS] {label}")
    return 1 if failed else 0


if __name__ == "__main__":
    sys.exit(main())
