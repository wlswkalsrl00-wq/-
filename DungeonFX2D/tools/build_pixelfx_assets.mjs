#!/usr/bin/env node
/**
 * build_pixelfx_assets.mjs
 * patch-gg/pixelfx (MIT) 저장소에서 19종의 도트 VFX 이펙트를 스트레이트 알파(RGBA)로 렌더링하고
 * 활성 프레임 샘플링 + 타이트 바운딩 박스 크롭 후 /tmp/pixelfx_export/ 에 내보냅니다.
 */

import { existsSync, mkdirSync, writeFileSync } from "node:fs";
import { spawnSync } from "node:child_process";
import { pathToFileURL } from "node:url";
import { join } from "node:path";

const PIXELFX_DIR = "/tmp/pixelfx_src";
const EXPORT_DIR = "/tmp/pixelfx_export";

if (!existsSync(join(PIXELFX_DIR, "tools", "lib", "fxlib.mjs"))) {
  console.log("Cloning patch-gg/pixelfx into /tmp/pixelfx_src ...");
  const res = spawnSync("git", ["clone", "--depth", "1", "https://github.com/patch-gg/pixelfx.git", PIXELFX_DIR], {
    stdio: "inherit",
  });
  if (res.status !== 0) {
    throw new Error("Failed to clone patch-gg/pixelfx");
  }
}

const fxlibUrl = pathToFileURL(join(PIXELFX_DIR, "tools", "lib", "fxlib.mjs")).href;
const pngUrl = pathToFileURL(join(PIXELFX_DIR, "tools", "lib", "png.mjs")).href;
const { loadEffect, renderFrames } = await import(fxlibUrl);
const { encodePNG } = await import(pngUrl);

const EFFECTS = [
  { key: "slash_1", id: "melee/sword-slash", frames: 8, maxW: 48, maxH: 40, renderFps: 18 },
  { key: "slash_combo", id: "melee/double-slash", frames: 8, maxW: 52, maxH: 42, renderFps: 18 },
  { key: "spin_slash", id: "melee/spin-slash", frames: 8, maxW: 64, maxH: 42, renderFps: 18 },
  { key: "fireball", id: "fire/fireball", frames: 8, maxW: 40, maxH: 20, renderFps: 14 },
  { key: "flame_pillar", id: "fire/flame-pillar", frames: 10, maxW: 52, maxH: 68, renderFps: 12 },
  { key: "torch", id: "fire/torch", frames: 8, maxW: 24, maxH: 36, renderFps: 12 },
  { key: "frost_nova", id: "ice/frost-nova", frames: 10, maxW: 72, maxH: 48, renderFps: 12 },
  { key: "lightning_strike", id: "lightning/lightning-strike", frames: 10, maxW: 56, maxH: 72, renderFps: 14 },
  { key: "arcane_orb", id: "arcane/arcane-orb", frames: 8, maxW: 30, maxH: 30, renderFps: 12 },
  { key: "blink_out", id: "arcane/blink-out", frames: 8, maxW: 40, maxH: 34, renderFps: 16 },
  { key: "portal", id: "arcane/portal", frames: 10, maxW: 48, maxH: 40, renderFps: 12 },
  { key: "black_hole", id: "shadow/black-hole", frames: 10, maxW: 56, maxH: 44, renderFps: 12 },
  { key: "heal", id: "holy/heal-aoe", frames: 8, maxW: 52, maxH: 34, renderFps: 12 },
  { key: "hit_spark", id: "impacts/hit-spark", frames: 6, maxW: 32, maxH: 26, renderFps: 20 },
  { key: "crit_hit", id: "impacts/crit-hit", frames: 8, maxW: 48, maxH: 36, renderFps: 18 },
  { key: "ground_slam", id: "impacts/ground-slam", frames: 9, maxW: 68, maxH: 48, renderFps: 14 },
  { key: "spawn_portal", id: "spawn/spawn-portal", frames: 10, maxW: 52, maxH: 38, renderFps: 14 },
  { key: "poof", id: "spawn/poof", frames: 8, maxW: 34, maxH: 30, renderFps: 14 },
  { key: "collect_burst", id: "pickups/collect-burst", frames: 8, maxW: 32, maxH: 32, renderFps: 16 },
];

function countOpaque(rgba, w, h) {
  let c = 0;
  for (let i = 3; i < w * h * 4; i += 4) {
    if (rgba[i] > 10) c++;
  }
  return c;
}

function sampleIndices(activeCount, targetCount) {
  if (activeCount <= 1) return [0];
  const out = [];
  for (let i = 0; i < targetCount; i++) {
    const idx = Math.round((i * (activeCount - 1)) / Math.max(1, targetCount - 1));
    out.push(idx);
  }
  return out;
}

mkdirSync(EXPORT_DIR, { recursive: true });
const manifest = {};

for (const spec of EFFECTS) {
  const fx = await loadEffect(spec.id);
  const r = renderFrames(fx, { fps: spec.renderFps, actor: false });
  const isLoop = Boolean(fx.meta.loop);

  // Find active range (skip completely blank head/tail frames for one-shots)
  let firstActive = 0;
  let lastActive = r.frames.length - 1;
  if (!isLoop) {
    while (firstActive < lastActive && countOpaque(r.frames[firstActive].clear, r.w, r.h) <= 4) {
      firstActive++;
    }
    while (lastActive > firstActive && countOpaque(r.frames[lastActive].clear, r.w, r.h) <= 4) {
      lastActive--;
    }
  }
  const activeFrames = r.frames.slice(firstActive, lastActive + 1);
  const pickedLocal = sampleIndices(activeFrames.length, spec.frames);
  const sampled = pickedLocal.map((i) => activeFrames[i]);

  // Union bounding box across sampled frames (alpha > 10)
  let x0 = r.w;
  let y0 = r.h;
  let x1 = 0;
  let y1 = 0;
  for (const f of sampled) {
    const d = f.clear;
    for (let y = 0; y < r.h; y++) {
      for (let x = 0; x < r.w; x++) {
        if (d[(y * r.w + x) * 4 + 3] > 10) {
          if (x < x0) x0 = x;
          if (y < y0) y0 = y;
          if (x > x1) x1 = x;
          if (y > y1) y1 = y;
        }
      }
    }
  }

  if (x1 < x0 || y1 < y0) {
    x0 = 0;
    y0 = 0;
    x1 = r.w - 1;
    y1 = r.h - 1;
  }

  const bw = x1 - x0 + 1;
  const bh = y1 - y0 + 1;
  const originX = fx.meta.origin ? fx.meta.origin[0] : r.w / 2;
  const originY = fx.meta.origin ? fx.meta.origin[1] : r.h / 2;
  const pivotX = Math.max(0, Math.min(1, (originX - x0) / bw));
  const pivotY = Math.max(0, Math.min(1, (originY - y0) / bh));

  const fxDir = join(EXPORT_DIR, spec.key);
  mkdirSync(fxDir, { recursive: true });

  sampled.forEach((f, idx) => {
    const cropped = new Uint8ClampedArray(bw * bh * 4);
    for (let yy = 0; yy < bh; yy++) {
      const sy = y0 + yy;
      for (let xx = 0; xx < bw; xx++) {
        const sx = x0 + xx;
        const si = (sy * r.w + sx) * 4;
        const di = (yy * bw + xx) * 4;
        const a = f.clear[si + 3];
        if (a === 0) {
          cropped[di] = 0;
          cropped[di + 1] = 0;
          cropped[di + 2] = 0;
          cropped[di + 3] = 0;
        } else {
          cropped[di] = f.clear[si];
          cropped[di + 1] = f.clear[si + 1];
          cropped[di + 2] = f.clear[si + 2];
          cropped[di + 3] = a;
        }
      }
    }
    const pngBuf = encodePNG(bw, bh, cropped);
    writeFileSync(join(fxDir, `frame_${String(idx).padStart(2, "0")}.png`), pngBuf);
  });

  // Playback FPS matches active duration spread across sampled frames
  const activeDuration = Math.max(0.25, activeFrames.length / spec.renderFps);
  const playFps = Math.max(8, Math.min(24, Math.round(sampled.length / activeDuration)));

  manifest[spec.key] = {
    id: spec.id,
    frameCount: sampled.length,
    rawW: bw,
    rawH: bh,
    maxW: spec.maxW,
    maxH: spec.maxH,
    fps: playFps,
    loop: isLoop,
    pivotX,
    pivotY,
  };

  console.log(`[pixelfx] ${spec.key.padEnd(18)} <- ${spec.id.padEnd(26)} ${bw}x${bh} (${sampled.length}f @ ${playFps}fps, loop=${isLoop})`);
}

writeFileSync(join(EXPORT_DIR, "manifest.json"), JSON.stringify(manifest, null, 2));
console.log("Exported all 19 pixelfx animations to", EXPORT_DIR);
