"""
AWS Secrets Manager — RDS PostgreSQL Rotation Lambda
Implements the 4-step rotation protocol: createSecret → setSecret → testSecret → finishSecret
"""

import boto3
import json
import logging
import os
import secrets
import string

import psycopg2

logger = logging.getLogger()
logger.setLevel(logging.INFO)

EXCLUDE_CHARS = "/@\"'\\"
PASSWORD_LENGTH = 32


def lambda_handler(event, context):
    """Entry point for Secrets Manager rotation."""
    secret_id = event["SecretId"]
    step = event["Step"]
    token = event["ClientRequestToken"]

    endpoint = os.environ.get("SECRETS_MANAGER_ENDPOINT")
    sm_client = boto3.client("secretsmanager", endpoint_url=endpoint)

    # Verify the secret exists and rotation is enabled
    metadata = sm_client.describe_secret(SecretId=secret_id)
    if not metadata.get("RotationEnabled"):
        raise ValueError(f"Secret {secret_id} does not have rotation enabled")

    # Verify the version is staged correctly
    versions = metadata.get("VersionIdsToStages", {})
    if token not in versions:
        raise ValueError(f"Secret version {token} has no stage for secret {secret_id}")

    if "AWSCURRENT" in versions.get(token, []):
        logger.info(f"Secret version {token} is already AWSCURRENT")
        return

    if "AWSPENDING" not in versions.get(token, []):
        raise ValueError(f"Secret version {token} is not set as AWSPENDING")

    # Dispatch to the appropriate step
    if step == "createSecret":
        _create_secret(sm_client, secret_id, token)
    elif step == "setSecret":
        _set_secret(sm_client, secret_id, token)
    elif step == "testSecret":
        _test_secret(sm_client, secret_id, token)
    elif step == "finishSecret":
        _finish_secret(sm_client, secret_id, token)
    else:
        raise ValueError(f"Invalid step: {step}")


def _create_secret(sm_client, secret_id, token):
    """Generate a new password and store as AWSPENDING."""
    logger.info("createSecret: generating new credentials")

    # Fetch current secret
    current = json.loads(
        sm_client.get_secret_value(
            SecretId=secret_id, VersionStage="AWSCURRENT"
        )["SecretString"]
    )

    # Generate new password
    new_password = "".join(
        secrets.choice(string.ascii_letters + string.digits)
        for _ in range(PASSWORD_LENGTH)
    )
    current["password"] = new_password

    # Store as AWSPENDING
    sm_client.put_secret_value(
        SecretId=secret_id,
        ClientRequestToken=token,
        SecretString=json.dumps(current),
        VersionStages=["AWSPENDING"],
    )
    logger.info("createSecret: new password stored as AWSPENDING")


def _set_secret(sm_client, secret_id, token):
    """Update the RDS user password to the new (AWSPENDING) value."""
    logger.info("setSecret: rotating password in RDS")

    # Fetch AWSPENDING credentials
    pending = json.loads(
        sm_client.get_secret_value(
            SecretId=secret_id, VersionId=token, VersionStage="AWSPENDING"
        )["SecretString"]
    )

    # Fetch AWSCURRENT credentials (to connect)
    current = json.loads(
        sm_client.get_secret_value(
            SecretId=secret_id, VersionStage="AWSCURRENT"
        )["SecretString"]
    )

    # Connect to RDS with current credentials and change password
    conn = psycopg2.connect(
        host=current["host"],
        port=current["port"],
        dbname=current["dbname"],
        user=current["username"],
        password=current["password"],
        connect_timeout=5,
        sslmode="require",
    )
    conn.autocommit = True
    try:
        with conn.cursor() as cur:
            cur.execute(
                "ALTER USER %s WITH PASSWORD %%s" % current["username"],
                (pending["password"],),
            )
        logger.info("setSecret: password updated in RDS")
    finally:
        conn.close()


def _test_secret(sm_client, secret_id, token):
    """Verify the new (AWSPENDING) credentials work."""
    logger.info("testSecret: verifying new credentials")

    pending = json.loads(
        sm_client.get_secret_value(
            SecretId=secret_id, VersionId=token, VersionStage="AWSPENDING"
        )["SecretString"]
    )

    conn = psycopg2.connect(
        host=pending["host"],
        port=pending["port"],
        dbname=pending["dbname"],
        user=pending["username"],
        password=pending["password"],
        connect_timeout=5,
        sslmode="require",
    )
    conn.close()
    logger.info("testSecret: new credentials verified successfully")


def _finish_secret(sm_client, secret_id, token):
    """Promote AWSPENDING to AWSCURRENT."""
    logger.info("finishSecret: promoting AWSPENDING → AWSCURRENT")

    metadata = sm_client.describe_secret(SecretId=secret_id)
    versions = metadata.get("VersionIdsToStages", {})

    # Find the current version ID
    current_version = None
    for version_id, stages in versions.items():
        if "AWSCURRENT" in stages and version_id != token:
            current_version = version_id
            break

    if current_version is None:
        logger.warning("finishSecret: no current version found, setting directly")

    sm_client.update_secret_version_stage(
        SecretId=secret_id,
        VersionStage="AWSCURRENT",
        MoveToVersionId=token,
        RemoveFromVersionId=current_version,
    )
    logger.info(f"finishSecret: version {token} is now AWSCURRENT")
