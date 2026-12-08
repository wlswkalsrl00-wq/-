# Google Flow (Nano Banana Pro) + Colab G4 (MiniMax H3 NVFP4) 애니메이션 자율 제작 런북

> [!IMPORTANT]
> **AI 에이전트 필독 (Cloud Session Runbook)**
> 이 문서는 새로운 클라우드 세션의 AI 에이전트가 사용자의 주제/콘티 요청을 받자마자 **추가 질문 없이** ① **Google Colab G4(`NVIDIA RTX PRO 6000 Blackwell`, 96GB VRAM) 할당 대기 및 세션 유지**, ② **Google Flow(`labs.google/fx/tools/flow`)의 Nano Banana Pro 시안 추출**, ③ **MiniMax H3 NVFP4 기반 네이티브 오디오 포함 애니메이션 렌더링 및 후처리**까지 처음부터 끝까지 자율 수행하기 위한 표준 실행 지침서입니다.

> [!CAUTION]
> **절대 수칙 (위반 금지)**
> 1. **G4 세션 절대 자동 종료 금지**: 렌더링이 완료되어도, 중간 에러가 발생해도, 유휴 대기 중이어도 **절대 `colab stop`을 자동 실행하거나 자동 종료되는 `colab run`(without `--keep`)을 사용하지 마십시오.** G4는 할당에만 약 30분이 걸리는 희소 자원이므로, **세션 종료(`colab stop`)는 오직 사용자가 명시적으로 `"G4 꺼"`, `"코랩 종료해"`라고 지시했을 때만** 수행합니다.
> 2. **비-Blackwell GPU 거부**: 본 파이프라인의 `NVFP4` 4비트 양자화 가속은 **Blackwell 아키텍처(`sm_120`, RTX PRO 6000 96GB)** 전용입니다. 할당 직후 반드시 GPU 모델과 `compute capability >= 10.0` 및 VRAM(~96GB)을 검증하십시오.
> 3. **최대 45분 할당 대기 제한**: G4 할당 대기 시작 후 **총 45분(2,700초)**이 경과해도 할당되지 않으면 재시도를 중단하고 사용자에게 현재 상태를 보고한 뒤 추가 대기 여부를 확인받으십시오.

---

## 1. 개요 및 전체 병렬 아키텍처

Colab G4 GPU 할당에는 평균 **30분(최대 45분)**의 대기 시간이 발생합니다. 따라서 세션을 시작하자마자 **터미널 백그라운드에서 G4 할당 대기(Track A)**를 먼저 걸어두고, 기다리는 동안 **동시에 브라우저 서브에이전트로 Google Flow에서 Nano Banana Pro 시안을 생성·검수(Track B)**하여 대기 시간 낭비를 0으로 만듭니다.

```mermaid
flowchart TD
    Start["새 클라우드 세션 시작 및 사용자 주제 수신"] --> Phase0["Phase 0: colab-cli 및 브라우저 로그인 상태 확인"]
    Phase0 --> Fork{"병렬 트랙 동시 가동"}

    Fork --> TrackA["Track A (터미널 백그라운드): Colab G4 할당 대기 (최대 45분)"]
    Fork --> TrackB["Track B (브라우저 서브에이전트): Google Flow Nano Banana Pro 시안 생성"]

    TrackA -->|"할당 끊김 시"| CheckSess["colab sessions로 백엔드 생존 여부 먼저 확인"]
    CheckSess -->|"미할당 시 30~45초 후 재시도 (45분 이내)"| TrackA
    CheckSess -->|"45분 초과"| NotifyUser["대기 중단 및 사용자에게 추가 대기 여부 보고"]
    TrackA -->|"할당 성공"| VerifyGPU["GPU 검증 (Blackwell 96GB) + Drive 마운트 + ComfyUI/모델 예열"]

    TrackB --> ModeCheck{"실행 모드 분기"}
    ModeCheck -->|"기본 모드 (시안 컨펌)"| UserConfirm["채팅창에 시안 표시 및 사용자 승인/재생성"]
    ModeCheck -->|"무인 모드 (무인으로 끝까지 해 지시 시)"| AutoSelect["에이전트가 최적 시안 자동 확정"]

    VerifyGPU --> ReadyCheck["시안 업로드 및 MiniMax H3 NVFP4 렌더링 실행"]
    UserConfirm -->|"승인 완료"| ReadyCheck
    AutoSelect --> ReadyCheck

    ReadyCheck --> Render["768p 24fps 10-step + 네이티브 32kHz 스테레오 오디오 생성"]
    Render --> DualSave["이중 저장: Google Drive 백업 + 클라우드 세션 직접 회수"]
    DualSave --> KeepWarm["G4 세션 끄지 않고 Warm 상태 유지 및 결과 보고"]
    KeepWarm -->|"사용자 후처리 오더 시"| PostProc["지정 컷만 SeedVR2/LTX 업스케일 + RIFE 48fps + FFmpeg 합본"]
    PostProc --> DualSave
    KeepWarm -->|"사용자가 명시적으로 G4 꺼 오더 시"| StopG4["colab stop -s h3-g4 실행 및 잔여 세션 0 확인"]
```

### 실행 모드 정의
1. **기본 모드 (시안 컨펌 모드 — 기본값)**:
   - Track A로 G4를 대기·예열하는 동안 Track B에서 뽑은 Nano Banana Pro 시안 이미지를 채팅창에 먼저 제시합니다.
   - 사용자가 시안을 승인하거나 수정·재생성 요청을 마친 뒤 G4에서 애니메이션 렌더링을 시작합니다.
2. **무인 전자동 모드 (`"무인으로 끝까지 해"` 등 명시적 지시 시)**:
   - 시안 중간 확인 단계를 생략하고 에이전트가 최적의 시안을 자동 선별·업로드하여 1차 렌더링 및 회수·백업까지 논스톱으로 완료합니다. (단, 이 모드에서도 **완료 후 G4 자동 종료는 금지**합니다.)

---

## 2. Phase 0 — 클라우드 세션 초기 세팅 및 1회 인증

새 클라우드 세션에서 작업을 시작할 때 가장 먼저 아래 도구 설치 및 인증 상태를 확인합니다.

### 2.1 터미널 `google-colab-cli` 설치 및 환경 설정

```bash
export PATH="$HOME/.local/bin:$PATH"

# 1. google-colab-cli + keyrings.alt 설치 (헤드리스 Linux에서 OAuth 토큰 영구 저장 필수)
if ! command -v colab >/dev/null 2>&1; then
  if command -v uv >/dev/null 2>&1; then
    uv tool install --with keyrings.alt google-colab-cli
  else
    pip install -U google-colab-cli keyrings.alt
  fi
fi

# 2. 업데이트 배너가 stdout/자동화 출력을 오염시키지 않도록 비활성화
mkdir -p ~/.config/colab-cli
cat << 'EOF' > ~/.config/colab-cli/settings.json
{"enable_update_check": false}
EOF

# 3. 버전 및 인증 상태 점검
colab version
colab usage
colab sessions
```

- **미인증 상태일 경우**: `colab usage` 또는 `colab new`가 OAuth 인증 URL을 출력하면, 해당 URL을 사용자에게 전달하여 브라우저 로그인 후 받은 인증 코드를 입력해 1회 인증을 완료합니다. (GCP ADC 인증 환경이라면 `--auth adc` 옵션 활용 가능)

### 2.2 브라우저 서브에이전트 Google Flow 접근 확인

- `browser` 서브에이전트(`Model: "flash"`)를 호출해 `https://labs.google/fx/tools/flow`에 접속합니다.
- 구글 로그인이 되어 있지 않다면 **스스로 우회하려 하지 말고 즉시 중단**하여 사용자에게 브라우저 패널에서 직접 Google 계정에 로그인해 달라고 요청한 뒤, 로그인 완료 후 **동일한 `conversationId`로 `send_message`를 보내 이어서 작업**합니다.

---

## 3. Track A (터미널 백그라운드) — Colab G4 최대 45분 대기 & 세션 영구 유지 프로토콜

> [!IMPORTANT]
> **G4 할당 대기 핵심 원리 (`ReadTimeout` 유령 세션 방지)**
> `google-colab-cli`의 기본 HTTP 요청 타임아웃(120초) 상태로 `colab new --gpu G4`를 실행하면, 코랩 백엔드가 뒤에서 G4를 할당하고 있는데도 CLI가 먼저 `ReadTimeout`으로 끊어져 로컬 세션 목록(`sessions.json`)에 등록되지 않은 과금 유령 VM이 남을 수 있습니다.
> 따라서 **반드시 `COLAB_CLI_REQUEST_TIMEOUT=2700` (45분)**을 지정하여 연결을 유지한 채 기다리고, 혹시라도 502/503/네트워크 단절로 끊기면 **재시도 전 무조건 `colab sessions`를 먼저 조회**해 백엔드에 이미 잡힌 G4가 있는지 확인하십시오.

### 3.1 백그라운드 G4 할당 대기 루프 (최대 45분)

에이전트는 아래 명령을 **백그라운드 비동기 작업(`WaitMsBeforeAsync` 최소치, `NotificationTimeoutSeconds` 활용)**으로 먼저 실행해 두고, 즉시 Track B(Flow 시안 작업)로 넘어갑니다.

```bash
bash -lc '
export PATH="$HOME/.local/bin:$PATH"
export COLAB_CLI_REQUEST_TIMEOUT=2700
SESSION_NAME="h3-g4"
MAX_WAIT_SEC=2700   # 최대 45분 대기
RETRY_DELAY=35      # 단절 시 재시도 간격(초)
START_TS=$(date +%s)

echo "[G4-WAIT] $(date "+%F %T") G4 할당 대기 시작 (최대 45분)"

while true; do
  # 1. 재시도 전 백엔드에 이미 할당된 세션(유령 세션 포함)이 있는지 먼저 동기화 확인
  SESS_OUT=$(colab sessions 2>&1 || true)
  echo "$SESS_OUT"

  if echo "$SESS_OUT" | grep -qiE "G4|gpu-g4"; then
    echo "[G4-WAIT] $(date "+%F %T") 기존 또는 신규 G4 할당 감지됨!"
    break
  fi

  NOW_TS=$(date +%s)
  ELAPSED=$((NOW_TS - START_TS))
  if [ "$ELAPSED" -ge "$MAX_WAIT_SEC" ]; then
    echo "[G4-WAIT] TIMEOUT_45M: 45분(${ELAPSED}s) 경과. 사용자 확인 필요."
    exit 124
  fi

  REMAIN=$((MAX_WAIT_SEC - ELAPSED))
  export COLAB_CLI_REQUEST_TIMEOUT="$REMAIN"
  echo "[G4-WAIT] $(date "+%F %T") colab new -s ${SESSION_NAME} --gpu G4 대기 진입 (남은 한도: ${REMAIN}s)"

  if colab new -s "$SESSION_NAME" --gpu G4; then
    echo "[G4-WAIT] $(date "+%F %T") G4 할당 성공! (세션명: ${SESSION_NAME})"
    break
  fi

  NOW_TS=$(date +%s)
  ELAPSED=$((NOW_TS - START_TS))
  if [ "$ELAPSED" -ge "$MAX_WAIT_SEC" ]; then
    echo "[G4-WAIT] TIMEOUT_45M: 45분 경과로 대기 종료."
    exit 124
  fi

  echo "[G4-WAIT] $(date "+%F %T") 할당 응답 끊김/미가용. ${RETRY_DELAY}초 후 재시도 (경과: ${ELAPSED}s)"
  sleep "$RETRY_DELAY"
done
'
```

- **세션 이름 복구 / 웹 런타임 → CLI 직통 인계(Adopt) 규칙 (실전 검증 완료)**:
  - `colab new --gpu G4`의 `POST /tun/m/assign` 요청이 구글 프런트엔드 30초 제한으로 계속 `HTTP 503`을 반환하거나, 사용자(또는 브라우저 에이전트)가 **[colab.research.google.com](https://colab.research.google.com) 웹 화면에서 직접 G4를 연결**한 경우에도 브라우저를 거치지 않고 100% CLI 직통으로 인계받아 제어할 수 있습니다.
  - 웹에서 G4가 연결되면 `colab sessions`에 `[?] gpu-g4-... | Hardware: G4` 형태로 뜨므로, 아래 스니펫으로 로컬 세션 명부(`sessions.json`)에 `h3-g4`로 등록(Adopt)한 뒤 즉시 `colab exec -s h3-g4 --timeout 0`으로 넘겨받으십시오:

```bash
# 웹에서 연결된 G4(또는 테스트 런타임)를 로컬 CLI 세션 'h3-g4'로 직통 인계(Adopt)
~/.local/share/uv/tools/google-colab-cli/bin/python - << 'PYEOF'
from colab_cli.common import state
from colab_cli.state import SessionState

assignments = state.client.list_assignments()
g4_list = [a for a in assignments if a.accelerator.value == "G4"] or assignments
assert g4_list, "서버에 활성화된 Colab 런타임이 없습니다."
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
state.store.add(s)
print("Adopted into CLI:", s.name, s.endpoint, s.accelerator)
PYEOF

colab sessions
```

### 3.2 할당 직후 필수 하드웨어 검증 & Drive 마운트 & 사전 예열

G4가 할당되자마자(Track B에서 사용자가 시안을 검토·컨펌하는 동안에도 놀지 않고) 즉시 아래 작업을 수행해 **렌더링 준비(Warm 상태)**를 마쳐 둡니다.

> [!WARNING]
> **`colab exec` 30초 기본 타임아웃 버그 회피 필수**
> `google-colab-cli`의 `colab exec`는 기본 `--timeout 30.0` 제한이 있어 30초가 넘는 설치/다운로드/렌더링 명령이 끊기거나 CPU 루프를 유발할 수 있습니다. **모든 `colab exec` 호출에는 반드시 `--timeout 0`을 붙이십시오.**

```bash
# 1. Blackwell G4 GPU 및 VRAM(96GB) 검증
colab exec -s h3-g4 --timeout 0 << 'PYEOF'
import torch, subprocess
assert torch.cuda.is_available(), "CUDA를 사용할 수 없습니다."
name = torch.cuda.get_device_name(0)
cap = torch.cuda.get_device_capability(0)
vram_gb = torch.cuda.get_device_properties(0).total_memory / (1024**3)
print(f"GPU: {name} | Compute Capability: {cap} | VRAM: {vram_gb:.2f} GiB")
assert cap >= (10, 0), f"Blackwell(sm_120) 전용 NVFP4 파이프라인입니다. 감지된 GPU: {name} {cap}"
assert vram_gb >= 75.0, f"VRAM 부족: {vram_gb:.2f} GiB"
print(subprocess.check_output(["nvidia-smi"]).decode())
PYEOF

# 2. Google Drive 마운트 (영상 백업용)
colab drivemount -s h3-g4
colab exec -s h3-g4 --timeout 0 << 'PYEOF'
import os
os.makedirs("/content/drive/MyDrive/MiniMax_H3_Outputs", exist_ok=True)
print("Drive 백업 경로 준비 완료:", os.path.exists("/content/drive/MyDrive/MiniMax_H3_Outputs"))
PYEOF
```

### 3.3 세션 영구 유지 (Keep-Alive & 프록시 토큰 TTL 갱신)

- Colab CLI 런타임 프록시 토큰은 약 60분 TTL을 가지며, 장시간 유휴 상태나 토큰 만료 시 로컬 세션 바인딩이 prune 되거나 백엔드가 유휴 VM을 회수할 수 있습니다.
- G4 확보 후 작업 간격이나 시안 수정 대기 중에는 **15~20분마다** 아래 하트비트를 실행해 프록시 토큰을 갱신하고 커널 활성 상태를 유지하십시오.

```bash
# 프록시 토큰 갱신 + 커널 활성 신호 전송
colab sessions
echo 'import time; print("G4 keep-alive:", time.strftime("%Y-%m-%d %H:%M:%S"))' | colab exec -s h3-g4 --timeout 0
```

- **렌더링이 모두 끝나도 절대 `colab stop`을 호출하지 마십시오.**

---

## 4. Track B (브라우저 병렬 작업) — Google Flow 나노바나나 Pro 시안 추출

G4가 백그라운드에서 할당 대기하는 동안, `browser` 서브에이전트(`Model: "flash"`)를 통해 **Google Flow**에서 애니메이션의 기준 시안을 생성합니다.

### 4.1 브라우저 서브에이전트 작업 절차

1. **사이트 접속**: `https://labs.google/fx/tools/flow` (기존 ImageFX/Whisk가 통합된 공식 Google Flow 워크스페이스)
2. **프로젝트 생성**: 새 프로젝트를 생성하고 주제에 맞는 프로젝트 이름을 지정합니다.
3. **모델 및 비율 설정**:
   - 이미지 생성 모델 드롭다운에서 반드시 **`Nano Banana Pro`** (`Gemini 3 Pro Image`)를 선택합니다. (기본값이 Nano Banana 2 등으로 되어 있을 수 있으므로 반드시 확인)
   - **화면 비율(Aspect Ratio)**:
     - 기본값: **`16:9`** (가로 와이드 애니메이션, H3 `1344×768` 매칭)
     - 사용자 요청 시: **`9:16`** (세로 쇼츠/릴스, H3 `768×1344` 매칭)
4. **MiniMax H3 모드에 따른 시안 생성 전략 (둘 다 지원)**:
   - **전략 1 — `FL2VA` 모드 (기본값: 컷별 시작/끝 키프레임 정밀 제어)**:
     - 각 컷의 구도·조명·선화·채색 스타일을 정확히 고정하기 위해 **시작 프레임(`shot01_start.png`, `shot02_start.png` ...)**을 생성합니다.
     - 시작 자세에서 끝 자세로의 정확한 연출 전환이 필요한 컷은 **끝 프레임(`shotXX_end.png`)**까지 함께 생성합니다.
     - 컷 간 캐릭터 동일성 유지를 위해 Flow의 **Ingredients / Reference(이미지 참조 편집)** 기능으로 첫 번째 기준 캐릭터 시안의 얼굴·의상·작화체를 고정해 다음 컷 프레임을 뽑습니다.
   - **전략 2 — `Ref2VA` 모드 (캐릭터/배경 시트 기반 다중 레퍼런스 연출)**:
     - 단일 프레임 고정 대신 캐릭터가 여러 각도로 자유롭게 움직여야 하는 경우, **캐릭터 정면/측면/표정 시트 + 배경 원화**(최대 9장 이미지, 전체 입력 최대 12파일)를 시안으로 생성합니다.
5. **프롬프트 작성 요령 (애니메이션 작화 품질 극대화)**:
   - 단순 키워드 나열 대신 피사체, 애니메이션 스튜디오 스타일(예: high-budget 2D anime key visual / 3D stylized cel-shaded animation), 렌즈/구도, 광원(rim light, chiaroscuro, volumetric lighting), 색감, 배경 디테일을 영어 문장으로 구체적으로 서술합니다.
6. **다운로드 및 파일 스테이징**:
   - 생성된 결과물 중 가장 완성도 높은 이미지를 **고해상도 원본(1K/2K)**으로 다운로드합니다.
   - 다운로드된 파일을 클라우드 세션 작업 폴더(`./workspace/drafts/`)와 현재 대화 아티팩트 폴더로 복사하여 정리합니다.

### 4.2 시안 컨펌 및 Colab G4 업로드

- **기본 모드**: 다운로드한 시안 이미지 경로와 아티팩트를 사용자에게 보여주며 컷별 구성/프롬프트 계획을 설명하고 **컨펌(또는 재뽑기 피드백)**을 받습니다.
- **무인 모드 (`"무인으로 끝까지 해"`)**: 컨펌 대기 없이 즉시 업로드 단계로 진행합니다.
- G4 세션과 ComfyUI 폴더가 준비되면 최종 시안들을 업로드합니다:

```bash
# 로컬 시안을 Colab G4의 ComfyUI input 디렉토리로 전송
colab upload -s h3-g4 ./workspace/drafts/shot01_start.png /content/ComfyUI/input/shot01_start.png
# (끝 프레임 또는 Ref2VA 다중 시안이 있는 경우 동일하게 업로드)
```

---

## 5. Colab G4 내 ComfyUI 헤드리스 & Blackwell NVFP4 환경 구축

> [!WARNING]
> **버전 호환성 및 PyTorch 보호 수칙 (필독)**
> 1. 반드시 **ComfyUI `>= 0.34.0`** 및 **`comfy-kitchen >= 0.2.31`** 이상 조합을 사용하십시오. 구버전(`0.30.0` / `comfy-kitchen 0.2.26`)에서는 2단계 리파인 시 에러 코드 없이 깨진 노이즈 프레임이 나오거나 `int8_attention_is_available` 임포트 에러가 발생합니다.
> 2. **절대 `pip install -r requirements.txt --upgrade`를 실행하지 마십시오.** ComfyUI의 `requirements.txt`에는 `torch` 버전 핀이 없어 `--upgrade` 시 Colab G4에 사전 최적화된 Blackwell CUDA PyTorch가 덮어씌워져 NVFP4 텐서코어 연산이 망가집니다.

### 5.1 ComfyUI 설치 및 필수 의존성 세팅

```bash
colab exec -s h3-g4 --timeout 0 << 'PYEOF'
import subprocess

setup_script = r"""
set -e
apt-get update -qq && apt-get install -y -qq ffmpeg aria2 git-lfs >/dev/null

cd /content
if [ ! -d /content/ComfyUI ]; then
  git clone https://github.com/comfyanonymous/ComfyUI.git
fi
cd /content/ComfyUI
git fetch --all --tags
# 최소 v0.34.0 이상 최신 안정판/메인 체크아웃 확인
echo "ComfyUI commit: $(git rev-parse --short HEAD)"

# 기존 PyTorch(cu128/cu130)를 건드리지 않고 필수 런타임 패키지만 설치
pip install -q --no-deps comfy-kitchen>=0.2.31 || pip install -q "comfy-kitchen>=0.2.31"
pip install -q safetensors einops transformers accelerate sentencepiece protobuf \
  aiohttp pyyaml Pillow scipy tqdm psutil kornia spandrel soundfile av \
  "huggingface_hub[cli]>=0.26.0" comfyui-frontend-package comfyui-workflow-templates \
  comfyui-embedded-docs

mkdir -p models/diffusion_models models/text_encoders models/vae models/loras input output
echo "ComfyUI 기본 세팅 완료"
"""
subprocess.run(["bash", "-c", setup_script], check=True)
PYEOF
```

*(참고: 만약 `ComfyUI/requirements.txt`에서 누락된 경량 패키지가 임포트 에러를 내면, `torch`, `torchvision`, `torchaudio`를 제외한 패키지만 개별 `pip install` 하십시오.)*

### 5.2 MiniMax H3 Blackwell 전용 NVFP4 모델 다운로드

별도의 게이티드 인증 토큰 없이 즉시 고속 다운로드할 수 있는 공개 레포 조합(`Abiray/Minimax-H3-nvfp4-INT4-INT8-Convrot` + `Comfy-Org/MiniMax-H3`)을 기본으로 사용합니다. (Colab G4 네트워크 기준 Hugging Face 직접 다운로드 소요 시간 약 3분)

| ComfyUI 저장 경로 | 파일명 | 출처 Hugging Face 레포 | 용량 | 용도 |
| :--- | :--- | :--- | :--- | :--- |
| `models/diffusion_models/` | `MiniMax_H3_FL2VA_pruned_nvfp4.safetensors` | `Abiray/Minimax-H3-nvfp4-INT4-INT8-Convrot` | 12.5 GB | **기본값 (T2VA / FL2VA 키프레임 보간)** |
| `models/diffusion_models/` | `MiniMax_H3_Ref2VA_pruned_nvfp4.safetensors` *(또는 `MiniMax_H3_Ref2VA_nvfp4_mixed.safetensors`)* | `Abiray/Minimax-H3-nvfp4-INT4-INT8-Convrot` | 12.5 GB *(24.4 GB)* | **Ref2VA (다중 이미지/영상/음성 참조)** |
| `models/text_encoders/` | `qwen3vl_32b_minimax_h3_nvfp4_awq.safetensors` | `Comfy-Org/MiniMax-H3` *(또는 `Abiray/...`)* | 15.7 GB | **Qwen3-VL-32B NVFP4-AWQ 텍스트/비전 인코더** |
| `models/vae/` | `minimax_h3_video_vae_fp16.safetensors` | `Abiray/Minimax-H3-nvfp4-INT4-INT8-Convrot` | 5.21 GB | **비디오 VAE (필수)** |
| `models/vae/` | `minimax_h3_audio_vae_fp32.safetensors` | `Abiray/Minimax-H3-nvfp4-INT4-INT8-Convrot` | 605 MB | **32kHz 스테레오 오디오 VAE (필수)** |
| `models/loras/` *(선택)* | `minimax_h3_fl2v_turbo_4step_v1.0_768p_comfyui_bf16.safetensors` | `Comfy-Org/MiniMax-H3` | ~1.8 GB | 빠른 초안 테스트용 4-step Turbo LoRA |

> [!TIP]
> **게이티드 레포(`coolthor/MiniMax-H3-pruned-NVFP4`) 사용 옵션**
> 사용자가 Hugging Face 라이선스 동의 후 `HF_TOKEN`을 제공한 경우에는 `coolthor/MiniMax-H3-pruned-NVFP4`의 `minimax_h3_fl2va_pruned_nvfp4.safetensors` (11.67 GiB) / `minimax_h3_ref2va_pruned_nvfp4.safetensors` (11.67 GiB)도 동일한 ComfyUI 슬롯으로 교체 사용할 수 있습니다. (단, 인코더는 `heretic` 버전보다 `qwen3vl_32b_minimax_h3_nvfp4_awq.safetensors`가 속도와 품질 면에서 더 우수합니다.)

```bash
colab exec -s h3-g4 --timeout 0 << 'PYEOF'
import os
from huggingface_hub import hf_hub_download

os.environ["HF_HUB_ENABLE_HF_TRANSFER"] = "1"
base = "/content/ComfyUI/models"

downloads = [
    # Diffusion Models (필요한 모드에 맞춰 FL2VA는 기본, Ref2VA는 필요 시 포함)
    ("Abiray/Minimax-H3-nvfp4-INT4-INT8-Convrot", "MiniMax_H3_FL2VA_pruned_nvfp4.safetensors", f"{base}/diffusion_models"),
    # Ref2VA 필요 시 주석 해제 또는 조건부 다운로드:
    # ("Abiray/Minimax-H3-nvfp4-INT4-INT8-Convrot", "MiniMax_H3_Ref2VA_pruned_nvfp4.safetensors", f"{base}/diffusion_models"),

    # Text Encoder (NVFP4-AWQ 권장)
    ("Abiray/Minimax-H3-nvfp4-INT4-INT8-Convrot", "text_encoders/qwen3vl_32b_minimax_h3_nvfp4_awq.safetensors", f"{base}"),

    # Video & Audio VAEs (둘 다 필수)
    ("Abiray/Minimax-H3-nvfp4-INT4-INT8-Convrot", "vae/minimax_h3_video_vae_fp16.safetensors", f"{base}"),
    ("Abiray/Minimax-H3-nvfp4-INT4-INT8-Convrot", "vae/minimax_h3_audio_vae_fp32.safetensors", f"{base}"),
]

# 레포 내 실제 폴더 경로 확인 후 파일 위치 정규화 (단일 파일명만 받는 경우 대비)
from huggingface_hub import HfApi
api = HfApi()
abiray_files = set(api.list_repo_files("Abiray/Minimax-H3-nvfp4-INT4-INT8-Convrot"))
print("Abiray 파일 샘플:", sorted([f for f in abiray_files if f.endswith(".safetensors")])[:15])
PYEOF
```

*주의: Hugging Face 레포 내 정확한 하위 디렉토리명(`text_encoders/...`, `vae/...`, 또는 루트)을 `HfApi().list_repo_files(...)`로 먼저 확인한 뒤 `hf_hub_download`로 정확히 `ComfyUI/models/{diffusion_models,text_encoders,vae}/` 아래에 배치하십시오. 만약 `text_encoders` 파일이 `Abiray` 레포에 없는 파일명이면 `Comfy-Org/MiniMax-H3`의 `split_files/text_encoders/...` 또는 `text_encoders/qwen3vl_32b_minimax_h3_nvfp4_awq.safetensors` 경로를 조회해 받으십시오.*

```bash
# 실제 경로 자동 탐지 다운로드 예시 (FL2VA + Ref2VA 선택 + Encoder + VAEs)
colab exec -s h3-g4 --timeout 0 << 'PYEOF'
import os, shutil
from huggingface_hub import HfApi, hf_hub_download

api = HfApi()
base = "/content/ComfyUI/models"

def fetch_by_basename(repo_candidates, target_basenames, dest_dir):
    os.makedirs(dest_dir, exist_ok=True)
    for basename in target_basenames:
        out_path = os.path.join(dest_dir, basename)
        if os.path.exists(out_path) and os.path.getsize(out_path) > 1024*1024:
            print(f"[SKIP] 이미 존재: {out_path}")
            continue
        found = False
        for repo in repo_candidates:
            files = api.list_repo_files(repo)
            matches = [f for f in files if os.path.basename(f).lower() == basename.lower()]
            if matches:
                remote_file = matches[0]
                print(f"[DOWN] {repo}/{remote_file} -> {out_path}")
                dl = hf_hub_download(repo_id=repo, filename=remote_file, local_dir="/tmp/hf_cache")
                shutil.move(dl, out_path)
                found = True
                break
        if not found:
            raise FileNotFoundError(f"{basename} 파일을 {repo_candidates}에서 찾지 못했습니다.")

REPOS = ["Abiray/Minimax-H3-nvfp4-INT4-INT8-Convrot", "Comfy-Org/MiniMax-H3"]

fetch_by_basename(REPOS, ["MiniMax_H3_FL2VA_pruned_nvfp4.safetensors"], f"{base}/diffusion_models")
# Ref2VA 사용 시 아래 줄 활성화
# fetch_by_basename(REPOS, ["MiniMax_H3_Ref2VA_pruned_nvfp4.safetensors"], f"{base}/diffusion_models")
fetch_by_basename(REPOS, ["qwen3vl_32b_minimax_h3_nvfp4_awq.safetensors"], f"{base}/text_encoders")
fetch_by_basename(REPOS, ["minimax_h3_video_vae_fp16.safetensors", "minimax_h3_audio_vae_fp32.safetensors"], f"{base}/vae")
print("모든 필수 NVFP4 모델 배치 완료!")
PYEOF
```

---

## 6. 애니메이션 기본 렌더링 스펙 & MiniMax H3 구조화 프롬프트 문법

### 6.1 기본 렌더링 스펙 (1차 빠른 생성 및 사용자 확인 표준)

| 항목 | 기본 스펙 | 비고 및 제약사항 |
| :--- | :--- | :--- |
| **기본 화면 비율 & 해상도** | **`16:9` → `1344 × 768`** | 짧은 변 768px 기준, 가로/세로 **32의 배수** 필수 |
| **세로형(쇼츠) 요청 시** | **`9:16` → `768 × 1344`** | Flow 시안 생성 단계부터 `9:16`으로 일치시킬 것 |
| **프레임 레이트** | **`24 fps`** | H3 네이티브 학습 프레임 레이트 |
| **총 프레임 수 (`17k + 5` 공식)** | **`124` (약 5.17초)** / **`243` (약 10.12초)** / **`362` (약 15.08초)** | **반드시 `17k + 5` 격자 준수** (어긋나면 노드가 임의로 상향 패딩함, 최대 362 프레임) |
| **샘플러 & 스케줄러** | **`res_multistep`** / **`simple`** | ComfyUI `KSamplerSelect` + `BasicScheduler` |
| **스텝 수 & 가이더** | **`10 steps`**, `denoise = 1.0`, **`BasicGuider`** | H3는 CFG-distilled 모델이므로 **네거티브 프롬프트·CFG 값 미사용**, 10스텝이 20스텝과 동급 화질에 속도 2배 |
| **오디오 출력** | **네이티브 `32 kHz` 스테레오 오디오** | `VAEDecodeAudio` + `CreateVideo` 노드로 영상과 단일 패스 동시 합성 |

### 6.2 MiniMax H3 필수 구조화 프롬프트 템플릿

> [!IMPORTANT]
> MiniMax H3에 단순 키워드(`anime girl, 4k, masterpiece`)만 넣으면 화질과 연출력이 급격히 떨어집니다. 에이전트는 **반드시 아래 구조화 3필드 포맷**으로 프롬프트를 변환해 입력하십시오.
> 특히 이미지 조건부 작업(`FL2VA`, `Ref2VA`)일 때는 **맨 첫 줄에 정렬 지시문과 빈 줄 1줄**을 반드시 포함해야 합니다.

```text
Align the generated video and audio seamlessly with the provided reference frame(s).

integrated_multimodal_description:
[Shot 1] High-budget 2D Japanese cel-shaded anime key animation, crisp ink linework, cinematic lighting. Medium shot. The camera pushes in slowly with small amplitude toward the silver-haired protagonist standing on a neon-lit rooftop. Her coat and hair flutter dynamically in the night wind as glowing embers drift across the frame. She turns her eyes sharply toward the lens and, with a clear, determined voice (S1), says: <d>[Korean] 드디어 시작이야. 준비됐어?</d>
[Shot 2] At 00:05.000, the camera cuts to a dynamic low-angle wide tracking shot as she leaps forward across the skyline, leaving a cyan energy trail.
overall_soundscape: Gusty night rooftop wind howling softly, crisp leather coat flapping, distant muffled city traffic hum, followed by a sharp aerodynamic whoosh on the leap.
non_diegetic_music: High-energy orchestral electronic anime soundtrack with urgent solo violin, driving synth bassline, and tight acoustic drums at 138 BPM, rising in intensity.
```

#### 프롬프트 작성 핵심 규칙
1. **타임스탬프 규칙**: `[Shot 1]`에는 타임스탬프를 붙이지 않습니다. 컷 전환이 있을 때만 `[Shot 2] At 00:05.000, ...`처럼 클립 총 길이 안에서 오름차순으로 표기합니다.
2. **카메라 워킹 서술**: 움직임 종류 + 진폭 + 속도를 자연스러운 영어 문장으로 작성합니다 (예: `The camera pushes in with small amplitude at slow speed toward ...`).
3. **대사 태그 규칙 (`<d>[언어] 대사</d>`)**: 화자 묘사(`with a bright voice (S1), says:`)는 태그 바깥에 두고, 태그 안에는 `[Korean]`, `[Japanese]`, `[English]` 등 11개 지원 언어 중 하나와 실제 발화 대사만 넣습니다. (대사가 없을 때는 대사 문장을 생략)
4. **3개 필드 음향 분리 원칙**:
   - `integrated_multimodal_description`: 시각 묘사 + 인물 대사 + 화면 내 연주 음악(Diegetic music)
   - `overall_soundscape`: 바람, 발소리, 타격음 등 환경음·효과음 (완전 무음 요청이 아니면 `N/A` 금지)
   - `non_diegetic_music`: 시청자에게 들리는 BGM/스코어(악기 구성, 템포, 리듬 묘사 — 추상적 기분 단어 배제, BGM 없으면 `N/A`)
5. **부정 표현 금지**: `"no glasses"`, `"without crowd"` 같은 부재 묘사는 무시되므로, 화면에 실제로 존재하는 기하 구조와 위치(`enters from the left edge of the frame`)만 서술합니다.

### 6.3 ComfyUI 헤드리스 서버 실행 및 API 렌더링 자동화

ComfyUI를 매 컷마다 CLI로 재실행하지 말고 **G4 내부 백그라운드 서버(`127.0.0.1:8188`)로 띄워두면** 12.5GB 트랜스포머와 15.7GB 텍스트 인코더가 96GB VRAM에 **상주(Warm 상태)**하여 2번째 컷부터 로딩 대기 없이 즉시 렌더링됩니다.

```bash
# 1. G4 내부에서 ComfyUI 헤드리스 서버 백그라운드 실행
colab exec -s h3-g4 --timeout 0 << 'PYEOF'
import subprocess, time, urllib.request

# 이미 떠 있는지 확인
try:
    urllib.request.urlopen("http://127.0.0.1:8188/system_stats", timeout=2)
    print("ComfyUI 서버가 이미 실행 중입니다.")
except Exception:
    cmd = (
        "cd /content/ComfyUI && "
        "nohup python3 main.py --listen 127.0.0.1 --port 8188 --highvram "
        "> /content/comfyui.log 2>&1 &"
    )
    subprocess.run(["bash", "-c", cmd], check=True)
    for _ in range(60):
        try:
            urllib.request.urlopen("http://127.0.0.1:8188/system_stats", timeout=2)
            print("ComfyUI 헤드리스 서버 기동 완료 (127.0.0.1:8188)")
            break
        except Exception:
            time.sleep(2)
    else:
        raise RuntimeError("ComfyUI 서버 기동 실패. /content/comfyui.log 확인 필요")
PYEOF
```

#### ComfyUI API 워크플로우 제출 및 출력 프레임 검증 규칙
- **ComfyUI 공식 템플릿 기반 그래프 구성**:
  1. 먼저 ComfyUI 내장 또는 `Comfy-Org/MiniMax-H3`의 공식 API JSON 워크플로우(또는 `/content/ComfyUI/web` 및 `comfyui-workflow-templates` 패키지에 포함된 MiniMax H3 FL2VA / Ref2VA 템플릿)의 노드 클래스명(`UNETLoader`, `CLIPLoader` (`type="minimax"`), `VAELoader`, `KSamplerSelect` (`res_multistep`), `BasicScheduler` (`simple`, `steps=10`), `BasicGuider`, `VAEDecode`, `VAEDecodeAudio`, `CreateVideo`, `SaveVideo` 등)을 확인해 API JSON을 구성합니다.
  2. **JSON 파싱 주의**: Python 스크립트 안에 워크플로우 JSON을 임베드할 때는 `true`/`false`/`null` 문법 에러를 피하기 위해 **반드시 raw 문자열(`r'''...'''`)을 `json.loads()`로 파싱**하십시오.
  3. **렌더링 직후 프레임 무결성 검증 필수**:
     - `POST http://127.0.0.1:8188/prompt` 제출 후 `GET /history/<prompt_id>`로 완료를 폴링합니다.
     - 출력 MP4 생성 직후 아래 검증 스크립트를 실행하여 **실제 영상 스트림, 오디오 스트림, 중간 프레임 밝기/표준편차(검은 화면/단색 노이즈가 아닌 정상 작화인지)**를 반드시 확인하십시오.

```bash
colab exec -s h3-g4 --timeout 0 << 'PYEOF'
import subprocess, json
from PIL import Image
import numpy as np

video_path = "/content/ComfyUI/output/shot01.mp4"  # 실제 출력 경로로 치환
probe = subprocess.check_output([
    "ffprobe", "-v", "error", "-show_entries", "stream=codec_type,width,height,r_frame_rate,duration",
    "-of", "json", video_path
]).decode()
print("FFprobe:", probe)

# 중간 프레임 추출 및 검은화면/노이즈 방어 체크
subprocess.run(["ffmpeg", "-y", "-ss", "00:00:02", "-i", video_path, "-frames:v", "1", "/tmp/check_frame.png"], check=True)
arr = np.array(Image.open("/tmp/check_frame.png").convert("RGB"))
print(f"Frame stats -> mean: {arr.mean():.2f}, std: {arr.std():.2f}")
assert arr.std() > 5.0 and arr.mean() > 3.0, "비정상 출력(검은 화면 또는 깨진 프레임) 감지!"
PYEOF
```

---

## 7. 이중 백업·회수 및 사용자 오더 기반 후처리 파이프라인

### 7.1 렌더링 직후 필수 이중 저장 (유실 방지 + 즉시 확인)

> [!CAUTION]
> **영상 회수 시 절대 base64 텍스트를 터미널 표준출력으로 인쇄하지 마십시오.** 수십 MB 영상을 텍스트로 출력하면 수십 분 동안 G4 유닛만 소모하고 연결이 끊깁니다. 반드시 **① Google Drive 파일 복사**와 **② `colab download` 바이너리 전송**만 사용하십시오.

```bash
# 1. Colab G4 내부에서 Google Drive로 즉시 백업 + SHA-256 해시 기록
colab exec -s h3-g4 --timeout 0 << 'PYEOF'
import hashlib, os, shutil, subprocess

PROJECT_TAG = "anime_project_01"
drive_dir = f"/content/drive/MyDrive/MiniMax_H3_Outputs/{PROJECT_TAG}"
os.makedirs(drive_dir, exist_ok=True)

src = "/content/ComfyUI/output/shot01.mp4"
dst = os.path.join(drive_dir, "shot01_768p_24fps.mp4")
shutil.copy2(src, dst)

h = hashlib.sha256(open(dst, "rb").read()).hexdigest()
with open(os.path.join(drive_dir, "checksums.sha256"), "a") as f:
    f.write(f"{h}  shot01_768p_24fps.mp4\n")
subprocess.run(["sync"], check=True)
print("Drive 백업 완료:", dst, "SHA256:", h)
PYEOF

# 2. 클라우드 세션 워킹 디렉토리로 직접 회수 (타임아웃 가드 적용)
mkdir -p ./outputs
timeout 300 colab download -s h3-g4 /content/ComfyUI/output/shot01.mp4 ./outputs/shot01_768p_24fps.mp4 \
  || echo "[WARN] colab download 지연/실패 — Google Drive 경로(/MyDrive/MiniMax_H3_Outputs/) 백업은 완료됨"
```

- 회수된 `./outputs/shot01_768p_24fps.mp4`의 해시/용량/재생 시간 및 Google Drive 백업 경로를 사용자에게 즉시 보고합니다. (필요 시 `ffmpeg`로 핵심 스틸컷 3장을 뽑아 채팅창에 프리뷰 이미지로 함께 첨부하면 사용자가 한눈에 작화 퀄리티를 확인하기 좋습니다.)

### 7.2 사용자 오더 기반 선택적 후처리 (승인된 컷만 고품질화)

G4 세션을 끄지 않고 따뜻하게 유지하고 있으므로, 사용자가 1차 `768p·24fps` 클립들을 검토한 뒤 **"2번 컷 업스케일하고 48fps로 만들어서 합쳐줘"**처럼 오더를 내리면 **지정된 컷에만** 아래 후처리를 실행합니다.

1. **고해상도 업스케일 (1080p ~ 2K)**:
   - **옵션 A (`SeedVR2`)**: `1344×768` → `1.5×` (`2016×1152`) 또는 `2×` 업스케일로 선화와 질감을 선명하게 보정.
   - **옵션 B (`LTX-2.5` 2-Stage Refine)**: `ComfyUI >= 0.34.0` 환경에서 `T8mars/comfyui-minimax-h3-audio-T8` + `Lightricks/LTX-2.5` 파이프라인 사용 시 **반드시 `sigma = 0.78` 적용** (공식 기본값 `0.909` 사용 시 캐릭터 얼굴이 변형되고 배경이 일렁이는 현상 발생).
2. **프레임 보간 (`24 fps → 48 fps`)**:
   - `ComfyUI-Frame-Interpolation` (`RIFE`)으로 영상 프레임을 2배(`48 fps`) 보간한 뒤, 원본 MiniMax H3의 `32 kHz` 스테레오 오디오 트랙을 무손실로 재결합합니다:
     ```bash
     ffmpeg -y -i shot01_upscaled_48fps_silent.mp4 -i shot01_768p_24fps.mp4 \
       -map 0:v:0 -map 1:a:0 -c:v libx264 -crf 16 -preset slow -c:a copy \
       shot01_final_48fps.mp4
     ```
3. **다중 컷 최종 마스터 합본**:
   - 모든 컷의 해상도·FPS·코덱·오디오 샘플레이트를 통일한 뒤 `ffmpeg`로 이어붙입니다:
     ```bash
     cat << 'EOF' > /tmp/concat_list.txt
     file '/content/ComfyUI/output/shot01_final.mp4'
     file '/content/ComfyUI/output/shot02_final.mp4'
     file '/content/ComfyUI/output/shot03_final.mp4'
     EOF
     ffmpeg -y -f concat -safe 0 -i /tmp/concat_list.txt -c copy /content/ComfyUI/output/final_master.mp4
     ```
   - 합본 완료 후에도 **Google Drive 백업 + `colab download` 회수**를 수행하고, **G4는 끄지 않고 대기**합니다.

---

## 8. 새 클라우드 세션 복붙용 시작 프롬프트 예시 & 종료 오더

### 8.1 새 세션 시작용 사용자 프롬프트 예시

#### ① 기본 컨펌 모드 (가로 `16:9` 애니메이션 — 추천)
```text
README.md 읽고 그대로 파이프라인 시작해.
주제는 [사이버펑크 서울의 비 오는 밤거리를 달리는 고양이 마법소녀 3컷 오프닝, 한국어 대사 포함]이야.
먼저 터미널 백그라운드로 코랩 G4(최대 45분) 할당 대기 걸어두고, 기다리는 동안 Flow에서 나노바나나 Pro로 16:9 시안 뽑아서 나한테 먼저 보여줘. 렌더링 끝나도 G4는 절대 끄지 마.
```

#### ② 세로형 쇼츠/릴스 모드 (`9:16`)
```text
README.md 규칙대로 진행해. 비율은 9:16 세로형으로 맞춰줘.
주제는 [중세 판타지 대장간에서 전설의 검을 벼리는 드워프 장인 2컷]이고, G4 대기 걸면서 Flow 나노바나나 Pro 시안 먼저 뽑아서 컨펌 받아줘.
```

#### ③ 완전 무인 논스톱 모드 (`"무인으로 끝까지 해"`)
```text
README.md 읽고 무인으로 끝까지 해.
주제는 [해질녘 바닷가 기차역을 스쳐 지나가는 청춘 애니메이션 2컷]이고, G4 대기하면서 Flow 나노바나나 Pro 시안 뽑고 컨펌 묻지 말고 바로 FL2VA 768p 24fps 네이티브 오디오 영상으로 뽑아서 드라이브 백업 및 세션 회수해 줘. 끝나도 G4는 켜둔 채로 결과 보고해.
```

### 8.2 G4 유휴(Idle) 만료 방지 Keep-Alive 프로토콜 (필수)

Colab 유료 GPU 런타임이라도 **약 60~90분 이상 아무 코드 실행(`colab exec`) 없이 유휴 상태로 방치되면 Colab 서버가 자동으로 런타임을 회수(`stale local session` 정리)** 합니다. G4 할당 직후(또는 렌더링 완료 후 대기 상태 전환 시) 반드시 [`scripts/keepalive_g4.sh`](scripts/keepalive_g4.sh) 백그라운드 데몬을 가동해 유휴 만료를 방지하십시오.

- **동작 방식**:
  1. `10분(600초)` 간격으로 `colab exec -s h3-g4`를 호출해 가벼운 Python 하트비트를 실행함으로써 Jupyter 커널 `last_activity` 타이머를 갱신합니다.
  2. 일시적 소켓 끊김 시 `colab-cli`가 `~/.config/colab-cli/sessions.json`에서 세션을 지우는 문제를 `/tmp/colab_sessions_backup.json` 병합으로 자동 복구하고, 필요 시 `colab restart-kernel -s h3-g4`로 복원합니다(`start_new_session=True`로 실행 중인 백그라운드 렌더·ComfyUI·Drive 마운트는 유지됨).
  3. 서버 측에서도 세션이 완전히 사라진 경우(`colab sessions` 미존재)에만 루프를 자동 종료합니다. *(단, Colab 정책상 최대 런타임 수명(보통 24시간) 도달이나 서버 점검 회수는 예외입니다.)*

```bash
# 1. G4 할당 직후 Keep-Alive 데몬 시작 (600초 간격, IsDaemon: true 또는 nohup)
chmod +x scripts/keepalive_g4.sh
nohup bash scripts/keepalive_g4.sh h3-g4 600 >/dev/null 2>&1 &

# 2. 동작 로그 확인
tail -n 20 /tmp/keepalive_h3-g4.log
```

### 8.3 G4 세션 최종 종료 오더 (사용자 명시 지시 시에만 실행)

사용자가 `"이제 G4 꺼"`, `"코랩 세션 종료해"`라고 명시적으로 오더를 내렸을 때만 Keep-Alive 데몬을 먼저 중지한 뒤 세션을 종료하고, 활성 세션이 `0`개인지 확인하여 보고합니다.

```bash
# Keep-Alive 데몬 종료 후 Colab 세션 종료
if [ -f /tmp/keepalive_h3-g4.pid ]; then kill "$(cat /tmp/keepalive_h3-g4.pid)" 2>/dev/null || true; fi
colab stop -s h3-g4
colab sessions
colab usage
```
