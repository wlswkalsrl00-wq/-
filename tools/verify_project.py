#!/usr/bin/env python3
"""
verify_project.py
Rojo 구조, Stages.luau 맵 무결성, SpriteManifest 키 참조 무결성,
생성된 PNG 규격 및 Luau 블록 구조 검증 스크립트
"""

import json
import re
import sys
from pathlib import Path
from PIL import Image

ROOT = Path(__file__).resolve().parent.parent


def check_rojo() -> list[str]:
    errors = []
    proj_path = ROOT / "default.project.json"
    if not proj_path.exists():
        return ["Missing default.project.json"]
    data = json.loads(proj_path.read_text(encoding="utf-8"))
    tree = data.get("tree", {})
    expected_paths = [
        tree.get("ReplicatedStorage", {}).get("Shared", {}).get("$path"),
        tree.get("ServerScriptService", {}).get("Server", {}).get("$path"),
        tree.get("StarterPlayer", {}).get("StarterPlayerScripts", {}).get("Client", {}).get("$path"),
    ]
    for p in expected_paths:
        if not p or not (ROOT / p).is_dir():
            errors.append(f"Invalid Rojo $path: {p}")
    return errors


def check_pngs() -> list[str]:
    errors = []
    expected = [
        "tileset_16x16.png",
        "player_16x16.png",
        "enemies_16x16.png",
        "boss_32x32.png",
        "effects_ui_16x16.png",
    ]
    for fname in expected:
        p = ROOT / "assets" / "spritesheets" / fname
        if not p.exists():
            errors.append(f"Missing PNG sprite sheet: {p}")
            continue
        with Image.open(p) as im:
            if im.size != (128, 64) or im.mode != "RGBA":
                errors.append(f"Unexpected PNG format for {fname}: {im.size} {im.mode}")
    return errors


def check_stages() -> list[str]:
    errors = []
    stages_text = (ROOT / "src" / "shared" / "Stages.luau").read_text(encoding="utf-8")
    blocks = re.findall(r"rows\s*=\s*\{(.*?)\}", stages_text, re.S)
    if len(blocks) != 3:
        errors.append(f"Expected 3 stages in Stages.luau, found {len(blocks)}")
        return errors

    valid_chars = set(".#=-^~SCHKGEBFM|dP")
    for idx, block in enumerate(blocks, 1):
        rows = re.findall(r'"([^"]+)"', block)
        if not rows:
            errors.append(f"Stage {idx} has no rows")
            continue
        width = len(rows[0])
        for r_idx, row in enumerate(rows):
            if len(row) != width:
                errors.append(f"Stage {idx} row {r_idx + 1} width {len(row)} != {width}")
            bad = set(row) - valid_chars
            if bad:
                errors.append(f"Stage {idx} row {r_idx + 1} has unknown chars: {bad}")
        joined = "".join(rows)
        if joined.count("P") != 1:
            errors.append(f"Stage {idx} must have exactly 1 spawn 'P', got {joined.count('P')}")
        if joined.count("G") != 1:
            errors.append(f"Stage {idx} must have exactly 1 goal 'G', got {joined.count('G')}")
        if idx == 3:
            if joined.count("M") != 1:
                errors.append(f"Stage 3 must have exactly 1 boss 'M', got {joined.count('M')}")
            if joined.count("|") < 1:
                errors.append("Stage 3 must have boss gate '|'")
    return errors


def check_sprite_keys() -> list[str]:
    errors = []
    manifest_text = (ROOT / "src" / "shared" / "SpriteManifest.luau").read_text(encoding="utf-8")
    defined_keys = set(re.findall(r"^\s*([a-z0-9_]+)\s*=\s*makeEntry\(", manifest_text, re.M))

    # Static sprite string literals passed to SpriteRenderer.createSprite / setSprite or theme definitions
    files_to_scan = [
        ROOT / "src" / "shared" / "Stages.luau",
        ROOT / "src" / "client" / "StageEngine.luau",
        ROOT / "src" / "client" / "UIController.luau",
    ]
    for fpath in files_to_scan:
        txt = fpath.read_text(encoding="utf-8")
        # Match createSprite(..., "key") or setSprite(..., "key") or Tile = "key"
        refs = re.findall(r'(?:createSprite|setSprite)\([^,]+,\s*"([a-z0-9_]+)"', txt)
        refs += re.findall(r'(?:topTile|fillTile|onewayTile|decoTile)\s*=\s*"([a-z0-9_]+)"', txt)
        for key in refs:
            if key not in defined_keys:
                errors.append(f"Undefined sprite key '{key}' referenced in {fpath.name}")

    # Dynamic keys generated in StageEngine
    for i in range(1, 5):
        for prefix in ("coin_", "player_run_"):
            if f"{prefix}{i}" not in defined_keys:
                errors.append(f"Missing dynamic key '{prefix}{i}' in SpriteManifest.luau")
    for k in ("hit_spark_1", "hit_spark_2", "dust_1", "dust_2", "slash_arc_f1", "slash_arc_f2", "slash_arc_d1", "slash_arc_d2"):
        if k not in defined_keys:
            errors.append(f"Missing effect key '{k}' in SpriteManifest.luau")
    return errors


def check_luau_sanity() -> list[str]:
    errors = []
    for fpath in sorted((ROOT / "src").rglob("*.luau")):
        txt = fpath.read_text(encoding="utf-8")
        # Check parentheses and curly braces outside strings/comments
        cleaned = re.sub(r"--.*", "", txt)
        cleaned = re.sub(r'"[^"\n]*"', '""', cleaned)
        for op, cl in (("(", ")"), ("{", "}")):
            if cleaned.count(op) != cleaned.count(cl):
                errors.append(f"Unbalanced {op}{cl} in {fpath.relative_to(ROOT)}: {cleaned.count(op)} vs {cleaned.count(cl)}")
    return errors


def main() -> int:
    checks = [
        ("Rojo Config", check_rojo),
        ("PNG Spritesheets", check_pngs),
        ("Stage Tilemaps", check_stages),
        ("SpriteManifest References", check_sprite_keys),
        ("Luau Delimiter Sanity", check_luau_sanity),
    ]
    all_errors: list[str] = []
    for name, fn in checks:
        errs = fn()
        if errs:
            print(f"[FAIL] {name}:")
            for e in errs:
                print(f"  - {e}")
            all_errors.extend(errs)
        else:
            print(f"[PASS] {name}")

    return 1 if all_errors else 0


if __name__ == "__main__":
    sys.exit(main())
