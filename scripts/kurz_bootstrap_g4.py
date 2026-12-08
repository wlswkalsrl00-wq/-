import argparse
import importlib
import importlib.metadata as md
import os
import shutil
import subprocess
import time
import urllib.request

os.environ["HF_XET_HIGH_PERFORMANCE"] = "1"
os.environ["HF_HUB_ENABLE_HF_TRANSFER"] = "1"


def run(cmd, cwd=None):
    print(f"[RUN] {cmd}", flush=True)
    subprocess.run(cmd, shell=True, cwd=cwd, check=True)


def main():
    ap = argparse.ArgumentParser()
    ap.add_argument("--fl2va-only", action="store_true", help="Skip downloading MiniMax-H3-Image weights")
    args = ap.parse_args()

    t0 = time.time()
    import torch
    assert torch.cuda.is_available(), "CUDA is not available!"
    name = torch.cuda.get_device_name(0)
    cap = torch.cuda.get_device_capability(0)
    vram_gb = torch.cuda.get_device_properties(0).total_memory / (1024 ** 3)
    print(f"GPU: {name} | cap: {cap} | VRAM: {vram_gb:.2f} GiB | torch: {torch.__version__}", flush=True)
    assert cap >= (8, 0), f"Expected A100/Blackwell GPU (cap >= 8.0), got {cap}"
    assert vram_gb >= 70.0, f"Expected >= 70 GiB VRAM, got {vram_gb:.2f} GiB"

    if shutil.which("ffmpeg") is None:
        run("apt-get update -qq && apt-get install -y -qq ffmpeg >/dev/null")
    print("ffmpeg:", shutil.which("ffmpeg"), flush=True)

    if not os.path.exists("/content/ComfyUI/.git"):
        run("git clone https://github.com/comfyanonymous/ComfyUI.git /content/ComfyUI")
    r = subprocess.run(["git", "-C", "/content/ComfyUI", "checkout", "237920dcc"], capture_output=True, text=True)
    if r.returncode != 0:
        print("Note: commit 237920dcc unavailable, staying on current HEAD", flush=True)
    head = subprocess.check_output(["git", "-C", "/content/ComfyUI", "log", "-1", "--oneline"], text=True).strip()
    print("ComfyUI HEAD:", head, flush=True)

    orig_torch = md.version("torch")
    constraints = []
    for pkg in ("torch", "torchvision", "torchaudio"):
        try:
            constraints.append(f"{pkg}=={md.version(pkg)}")
        except Exception:
            pass
    with open("/tmp/torch_constraint.txt", "w") as f:
        f.write("\n".join(constraints) + "\n")
    print("Torch constraints:", constraints, flush=True)

    run("pip install -q -c /tmp/torch_constraint.txt -r /content/ComfyUI/requirements.txt 'huggingface_hub>=0.26.0'")

    importlib.invalidate_caches()
    new_torch = md.version("torch")
    assert new_torch == orig_torch, f"PyTorch changed from {orig_torch} to {new_torch}!"
    for mod in ("comfy_kitchen", "av", "alembic", "kornia", "spandrel"):
        importlib.import_module(mod)
    print(f"Verified ComfyUI runtime dependencies and preserved PyTorch {new_torch}.", flush=True)

    base = "/content/ComfyUI/models"
    for d in ("diffusion_models", "text_encoders", "vae", "loras"):
        os.makedirs(f"{base}/{d}", exist_ok=True)
    os.makedirs("/content/ComfyUI/input", exist_ok=True)
    os.makedirs("/content/ComfyUI/output", exist_ok=True)

    from huggingface_hub import hf_hub_download

    targets = []
    if not args.fl2va_only:
        targets.extend([
            ("Comfy-Org/MiniMax-H3-Image", "diffusion_models/minimax_h3_image_pruned_int8_convrot.safetensors", f"{base}/diffusion_models/minimax_h3_image_pruned_int8_convrot.safetensors"),
            ("Comfy-Org/MiniMax-H3-Image", "vae/minimax_h3_image_vae_fp16.safetensors", f"{base}/vae/minimax_h3_image_vae_fp16.safetensors"),
        ])
    targets.extend([
        ("Comfy-Org/MiniMax-H3", "diffusion_models/minimax_h3_fl2va_pruned_int8_convrot.safetensors", f"{base}/diffusion_models/minimax_h3_fl2va_pruned_int8_convrot.safetensors"),
        ("Comfy-Org/MiniMax-H3", "text_encoders/qwen3vl_32b_minimax_h3_nvfp4_awq.safetensors", f"{base}/text_encoders/qwen3vl_32b_minimax_h3_nvfp4_awq.safetensors"),
        ("Comfy-Org/MiniMax-H3", "vae/minimax_h3_video_vae_fp16.safetensors", f"{base}/vae/minimax_h3_video_vae_fp16.safetensors"),
        ("Comfy-Org/MiniMax-H3", "vae/minimax_h3_audio_vae_fp32.safetensors", f"{base}/vae/minimax_h3_audio_vae_fp32.safetensors"),
    ])

    for repo_id, remote_file, dest_path in targets:
        if os.path.exists(dest_path) and os.path.getsize(dest_path) > 1024 * 1024:
            print(f"[SKIP] Exists: {dest_path} ({os.path.getsize(dest_path)/1e9:.2f} GB)", flush=True)
            continue
        td = time.time()
        print(f"[DOWN] {repo_id}/{remote_file} -> {dest_path}", flush=True)
        shutil.rmtree("/tmp/hf_cache", ignore_errors=True)
        dl_p = hf_hub_download(repo_id=repo_id, filename=remote_file, local_dir="/tmp/hf_cache")
        shutil.move(dl_p, dest_path)
        shutil.rmtree("/tmp/hf_cache", ignore_errors=True)
        print(f"  Done in {time.time()-td:.1f}s ({os.path.getsize(dest_path)/1e9:.2f} GB)", flush=True)

    already_up = False
    try:
        urllib.request.urlopen("http://127.0.0.1:8188/system_stats", timeout=2)
        already_up = True
        print("ComfyUI already running on 127.0.0.1:8188", flush=True)
    except Exception:
        pass

    if not already_up:
        log_f = open("/content/comfyui.log", "w")
        p = subprocess.Popen(
            ["python3", "main.py", "--listen", "127.0.0.1", "--port", "8188", "--highvram"],
            cwd="/content/ComfyUI",
            stdin=subprocess.DEVNULL,
            stdout=log_f,
            stderr=subprocess.STDOUT,
            start_new_session=True,
        )
        log_f.close()
        print(f"Spawned ComfyUI server PID {p.pid}, polling /system_stats...", flush=True)
        for _ in range(60):
            try:
                urllib.request.urlopen("http://127.0.0.1:8188/system_stats", timeout=2)
                break
            except Exception:
                time.sleep(2)
        else:
            tail = open("/content/comfyui.log").read()[-2000:] if os.path.exists("/content/comfyui.log") else ""
            raise RuntimeError(f"ComfyUI failed to start within 120s. Log tail:\n{tail}")

    print(f"KURZ_G4_COMFY_READY (elapsed {time.time()-t0:.1f}s)", flush=True)


if __name__ == "__main__":
    main()
