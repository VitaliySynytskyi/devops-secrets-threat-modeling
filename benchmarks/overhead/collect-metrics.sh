#!/bin/bash
# =============================================================================
# Vault Sidecar Overhead — Metric Collection Script
# Collects CPU, memory, network metrics from Prometheus and outputs CSV
# =============================================================================
set -euo pipefail

PROM_URL="${PROM_URL:-http://prometheus.monitoring.svc.cluster.local:9090}"
NAMESPACE="${NAMESPACE:-flask-app}"
OUTPUT_DIR="${OUTPUT_DIR:-./results}"
TIMESTAMP=$(date +%Y%m%d-%H%M%S)

mkdir -p "$OUTPUT_DIR"

echo "╔══════════════════════════════════════════════════════════════╗"
echo "║     VAULT SIDECAR OVERHEAD — METRICS COLLECTION              ║"
echo "╚══════════════════════════════════════════════════════════════╝"
echo ""
echo "Prometheus: $PROM_URL"
echo "Namespace:  $NAMESPACE"
echo "Output:     $OUTPUT_DIR"
echo ""

query_prometheus() {
    local query="$1"
    local result
    result=$(curl -sf "${PROM_URL}/api/v1/query" \
        --data-urlencode "query=${query}" 2>/dev/null | \
        python3 -c "
import sys, json
data = json.load(sys.stdin)
results = data.get('data', {}).get('result', [])
if results:
    values = [float(r['value'][1]) for r in results]
    print(sum(values))
else:
    print('0')
" 2>/dev/null || echo "0")
    echo "$result"
}

query_prometheus_range() {
    local query="$1"
    local start="$2"
    local end="$3"
    local step="${4:-60}"
    curl -sf "${PROM_URL}/api/v1/query_range" \
        --data-urlencode "query=${query}" \
        --data-urlencode "start=${start}" \
        --data-urlencode "end=${end}" \
        --data-urlencode "step=${step}" 2>/dev/null
}

# ─── Collect CPU Metrics ─────────────────────────────────────────────
echo "═══ CPU METRICS ═══"

APP_CPU=$(query_prometheus "sum(rate(container_cpu_usage_seconds_total{namespace=\"${NAMESPACE}\",container=\"flask-app\"}[5m]))")
SIDECAR_CPU=$(query_prometheus "sum(rate(container_cpu_usage_seconds_total{namespace=\"${NAMESPACE}\",container=\"vault-agent\"}[5m]))")
TOTAL_CPU=$(query_prometheus "sum(rate(container_cpu_usage_seconds_total{namespace=\"${NAMESPACE}\",pod=~\"flask-app-.*\"}[5m]))")

echo "  App container CPU:     ${APP_CPU} cores"
echo "  Vault sidecar CPU:     ${SIDECAR_CPU} cores"
echo "  Total pod CPU:         ${TOTAL_CPU} cores"

if [ "$(echo "$TOTAL_CPU > 0" | bc -l 2>/dev/null || echo 0)" = "1" ]; then
    SIDECAR_CPU_PCT=$(echo "scale=2; $SIDECAR_CPU / $TOTAL_CPU * 100" | bc -l 2>/dev/null || echo "N/A")
    echo "  Sidecar CPU overhead:  ${SIDECAR_CPU_PCT}%"
else
    SIDECAR_CPU_PCT="N/A"
fi
echo ""

# ─── Collect Memory Metrics ──────────────────────────────────────────
echo "═══ MEMORY METRICS ═══"

APP_MEM=$(query_prometheus "sum(container_memory_working_set_bytes{namespace=\"${NAMESPACE}\",container=\"flask-app\"})")
SIDECAR_MEM=$(query_prometheus "sum(container_memory_working_set_bytes{namespace=\"${NAMESPACE}\",container=\"vault-agent\"})")
TOTAL_MEM=$(query_prometheus "sum(container_memory_working_set_bytes{namespace=\"${NAMESPACE}\",pod=~\"flask-app-.*\"})")

APP_MEM_MB=$(echo "scale=2; $APP_MEM / 1048576" | bc -l 2>/dev/null || echo "0")
SIDECAR_MEM_MB=$(echo "scale=2; $SIDECAR_MEM / 1048576" | bc -l 2>/dev/null || echo "0")
TOTAL_MEM_MB=$(echo "scale=2; $TOTAL_MEM / 1048576" | bc -l 2>/dev/null || echo "0")

echo "  App container memory:  ${APP_MEM_MB} MiB"
echo "  Vault sidecar memory:  ${SIDECAR_MEM_MB} MiB"
echo "  Total pod memory:      ${TOTAL_MEM_MB} MiB"

if [ "$(echo "$TOTAL_MEM > 0" | bc -l 2>/dev/null || echo 0)" = "1" ]; then
    SIDECAR_MEM_PCT=$(echo "scale=2; $SIDECAR_MEM / $TOTAL_MEM * 100" | bc -l 2>/dev/null || echo "N/A")
    echo "  Sidecar memory overhead: ${SIDECAR_MEM_PCT}%"
else
    SIDECAR_MEM_PCT="N/A"
fi
echo ""

# ─── Collect Network Metrics ────────────────────────────────────────
echo "═══ NETWORK METRICS ═══"

NET_RX=$(query_prometheus "sum(rate(container_network_receive_bytes_total{namespace=\"${NAMESPACE}\",pod=~\"flask-app-.*\"}[5m]))")
NET_TX=$(query_prometheus "sum(rate(container_network_transmit_bytes_total{namespace=\"${NAMESPACE}\",pod=~\"flask-app-.*\"}[5m]))")

NET_RX_KB=$(echo "scale=2; $NET_RX / 1024" | bc -l 2>/dev/null || echo "0")
NET_TX_KB=$(echo "scale=2; $NET_TX / 1024" | bc -l 2>/dev/null || echo "0")

echo "  Pod network RX rate:   ${NET_RX_KB} KiB/s"
echo "  Pod network TX rate:   ${NET_TX_KB} KiB/s"
echo ""

# ─── Collect Startup Time ───────────────────────────────────────────
echo "═══ STARTUP TIME ═══"

STARTUP_TIME=$(query_prometheus "avg(kube_pod_status_ready_time{namespace=\"${NAMESPACE}\",pod=~\"flask-app-.*\"} - kube_pod_created{namespace=\"${NAMESPACE}\",pod=~\"flask-app-.*\"})")
echo "  Avg pod startup time:  ${STARTUP_TIME} seconds"
echo ""

# ─── Collect Flask Latency ──────────────────────────────────────────
echo "═══ FLASK APPLICATION LATENCY ═══"

FLASK_P50=$(query_prometheus "histogram_quantile(0.50, sum(rate(flask_request_duration_seconds_bucket{namespace=\"${NAMESPACE}\"}[5m])) by (le))")
FLASK_P95=$(query_prometheus "histogram_quantile(0.95, sum(rate(flask_request_duration_seconds_bucket{namespace=\"${NAMESPACE}\"}[5m])) by (le))")
FLASK_P99=$(query_prometheus "histogram_quantile(0.99, sum(rate(flask_request_duration_seconds_bucket{namespace=\"${NAMESPACE}\"}[5m])) by (le))")

FLASK_P50_MS=$(echo "scale=2; $FLASK_P50 * 1000" | bc -l 2>/dev/null || echo "0")
FLASK_P95_MS=$(echo "scale=2; $FLASK_P95 * 1000" | bc -l 2>/dev/null || echo "0")
FLASK_P99_MS=$(echo "scale=2; $FLASK_P99 * 1000" | bc -l 2>/dev/null || echo "0")

echo "  Flask latency p50:     ${FLASK_P50_MS} ms"
echo "  Flask latency p95:     ${FLASK_P95_MS} ms"
echo "  Flask latency p99:     ${FLASK_P99_MS} ms"
echo ""

# ─── Export CSV ──────────────────────────────────────────────────────
CSV_FILE="$OUTPUT_DIR/overhead-metrics-${TIMESTAMP}.csv"
cat > "$CSV_FILE" <<EOF
metric,value,unit
app_cpu_cores,${APP_CPU},cores
sidecar_cpu_cores,${SIDECAR_CPU},cores
total_cpu_cores,${TOTAL_CPU},cores
sidecar_cpu_pct,${SIDECAR_CPU_PCT},%
app_memory_mib,${APP_MEM_MB},MiB
sidecar_memory_mib,${SIDECAR_MEM_MB},MiB
total_memory_mib,${TOTAL_MEM_MB},MiB
sidecar_memory_pct,${SIDECAR_MEM_PCT},%
network_rx_kbps,${NET_RX_KB},KiB/s
network_tx_kbps,${NET_TX_KB},KiB/s
startup_time,${STARTUP_TIME},seconds
flask_p50_ms,${FLASK_P50_MS},ms
flask_p95_ms,${FLASK_P95_MS},ms
flask_p99_ms,${FLASK_P99_MS},ms
EOF

echo "═══ EXPORT ═══"
echo "  CSV saved: $CSV_FILE"
echo ""
echo "Done."
