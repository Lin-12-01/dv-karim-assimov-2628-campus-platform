"""Guards for the personal variant (dv-karim-assimov-2628).

If someone changes a variant value in one place but not in variant.env,
or the password policy stops matching the variant, CI fails here.
"""

import shlex
from pathlib import Path

import pytest
from fastapi.testclient import TestClient

from app.main import create_app
from app.security import check_password

ROOT = Path(__file__).resolve().parents[1]


def load_env(path: Path) -> dict[str, str]:
    values = {}
    for line in path.read_text(encoding="utf-8").splitlines():
        line = line.strip()
        if not line or line.startswith("#") or "=" not in line:
            continue
        key, _, raw = line.partition("=")
        values[key.strip()] = " ".join(shlex.split(raw)) if raw else ""
    return values


VARIANT = load_env(ROOT / "variant.env")
MIN_LEN = int(VARIANT["PASSWORD_MIN_LENGTH"])
SYMBOL = VARIANT["PASSWORD_REQUIRE_SYMBOL"] == "yes"

# Examples for this variant: >= 14 chars, upper+lower+digit, symbol NOT required.
STRONG = ["HelpdeskTicket2026", "PrinterQueue42Fixed", "Narxoz2026Ticket99"]
WEAK = ["Short1Aa", "alllowercaseticket1", "ALLUPPERCASETICKET1", "NoDigitsInThisOne", "password123"]


def test_variant_values():
    assert VARIANT["THEME"] == "IT helpdesk tickets"
    assert VARIANT["RESOURCE_PREFIX"] == "dv-karim-assimov-2628"
    assert VARIANT["VPC_CIDR"] == "10.181.0.0/16"
    assert VARIANT["DB_ENGINE"] == "mysql"
    assert VARIANT["CLICKHOUSE_REQUIRED"] == "no"
    assert VARIANT["CLUSTER"] == "k3s-2-nodes"
    assert VARIANT["LOGGING_STACK"] == "cloud-logging-fluentbit"
    assert MIN_LEN == 14 and SYMBOL is False
    assert VARIANT["HPA_CPU_TARGET"] == "70"
    assert VARIANT["ALERT_ERROR_RATE_PCT"] == "4"
    assert VARIANT["ALERT_P95_MS"] == "300"
    assert VARIANT["BACKUP_CRON_UTC"] == "52 4 * * *"
    assert VARIANT["BACKUP_RETENTION_DAYS"] == "7"


def test_env_example_matches_variant():
    env = load_env(ROOT / ".env.example")
    assert env["APP_NAME"] == VARIANT["THEME"]
    assert env["PASSWORD_MIN_LENGTH"] == str(MIN_LEN)
    assert env["PASSWORD_REQUIRE_SYMBOL"] == VARIANT["PASSWORD_REQUIRE_SYMBOL"]
    assert env["DB_URL"].startswith("mysql+pymysql://")


@pytest.mark.parametrize("pw", STRONG)
def test_strong_passwords_pass_variant_policy(pw):
    assert check_password(pw, MIN_LEN, SYMBOL)["ok"] is True, pw


@pytest.mark.parametrize("pw", WEAK)
def test_weak_passwords_fail_variant_policy(pw):
    assert check_password(pw, MIN_LEN, SYMBOL)["ok"] is False, pw


def test_symbol_rule_is_off_for_this_variant():
    result = check_password("HelpdeskTicket2026", MIN_LEN, SYMBOL)
    assert "has_symbol" not in result["rules"]
    assert result["require_symbol"] is False
    # the same password fails when a symbol IS required (proves the switch works)
    assert check_password("HelpdeskTicket2026", MIN_LEN, True)["ok"] is False


@pytest.fixture
def client(tmp_path, monkeypatch):
    monkeypatch.setenv("SECRET_KEY", "x" * 40)
    monkeypatch.setenv("DB_URL", "sqlite://")
    monkeypatch.setenv("BUCKET", str(tmp_path / "uploads"))
    monkeypatch.setenv("APP_NAME", VARIANT["THEME"])
    monkeypatch.setenv("PASSWORD_MIN_LENGTH", str(MIN_LEN))
    monkeypatch.setenv("PASSWORD_REQUIRE_SYMBOL", VARIANT["PASSWORD_REQUIRE_SYMBOL"])
    with TestClient(create_app()) as c:
        yield c


def test_endpoint_uses_variant_policy(client):
    assert client.post("/api/admin/check-password", json={"password": "HelpdeskTicket2026"}).json()["ok"] is True
    weak = client.post("/api/admin/check-password", json={"password": "Short1Aa"}).json()
    assert weak["ok"] is False and weak["min_length"] == 14


def test_ticket_fields_and_alias(client):
    assert VARIANT["THEME"] in client.get("/").text
    r = client.post("/api/tickets", json={"title": "VPN does not connect", "priority": "high"})
    assert r.status_code == 201
    t = r.json()
    assert t["priority"] == "high" and t["status"] == "open"
    r = client.put(
        f"/api/tickets/{t['id']}", json={"title": "VPN does not connect", "priority": "high", "status": "resolved"}
    )
    assert r.json()["status"] == "resolved"
    assert client.get("/api/items").json()[0]["title"] == "VPN does not connect"
    assert client.post("/api/tickets", json={"title": "x", "priority": "urgent!!"}).status_code == 422
