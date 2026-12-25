import os
import tempfile

_tmp_db = tempfile.NamedTemporaryFile(suffix=".db", delete=False)
_tmp_db.close()
os.environ.setdefault("DATABASE_URL", f"sqlite:///{_tmp_db.name}")
os.environ.setdefault("JWT_SECRET_KEY", "test_secret_key_for_unit_tests_only_1234567890")
os.environ.setdefault("LIVEKIT_API_KEY", "devkey")
os.environ.setdefault("LIVEKIT_API_SECRET", "secret_change_me_to_32_plus_chars_long")

from fastapi.testclient import TestClient  # noqa: E402
from app.main import app  # noqa: E402


def _register(client: TestClient, username: str, email: str, display_name: str):
    resp = client.post(
        "/api/auth/register",
        json={
            "username": username,
            "display_name": display_name,
            "email": email,
            "password": "StrongPassword123!",
        },
    )
    assert resp.status_code == 201, resp.text
    return resp.json()


def test_user_search_connection_request_and_direct_room():
    with TestClient(app) as client:
        u1 = _register(client, "karthik_dev", "karthik@example.com", "Karthik")
        u2 = _register(client, "arjun_dev", "arjun@example.com", "Arjun")

        h1 = {"Authorization": f"Bearer {u1['access_token']}"}
        h2 = {"Authorization": f"Bearer {u2['access_token']}"}

        # 1. Search by username
        search_res = client.get("/api/connections/search?q=arjun", headers=h1)
        assert search_res.status_code == 200
        items = search_res.json()
        assert len(items) == 1
        assert items[0]["username"] == "arjun_dev"
        assert items[0]["connection_status"] == "none"

        # 2. Cannot open direct room before accepted
        blocked = client.post(f"/api/connections/{u2['user']['id']}/direct-room", headers=h1)
        assert blocked.status_code == 403

        # 3. Send connection request
        req_res = client.post(
            "/api/connections/request",
            json={"target_user_id": u2["user"]["id"]},
            headers=h1,
        )
        assert req_res.status_code == 201
        conn_id = req_res.json()["id"]
        assert req_res.json()["status"] == "pending"

        # 4. User 2 sees incoming request
        list_u2 = client.get("/api/connections", headers=h2).json()
        assert len(list_u2["incoming_requests"]) == 1
        assert list_u2["incoming_requests"][0]["peer"]["username"] == "karthik_dev"

        # 5. User 2 accepts request
        acc_res = client.post(f"/api/connections/{conn_id}/accept", headers=h2)
        assert acc_res.status_code == 200
        assert acc_res.json()["status"] == "accepted"
        direct_room_id = acc_res.json()["direct_room_id"]
        assert direct_room_id is not None

        # 6. Both can open direct room & get LiveKit token for voice/video/screen share
        dr1 = client.post(f"/api/connections/{u2['user']['id']}/direct-room", headers=h1)
        dr2 = client.post(f"/api/connections/{u1['user']['id']}/direct-room", headers=h2)
        assert dr1.status_code == 200 and dr2.status_code == 200
        assert dr1.json()["room_id"] == direct_room_id == dr2.json()["room_id"]

        lk = client.post("/api/livekit/join", json={"room_id": direct_room_id}, headers=h1)
        assert lk.status_code == 200
        assert "token" in lk.json()
