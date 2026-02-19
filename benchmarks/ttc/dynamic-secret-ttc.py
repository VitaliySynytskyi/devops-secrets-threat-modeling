#!/usr/bin/env python3
"""
Time-to-Credential (TTC) Benchmark — Dynamic Secrets via Vault Database Engine.

Measures:
  1. Total time to obtain a fresh dynamic DB credential from Vault
  2. Time breakdown: Vault auth -> credential generation -> DB connection test
  3. TTL validation: credential expiration behaviour

Outputs:
  - Detailed per-iteration timing
  - Aggregate statistics (mean, median, p95, p99, stddev)
  - CSV for diploma charts
"""

import os
import sys
import time
import json
import statistics
import csv
from datetime import datetime

try:
    import requests
    import psycopg2
except ImportError:
    print("Install: pip install requests psycopg2-binary")
    sys.exit(1)

# ─── Configuration ──────────────────────────────────────────────────
VAULT_ADDR = os.getenv("VAULT_ADDR", "https://vault.vault.svc.cluster.local:8200")
VAULT_ROLE = os.getenv("VAULT_ROLE", "flask-app")
K8S_SA_TOKEN_PATH = "/var/run/secrets/kubernetes.io/serviceaccount/token"
DB_HOST = os.getenv("DB_HOST", "")
DB_PORT = int(os.getenv("DB_PORT", "5432"))
DB_NAME = os.getenv("DB_NAME", "flaskapp")
ITERATIONS = int(os.getenv("ITERATIONS", "50"))
VERIFY_TLS = os.getenv("VERIFY_TLS", "false").lower() == "true"
RESULTS_FILE = os.getenv("RESULTS_FILE", "dynamic-secret-ttc-results.csv")


def vault_k8s_login() -> tuple[str, float]:
    """Authenticate to Vault via Kubernetes auth method. Returns (token, elapsed_ms)."""
    with open(K8S_SA_TOKEN_PATH) as f:
        jwt = f.read().strip()

    start = time.perf_counter()
    resp = requests.post(
        f"{VAULT_ADDR}/v1/auth/kubernetes/login",
        json={"role": VAULT_ROLE, "jwt": jwt},
        verify=VERIFY_TLS,
        timeout=10,
    )
    elapsed = (time.perf_counter() - start) * 1000
    resp.raise_for_status()
    token = resp.json()["auth"]["client_token"]
    return token, elapsed


def request_db_credential(token: str) -> tuple[dict, float]:
    """Request dynamic DB credential from Vault. Returns (cred_data, elapsed_ms)."""
    start = time.perf_counter()
    resp = requests.get(
        f"{VAULT_ADDR}/v1/database/creds/flask-app-role",
        headers={"X-Vault-Token": token},
        verify=VERIFY_TLS,
        timeout=10,
    )
    elapsed = (time.perf_counter() - start) * 1000
    resp.raise_for_status()
    data = resp.json()
    return {
        "username": data["data"]["username"],
        "password": data["data"]["password"],
        "lease_id": data["lease_id"],
        "lease_duration": data["lease_duration"],
    }, elapsed


def test_db_connection(username: str, password: str) -> tuple[bool, float]:
    """Test the dynamic credential against the actual database."""
    start = time.perf_counter()
    try:
        conn = psycopg2.connect(
            host=DB_HOST,
            port=DB_PORT,
            dbname=DB_NAME,
            user=username,
            password=password,
            connect_timeout=5,
        )
        cur = conn.cursor()
        cur.execute("SELECT 1")
        cur.close()
        conn.close()
        elapsed = (time.perf_counter() - start) * 1000
        return True, elapsed
    except Exception as e:
        elapsed = (time.perf_counter() - start) * 1000
        print(f"    DB connection failed: {e}")
        return False, elapsed


def revoke_lease(token: str, lease_id: str):
    """Revoke the dynamic credential lease."""
    requests.put(
        f"{VAULT_ADDR}/v1/sys/leases/revoke",
        headers={"X-Vault-Token": token},
        json={"lease_id": lease_id},
        verify=VERIFY_TLS,
        timeout=10,
    )


def main():
    print("╔══════════════════════════════════════════════════════════════╗")
    print("║     DYNAMIC SECRET TIME-TO-CREDENTIAL BENCHMARK             ║")
    print("╚══════════════════════════════════════════════════════════════╝")
    print(f"  Vault:      {VAULT_ADDR}")
    print(f"  DB Host:    {DB_HOST}:{DB_PORT}/{DB_NAME}")
    print(f"  Role:       {VAULT_ROLE}")
    print(f"  Iterations: {ITERATIONS}")
    print()

    results = []

    for i in range(1, ITERATIONS + 1):
        try:
            # Step 1: Vault K8s auth
            token, auth_ms = vault_k8s_login()

            # Step 2: Request dynamic credential
            cred, cred_ms = request_db_credential(token)

            # Step 3: Test DB connection
            ok, db_ms = test_db_connection(cred["username"], cred["password"])

            total_ms = auth_ms + cred_ms + db_ms

            results.append({
                "iteration": i,
                "auth_ms": round(auth_ms, 2),
                "cred_ms": round(cred_ms, 2),
                "db_connect_ms": round(db_ms, 2),
                "total_ms": round(total_ms, 2),
                "lease_ttl": cred["lease_duration"],
                "db_ok": ok,
            })

            status = "OK" if ok else "FAIL"
            print(f"  [{i:3d}/{ITERATIONS}] auth={auth_ms:7.2f}ms  "
                  f"cred={cred_ms:7.2f}ms  db={db_ms:7.2f}ms  "
                  f"total={total_ms:7.2f}ms  [{status}]")

            # Clean up: revoke lease
            revoke_lease(token, cred["lease_id"])

        except Exception as e:
            print(f"  [{i:3d}/{ITERATIONS}] ERROR: {e}")
            results.append({
                "iteration": i,
                "auth_ms": 0, "cred_ms": 0, "db_connect_ms": 0,
                "total_ms": 0, "lease_ttl": 0, "db_ok": False,
            })

    # ─── Statistics ──────────────────────────────────────────────
    print()
    print("═══ STATISTICS ═══")
    totals = [r["total_ms"] for r in results if r["db_ok"]]
    if totals:
        print(f"  Successful: {len(totals)}/{ITERATIONS}")
        print(f"  Mean:       {statistics.mean(totals):.2f} ms")
        print(f"  Median:     {statistics.median(totals):.2f} ms")
        print(f"  Stddev:     {statistics.stdev(totals):.2f} ms" if len(totals) > 1 else "")
        sorted_t = sorted(totals)
        p95_idx = int(len(sorted_t) * 0.95)
        p99_idx = int(len(sorted_t) * 0.99)
        print(f"  p95:        {sorted_t[p95_idx]:.2f} ms")
        print(f"  p99:        {sorted_t[p99_idx]:.2f} ms")
        print(f"  Min:        {min(totals):.2f} ms")
        print(f"  Max:        {max(totals):.2f} ms")
    else:
        print("  No successful iterations!")

    # ─── CSV Export ──────────────────────────────────────────────
    with open(RESULTS_FILE, "w", newline="") as f:
        writer = csv.DictWriter(f, fieldnames=[
            "iteration", "auth_ms", "cred_ms", "db_connect_ms",
            "total_ms", "lease_ttl", "db_ok",
        ])
        writer.writeheader()
        writer.writerows(results)
    print(f"\n  CSV saved: {RESULTS_FILE}")


if __name__ == "__main__":
    main()
