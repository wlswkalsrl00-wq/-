#!/bin/bash
set -u
export PATH="$HOME/.local/bin:$PATH"
G4_CFG="/home/antigravity/.config/colab-cli/g4_sessions.json"
MAIN_CFG="/home/antigravity/.config/colab-cli/sessions.json"
LOG="/tmp/alloc_g4_bg.log"
FLAG="/tmp/kurz_g4_allocated.flag"
MAX_WAIT=86400
START_TS=$(date +%s)

mkdir -p /home/antigravity/.config/colab-cli
rm -f "$FLAG"
[ -f "$G4_CFG" ] || echo '{}' > "$G4_CFG"

exec > "$LOG" 2>&1
echo "[alloc_g4_bg] Starting isolated G4 background waiter at $(date -Is)"

merge_g4_into_main() {
  ~/.local/share/uv/tools/google-colab-cli/bin/python - << 'PYEOF'
import json, os, tempfile
from colab_cli.common import state
from colab_cli.state import SessionState

g4_cfg = "/home/antigravity/.config/colab-cli/g4_sessions.json"
main_cfg = "/home/antigravity/.config/colab-cli/sessions.json"

g4_data = {}
if os.path.exists(g4_cfg):
    with open(g4_cfg) as f:
        g4_data = json.load(f)

entry = g4_data.get("sessions", {}).get("h3-g4") or g4_data.get("h3-g4")
if not entry:
    assignments = state.client.list_assignments()
    g4_list = [a for a in assignments if a.accelerator.value == "G4"]
    assert g4_list, "No active G4 assignment found on server."
    a = g4_list[0]
    s = SessionState(
        name="h3-g4",
        token=a.runtime_proxy_info.token,
        url=a.runtime_proxy_info.url,
        endpoint=a.endpoint,
        token_expires_at=a.runtime_proxy_info.expires_at(),
        variant=a.variant.name,
        accelerator=a.accelerator.value,
        machine_shape=a.machine_shape.name,
    )
    entry = s.to_dict() if hasattr(s, "to_dict") else {
        "name": s.name,
        "token": s.token,
        "url": s.url,
        "endpoint": s.endpoint,
        "token_expires_at": s.token_expires_at,
        "variant": s.variant,
        "accelerator": s.accelerator,
        "machine_shape": s.machine_shape,
    }

main_data = {}
if os.path.exists(main_cfg):
    with open(main_cfg) as f:
        main_data = json.load(f)

if "sessions" in main_data or isinstance(main_data.get("sessions"), dict):
    main_data.setdefault("sessions", {})["h3-g4"] = entry
else:
    main_data["h3-g4"] = entry

fd, tmp_p = tempfile.mkstemp(dir=os.path.dirname(main_cfg), suffix=".json")
with os.fdopen(fd, "w") as f:
    json.dump(main_data, f, indent=2)
os.replace(tmp_p, main_cfg)
print("Atomically merged h3-g4 into main sessions.json")
PYEOF
}

while true; do
  SESS=$(colab --config "$G4_CFG" sessions 2>&1 || true)
  echo "[alloc_g4_bg $(date '+%H:%M:%S')] check:"
  echo "$SESS"

  if echo "$SESS" | grep -qiE "Hardware: G4|gpu-g4"; then
    merge_g4_into_main
    touch "$FLAG"
    echo "[alloc_g4_bg] G4 READY! Flag set at $FLAG"
    exit 0
  fi

  NOW_TS=$(date +%s)
  ELAPSED=$((NOW_TS - START_TS))
  if [ "$ELAPSED" -ge "$MAX_WAIT" ]; then
    echo "[alloc_g4_bg] TIMEOUT_2H (${ELAPSED}s elapsed)"
    exit 0
  fi

  echo "[alloc_g4_bg] Requesting G4 (${ELAPSED}s/${MAX_WAIT}s)..."
  COLAB_CLI_REQUEST_TIMEOUT=90 colab --config "$G4_CFG" new -s h3-g4 --gpu G4 || true

  SESS=$(colab --config "$G4_CFG" sessions 2>&1 || true)
  if echo "$SESS" | grep -qiE "Hardware: G4|gpu-g4"; then
    merge_g4_into_main
    touch "$FLAG"
    echo "[alloc_g4_bg] G4 ALLOCATED & MERGED! Flag set at $FLAG"
    exit 0
  fi

  sleep 45
done
