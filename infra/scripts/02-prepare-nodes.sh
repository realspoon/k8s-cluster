#!/usr/bin/env bash
set -euo pipefail

# 노드 준비 스크립트
# RKE2 설치를 위해 Rocky Linux 노드를 준비합니다
# VM 생성 및 SSH 접속이 가능한 상태에서 실행해야 합니다

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
PROJECT_ROOT="$(cd "${SCRIPT_DIR}/../.." && pwd)"
INVENTORY_FILE="${PROJECT_ROOT}/rke2/inventory/hosts.ini"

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

# Ansible 설치 확인
if ! command -v ansible &> /dev/null; then
    log_error "Ansible이 설치되어 있지 않습니다. 다음 명령으로 설치하세요:"
    echo "  macOS: brew install ansible"
    echo "  Linux: pip3 install ansible"
    exit 1
fi

log_info "Ansible 버전: $(ansible --version | head -n1)"

# 인벤토리 파일 확인
if [[ ! -f "$INVENTORY_FILE" ]]; then
    log_error "인벤토리 파일을 찾을 수 없습니다: $INVENTORY_FILE"
    exit 1
fi

log_info "사용 중인 인벤토리: $INVENTORY_FILE"

# SSH 연결 테스트
log_step "모든 노드에 대한 SSH 연결 테스트 중..."

if ! ansible all -i "$INVENTORY_FILE" -m ping; then
    log_error "SSH 연결 테스트 실패. 다음을 확인하세요:"
    echo "  1. VM이 실행 중인지 확인"
    echo "  2. SSH 키가 복사되었는지 확인 (ssh-copy-id)"
    echo "  3. 인벤토리의 IP 주소가 올바른지 확인"
    exit 1
fi

log_info "SSH 연결 테스트 통과!"

# 노드 준비를 위한 임시 플레이북 생성
TEMP_PLAYBOOK="/tmp/prepare-nodes-$(date +%s).yaml"

cat > "$TEMP_PLAYBOOK" << 'EOF'
---
- name: Prepare nodes for RKE2 installation
  hosts: all
  become: true
  gather_facts: true

  tasks:
    - name: Set hostname
      hostname:
        name: "{{ inventory_hostname }}"

    - name: Update /etc/hosts
      lineinfile:
        path: /etc/hosts
        line: "{{ hostvars[item]['ansible_host'] }} {{ item }}"
        state: present
      loop: "{{ groups['all'] }}"

    - name: Disable SELinux (required for RKE2)
      selinux:
        state: disabled
      when: ansible_selinux.status != 'disabled'

    - name: Disable firewalld
      systemd:
        name: firewalld
        state: stopped
        enabled: false
      ignore_errors: true

    - name: Disable swap
      shell: |
        swapoff -a
        sed -i '/swap/d' /etc/fstab
      args:
        executable: /bin/bash

    - name: Load kernel modules
      modprobe:
        name: "{{ item }}"
        state: present
      loop:
        - overlay
        - br_netfilter

    - name: Persist kernel modules
      copy:
        dest: /etc/modules-load.d/rke2.conf
        content: |
          overlay
          br_netfilter

    - name: Set sysctl parameters for Kubernetes
      sysctl:
        name: "{{ item.name }}"
        value: "{{ item.value }}"
        state: present
        reload: true
        sysctl_file: /etc/sysctl.d/99-kubernetes.conf
      loop:
        - { name: 'net.bridge.bridge-nf-call-iptables', value: '1' }
        - { name: 'net.bridge.bridge-nf-call-ip6tables', value: '1' }
        - { name: 'net.ipv4.ip_forward', value: '1' }

    - name: Install required packages
      dnf:
        name:
          - curl
          - wget
          - tar
          - gzip
          - iptables
          - container-selinux
          - policycoreutils-python-utils
        state: present
        update_cache: true

    - name: Update all packages
      dnf:
        name: '*'
        state: latest
        update_cache: true

    - name: Create RKE2 directories
      file:
        path: "{{ item }}"
        state: directory
        mode: '0755'
      loop:
        - /etc/rancher/rke2
        - /var/lib/rancher/rke2

    - name: Check if reboot is required
      stat:
        path: /var/run/reboot-required
      register: reboot_required

    - name: Notify if reboot is needed
      debug:
        msg: "A reboot may be required after kernel updates"
      when: reboot_required.stat.exists

- name: Display node information
  hosts: all
  gather_facts: true
  tasks:
    - name: Show node info
      debug:
        msg:
          - "Hostname: {{ inventory_hostname }}"
          - "IP Address: {{ ansible_host }}"
          - "OS: {{ ansible_distribution }} {{ ansible_distribution_version }}"
          - "Kernel: {{ ansible_kernel }}"
          - "Architecture: {{ ansible_architecture }}"
EOF

log_step "노드 준비 플레이북 실행 중..."

ansible-playbook -i "$INVENTORY_FILE" "$TEMP_PLAYBOOK"

# 정리
rm -f "$TEMP_PLAYBOOK"

echo ""
echo -e "${GREEN}═══════════════════════════════════════════════════════════${NC}"
echo -e "${GREEN}  노드 준비 완료!${NC}"
echo -e "${GREEN}═══════════════════════════════════════════════════════════${NC}"
echo ""
echo -e "${BLUE}수행된 작업:${NC}"
echo "  ✓ 호스트명 설정"
echo "  ✓ /etc/hosts 업데이트"
echo "  ✓ SELinux 비활성화"
echo "  ✓ Firewalld 비활성화"
echo "  ✓ Swap 비활성화"
echo "  ✓ 커널 모듈 로드 (overlay, br_netfilter)"
echo "  ✓ Kubernetes용 sysctl 파라미터 설정"
echo "  ✓ 필수 패키지 설치"
echo "  ✓ 모든 패키지 업데이트"
echo "  ✓ RKE2 디렉토리 생성"
echo ""
echo -e "${YELLOW}중요 사항:${NC}"
echo "  - SELinux가 비활성화되었습니다 (RKE2 요구사항)"
echo "  - Firewalld가 비활성화되었습니다"
echo "  - 커널이 업데이트된 경우 재부팅을 권장합니다"
echo ""
echo -e "${BLUE}다음 단계:${NC}"
echo -e "  1. ${YELLOW}(권장)${NC} 모든 노드 재부팅:"
echo -e "     ${GREEN}ansible all -i ${INVENTORY_FILE} -b -m reboot${NC}"
echo ""
echo "  2. 재부팅 후 RKE2 설치 진행:"
echo -e "     ${GREEN}cd ../../rke2${NC}"
echo -e "     ${GREEN}ansible-playbook -i inventory/hosts.ini playbooks/rke2-install.yaml${NC}"
echo ""
echo -e "${GREEN}═══════════════════════════════════════════════════════════${NC}"
echo ""

log_info "노드 준비 스크립트 완료!"

# 재부팅 확인
read -p "지금 모든 노드를 재부팅하시겠습니까? (y/N): " -n 1 -r
echo
if [[ $REPLY =~ ^[Yy]$ ]]; then
    log_step "모든 노드 재부팅 중..."
    ansible all -i "$INVENTORY_FILE" -b -m reboot -a "reboot_timeout=300"
    log_info "노드가 재부팅되었습니다!"
    log_info "노드가 다시 온라인 상태가 될 때까지 대기 중 (30초)..."
    sleep 30
    ansible all -i "$INVENTORY_FILE" -m ping
fi
