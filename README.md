# RKE2 Kubernetes Cluster on UTM

RKE2로 Kubernetes 1.34.2 클러스터를 UTM 가상환경에 구축하는 프로젝트입니다.

## 프로젝트 구조

```
k8s-cluster/
├── infra/              # UTM VM 인프라 관리
│   ├── vm-config.yaml  # VM 스펙 및 네트워크 설정
│   ├── scripts/        # VM 생성/관리 스크립트
│   └── README.md       # 인프라 설정 가이드
├── rke2/               # RKE2 배포 (Ansible)
│   ├── inventory/      # Ansible 인벤토리
│   ├── playbooks/      # Ansible 플레이북
│   ├── roles/          # Ansible Role
│   └── README.md       # 배포 가이드
├── configs/            # 클러스터 설정
│   └── rke2-config.yaml
└── docs/               # 문서
```

## 시스템 요구사항

### 호스트 시스템
- macOS (Apple Silicon 또는 Intel)
- UTM 설치
- Ansible 설치

### VM 스펙 (각 노드)
- CPU: 4 cores
- Memory: 8GB
- Disk: 100GB
- OS: Rocky Linux 9.4

## 클러스터 구성

- **Master Node**: k8s-master01 (192.168.64.10)
- **Worker Node**: k8s-worker01 (192.168.64.11)
- **Kubernetes Version**: 1.34.2
- **CNI**: Cilium

## 설치 단계

### 1. 인프라 준비 (UTM VM)
```bash
cd infra/
# 스크립트 실행 (추후 추가 예정)
```

### 2. RKE2 배포
```bash
cd rke2/
ansible-playbook -i inventory/hosts.ini playbooks/rke2-install.yaml
```

## 주요 특징

- **멱등성**: Ansible을 사용하여 반복 실행 가능
- **분리된 관리**: 인프라와 배포 스크립트 분리
- **버전 관리**: 설정 파일 기반 버전 관리

## 참고 문서

- [RKE2 공식 문서](https://docs.rke2.io/)
- [Ansible 문서](https://docs.ansible.com/)
- [UTM 문서](https://docs.getutm.app/)
