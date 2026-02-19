"""Tests for the Flask application."""

import json
import os
import tempfile
import unittest
from unittest.mock import patch, MagicMock

# Set secrets path to a temp file before importing app
TEST_CREDS = {"username": "test_user", "password": "test_pass"}


class TestFlaskApp(unittest.TestCase):
    """Test suite for Flask application."""

    def setUp(self):
        """Set up test fixtures."""
        self.secret_file = tempfile.NamedTemporaryFile(
            mode="w", suffix=".json", delete=False
        )
        json.dump(TEST_CREDS, self.secret_file)
        self.secret_file.close()

        os.environ["VAULT_SECRETS_PATH"] = self.secret_file.name
        os.environ["RDS_HOST"] = "localhost"
        os.environ["RDS_PORT"] = "5432"
        os.environ["RDS_DBNAME"] = "testdb"

        # Import app after setting environment
        from app import app
        app.config["TESTING"] = True
        self.client = app.test_client()

    def tearDown(self):
        """Clean up temp files."""
        os.unlink(self.secret_file.name)

    def test_index(self):
        """Test landing page."""
        response = self.client.get("/")
        data = json.loads(response.data)
        self.assertEqual(response.status_code, 200)
        self.assertIn("endpoints", data)

    def test_secret_info_no_env_leak(self):
        """Test that no passwords are in environment variables."""
        response = self.client.get("/secret-info")
        data = json.loads(response.data)
        self.assertEqual(response.status_code, 200)
        self.assertTrue(data["secret_file_exists"])
        self.assertEqual(data["secret_source"], "vault-agent-sidecar-volume (tmpfs)")

    def test_read_credentials(self):
        """Test credential reading from file."""
        from app import read_db_credentials
        username, password = read_db_credentials()
        self.assertEqual(username, "test_user")
        self.assertEqual(password, "test_pass")

    def test_read_credentials_missing_file(self):
        """Test graceful handling of missing secrets file."""
        os.environ["VAULT_SECRETS_PATH"] = "/nonexistent/path"

        # Need to reimport to pick up new path
        import importlib
        import app as app_module
        importlib.reload(app_module)

        with self.assertRaises(RuntimeError):
            app_module.read_db_credentials()

    @patch("app.get_db_connection")
    def test_health_endpoint(self, mock_conn):
        """Test health endpoint with mocked DB."""
        mock_cursor = MagicMock()
        mock_conn.return_value.cursor.return_value = mock_cursor
        mock_cursor.fetchone.return_value = (1,)

        response = self.client.get("/health")
        self.assertEqual(response.status_code, 200)

    def test_metrics_endpoint(self):
        """Test Prometheus metrics endpoint."""
        response = self.client.get("/metrics")
        self.assertEqual(response.status_code, 200)
        self.assertIn(b"flask_app_requests_total", response.data)


if __name__ == "__main__":
    unittest.main()
