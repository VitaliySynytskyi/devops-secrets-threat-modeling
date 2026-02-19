"""
Flask Application — Demonstrates Vault Agent Sidecar Secret Injection
Reads database credentials from /vault/secrets/db-creds (tmpfs volume),
NEVER from environment variables.
"""

import json
import logging
import os
import time
from datetime import datetime, timezone

import psycopg2
from flask import Flask, jsonify, request
from prometheus_client import (
    Counter,
    Histogram,
    generate_latest,
    CONTENT_TYPE_LATEST,
)

# ─── Configuration ──────────────────────────────────────────────────────
app = Flask(__name__)
app.logger.setLevel(logging.INFO)

SECRETS_PATH = os.environ.get("VAULT_SECRETS_PATH", "/vault/secrets/db-creds")
RDS_HOST = os.environ.get("RDS_HOST", "localhost")
RDS_PORT = int(os.environ.get("RDS_PORT", "5432"))
RDS_DBNAME = os.environ.get("RDS_DBNAME", "appdb")

# ─── Prometheus Metrics ─────────────────────────────────────────────────
REQUEST_COUNT = Counter(
    "flask_app_requests_total",
    "Total requests",
    ["method", "endpoint", "status"],
)
REQUEST_LATENCY = Histogram(
    "flask_app_request_duration_seconds",
    "Request latency",
    ["endpoint"],
)
DB_CONNECTION_COUNT = Counter(
    "flask_app_db_connections_total",
    "Total DB connections",
    ["status"],
)
SECRET_READ_COUNT = Counter(
    "flask_app_secret_reads_total",
    "Total secret file reads",
    ["status"],
)


# ═══════════════════════════════════════════════════════════════════════════
# Secret Reading — Core of the Vault Agent Sidecar pattern
# ═══════════════════════════════════════════════════════════════════════════
def read_db_credentials():
    """
    Read dynamically-rotated credentials from Vault Agent sidecar volume.
    The sidecar renders credentials to a tmpfs-backed shared volume.
    Credentials are refreshed automatically before TTL expiry.
    """
    max_retries = 10
    for attempt in range(max_retries):
        try:
            with open(SECRETS_PATH, "r") as f:
                creds = json.load(f)

            if "username" not in creds or "password" not in creds:
                raise ValueError("Credentials file missing username/password")

            SECRET_READ_COUNT.labels(status="success").inc()
            return creds["username"], creds["password"]

        except FileNotFoundError:
            app.logger.warning(
                f"Secrets file not found (attempt {attempt + 1}/{max_retries}), "
                f"Vault Agent may still be initializing..."
            )
            SECRET_READ_COUNT.labels(status="not_found").inc()
        except json.JSONDecodeError as e:
            app.logger.warning(
                f"Failed to parse secrets file (attempt {attempt + 1}/{max_retries}): {e}"
            )
            SECRET_READ_COUNT.labels(status="parse_error").inc()
        except ValueError as e:
            app.logger.warning(f"Invalid credentials format: {e}")
            SECRET_READ_COUNT.labels(status="invalid_format").inc()

        if attempt < max_retries - 1:
            time.sleep(1)

    raise RuntimeError(
        f"Cannot read database credentials from {SECRETS_PATH} "
        f"after {max_retries} attempts"
    )


def get_db_connection():
    """
    Create a fresh DB connection using current dynamic credentials.
    Each call re-reads the secret file to pick up rotated credentials.
    """
    try:
        username, password = read_db_credentials()
        conn = psycopg2.connect(
            host=RDS_HOST,
            port=RDS_PORT,
            dbname=RDS_DBNAME,
            user=username,
            password=password,
            sslmode="require",
            connect_timeout=5,
        )
        DB_CONNECTION_COUNT.labels(status="success").inc()
        return conn
    except psycopg2.OperationalError as e:
        DB_CONNECTION_COUNT.labels(status="auth_failure").inc()
        app.logger.error(f"DB connection failed (credentials may have rotated): {e}")

        # Retry once with fresh credentials (in case of mid-rotation)
        time.sleep(1)
        username, password = read_db_credentials()
        conn = psycopg2.connect(
            host=RDS_HOST,
            port=RDS_PORT,
            dbname=RDS_DBNAME,
            user=username,
            password=password,
            sslmode="require",
            connect_timeout=5,
        )
        DB_CONNECTION_COUNT.labels(status="retry_success").inc()
        return conn


# ═══════════════════════════════════════════════════════════════════════════
# Application init — create tables on first run
# ═══════════════════════════════════════════════════════════════════════════
def init_db():
    """Create application tables if they don't exist."""
    try:
        conn = get_db_connection()
        conn.autocommit = True
        with conn.cursor() as cur:
            cur.execute("""
                CREATE TABLE IF NOT EXISTS app_data (
                    id SERIAL PRIMARY KEY,
                    key VARCHAR(255) NOT NULL,
                    value TEXT,
                    created_at TIMESTAMP WITH TIME ZONE DEFAULT NOW()
                );
            """)
            # Insert sample data if table is empty
            cur.execute("SELECT COUNT(*) FROM app_data")
            if cur.fetchone()[0] == 0:
                cur.execute("""
                    INSERT INTO app_data (key, value) VALUES
                    ('demo_key_1', 'This data was accessed using dynamic Vault credentials'),
                    ('demo_key_2', 'Credentials are ephemeral and auto-rotated'),
                    ('demo_key_3', 'Secret never appears in environment variables');
                """)
        conn.close()
        app.logger.info("Database initialized successfully")
    except Exception as e:
        app.logger.warning(f"Database init skipped: {e}")


# ═══════════════════════════════════════════════════════════════════════════
# Routes
# ═══════════════════════════════════════════════════════════════════════════
@app.route("/health")
def health():
    """Health check — verifies DB connectivity with current credentials."""
    with REQUEST_LATENCY.labels(endpoint="/health").time():
        try:
            conn = get_db_connection()
            cur = conn.cursor()
            cur.execute("SELECT 1")
            cur.close()
            conn.close()
            REQUEST_COUNT.labels(method="GET", endpoint="/health", status="200").inc()
            return jsonify({"status": "healthy", "timestamp": datetime.now(timezone.utc).isoformat()}), 200
        except Exception as e:
            REQUEST_COUNT.labels(method="GET", endpoint="/health", status="503").inc()
            return jsonify({"status": "unhealthy", "error": str(e)}), 503


@app.route("/data")
def get_data():
    """Fetch application data using dynamic credentials."""
    with REQUEST_LATENCY.labels(endpoint="/data").time():
        try:
            conn = get_db_connection()
            cur = conn.cursor()
            cur.execute("SELECT id, key, value, created_at FROM app_data ORDER BY id LIMIT 50")
            columns = [desc[0] for desc in cur.description]
            rows = [dict(zip(columns, row)) for row in cur.fetchall()]
            cur.close()
            conn.close()

            REQUEST_COUNT.labels(method="GET", endpoint="/data", status="200").inc()
            return jsonify({"data": rows, "count": len(rows)}), 200
        except Exception as e:
            REQUEST_COUNT.labels(method="GET", endpoint="/data", status="500").inc()
            return jsonify({"error": str(e)}), 500


@app.route("/data", methods=["POST"])
def create_data():
    """Create a new data entry."""
    with REQUEST_LATENCY.labels(endpoint="/data").time():
        try:
            body = request.get_json()
            if not body or "key" not in body or "value" not in body:
                return jsonify({"error": "Missing 'key' and 'value' in request body"}), 400

            conn = get_db_connection()
            cur = conn.cursor()
            cur.execute(
                "INSERT INTO app_data (key, value) VALUES (%s, %s) RETURNING id",
                (body["key"], body["value"]),
            )
            new_id = cur.fetchone()[0]
            conn.commit()
            cur.close()
            conn.close()

            REQUEST_COUNT.labels(method="POST", endpoint="/data", status="201").inc()
            return jsonify({"id": new_id, "message": "created"}), 201
        except Exception as e:
            REQUEST_COUNT.labels(method="POST", endpoint="/data", status="500").inc()
            return jsonify({"error": str(e)}), 500


@app.route("/secret-info")
def secret_info():
    """
    Debug endpoint — shows WHERE credentials come from.
    Demonstrates that secrets are NOT in environment variables.
    """
    # Check env vars for any credential leaks (should be empty)
    env_passwords = {
        k: "***FOUND***"
        for k, v in os.environ.items()
        if any(s in k.upper() for s in ["PASSWORD", "SECRET", "DB_PASS", "CREDENTIAL"])
    }

    # Read secret metadata (not the actual secret values)
    secret_file_exists = os.path.exists(SECRETS_PATH)
    secret_source = "vault-agent-sidecar-volume (tmpfs)"

    try:
        username, _ = read_db_credentials()
        # Show username only (not password), demonstrating it's a dynamic ephemeral user
        username_preview = username[:20] + "..." if len(username) > 20 else username
    except Exception:
        username_preview = "unavailable"

    return jsonify({
        "secret_source": secret_source,
        "secret_file_path": SECRETS_PATH,
        "secret_file_exists": secret_file_exists,
        "dynamic_username_preview": username_preview,
        "env_var_credentials_found": env_passwords if env_passwords else "NONE — secrets are NOT in env vars",
        "security_note": "Credentials are read from tmpfs volume, never from environment variables. "
                        "Each pod gets unique ephemeral credentials with limited TTL.",
    }), 200


@app.route("/metrics")
def metrics():
    """Prometheus metrics endpoint."""
    return generate_latest(), 200, {"Content-Type": CONTENT_TYPE_LATEST}


@app.route("/")
def index():
    """Landing page."""
    return jsonify({
        "app": "Diploma Secrets Demo",
        "description": "Demonstrates Vault Agent Sidecar secret injection pattern",
        "endpoints": {
            "/health": "Health check (DB connectivity)",
            "/data": "CRUD application data (GET, POST)",
            "/secret-info": "Secret source information (debug)",
            "/metrics": "Prometheus metrics",
        },
    }), 200


# ═══════════════════════════════════════════════════════════════════════════
# Startup
# ═══════════════════════════════════════════════════════════════════════════
if __name__ == "__main__":
    init_db()
    app.run(host="0.0.0.0", port=5000, debug=False)
