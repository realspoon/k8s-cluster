# Infrastructure Setup - UTM Virtual Machines

이 디렉토리는 UTM을 사용한 가상 머신 인프라 구성을 관리합니다.

## 파일 구조

```
infra/
├── vm-config.yaml          # VM 스펙 및 네트워크 설정
├── scripts/
│   ├── 00-download-iso.sh  # Rocky Linux ISO 다운로드
│   ├── 01-create-vms.sh    # UTM VM 생성 가이드
│   └── 02-prepare-nodes.sh # 노드 초기 설정 (Ansible)
├── iso/                    # ISO 파일 저장 위치 (자동 생성)
└── README.md
```

## 사전 요구사항

### 필수 소프트웨어
- **UTM**: macOS용 가상화 소프트웨어
  ```bash
  brew install --cask utm
  ```

- **Ansible**: 노드 설정 자동화
  ```bash
  brew install ansible
  ```

- **yq** (선택사항): YAML 파싱 도구
  ```bash
  brew install yq
  ```

### 시스템 요구사항
- macOS (Apple Silicon 또는 Intel)
- 최소 16GB RAM (각 VM에 8GB 할당)
- 최소 250GB 여유 디스크 공간

## 설치 단계

### 1단계: ISO 다운로드

Rocky Linux 9.4 ISO를 다운로드합니다:

```bash
cd scripts/
./00-download-iso.sh
```

**실행 내용:**
- 시스템 아키텍처 자동 감지 (aarch64/x86_64)
- Rocky Linux 9.4 minimal ISO 다운로드
- SHA256 체크섬 검증
- `vm-config.yaml`에 ISO 경로 자동 업데이트

### 2단계: VM 생성

UTM에서 가상 머신을 생성합니다:

```bash
./01-create-vms.sh
```

**이 스크립트는:**
- VM 생성 가이드 제공 (UTM CLI 제한으로 수동 생성 필요)
- 설정 체크리스트 생성
- 네트워크 및 스펙 정보 표시

**수동 작업 필요:**
1. UTM 앱 실행
2. 각 VM 생성 (마스터 1대, 워커 1대)
3. Rocky Linux 설치
4. 정적 IP 설정:
   - Master: `192.168.64.10`
   - Worker: `192.168.64.11`
5. SSH 활성화

### 3단계: 노드 준비

SSH를 통해 노드를 RKE2 설치를 위해 준비합니다:

```bash
# SSH 키 복사 (각 노드)
ssh-copy-id rocky@192.168.64.10
ssh-copy-id rocky@192.168.64.11

# 노드 준비 스크립트 실행
./02-prepare-nodes.sh
```

**자동으로 수행:**
- ✓ 호스트명 설정
- ✓ /etc/hosts 업데이트
- ✓ SELinux 비활성화
- ✓ Firewalld 비활성화
- ✓ Swap 비활성화
- ✓ 커널 모듈 로드 (overlay, br_netfilter)
- ✓ Sysctl 파라미터 설정
- ✓ 필수 패키지 설치
- ✓ RKE2 디렉토리 생성

**멱등성:** 이 스크립트는 여러 번 실행해도 안전합니다.

## 설정 파일

### vm-config.yaml

VM 스펙과 네트워크 설정을 정의합니다:

```yaml
vms:
  - name: k8s-master01
    role: master
    cpu: 4
    memory: 8192  # MB
    disk: 100     # GB
    ip: 192.168.64.10
```

필요에 따라 이 파일을 수정하여 리소스를 조정할 수 있습니다.

## 검증

모든 단계 완료 후 연결 테스트:

```bash
# SSH 연결 테스트
ssh rocky@192.168.64.10
ssh rocky@192.168.64.11

# Ansible ping 테스트
cd ../rke2/
ansible all -i inventory/hosts.ini -m ping
```

## 다음 단계

노드 준비가 완료되면 RKE2 설치를 진행합니다:

```bash
cd ../rke2/
ansible-playbook -i inventory/hosts.ini playbooks/rke2-install.yaml
```

## 문제 해결

### SSH 연결 실패
```bash
# SSH 키 권한 확인
chmod 600 ~/.ssh/id_rsa
chmod 644 ~/.ssh/id_rsa.pub

# known_hosts 초기화
ssh-keygen -R 192.168.64.10
ssh-keygen -R 192.168.64.11
```

### VM 네트워크 문제
- UTM 네트워크 모드 확인 (Bridged 또는 Shared)
- 게이트웨이 주소 확인: `192.168.64.1`
- VM 내부에서 ping 테스트: `ping 8.8.8.8`

### Ansible 실행 오류
```bash
# Ansible 버전 확인
ansible --version  # 2.9 이상 권장

# Python 의존성 설치
pip3 install ansible

# 상세 로그로 실행
ansible-playbook -vvv ...
```

## 참고 자료

- [UTM 공식 문서](https://docs.getutm.app/)
- [Rocky Linux 문서](https://docs.rockylinux.org/)
- [Ansible 문서](https://docs.ansible.com/)
