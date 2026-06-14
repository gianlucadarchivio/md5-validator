import hashlib
import json

from fastapi.testclient import TestClient

from app.main import app, compute_md5

client = TestClient(app)


def test_health():
    r = client.get("/health")
    assert r.status_code == 200
    assert r.json() == {"status": "ok"}


def test_validate_md5_ok():
    payload = {"user": "gianluca", "id": 1}
    md5 = compute_md5(payload)
    r = client.post("/validate-md5", json={"payload": payload, "md5": md5})
    assert r.status_code == 200
    assert r.json()["md5"] == md5


def test_validate_md5_mismatch():
    r = client.post(
        "/validate-md5",
        json={"payload": {"a": 1}, "md5": "00000000000000000000000000000000"},
    )
    assert r.status_code == 422
    assert r.json()["detail"]["error"] == "md5 mismatch"


def test_md5_is_key_order_independent():
    a = {"a": 1, "b": 2}
    b = {"b": 2, "a": 1}
    assert compute_md5(a) == compute_md5(b)


def test_md5_case_insensitive_input():
    payload = {"x": 1}
    md5 = compute_md5(payload).upper()
    r = client.post("/validate-md5", json={"payload": payload, "md5": md5})
    assert r.status_code == 200


def test_validate_md5_against_manual_hash():
    # sanity: que coincida con lo que cualquier cliente puede calcular igual
    payload = {"hello": "world"}
    expected = hashlib.md5(
        json.dumps(payload, sort_keys=True, separators=(",", ":")).encode("utf-8")
    ).hexdigest()
    r = client.post("/validate-md5", json={"payload": payload, "md5": expected})
    assert r.status_code == 200
