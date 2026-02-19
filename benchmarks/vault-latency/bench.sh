#!/bin/bash
# =============================================================================
# Vault Latency Benchmark (vegeta load test)
# Measures read/write latency of Vault secret operations under load
# =============================================================================
set -euo pipefail

VAULT_ADDR="${VAULT_ADDR:-https://vault.vault.svc.cluster.local:8200}"
VAULT_TOKEN="${VAULT_TOKEN:-}"
RESULTS_DIR="./results/$(date +%Y%m%d-%H%M%S)"
DURATION="${DURATION:-30s}"
RATES="${RATES:-10 50 100 200 500}"

mkdir -p "$RESULTS_DIR"

echo "╔══════════════════════════════════════════════════════════════╗"
echo "║     VAULT LATENCY BENCHMARK                                  ║"
echo "╚══════════════════════════════════════════════════════════════╝"
echo ""
echo "Vault: $VAULT_ADDR"
echo "Duration per test: $DURATION"
echo "Target rates (req/s): $RATES"
echo "Results: $RESULTS_DIR"
echo ""

if [ -z "$VAULT_TOKEN" ]; then
    echo "ERROR: VAULT_TOKEN must be set"
    exit 1
fi

if ! command -v vegeta &>/dev/null; then
    echo "ERROR: vegeta not found. Install: go install github.com/tsenart/vegeta/v12@latest"
    exit 1
fi

# ─── Prepare test secret ────────────────────────────────────────────
echo "Preparing test secret..."
curl -sk -X POST \
    -H "X-Vault-Token: $VAULT_TOKEN" \
    -d '{"data":{"username":"bench-user","password":"bench-pass-1234"}}' \
    "$VAULT_ADDR/v1/secret/data/benchmark/test" >/dev/null
echo ""

# ─── KV Read Benchmark ──────────────────────────────────────────────
echo "═══ KV v2 READ Benchmark ═══"
for rate in $RATES; do
    echo "  Rate: ${rate} req/s for $DURATION ..."
    echo "GET $VAULT_ADDR/v1/secret/data/benchmark/test" | \
        vegeta attack \
            -header "X-Vault-Token: $VAULT_TOKEN" \
            -rate "$rate" \
            -duration "$DURATION" \
            -insecure \
        | tee "$RESULTS_DIR/kv-read-${rate}rps.bin" \
        | vegeta report > "$RESULTS_DIR/kv-read-${rate}rps.txt"

    # Extract key metrics
    P50=$(vegeta report -type=text < "$RESULTS_DIR/kv-read-${rate}rps.bin" | grep "50th" | awk '{print $2}')
    P99=$(vegeta report -type=text < "$RESULTS_DIR/kv-read-${rate}rps.bin" | grep "99th" | awk '{print $2}')
    echo "    p50=$P50  p99=$P99"

    # Generate latency histogram (HDR)
    vegeta report -type=hdrplot < "$RESULTS_DIR/kv-read-${rate}rps.bin" \
        > "$RESULTS_DIR/kv-read-${rate}rps-hdr.txt"
done
echo ""

# ─── KV Write Benchmark ─────────────────────────────────────────────
echo "═══ KV v2 WRITE Benchmark ═══"
for rate in $RATES; do
    echo "  Rate: ${rate} req/s for $DURATION ..."

    # Generate unique payloads per request
    echo "POST $VAULT_ADDR/v1/secret/data/benchmark/write-test
X-Vault-Token: $VAULT_TOKEN
Content-Type: application/json
@<(echo '{\"data\":{\"ts\":\"$(date +%s%N)\",\"value\":\"bench-data\"}}')" | \
        vegeta attack \
            -header "X-Vault-Token: $VAULT_TOKEN" \
            -body <(echo '{"data":{"ts":"bench","value":"bench-data"}}') \
            -rate "$rate" \
            -duration "$DURATION" \
            -insecure \
        | tee "$RESULTS_DIR/kv-write-${rate}rps.bin" \
        | vegeta report > "$RESULTS_DIR/kv-write-${rate}rps.txt"

    P50=$(vegeta report -type=text < "$RESULTS_DIR/kv-write-${rate}rps.bin" | grep "50th" | awk '{print $2}')
    P99=$(vegeta report -type=text < "$RESULTS_DIR/kv-write-${rate}rps.bin" | grep "99th" | awk '{print $2}')
    echo "    p50=$P50  p99=$P99"
done
echo ""

# ─── Dynamic Secret (DB creds) Benchmark ────────────────────────────
echo "═══ DYNAMIC SECRET (database/creds) Benchmark ═══"
for rate in $RATES; do
    echo "  Rate: ${rate} req/s for $DURATION ..."
    echo "GET $VAULT_ADDR/v1/database/creds/flask-app-role" | \
        vegeta attack \
            -header "X-Vault-Token: $VAULT_TOKEN" \
            -rate "$rate" \
            -duration "$DURATION" \
            -insecure \
        | tee "$RESULTS_DIR/db-creds-${rate}rps.bin" \
        | vegeta report > "$RESULTS_DIR/db-creds-${rate}rps.txt"

    P50=$(vegeta report -type=text < "$RESULTS_DIR/db-creds-${rate}rps.bin" | grep "50th" | awk '{print $2}')
    P99=$(vegeta report -type=text < "$RESULTS_DIR/db-creds-${rate}rps.bin" | grep "99th" | awk '{print $2}')
    echo "    p50=$P50  p99=$P99"
done
echo ""

# ─── Generate consolidated report ───────────────────────────────────
echo "═══ CONSOLIDATED REPORT ═══"
echo ""
printf "%-20s %-10s %-15s %-15s %-10s\n" "Test" "Rate" "Latency p50" "Latency p99" "Success%"
printf "%-20s %-10s %-15s %-15s %-10s\n" "----" "----" "-----------" "-----------" "--------"

for bin_file in "$RESULTS_DIR"/*.bin; do
    TEST_NAME=$(basename "$bin_file" .bin)
    RATE=$(echo "$TEST_NAME" | grep -oP '\d+rps' || echo "?")
    TYPE=$(echo "$TEST_NAME" | sed "s/-${RATE}//" || echo "?")
    REPORT=$(vegeta report -type=text < "$bin_file" 2>/dev/null)
    P50=$(echo "$REPORT" | grep "50th" | awk '{print $2}' || echo "?")
    P99=$(echo "$REPORT" | grep "99th" | awk '{print $2}' || echo "?")
    SUCCESS=$(echo "$REPORT" | grep "Success" | head -1 | awk '{print $3}' || echo "?")
    printf "%-20s %-10s %-15s %-15s %-10s\n" "$TYPE" "$RATE" "$P50" "$P99" "$SUCCESS"
done

echo ""
echo "Detailed reports: $RESULTS_DIR/"
