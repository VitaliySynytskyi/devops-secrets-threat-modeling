# Metrics Methodology — Experimental Research

## 1. Research Questions

| #  | Question                                                                                     |
|----|----------------------------------------------------------------------------------------------|
| RQ1| What is the latency overhead of Vault dynamic secrets compared to static secrets?            |
| RQ2| How does TTL duration affect the blast radius of a compromised credential?                   |
| RQ3| What is the CPU/memory overhead of a Vault Agent sidecar on application pods?                |
| RQ4| How effective are shift-left scanning tools at detecting hardcoded secrets?                   |
| RQ5| Does Policy-as-Code (OPA/Conftest) prevent security misconfigurations in Terraform and K8s?  |

---

## 2. Metrics Definition

### 2.1 Vault Latency (RQ1)

| Metric               | Unit | Tool     | Description                              |
|----------------------|------|----------|------------------------------------------|
| KV Read Latency p50  | ms   | vegeta   | Median time to read a KV v2 secret       |
| KV Read Latency p99  | ms   | vegeta   | 99th percentile read latency             |
| KV Write Latency p50 | ms   | vegeta   | Median time to write a KV v2 secret      |
| DB Cred Latency p50  | ms   | vegeta   | Median time to generate dynamic DB cred  |
| DB Cred Latency p99  | ms   | vegeta   | 99th percentile dynamic cred latency     |
| Throughput            | rps  | vegeta   | Maximum sustainable request rate         |

**Methodology**: `benchmarks/vault-latency/bench.sh`
- Target rates: 10, 50, 100, 200, 500 req/s
- Duration: 30s per rate
- 3 test types: KV read, KV write, dynamic DB creds
- Output: vegeta binary files → analyzed with `analyze.py`

### 2.2 Time-to-Credential (RQ1)

| Metric               | Unit | Tool             | Description                              |
|----------------------|------|------------------|------------------------------------------|
| Dynamic TTC          | ms   | Python script    | K8s auth + Vault API + DB connect        |
| Static TTC           | ms   | Python script    | File read + DB connect                   |
| Auth overhead         | ms   | Python script    | Vault K8s auth alone                     |
| Cred generation       | ms   | Python script    | Vault database/creds alone               |

**Methodology**: `benchmarks/ttc/`
- 50 iterations each (dynamic vs static)
- Statistics: mean, median, p95, p99, stddev
- Breakdown: auth_ms + cred_ms + db_connect_ms = total_ms
- Both scripts run inside EKS pods (same network path)

### 2.3 Blast Radius (RQ2)

| Metric                    | Unit  | Tool          | Description                         |
|---------------------------|-------|---------------|-------------------------------------|
| Exposure Duration (mean)  | hours | Monte Carlo   | Average valid window after theft    |
| Exposure Duration (p95)   | hours | Monte Carlo   | 95th percentile valid window        |
| Blast Radius Score        | 1-10  | Expert model  | Multi-dimensional impact score      |
| Total Blast Radius        | 6-60  | Expert model  | Sum across 6 dimensions             |

**Methodology**: `benchmarks/blast-radius/`
- `scope-analysis.py`: Expert-scored model (6 dimensions × 4 approaches)
- `ttl-analysis.py`: Monte Carlo simulation (1000 runs per strategy)
- Strategies: Static, Manual 90d, AWS SM 30d, Vault 24h, Vault 1h
- Outputs: Radar chart, bar chart, timeline visualization

### 2.4 Sidecar Overhead (RQ3)

| Metric                 | Unit    | Source      | Description                          |
|------------------------|---------|-------------|--------------------------------------|
| Sidecar CPU usage      | cores   | Prometheus  | Vault Agent container CPU rate       |
| Sidecar memory         | MiB     | Prometheus  | Vault Agent working set memory       |
| Sidecar CPU % of pod   | %       | Prometheus  | Overhead relative to total pod       |
| Sidecar memory % of pod| %       | Prometheus  | Memory overhead relative to pod      |
| Pod startup time       | seconds | Prometheus  | Ready time − created time            |
| Flask latency impact   | ms      | Prometheus  | p95 latency with vs without sidecar  |

**Methodology**: `benchmarks/overhead/`
- PromQL queries in `prometheus-queries.md`
- Automated collection via `collect-metrics.sh`
- Compare two deployments: with sidecar vs without sidecar
- Sampling: 5-minute rate windows

### 2.5 Shift-Left Effectiveness (RQ4)

| Metric               | Tool        | Description                              |
|----------------------|-------------|------------------------------------------|
| True positives       | Gitleaks    | Correctly identified hardcoded secrets   |
| False positives      | Gitleaks    | Flagged non-secrets                      |
| Scan time            | Gitleaks    | PR gate execution time                   |
| Verified secrets     | TruffleHog  | Secrets confirmed reachable/valid        |
| Deep scan time       | TruffleHog  | Full repo scan duration                  |

**Methodology**: GitHub Actions workflow `shift-left-scan.yaml`
- Inject test secrets into a branch
- Measure detection rate and scan time
- Compare: Gitleaks (regex) vs TruffleHog (verification)

### 2.6 Policy-as-Code (RQ5)

| Metric               | Tool     | Description                              |
|----------------------|----------|------------------------------------------|
| Violations caught    | Conftest | Terraform plan violations blocked        |
| K8s violations       | Conftest | Manifest violations blocked              |
| False negatives      | Manual   | Misconfigurations not caught             |
| Pipeline gate time   | CI       | Conftest execution time in pipeline      |

**Methodology**: GitHub Actions workflow `policy-check.yaml`
- 3 Terraform policies: deny_public_rds, require_encryption, deny_wildcard_iam
- 3 K8s policies: deny_privileged, require_vault_annotations, deny_host_network

---

## 3. Experimental Setup

### Environment

| Component         | Specification                          |
|-------------------|----------------------------------------|
| AWS Region        | eu-central-1                           |
| EKS Version       | 1.31                                   |
| Node Type         | t3.medium (2 vCPU, 4 GiB)             |
| Node Count        | 2–4 (autoscaling)                      |
| Vault Version     | 1.17.6 (HA, 3 replicas)               |
| RDS Instance      | db.t3.micro, PostgreSQL 16.4           |

### Test Sequence

1. Deploy infrastructure via Terragrunt
2. Verify Vault HA health (all 3 nodes)
3. Deploy Flask app with Vault sidecar
4. Run vault-latency benchmarks
5. Run TTC benchmarks (dynamic + static)
6. Collect sidecar overhead metrics (15-min window)
7. Run pentesting suite
8. Run blast-radius analysis
9. Collect shift-left and policy-check metrics from CI
10. Destroy infrastructure

### Repeatability

- All benchmarks use fixed random seeds where applicable
- Environment parameters locked in Terragrunt configs
- Results stored as CSV with timestamps
- Charts generated from data (matplotlib), not manually drawn

---

## 4. Expected Results

| Metric                          | Expected Value     | Justification                    |
|---------------------------------|--------------------|----------------------------------|
| Vault KV read p50               | < 5 ms             | Local Raft, same VPC             |
| Dynamic cred p50                | 20–50 ms           | DB plugin + create user          |
| Static TTC total                | 5–15 ms            | File read (~0.01ms) + DB connect |
| Dynamic TTC total               | 100–300 ms         | Auth + cred + DB connect         |
| Sidecar CPU overhead            | < 15%              | Agent mostly idle between renewals |
| Sidecar memory overhead         | 30–60 MiB          | Vault Agent baseline footprint   |
| Vault dynamic blast radius score| 12/60              | Lowest among all approaches      |
| Gitleaks scan time              | < 30 seconds       | Regex-based, fast                |
| Conftest violations caught      | 6/6                | All test policies should fire    |

---

## 5. Statistical Validity

- **Sample size**: 50 iterations for TTC, 30s × 5 rates for latency
- **Variance control**: Same EKS cluster, sequential test runs
- **Outlier handling**: Report p95/p99 alongside mean/median
- **Reproducibility**: Seeds fixed, configs version-controlled
- **Confidence**: Standard deviation reported for all measurements
