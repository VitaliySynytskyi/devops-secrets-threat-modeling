#!/usr/bin/env python3
"""
Time-to-Credential (TTC) Benchmark — Static Secrets (K8s Secrets / Env Vars).

Baseline comparison for dynamic secrets benchmark.
Measures time to read a pre-provisioned Kubernetes Secret mounted as a file
or environment variable.

Outputs:
  - Per-iteration timing
  - Aggregate statistics
  - CSV for diploma charts
"""

import os
import sys
import time
import statistics
import csv

try:
    import psycopg2
except ImportError:
    print("Install: pip install psycopg2-binary")
    sys.exit(1)

# ─── Configuration ──────────────────────────────────────────────────
SECRET_FILE = os.getenv("SECRET_FILE", "/etc/secrets/db-password")
DB_HOST = os.getenv("DB_HOST", "")
DB_PORT = int(os.getenv("DB_PORT", "5432"))
DB_NAME = os.getenv("DB_NAME", "flaskapp")
DB_USER = os.getenv("DB_USER", "flaskapp")
# If SECRET_FILE does not exist, fall back to env var
DB_PASS_ENV = os.getenv("DB_PASSWORD", "")
ITERATIONS = int(os.getenv("ITERATIONS", "50"))
RESULTS_FILE = os.getenv("RESULTS_FILE", "static-secret-ttc-results.csv")


def read_secret() -> tuple[str, float]:
    """Read the static secret from file or env. Returns (password, elapsed_ms)."""
    start = time.perf_counter()
    if os.path.isfile(SECRET_FILE):
        with open(SECRET_FILE) as f:
            password = f.read().strip()
    elif DB_PASS_ENV:
        password = DB_PASS_ENV
    else:
        raise RuntimeError(
            f"No secret found: {SECRET_FILE} does not exist and DB_PASSWORD env is empty"
        )
    elapsed = (time.perf_counter() - start) * 1000
    return password, elapsed


def test_db_connection(password: str) -> tuple[bool, float]:
    """Connect to the database and run a trivial query."""
    start = time.perf_counter()
    try:
        conn = psycopg2.connect(
            host=DB_HOST,
            port=DB_PORT,
            dbname=DB_NAME,
            user=DB_USER,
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


def main():
    print("╔══════════════════════════════════════════════════════════════╗")
    print("║     STATIC SECRET TIME-TO-CREDENTIAL BENCHMARK              ║")
    print("╚══════════════════════════════════════════════════════════════╝")
    print(f"  Secret file: {SECRET_FILE}")
    print(f"  DB Host:     {DB_HOST}:{DB_PORT}/{DB_NAME}")
    print(f"  DB User:     {DB_USER}")
    print(f"  Iterations:  {ITERATIONS}")
    print()

    results = []

    for i in range(1, ITERATIONS + 1):
        try:
            # Step 1: Read secret (file or env)
            password, read_ms = read_secret()

            # Step 2: Connect to DB
            ok, db_ms = test_db_connection(password)

            total_ms = read_ms + db_ms

            results.append({
                "iteration": i,
                "read_ms": round(read_ms, 4),
                "db_connect_ms": round(db_ms, 2),
                "total_ms": round(total_ms, 2),
                "db_ok": ok,
            })

            status = "OK" if ok else "FAIL"
            print(f"  [{i:3d}/{ITERATIONS}] read={read_ms:8.4f}ms  "
                  f"db={db_ms:7.2f}ms  total={total_ms:7.2f}ms  [{status}]")

        except Exception as e:
            print(f"  [{i:3d}/{ITERATIONS}] ERROR: {e}")
            results.append({
                "iteration": i,
                "read_ms": 0, "db_connect_ms": 0,
                "total_ms": 0, "db_ok": False,
            })

    # ─── Statistics ──────────────────────────────────────────────
    print()
    print("═══ STATISTICS ═══")
    totals = [r["total_ms"] for r in results if r["db_ok"]]
    if totals:
        print(f"  Successful: {len(totals)}/{ITERATIONS}")
        print(f"  Mean:       {statistics.mean(totals):.2f} ms")
        print(f"  Median:     {statistics.median(totals):.2f} ms")
        if len(totals) > 1:
            print(f"  Stddev:     {statistics.stdev(totals):.2f} ms")
        sorted_t = sorted(totals)
        p95_idx = int(len(sorted_t) * 0.95)
        p99_idx = int(len(sorted_t) * 0.99)
        print(f"  p95:        {sorted_t[p95_idx]:.2f} ms")
        print(f"  p99:        {sorted_t[p99_idx]:.2f} ms")
        print(f"  Min:        {min(totals):.2f} ms")
        print(f"  Max:        {max(totals):.2f} ms")

        # Compare with dynamic secret overhead
        reads = [r["read_ms"] for r in results if r["db_ok"]]
        print()
        print("  Secret read overhead:")
        print(f"    Mean:   {statistics.mean(reads):.4f} ms")
        print(f"    Median: {statistics.median(reads):.4f} ms")
        print("    (Static file/env read is near-zero compared to Vault API)")
    else:
        print("  No successful iterations!")

    # ─── CSV Export ──────────────────────────────────────────────
    with open(RESULTS_FILE, "w", newline="") as f:
        writer = csv.DictWriter(f, fieldnames=[
            "iteration", "read_ms", "db_connect_ms", "total_ms", "db_ok",
        ])
        writer.writeheader()
        writer.writerows(results)
    print(f"\n  CSV saved: {RESULTS_FILE}")


if __name__ == "__main__":
    main()
