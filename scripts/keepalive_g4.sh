#!/usr/bin/env bash
# G4 세션 유휴(Idle) 만료 방지 Keep-Alive 데몬
# - 10분(기본 600초)마다 가벼운 Jupyter 커널 실행으로 last_activity를 갱신해 유휴 회수를 방지합니다.
# - 일시적 소켓 끊김 시 colab-cli가 sessions.json에서 세션을 지우는 문제를 백업 파일로 자동 복구합니다.
# - 서버 측에서 세션이 실제로 종료된 경우(colab sessions에 미존재)에만 루프를 종료합니다.

set -u

SESSION_NAME="${1:-h3-g4}"
INTERVAL_SEC="${2:-600}"
export PATH="$HOME/.local/bin:$PATH"

SESS_FILE="${HOME}/.config/colab-cli/sessions.json"
BACKUP_FILE="/tmp/colab_sessions_backup.json"
PID_FILE="/tmp/keepalive_${SESSION_NAME}.pid"
LOG_FILE="/tmp/keepalive_${SESSION_NAME}.log"

echo $$ > "$PID_FILE"

ensure_sessions() {
  python3 - "$SESS_FILE" "$BACKUP_FILE" <<'PY'
import json, os, sys
sf, bf = sys.argv[1], sys.argv[2]
cur = json.load(open(sf)) if os.path.exists(sf) else {}
bak = json.load(open(bf)) if os.path.exists(bf) else {}
merged = dict(bak)
merged.update(cur)
if merged != cur and merged:
    os.makedirs(os.path.dirname(sf), exist_ok=True)
    with open(sf + ".tmp", "w") as f:
        json.dump(merged, f, indent=2)
    os.replace(sf + ".tmp", sf)
if merged:
    with open(bf + ".tmp", "w") as f:
        json.dump(merged, f, indent=2)
    os.replace(bf + ".tmp", bf)
PY
}

cleanup() {
  rm -f "$PID_FILE"
  echo "[$(date -u '+%Y-%m-%d %H:%M:%S UTC')] Keep-alive stopped for ${SESSION_NAME}." >> "$LOG_FILE"
}
trap cleanup EXIT INT TERM

echo "[$(date -u '+%Y-%m-%d %H:%M:%S UTC')] Keep-alive started (session=${SESSION_NAME}, interval=${INTERVAL_SEC}s, pid=$$)" >> "$LOG_FILE"

while true; do
  ensure_sessions

  # 실제 서버 활성 세션 확인
  SESS_LIST=$(timeout 30 colab sessions 2>&1 || true)
  if ! echo "$SESS_LIST" | grep -q "\[$SESSION_NAME\]"; then
    echo "[$(date -u '+%Y-%m-%d %H:%M:%S UTC')] Session '${SESSION_NAME}' not found on server. Exiting keep-alive." >> "$LOG_FILE"
    break
  fi

  # 가벼운 커널 실행으로 idle 타이머 리셋
  OUT=$(timeout 35 colab exec -s "$SESSION_NAME" <<'PY' 2>&1
import time
print("G4_KEEPALIVE_OK", time.strftime("%Y-%m-%d %H:%M:%S"))
PY
  )
  RC=$?

  if [ $RC -eq 0 ] && echo "$OUT" | grep -q "G4_KEEPALIVE_OK"; then
    echo "[$(date -u '+%Y-%m-%d %H:%M:%S UTC')] $OUT" | tail -n 1 >> "$LOG_FILE"
  else
    echo "[$(date -u '+%Y-%m-%d %H:%M:%S UTC')] WARN exec rc=$RC; restoring sessions.json & restarting kernel..." >> "$LOG_FILE"
    ensure_sessions
    timeout 25 colab restart-kernel -s "$SESSION_NAME" >/dev/null 2>&1 || true
  fi

  sleep "$INTERVAL_SEC"
done
