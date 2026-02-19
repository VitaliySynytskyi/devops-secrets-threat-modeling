# Architecture — Secrets Management in DevOps

## High-Level Architecture

```
┌──────────────────────────────────────────────────────────────────────┐
│                        GitHub Actions CI/CD                          │
│  ┌──────────┐  ┌──────────┐  ┌───────────┐  ┌───────────────────┐  │
│  │ Shift-Left│  │ Conftest  │  │    CI      │  │       CD          │  │
│  │ (Gitleaks │  │ (OPA/Rego │  │ lint+test  │  │ Terragrunt plan  │  │
│  │ TruffleHog│  │  checks)  │  │ build+push │  │ + apply          │  │
│  └──────────┘  └──────────┘  └───────────┘  └───────────────────┘  │
└────────────────────────────────┬─────────────────────────────────────┘
                                 │
                    ┌────────────▼────────────┐
                    │     AWS Account          │
                    │     eu-central-1         │
                    │                          │
                    │  ┌────────────────────┐  │
                    │  │       VPC           │  │
                    │  │   10.0.0.0/16       │  │
                    │  │                     │  │
                    │  │  ┌──────────────┐   │  │
                    │  │  │ EKS Cluster  │   │  │
                    │  │  │ (K8s 1.31)   │   │  │
                    │  │  │              │   │  │
                    │  │  │ ┌──────────┐ │   │  │
                    │  │  │ │Vault HA  │ │   │  │
                    │  │  │ │(3 nodes) │ │   │  │
                    │  │  │ │Raft+KMS  │ │   │  │
                    │  │  │ └────┬─────┘ │   │  │
                    │  │  │      │       │   │  │
                    │  │  │ ┌────▼─────┐ │   │  │
                    │  │  │ │Flask App │ │   │  │
                    │  │  │ │+ Sidecar │ │   │  │
                    │  │  │ └────┬─────┘ │   │  │
                    │  │  └──────┼───────┘   │  │
                    │  │         │            │  │
                    │  │  ┌──────▼──────┐     │  │
                    │  │  │ RDS Postgres │     │  │
                    │  │  │ (encrypted)  │     │  │
                    │  │  └─────────────┘     │  │
                    │  │                      │  │
                    │  │  ┌───────┐ ┌──────┐  │  │
                    │  │  │  KMS  │ │Secrets│  │  │
                    │  │  │(auto- │ │Manager│  │  │
                    │  │  │unseal)│ │+Lambda│  │  │
                    │  │  └───────┘ └──────┘  │  │
                    │  └────────────────────┘  │
                    └──────────────────────────┘
```

## Component Details

### 1. Network Layer (VPC)

| Parameter       | Value                            |
|-----------------|----------------------------------|
| CIDR            | `10.0.0.0/16`                    |
| AZs             | 3 (`eu-central-1a/b/c`)          |
| Private subnets | `10.0.1.0/24`, `10.0.2.0/24`, `10.0.3.0/24` |
| Public subnets  | `10.0.101.0/24`, `10.0.102.0/24`, `10.0.103.0/24` |
| Database subnets| `10.0.201.0/24`, `10.0.202.0/24`, `10.0.203.0/24` |
| NAT Gateway     | Single (dev), Multi-AZ (prod)    |

### 2. EKS Cluster

| Parameter       | Value                            |
|-----------------|----------------------------------|
| K8s version     | 1.31                             |
| Node type       | t3.medium (managed node group)   |
| Scaling         | 2–4 nodes                        |
| Auth            | IRSA (IAM Roles for Service Accounts) |
| Encryption      | Envelope encryption (KMS)        |
| Logging         | API, audit, authenticator        |
| Network         | VPC-CNI with IRSA role           |

### 3. HashiCorp Vault HA

| Parameter        | Value                            |
|------------------|----------------------------------|
| Version          | 1.17.6                           |
| Helm chart       | 0.28.1                           |
| Storage backend  | Integrated Raft (3 replicas)     |
| Auto-unseal      | AWS KMS                          |
| TLS              | Enabled (internal CA)            |
| Injector         | Vault Agent (Mutating Webhook)   |
| Auth methods     | Kubernetes, Token                |
| Secret engines   | KV v2, Database (PostgreSQL)     |
| Audit backend    | stdout (collected by Prometheus) |

### 4. RDS PostgreSQL

| Parameter       | Value                            |
|-----------------|----------------------------------|
| Engine          | PostgreSQL 16.4                  |
| Instance        | db.t3.micro (dev)                |
| Storage         | 20 GiB, encrypted (KMS)         |
| Network         | Database subnet group, private   |
| Vault-managed   | Dynamic credentials (1h TTL)     |

### 5. AWS Secrets Manager

| Parameter       | Value                            |
|-----------------|----------------------------------|
| Secret type     | RDS master password              |
| Rotation        | Lambda-based, 30-day cycle       |
| Protocol        | 4-step (create/set/test/finish)  |

### 6. Flask Application

| Parameter       | Value                            |
|-----------------|----------------------------------|
| Runtime         | Python 3.12, Flask 3.1.0         |
| Server          | Gunicorn (4 workers)             |
| Secret source   | File (`/vault/secrets/db-creds`) |
| Volume type     | tmpfs (emptyDir medium: Memory)  |
| Metrics         | Prometheus (counter + histogram) |
| Endpoints       | `/`, `/health`, `/data`, `/secret-info`, `/metrics` |

### 7. Monitoring

| Component       | Tool                             |
|-----------------|----------------------------------|
| Metrics         | Prometheus (kube-prometheus-stack 65.1.1) |
| Dashboards      | Grafana                          |
| Vault metrics   | Prometheus scrape + ServiceMonitor |
| App metrics     | Flask prometheus-client           |

## Secret Flow

```
1. Pod created → Vault Agent init container starts
2. Init container authenticates to Vault (K8s auth)
3. Vault validates SA token with K8s API
4. Vault issues client token (scoped to flask-app policy)
5. Init container requests database/creds/flask-app-role
6. Vault generates unique PostgreSQL user + password (TTL: 1h)
7. Credentials rendered to /vault/secrets/db-creds (tmpfs)
8. Flask app reads creds from file
9. Sidecar agent keeps renewing lease & refreshing file
10. On lease expiry, new creds generated, file updated
11. Flask app re-reads creds on next request
```

## Deployment Order (Terragrunt Dependencies)

```
vpc → kms → eks → irsa → rds → vault-ha → vault-config → secrets-manager
```

Each Terragrunt module declares explicit `dependency` blocks with
`mock_outputs` to allow `terragrunt plan` before dependencies exist.

## Security Controls

| Layer          | Control                           |
|----------------|-----------------------------------|
| Network        | Private subnets, security groups, NetworkPolicy |
| Identity       | IRSA (no shared node credentials) |
| Encryption     | KMS (at rest), TLS (in transit)   |
| Secrets        | Vault dynamic, tmpfs, short TTL   |
| Policy         | OPA/Conftest, Pod Security Standards |
| Scanning       | Gitleaks, TruffleHog (shift left) |
| Audit          | Vault audit log, CloudTrail, EKS audit |
