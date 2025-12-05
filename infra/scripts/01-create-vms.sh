#!/usr/bin/env bash
set -euo pipefail

# UTM VM 생성 스크립트
# vm-config.yaml 설정을 기반으로 UTM VM을 생성합니다
# 참고: UTM CLI 지원이 제한적이므로 이 스크립트는 가이드를 제공합니다

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
PROJECT_ROOT="$(cd "${SCRIPT_DIR}/../.." && pwd)"
CONFIG_FILE="${PROJECT_ROOT}/infra/vm-config.yaml"

# 출력 색상 설정
RED='\033[0;31m'
GREEN='\033[0;32m'
YELLOW='\033[1;33m'
BLUE='\033[0;34m'
NC='\033[0m' # 색상 없음

log_info() {
    echo -e "${GREEN}[INFO]${NC} $1"
}

log_warn() {
    echo -e "${YELLOW}[WARN]${NC} $1"
}

log_error() {
    echo -e "${RED}[ERROR]${NC} $1"
}

log_step() {
    echo -e "${BLUE}[STEP]${NC} $1"
}

# UTM 설치 확인
if [[ ! -d "/Applications/UTM.app" ]]; then
    log_error "UTM이 설치되어 있지 않습니다. https://mac.getutm.app/ 에서 설치해주세요"
    exit 1
fi

log_info "UTM이 설치되어 있습니다"

# 설정 파일 파싱 (yq 필요)
if ! command -v yq &> /dev/null; then
    log_warn "yq가 설치되어 있지 않습니다. 설치: brew install yq"
    log_warn "수동 설정으로 진행합니다..."
    USE_YQ=false
else
    USE_YQ=true
fi

# 설정값 읽기 함수
get_config_value() {
    local key=$1
    if [[ "$USE_YQ" == "true" ]]; then
        yq eval "$key" "$CONFIG_FILE"
    else
        echo ""
    fi
}

# VM 설정 읽기
if [[ "$USE_YQ" == "true" ]]; then
    MASTER_NAME=$(yq eval '.vms[0].name' "$CONFIG_FILE")
    MASTER_CPU=$(yq eval '.vms[0].cpu' "$CONFIG_FILE")
    MASTER_MEM=$(yq eval '.vms[0].memory' "$CONFIG_FILE")
    MASTER_DISK=$(yq eval '.vms[0].disk' "$CONFIG_FILE")
    MASTER_IP=$(yq eval '.vms[0].ip' "$CONFIG_FILE")

    WORKER_NAME=$(yq eval '.vms[1].name' "$CONFIG_FILE")
    WORKER_CPU=$(yq eval '.vms[1].cpu' "$CONFIG_FILE")
    WORKER_MEM=$(yq eval '.vms[1].memory' "$CONFIG_FILE")
    WORKER_DISK=$(yq eval '.vms[1].disk' "$CONFIG_FILE")
    WORKER_IP=$(yq eval '.vms[1].ip' "$CONFIG_FILE")

    ISO_PATH=$(yq eval '.os.iso_path' "$CONFIG_FILE")
    ARCH=$(yq eval '.os.arch' "$CONFIG_FILE")
else
    # Default values
    MASTER_NAME="k8s-master01"
    MASTER_CPU=4
    MASTER_MEM=8192
    MASTER_DISK=100
    MASTER_IP="192.168.64.10"

    WORKER_NAME="k8s-worker01"
    WORKER_CPU=4
    WORKER_MEM=8192
    WORKER_DISK=100
    WORKER_IP="192.168.64.11"

    ARCH=$(uname -m)
    [[ "$ARCH" == "arm64" ]] && ARCH="aarch64"

    # 설정 파일에서 ISO 경로를 수동으로 추출
    ISO_PATH=$(grep 'iso_path:' "$CONFIG_FILE" | sed 's/.*iso_path: *"\?\([^"]*\)"\?.*/\1/')
fi

# ISO 경로 확인
if [[ -z "$ISO_PATH" ]]; then
    log_error "vm-config.yaml에 ISO 경로가 설정되지 않았습니다. 다음 명령을 실행하세요: ./00-download-iso.sh"
    exit 1
fi

if [[ ! -f "$ISO_PATH" ]]; then
    log_error "ISO 파일을 찾을 수 없습니다: $ISO_PATH"
    log_error "다음 명령을 실행하세요: ./00-download-iso.sh"
    exit 1
fi

log_info "사용할 ISO: $ISO_PATH"

echo ""
echo -e "${BLUE}═══════════════════════════════════════════════════════════${NC}"
echo -e "${GREEN}  UTM VM 생성 가이드${NC}"
echo -e "${BLUE}═══════════════════════════════════════════════════════════${NC}"
echo ""
echo -e "${YELLOW}참고:${NC} UTM은 완전한 CLI를 지원하지 않습니다."
echo "이 스크립트는 VM을 수동으로 생성하는 가이드를 제공합니다."
echo ""
echo -e "${BLUE}설정 정보:${NC}"
echo "  마스터 노드: $MASTER_NAME"
echo "  - CPU: $MASTER_CPU 코어"
echo "  - 메모리: $MASTER_MEM MB"
echo "  - 디스크: $MASTER_DISK GB"
echo "  - IP: $MASTER_IP"
echo ""
echo "  워커 노드: $WORKER_NAME"
echo "  - CPU: $WORKER_CPU 코어"
echo "  - 메모리: $WORKER_MEM MB"
echo "  - 디스크: $WORKER_DISK GB"
echo "  - IP: $WORKER_IP"
echo ""
echo -e "${BLUE}═══════════════════════════════════════════════════════════${NC}"
echo ""

read -p "Enter 키를 눌러 VM 생성 단계를 확인하세요..."

echo ""
echo -e "${GREEN}VM 생성 단계:${NC}"
echo ""
echo -e "${BLUE}1. 마스터 노드 생성 ($MASTER_NAME):${NC}"
cat << 'EOFSECTION'

   a) UTM 애플리케이션 실행
   b) "Create a New Virtual Machine" 클릭
   c) "Virtualize" (Apple Silicon) 또는 "Emulate" (Intel) 선택
   d) "Linux" 선택
   e) VM 설정:
EOFSECTION
echo "      - Name: $MASTER_NAME"
echo "      - CPU Cores: $MASTER_CPU 코어"
echo "      - Memory: $MASTER_MEM MB"
echo "      - Boot ISO Image: $ISO_PATH"
echo "      - Storage: $MASTER_DISK GB"
cat << 'EOFSECTION'
   f) Network:
      - Mode: Bridged (Advanced) 또는 Shared
      - 나중에 설정할 네트워크 인터페이스를 기억해두세요
   g) "Save" 클릭
EOFSECTION

echo ""
echo -e "${BLUE}2. 워커 노드 생성 ($WORKER_NAME):${NC}"
echo ""
echo "   동일한 단계를 반복하되 다음 설정 사용:"
echo "      - Name: $WORKER_NAME"
echo "      - CPU Cores: $WORKER_CPU 코어"
echo "      - Memory: $WORKER_MEM MB"
echo "      - Boot ISO Image: $ISO_PATH"
echo "      - Storage: $WORKER_DISK GB"
echo ""
echo -e "${BLUE}3. 양쪽 VM에 Rocky Linux 설치:${NC}"
cat << 'EOFSECTION'

   a) VM 실행 (UTM에서 해당 VM 선택 후 ▶ Run 버튼 클릭)
   b) Rocky Linux 설치 진행:
      - "Install Rocky Linux 9" 선택
      - Language: English
      - Installation Destination: 디스크 선택, Automatic partitioning
      - Network & Hostname:
        * 네트워크 인터페이스 활성화 (ON으로 설정)
EOFSECTION
echo "        * 호스트명 설정 (예: $MASTER_NAME)"
echo "        * 고정 IP 설정:"
echo "          - Master: $MASTER_IP"
echo "          - Worker: $WORKER_IP"
cat << 'EOFSECTION'
          - Netmask: 255.255.255.0
          - Gateway: 192.168.64.1
          - DNS: 8.8.8.8
      - Software Selection: Minimal Install
      - Root Password: 강력한 비밀번호 설정
      - User Creation: "rocky" 사용자 생성 (sudo 권한 부여)
   c) Begin Installation 클릭
   d) 설치 완료 후 재부팅
EOFSECTION

echo ""
echo -e "${BLUE}4. 설치 후 초기 설정:${NC}"
echo ""
echo "   각 VM에서 첫 부팅 후 다음 명령 실행:"
echo ""
echo -e "   ${YELLOW}# SSH 활성화${NC}"
cat << 'EOFSECTION'
   sudo systemctl enable --now sshd
EOFSECTION
echo ""
echo -e "   ${YELLOW}# 시스템 업데이트${NC}"
cat << 'EOFSECTION'
   sudo dnf update -y
EOFSECTION
echo ""
echo -e "   ${YELLOW}# 필수 패키지 설치${NC}"
cat << 'EOFSECTION'
   sudo dnf install -y curl wget tar gzip
EOFSECTION
echo ""
echo -e "   ${YELLOW}# SSH 키 설정 (호스트 머신에서 실행)${NC}"
echo "   # SSH 공개키를 VM에 복사"
echo "   ssh-copy-id rocky@$MASTER_IP"
echo "   ssh-copy-id rocky@$WORKER_IP"
echo ""
echo -e "${BLUE}5. VM 확인:${NC}"
echo ""
echo "   SSH 연결 테스트:"
echo -e "   ${YELLOW}ssh rocky@$MASTER_IP${NC}"
echo -e "   ${YELLOW}ssh rocky@$WORKER_IP${NC}"
echo ""
echo -e "${BLUE}═══════════════════════════════════════════════════════════${NC}"
echo ""
echo -e "${GREEN}다음 단계:${NC}"
echo "VM 생성 및 SSH 접속이 가능하면 다음 명령을 실행하세요:"
echo -e "  ${YELLOW}./02-prepare-nodes.sh${NC}"
echo ""
echo "이 스크립트는 RKE2 설치를 위한 노드 준비 작업을 수행합니다."
echo ""
echo -e "${BLUE}═══════════════════════════════════════════════════════════${NC}"
echo ""


# VM 생성 체크리스트 생성
CHECKLIST_FILE="${PROJECT_ROOT}/infra/vm-creation-checklist.txt"
cat > "$CHECKLIST_FILE" << EOF
UTM VM 생성 체크리스트
=====================

[ ] Rocky Linux ISO 다운로드 (00-download-iso.sh)
[ ] 마스터 VM 생성: $MASTER_NAME
    [ ] CPU: $MASTER_CPU 코어
    [ ] 메모리: $MASTER_MEM MB
    [ ] 디스크: $MASTER_DISK GB
    [ ] Rocky Linux 설치
    [ ] 고정 IP 설정: $MASTER_IP
    [ ] SSH 활성화
    [ ] SSH 연결 테스트

[ ] 워커 VM 생성: $WORKER_NAME
    [ ] CPU: $WORKER_CPU 코어
    [ ] 메모리: $WORKER_MEM MB
    [ ] 디스크: $WORKER_DISK GB
    [ ] Rocky Linux 설치
    [ ] 고정 IP 설정: $WORKER_IP
    [ ] SSH 활성화
    [ ] SSH 연결 테스트

[ ] 양쪽 VM에 SSH 키 복사
[ ] 호스트 머신의 /etc/hosts 업데이트:
    $MASTER_IP    $MASTER_NAME
    $WORKER_IP    $WORKER_NAME

[ ] 다음 스크립트 실행: ./02-prepare-nodes.sh
EOF

log_info "체크리스트 저장됨: $CHECKLIST_FILE"
log_info "VM 생성 가이드 완료!"
