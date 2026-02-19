# Threat Models and Risk Analysis for Secrets in DevOps Processes

> **Diploma project** — Infrastructure testbed demonstrating secure secret management patterns using HashiCorp Vault, AWS, and Kubernetes.

## Architecture Overview

```
┌─────────────────────────────────────────────────────────────────┐
│                        GitHub Actions                           │
│  ┌──────────┐  ┌──────────────┐  ┌────────────┐  ┌──────────┐ │
│  │ Gitleaks  │  │  TruffleHog  │  │  Conftest   │  │  CD/IaC  │ │
│  │ (PR gate) │  │  (verified)  │  │  (OPA/Rego) │  │  deploy  │ │
│  └──────────┘  └──────────────┘  └────────────┘  └──────────┘ │
└─────────────────────────────────────────────────────────────────┘
                              │
                    Terragrunt apply
                              ▼
┌─────────────────── AWS (eu-central-1) ──────────────────────────┐
│                                                                  │
│  ┌──────────── EKS Cluster (v1.31) ──────────────────────────┐  │
│  │                                                            │  │
│  │  ┌─────────── namespace: vault ────────────────────────┐  │  │
│  │  │  Vault HA (Raft, 3 replicas)                        │  │  │
│  │  │  ├── Auto-unseal via AWS KMS (IRSA)                 │  │  │
│  │  │  ├── Database Secrets Engine → RDS PostgreSQL        │  │  │
│  │  │  ├── K8s Auth Backend                               │  │  │
│  │  │  └── Audit logging (stdout → CloudWatch)            │  │  │
│  │  └────────────────────────────────────────────────────┘  │  │
│  │                                                            │  │
│  │  ┌─────────── namespace: flask-app ────────────────────┐  │  │
│  │  │  Flask App Deployment                               │  │  │
│  │  │  ├── Vault Agent Sidecar (init + sidecar)           │  │  │
│  │  │  ├── Reads /vault/secrets/db-creds (tmpfs)          │  │  │
│  │  │  └── NetworkPolicy (isolated)                       │  │  │
│  │  └────────────────────────────────────────────────────┘  │  │
│  │                                                            │  │
│  │  ┌─────────── namespace: monitoring ───────────────────┐  │  │
│  │  │  Prometheus + Grafana (kube-prometheus-stack)        │  │  │
│  │  └────────────────────────────────────────────────────┘  │  │
│  └────────────────────────────────────────────────────────────┘  │
│                                                                  │
│  ┌──────────────┐  ┌─────────────────────┐  ┌────────────────┐  │
│  │ RDS Postgres  │  │ AWS Secrets Manager  │  │   AWS KMS      │  │
│  │ (v16.4)       │  │ + Lambda rotation    │  │  (auto-unseal) │  │
│  └──────────────┘  └─────────────────────┘  └────────────────┘  │
└──────────────────────────────────────────────────────────────────┘
```

## Project Structure

```
diploma/
├── terragrunt.hcl              # Root IaC config (S3 state, providers)
├── environments/               # Live infrastructure (Terragrunt)
│   ├── common.hcl
│   └── dev/                    # Dev environment modules
├── modules/                    # Reusable Terraform modules
├── app/                        # Flask web application
├── k8s-manifests/              # Kubernetes manifests
├── .github/workflows/          # CI/CD pipelines
├── policies/opa/               # Policy as Code (OPA/Rego)
├── pentesting/                 # Attack simulation scripts
├── benchmarks/                 # Performance & security metrics
└── docs/                       # Architecture documentation
```

## Quick Start

### Prerequisites

- AWS CLI configured with appropriate credentials
- Terraform >= 1.9.0
- Terragrunt >= 0.68.0
- kubectl
- Helm 3
- Docker
- Python 3.12+

### Deploy Infrastructure

```bash
# 1. Initialize and deploy all modules (dependency order is automatic)
cd environments/dev
terragrunt run-all plan
terragrunt run-all apply

# 2. Configure kubectl
aws eks update-kubeconfig --name diploma-secrets-eks --region eu-central-1

# 3. Initialize Vault
kubectl exec -it vault-0 -n vault -- vault operator init

# 4. Deploy Flask app
kubectl apply -f k8s-manifests/namespaces/
kubectl apply -f k8s-manifests/flask-app/

# 5. Deploy monitoring
helm install monitoring prometheus-community/kube-prometheus-stack \
  -n monitoring --create-namespace \
  -f k8s-manifests/monitoring/prometheus-values.yaml
```

### Run Security Scans

```bash
# Secret scanning (local)
gitleaks detect --source . --verbose

# OPA policy validation
conftest test environments/dev/rds/tfplan.json --policy policies/opa/terraform/
conftest test k8s-manifests/flask-app/*.yaml   --policy policies/opa/kubernetes/
```

### Run Benchmarks

```bash
# Vault latency
./benchmarks/vault-latency/bench.sh

# Time-to-compromise comparison
python benchmarks/ttc/dynamic-secret-ttc.py
python benchmarks/ttc/static-secret-ttc.py
```

## Key Technologies

| Component | Version | Purpose |
|---|---|---|
| Terraform | >= 1.9.0 | Infrastructure as Code |
| Terragrunt | >= 0.68.0 | IaC orchestration, DRY configs |
| HashiCorp Vault | 1.17.6 | Dynamic secrets, encryption |
| AWS EKS | 1.31 | Kubernetes platform |
| AWS RDS PostgreSQL | 16.4 | Application database |
| AWS Secrets Manager | — | Managed secret rotation (comparison) |
| Flask | 3.1.x | Demo web application |
| Conftest / OPA | 0.56.0 | Policy as Code |
| Gitleaks | 8.18.4 | Secret scanning |
| TruffleHog | 3.82.x | Verified secret scanning |
| kube-prometheus-stack | 65.1.1 | Monitoring & metrics |

## License

This project is developed as part of a university diploma thesis.
