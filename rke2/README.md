# RKE2 Deployment - Ansible Automation

이 디렉토리는 Ansible을 사용한 RKE2 Kubernetes 클러스터 배포를 관리합니다.

## 디렉토리 구조

```
rke2/
├── inventory/
│   └── hosts.ini           # Ansible 인벤토리
├── playbooks/
│   ├── rke2-install.yaml   # RKE2 설치 플레이북
│   └── verify-cluster.yaml # 클러스터 검증 플레이북
├── roles/
│   └── rke2/               # RKE2 설치 Role
│       ├── defaults/       # 기본 변수
│       ├── tasks/          # 설치 태스크
│       ├── templates/      # 설정 템플릿
│       └── handlers/       # 서비스 핸들러
└── README.md
```

## 사전 요구사항

### 1. 인프라 준비 완료
```bash
# infra 디렉토리에서 다음 단계 완료
cd ../infra/scripts/
./00-download-iso.sh        # ISO 다운로드
./01-create-vms.sh          # VM 생성 (수동)
./02-prepare-nodes.sh       # 노드 준비
```

### 2. SSH 접근 확인
```bash
# 모든 노드에 SSH 접근 가능해야 함
ansible all -i inventory/hosts.ini -m ping
```

### 3. 필수 소프트웨어
- Ansible 2.9 이상
- Python 3.x

## 설정 파일

### inventory/hosts.ini
노드 정보를 정의합니다:
```ini
[masters]
k8s-master01 ansible_host=192.168.64.10 ansible_user=rocky

[workers]
k8s-worker01 ansible_host=192.168.64.11 ansible_user=rocky
```

### ../configs/rke2-config.yaml
클러스터 설정을 정의합니다:
```yaml
cluster:
  version: "v1.34.2+rke2r1"
  network:
    plugin: "cilium"
    service_cidr: "10.43.0.0/16"
    cluster_cidr: "10.42.0.0/16"
```

## 사용 방법

### 1. RKE2 설치

전체 클러스터를 설치합니다:

```bash
cd rke2/
ansible-playbook -i inventory/hosts.ini playbooks/rke2-install.yaml
```

**실행 과정:**
1. 마스터 노드에 RKE2 server 설치
2. 워커 노드에 RKE2 agent 설치
3. 클러스터 구성 및 검증

**예상 소요 시간:** 10-15분

### 2. 클러스터 검증

설치 후 클러스터 상태를 확인합니다:

```bash
ansible-playbook -i inventory/hosts.ini playbooks/verify-cluster.yaml
```

**검증 항목:**
- ✓ RKE2 서비스 상태
- ✓ API 서버 health
- ✓ 노드 Ready 상태
- ✓ 시스템 Pod 상태
- ✓ CNI 동작 확인
- ✓ Pod 네트워킹 테스트

### 3. 클러스터 접근

#### Master 노드에서 직접 접근:
```bash
ssh rocky@192.168.64.10
kubectl get nodes
kubectl get pods -A
```

#### 로컬 머신에서 접근:
```bash
# kubeconfig 다운로드
scp rocky@192.168.64.10:~/.kube/config ~/.kube/rke2-config

# kubectl 설정
export KUBECONFIG=~/.kube/rke2-config

# 클러스터 확인
kubectl get nodes
kubectl cluster-info
```

## Ansible Role 상세

### rke2 Role

멱등성을 보장하는 RKE2 설치 Role입니다.

#### 주요 변수 (defaults/main.yaml)

```yaml
rke2_version: "v1.34.2+rke2r1"     # 설치할 버전
rke2_cni: cilium                    # CNI 플러그인
rke2_service_cidr: "10.43.0.0/16"  # 서비스 CIDR
rke2_cluster_cidr: "10.42.0.0/16"  # Pod CIDR
```

#### Tasks 구조

1. **server.yaml** - 마스터 노드 설치
   - RKE2 다운로드 및 설치
   - 설정 파일 생성
   - 서비스 시작
   - 토큰 생성 및 공유

2. **agent.yaml** - 워커 노드 설치
   - RKE2 agent 설치
   - 마스터 연결 설정
   - 서비스 시작

3. **post-install.yaml** - 후처리
   - 환경 변수 설정
   - kubectl 설정

#### 멱등성 보장

이 Role은 다음과 같이 멱등성을 보장합니다:

- ✓ 이미 설치된 버전 확인
- ✓ 설정 변경 시에만 재시작
- ✓ 중복 설치 방지
- ✓ 반복 실행 안전

```bash
# 여러 번 실행해도 안전
ansible-playbook -i inventory/hosts.ini playbooks/rke2-install.yaml
ansible-playbook -i inventory/hosts.ini playbooks/rke2-install.yaml  # OK!
```

## 고급 사용법

### 특정 노드만 설치

```bash
# 마스터 노드만
ansible-playbook -i inventory/hosts.ini playbooks/rke2-install.yaml --limit masters

# 특정 노드만
ansible-playbook -i inventory/hosts.ini playbooks/rke2-install.yaml --limit k8s-worker01
```

### 상세 로그 확인

```bash
# Verbose 모드
ansible-playbook -i inventory/hosts.ini playbooks/rke2-install.yaml -v

# 더 상세한 로그
ansible-playbook -i inventory/hosts.ini playbooks/rke2-install.yaml -vvv
```

### Dry-run 실행

```bash
# Check 모드 (실제 변경 없이 확인)
ansible-playbook -i inventory/hosts.ini playbooks/rke2-install.yaml --check
```

### 설정 변경 및 재배포

`../configs/rke2-config.yaml`을 수정한 후:

```bash
ansible-playbook -i inventory/hosts.ini playbooks/rke2-install.yaml
```

Role이 변경사항을 감지하고 필요한 부분만 업데이트합니다.

## 문제 해결

### 설치 실패 시

```bash
# 서비스 상태 확인
ansible all -i inventory/hosts.ini -b -m shell -a "systemctl status rke2-server || systemctl status rke2-agent"

# 로그 확인
ansible masters -i inventory/hosts.ini -b -m shell -a "journalctl -u rke2-server -n 100"
ansible workers -i inventory/hosts.ini -b -m shell -a "journalctl -u rke2-agent -n 100"
```

### 노드가 Ready 상태가 아닐 때

```bash
# 마스터 노드에서 확인
ssh rocky@192.168.64.10
kubectl get nodes -o wide
kubectl describe node <node-name>

# Pod 상태 확인
kubectl get pods -n kube-system
```

### 네트워크 문제

```bash
# CNI Pod 확인
kubectl get pods -n kube-system -l k8s-app=cilium

# CNI 로그 확인
kubectl logs -n kube-system -l k8s-app=cilium
```

### 재설치

```bash
# RKE2 제거 (각 노드에서)
ansible all -i inventory/hosts.ini -b -m shell -a "
  systemctl stop rke2-server rke2-agent || true
  /usr/local/bin/rke2-uninstall.sh || /usr/local/bin/rke2-agent-uninstall.sh || true
  rm -rf /etc/rancher /var/lib/rancher
"

# 재설치
ansible-playbook -i inventory/hosts.ini playbooks/rke2-install.yaml
```

## 유지보수

### 버전 업그레이드

1. `../configs/rke2-config.yaml`에서 버전 수정:
```yaml
cluster:
  version: "v1.34.3+rke2r1"  # 새 버전
```

2. 플레이북 실행:
```bash
ansible-playbook -i inventory/hosts.ini playbooks/rke2-install.yaml
```

### 노드 추가

1. `inventory/hosts.ini`에 새 노드 추가
2. 인프라 준비 스크립트 실행
3. 플레이북 실행 (새 노드만 대상):
```bash
ansible-playbook -i inventory/hosts.ini playbooks/rke2-install.yaml --limit <new-node>
```

## 참고 자료

- [RKE2 공식 문서](https://docs.rke2.io/)
- [Ansible 문서](https://docs.ansible.com/)
- [Kubernetes 문서](https://kubernetes.io/docs/)
- [Cilium 문서](https://docs.cilium.io/)

## 다음 단계

클러스터가 준비되면:

1. **스토리지 설정** - Persistent Volume 설정
2. **Ingress 설정** - 외부 접근 설정
3. **모니터링** - Prometheus, Grafana 설치
4. **애플리케이션 배포** - 실제 워크로드 배포
