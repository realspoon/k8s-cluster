#!/usr/bin/env bash
set -euo pipefail

# Rocky Linux ISO 다운로드 스크립트
# Rocky Linux 9.4 ISO를 다운로드하고 체크섬을 검증합니다

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
PROJECT_ROOT="$(cd "${SCRIPT_DIR}/../.." && pwd)"
CONFIG_FILE="${PROJECT_ROOT}/infra/vm-config.yaml"
ISO_DIR="${PROJECT_ROOT}/infra/iso"

# 출력 색상 설정
RED='\033[0;31m'
GREEN='\033[0;32m'
YELLOW='\033[1;33m'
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

# 아키텍처 감지
ARCH=$(uname -m)
if [[ "$ARCH" == "arm64" ]]; then
    ARCH="aarch64"
elif [[ "$ARCH" == "x86_64" ]]; then
    ARCH="x86_64"
else
    log_error "지원하지 않는 아키텍처입니다: $ARCH"
    exit 1
fi

log_info "감지된 아키텍처: $ARCH"

# Rocky Linux 9.7 다운로드 URL
ROCKY_VERSION="9.7"
if [[ "$ARCH" == "aarch64" ]]; then
    ISO_URL="https://download.rockylinux.org/pub/rocky/9/isos/aarch64/Rocky-9.7-aarch64-minimal.iso"
    CHECKSUM_URL="https://download.rockylinux.org/pub/rocky/9/isos/aarch64/CHECKSUM"
else
    ISO_URL="https://download.rockylinux.org/pub/rocky/9/isos/x86_64/Rocky-9.7-x86_64-minimal.iso"
    CHECKSUM_URL="https://download.rockylinux.org/pub/rocky/9/isos/x86_64/CHECKSUM"
fi

ISO_NAME=$(basename "$ISO_URL")
ISO_PATH="${ISO_DIR}/${ISO_NAME}"

# ISO 디렉토리 생성
mkdir -p "$ISO_DIR"

# 이미 ISO 파일이 존재하는지 확인
if [[ -f "$ISO_PATH" ]]; then
    log_warn "ISO 파일이 이미 존재합니다: $ISO_PATH"
    read -p "다시 다운로드하시겠습니까? (y/N): " -n 1 -r
    echo
    if [[ ! $REPLY =~ ^[Yy]$ ]]; then
        log_info "기존 ISO 파일 사용: $ISO_PATH"

        # 설정 파일에 ISO 경로 업데이트
        if command -v yq &> /dev/null; then
            yq eval ".os.iso_path = \"$ISO_PATH\"" -i "$CONFIG_FILE"
            log_info "vm-config.yaml에 ISO 경로가 업데이트되었습니다"
        else
            log_warn "yq를 찾을 수 없습니다. vm-config.yaml을 수동으로 업데이트해주세요:"
            log_warn "  os.iso_path: \"$ISO_PATH\""
        fi

        exit 0
    fi
    rm -f "$ISO_PATH"
fi

# ISO 다운로드
log_info "Rocky Linux $ROCKY_VERSION ($ARCH) 다운로드 중..."
log_info "URL: $ISO_URL"
log_info "저장 위치: $ISO_PATH"

if command -v curl &> /dev/null; then
    curl -L -o "$ISO_PATH" --progress-bar "$ISO_URL"
elif command -v wget &> /dev/null; then
    wget -O "$ISO_PATH" "$ISO_URL"
else
    log_error "curl 또는 wget이 설치되어 있지 않습니다. 둘 중 하나를 설치해주세요."
    exit 1
fi

# 체크섬 파일 다운로드
log_info "체크섬 파일 다운로드 중..."
CHECKSUM_FILE="${ISO_DIR}/CHECKSUM"
if command -v curl &> /dev/null; then
    curl -sL -o "$CHECKSUM_FILE" "$CHECKSUM_URL"
else
    wget -q -O "$CHECKSUM_FILE" "$CHECKSUM_URL"
fi

# 체크섬 검증
log_info "ISO 체크섬 검증 중..."
cd "$ISO_DIR"

if command -v sha256sum &> /dev/null; then
    SHA256_CHECKSUM=$(grep "$ISO_NAME" CHECKSUM | grep SHA256 | awk '{print $4}')
    CALCULATED_CHECKSUM=$(sha256sum "$ISO_NAME" | awk '{print $1}')

    if [[ "$SHA256_CHECKSUM" == "$CALCULATED_CHECKSUM" ]]; then
        log_info "체크섬 검증 성공!"
    else
        log_error "체크섬 검증 실패!"
        log_error "예상값: $SHA256_CHECKSUM"
        log_error "실제값: $CALCULATED_CHECKSUM"
        exit 1
    fi
else
    log_warn "sha256sum을 찾을 수 없습니다. 체크섬 검증을 건너뜁니다."
fi

cd - > /dev/null

# 설정 파일에 ISO 경로 업데이트
if command -v yq &> /dev/null; then
    yq eval ".os.iso_path = \"$ISO_PATH\"" -i "$CONFIG_FILE"
    log_info "vm-config.yaml에 ISO 경로가 업데이트되었습니다"
else
    log_warn "yq를 찾을 수 없습니다. vm-config.yaml을 수동으로 업데이트해주세요:"
    log_warn "  os.iso_path: \"$ISO_PATH\""
fi

log_info "ISO 다운로드가 완료되었습니다!"
log_info "ISO 위치: $ISO_PATH"
