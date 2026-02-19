# Threat Model — Secrets in DevOps Processes

## 1. Overview

This threat model analyses risks associated with storing and using secrets
(credentials, API keys, certificates) across the DevOps lifecycle:
code → build → deploy → runtime → monitor.

**Methodology**: STRIDE + DREAD scoring, mapped to MITRE ATT&CK for
Containers and OWASP Top 10 CI/CD Security Risks.

---

## 2. Assets

| ID  | Asset                      | Sensitivity | Location             |
|-----|----------------------------|-------------|----------------------|
| A1  | Database credentials       | Critical    | Vault / RDS          |
| A2  | Vault root token           | Critical    | Vault cluster        |
| A3  | AWS IAM credentials        | Critical    | IRSA / GitHub OIDC   |
| A4  | K8s service account tokens | High        | Pod mounts           |
| A5  | TLS certificates           | High        | Vault PKI / K8s      |
| A6  | Application source code    | Medium      | GitHub repository    |
| A7  | Terraform state            | High        | S3 (encrypted)       |
| A8  | CI/CD pipeline secrets     | Critical    | GitHub Secrets       |

---

## 3. Threat Actors

| Actor               | Capability | Motivation            | Access Level    |
|----------------------|------------|-----------------------|-----------------|
| External attacker    | High       | Data theft, ransom    | Network         |
| Malicious insider    | High       | Sabotage, profit      | Cluster/repo    |
| Compromised pipeline | Medium     | Supply chain attack   | CI/CD           |
| Misconfigured system | N/A        | N/A (accidental)      | Internal        |

---

## 4. STRIDE Threat Analysis

### 4.1 Spoofing (S)

| ID   | Threat                                     | Target | DREAD | Mitigation                      |
|------|--------------------------------------------|--------|-------|---------------------------------|
| S-01 | Forge K8s SA token to auth with Vault      | A4→A1  | 7.2   | Bound SA, namespace restriction |
| S-02 | Steal OIDC token for AWS access            | A3     | 6.8   | Short-lived tokens, scope limit |
| S-03 | Impersonate CI runner                      | A8     | 7.0   | Ephemeral runners, OIDC auth    |

### 4.2 Tampering (T)

| ID   | Threat                                     | Target | DREAD | Mitigation                      |
|------|--------------------------------------------|--------|-------|---------------------------------|
| T-01 | Modify Terraform state to inject resources | A7     | 8.0   | State encryption, lock, MFA     |
| T-02 | Alter Vault policy to escalate privileges  | A2     | 8.5   | Policy as Code, audit log       |
| T-03 | Poisoned Pipeline Execution (PPE)          | A8     | 8.0   | Branch protection, CODEOWNERS   |

### 4.3 Repudiation (R)

| ID   | Threat                                     | Target | DREAD | Mitigation                      |
|------|--------------------------------------------|--------|-------|---------------------------------|
| R-01 | Disable Vault audit log                    | A2     | 7.5   | Mandatory audit, external sink  |
| R-02 | Delete CloudTrail logs                     | A3     | 7.0   | Log protection, S3 Object Lock  |

### 4.4 Information Disclosure (I)

| ID   | Threat                                     | Target | DREAD | Mitigation                      |
|------|--------------------------------------------|--------|-------|---------------------------------|
| I-01 | Secrets in environment variables           | A1     | 8.5   | File-based (tmpfs) delivery     |
| I-02 | Secrets in container logs                  | A1     | 7.0   | No-log policy, audit framework  |
| I-03 | Secrets in source code (hardcoded)         | A1     | 9.0   | Gitleaks + TruffleHog scanning  |
| I-04 | Secrets in Docker image layers             | A1     | 7.5   | Multi-stage build, no COPY .env |
| I-05 | Memory dump of application process         | A1     | 6.0   | Short TTL, unique creds per pod |
| I-06 | Terraform state contains plaintext secrets | A7     | 8.0   | S3 encryption, state isolation  |

### 4.5 Denial of Service (D)

| ID   | Threat                                     | Target | DREAD | Mitigation                      |
|------|--------------------------------------------|--------|-------|---------------------------------|
| D-01 | Vault cluster outage blocks credential     | A1     | 7.0   | HA (3 nodes), Raft consensus    |
| D-02 | KMS key deletion locks Vault               | A2     | 9.0   | Key rotation, deletion window   |
| D-03 | Lease flood exhausts Vault resources       | A2     | 6.5   | Rate limiting, quota policies   |

### 4.6 Elevation of Privilege (E)

| ID   | Threat                                     | Target | DREAD | Mitigation                      |
|------|--------------------------------------------|--------|-------|---------------------------------|
| E-01 | Container escape to node                   | A1,A4  | 8.5   | Pod Security Standards, no priv |
| E-02 | Vault token with wildcard policy           | A2     | 8.0   | Least privilege, deny wildcard  |
| E-03 | IRSA role with excessive IAM permissions   | A3     | 7.5   | OPA deny_wildcard_iam policy    |

---

## 5. Attack Trees

### 5.1 Database Credential Theft

```
Goal: Obtain production DB credentials
├── 1. Extract from environment variables [I-01]
│   ├── kubectl exec into pod → env
│   └── /proc/1/environ read
├── 2. Extract from source code [I-03]
│   ├── git log --all -S "password"
│   └── Search .env files in repo
├── 3. Extract from CI/CD pipeline [T-03]
│   ├── PPE: inject workflow step
│   └── Extract from runner residual state
├── 4. Extract from Vault [S-01, E-02]
│   ├── Steal SA token → Vault auth
│   └── Exploit wildcard policy
└── 5. Extract from Terraform state [I-06]
    ├── Read S3 bucket directly
    └── terraform state pull
```

### 5.2 Cluster Compromise via Secrets

```
Goal: Full cluster access via secret pivoting
├── 1. Container escape [E-01]
│   ├── Privileged container → nsenter host
│   └── hostPath mount → kubelet creds
├── 2. Service account escalation [S-01]
│   ├── Mount SA token → list secrets
│   └── Pivot to other namespaces
└── 3. Cloud credential theft [S-02]
    ├── IMDS access (169.254.169.254)
    └── IRSA token exchange → AWS API
```

---

## 6. DREAD Scoring Summary

| Threat | Damage | Reproducibility | Exploitability | Affected Users | Discoverability | **Score** |
|--------|--------|-----------------|----------------|----------------|-----------------|-----------|
| I-03   | 10     | 10              | 9              | 8              | 8               | **9.0**   |
| I-01   | 9      | 9               | 8              | 8              | 9               | **8.5**   |
| T-02   | 9      | 8               | 8              | 10             | 8               | **8.5**   |
| E-01   | 9      | 7               | 8              | 9              | 10              | **8.5**   |
| T-01   | 9      | 7               | 8              | 10             | 6               | **8.0**   |
| T-03   | 8      | 8               | 8              | 8              | 8               | **8.0**   |
| I-06   | 9      | 8               | 7              | 8              | 8               | **8.0**   |
| D-02   | 10     | 5               | 6              | 10             | 4               | **7.0**   |

---

## 7. Risk Matrix

```
         ┌───────────────────────────────────────────────┐
         │              IMPACT                            │
         │    Low    Medium    High    Critical           │
 L  High │          │ D-03   │ S-01  │ I-03, T-03       │
 I       ├──────────┼────────┼───────┼──────────────────│
 K  Med  │          │ R-02   │ I-04  │ I-01, E-01, T-02 │
 E       ├──────────┼────────┼───────┼──────────────────│
 L  Low  │          │        │ D-01  │ D-02, T-01       │
 I       ├──────────┼────────┼───────┼──────────────────│
 H  Rare │          │        │ I-05  │ E-02             │
         └───────────────────────────────────────────────┘
```

---

## 8. Mitigation Summary

| Control Category    | Implemented Controls                              |
|---------------------|---------------------------------------------------|
| **Prevention**      | Vault dynamic secrets, tmpfs delivery, OPA policies, shift-left scanning, Pod Security Standards |
| **Detection**       | Vault audit log, Gitleaks/TruffleHog, Prometheus alerts, kube-hunter |
| **Response**        | Automatic lease revocation, Lambda rotation, ephemeral credentials |
| **Recovery**        | Vault HA (Raft), KMS key rotation, S3 state backups |

---

## 9. MITRE ATT&CK Mapping

| MITRE Technique                     | ID          | Threat IDs    |
|--------------------------------------|-------------|---------------|
| Unsecured Credentials               | T1552       | I-01, I-03    |
| Container Escape                     | T1611       | E-01          |
| Steal Application Access Token       | T1528       | S-01, S-02    |
| Supply Chain Compromise              | T1195       | T-03          |
| Data from Cloud Storage              | T1530       | I-06          |
| Modify Cloud Infrastructure          | T1578       | T-01, T-02    |
| Inhibit System Recovery              | T1490       | D-02          |

---

## 10. Residual Risks

| Risk                               | Severity | Justification for acceptance        |
|-------------------------------------|----------|--------------------------------------|
| In-memory secret exposure           | Low      | Short TTL, unique per pod            |
| Vault cluster compromise            | Low      | HA + KMS + audit + restricted access |
| OIDC token replay (short window)    | Low      | 15-minute lifetime, bound claims     |
