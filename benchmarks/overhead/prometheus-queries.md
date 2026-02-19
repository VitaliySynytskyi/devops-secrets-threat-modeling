# Vault Sidecar Overhead — Prometheus Queries

PromQL queries for measuring Vault Agent sidecar overhead on the Flask
application. Execute in Grafana or via Prometheus HTTP API.

## 1. CPU Overhead

### Flask app container CPU (without Vault overhead)

```promql
rate(container_cpu_usage_seconds_total{
  namespace="flask-app",
  pod=~"flask-app-.*",
  container="flask-app"
}[5m])
```

### Vault Agent sidecar CPU

```promql
rate(container_cpu_usage_seconds_total{
  namespace="flask-app",
  pod=~"flask-app-.*",
  container="vault-agent"
}[5m])
```

### Vault Agent init container CPU (one-shot)

```promql
rate(container_cpu_usage_seconds_total{
  namespace="flask-app",
  pod=~"flask-app-.*",
  container="vault-agent-init"
}[5m])
```

### Total pod CPU (app + sidecar)

```promql
sum by (pod) (
  rate(container_cpu_usage_seconds_total{
    namespace="flask-app",
    pod=~"flask-app-.*"
  }[5m])
)
```

### Sidecar CPU as % of total pod CPU

```promql
sum(rate(container_cpu_usage_seconds_total{
  namespace="flask-app", container="vault-agent"
}[5m]))
/
sum(rate(container_cpu_usage_seconds_total{
  namespace="flask-app", pod=~"flask-app-.*"
}[5m]))
* 100
```

---

## 2. Memory Overhead

### Flask app container memory

```promql
container_memory_working_set_bytes{
  namespace="flask-app",
  pod=~"flask-app-.*",
  container="flask-app"
}
```

### Vault Agent sidecar memory

```promql
container_memory_working_set_bytes{
  namespace="flask-app",
  pod=~"flask-app-.*",
  container="vault-agent"
}
```

### Sidecar memory as % of total pod memory

```promql
sum(container_memory_working_set_bytes{
  namespace="flask-app", container="vault-agent"
})
/
sum(container_memory_working_set_bytes{
  namespace="flask-app", pod=~"flask-app-.*"
})
* 100
```

---

## 3. Network Overhead (Vault API calls from sidecar)

### Vault Agent → Vault server request rate

```promql
rate(vault_agent_auth_success{
  namespace="flask-app"
}[5m])
```

### Pod network receive bytes (captures Vault traffic)

```promql
rate(container_network_receive_bytes_total{
  namespace="flask-app",
  pod=~"flask-app-.*"
}[5m])
```

---

## 4. Vault Server Metrics

### Vault request latency by operation

```promql
histogram_quantile(0.99,
  sum(rate(vault_route_rollback_duration_seconds_bucket[5m])) by (le, mount_point)
)
```

### Vault token creation rate (from sidecar renewals)

```promql
rate(vault_token_creation_count[5m])
```

### Vault audit log entry rate

```promql
rate(vault_audit_log_request_count[5m])
```

### Vault lease creation rate

```promql
rate(vault_expire_num_leases[5m])
```

---

## 5. Application Impact

### Flask request latency (includes waiting for DB creds from file)

```promql
histogram_quantile(0.95,
  sum(rate(flask_request_duration_seconds_bucket{
    namespace="flask-app"
  }[5m])) by (le, endpoint)
)
```

### Flask app startup time (from pod ready)

```promql
kube_pod_status_ready_time{
  namespace="flask-app",
  pod=~"flask-app-.*"
}
-
kube_pod_created{
  namespace="flask-app",
  pod=~"flask-app-.*"
}
```

---

## 6. Comparison Dashboard Parameters

For the diploma, compare these metrics between two deployments:

| Metric                    | Without Vault Sidecar | With Vault Sidecar |
|---------------------------|-----------------------|--------------------|
| Pod CPU (total)           | promql query above    | promql query above |
| Pod Memory (total)        | —                     | —                  |
| Pod Startup Time          | —                     | —                  |
| Flask p95 latency         | —                     | —                  |
| Network bytes/sec         | —                     | —                  |

Deploy both versions and fill in the table with actual measurements.

---

## Usage

### Via Prometheus HTTP API

```bash
curl -s "http://prometheus.monitoring.svc:9090/api/v1/query" \
  --data-urlencode 'query=container_memory_working_set_bytes{namespace="flask-app",container="vault-agent"}' \
  | jq '.data.result[].value[1]'
```

### Via Grafana

Import the provided dashboard JSON or create panels using the queries above.
