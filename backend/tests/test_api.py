import os
import re
import tempfile

# Use an isolated temp SQLite database for tests
_tmp_db = tempfile.NamedTemporaryFile(suffix=".db", delete=False)
_tmp_db.close()
os.environ["DATABASE_URL"] = f"sqlite:///{_tmp_db.name}"
os.environ["JWT_SECRET_KEY"] = "test_secret_key_for_unit_tests_only_1234567890"
os.environ["LIVEKIT_API_KEY"] = "devkey"
os.environ["LIVEKIT_API_SECRET"] = "secret_change_me_to_32_plus_chars_long"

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


def test_full_backend_flow():
    with TestClient(app) as client:
        # 1. Health
        r = client.get("/health")
        assert r.status_code == 200
        assert r.json()["status"] == "ok"

        # 2. Register User A and User B
        auth_a = _register(client, "alice_test", "alice@example.com", "Alice")
        auth_b = _register(client, "bob_test", "bob@example.com", "Bob")
        auth_c = _register(client, "charlie_test", "charlie@example.com", "Charlie")

        headers_a = {"Authorization": f"Bearer {auth_a['access_token']}"}
        headers_b = {"Authorization": f"Bearer {auth_b['access_token']}"}
        headers_c = {"Authorization": f"Bearer {auth_c['access_token']}"}

        # 3. Duplicate registration fails
        dup = client.post(
            "/api/auth/register",
            json={
                "username": "alice_test",
                "display_name": "Alice 2",
                "email": "alice2@example.com",
                "password": "StrongPassword123!",
            },
        )
        assert dup.status_code == 409

        # 4. Login & profile update
        login_res = client.post(
            "/api/auth/login",
            json={"username_or_email": "alice_test", "password": "StrongPassword123!"},
        )
        assert login_res.status_code == 200

        prof_res = client.put(
            "/api/auth/profile",
            headers=headers_a,
            json={"display_name": "Alice Updated"},
        )
        assert prof_res.status_code == 200
        assert prof_res.json()["display_name"] == "Alice Updated"

        # 5. Create Room -> 8-digit numeric code
        room_res = client.post(
            "/api/rooms/create",
            headers=headers_a,
            json={"room_name": "Team Sync", "is_private": True},
        )
        assert room_res.status_code == 201, room_res.text
        room = room_res.json()
        assert re.match(r"^\d{8}$", room["room_code"])
        room_id = room["id"]
        room_code = room["room_code"]

        # 6. User B joins with 8-digit code
        join_res = client.post(
            "/api/rooms/join",
            headers=headers_b,
            json={"room_code": room_code},
        )
        assert join_res.status_code == 200
        assert join_res.json()["member_count"] == 2

        # Duplicate join does not duplicate membership
        join_dup = client.post(
            "/api/rooms/join",
            headers=headers_b,
            json={"room_code": room_code},
        )
        assert join_dup.status_code == 200
        assert join_dup.json()["member_count"] == 2

        # 7. Unauthorized User C cannot read messages or get LiveKit token
        unauth_msg = client.get(f"/api/rooms/{room_id}/messages", headers=headers_c)
        assert unauth_msg.status_code == 403

        unauth_lk = client.post(
            "/api/livekit/token",
            headers=headers_c,
            json={"room_id": room_id},
        )
        assert unauth_lk.status_code == 403

        # 8. Lock room prevents User C from joining
        lock_res = client.post(
            f"/api/rooms/{room_id}/lock",
            headers=headers_a,
            json={"is_locked": True},
        )
        assert lock_res.status_code == 200
        assert lock_res.json()["is_locked"] is True

        join_locked = client.post(
            "/api/rooms/join",
            headers=headers_c,
            json={"room_code": room_code},
        )
        assert join_locked.status_code == 423

        # 9. Chat messages & WebSocket
        msg_res = client.post(
            f"/api/rooms/{room_id}/messages",
            headers=headers_a,
            json={"message": "Hello Bob!", "message_type": "text"},
        )
        assert msg_res.status_code == 201

        hist_res = client.get(f"/api/rooms/{room_id}/messages", headers=headers_b)
        assert hist_res.status_code == 200
        assert len(hist_res.json()["messages"]) == 1
        assert hist_res.json()["messages"][0]["message"] == "Hello Bob!"

        with client.websocket_connect(f"/ws/rooms/{room_id}?token={auth_b['access_token']}") as ws:
            ws.send_json({"event": "ping"})
            pong = ws.receive_json()
            assert pong["event"] == "pong"

            ws.send_json({"event": "send_message", "message": "Hi Alice via WS!"})
            ws_msg = ws.receive_json()
            assert ws_msg["event"] == "new_message"
            assert ws_msg["data"]["message"] == "Hi Alice via WS!"

        # 10. LiveKit token generation
        lk_res = client.post(
            "/api/livekit/token",
            headers=headers_a,
            json={"room_id": room_id},
        )
        assert lk_res.status_code == 200
        lk_data = lk_res.json()
        assert len(lk_data["token"]) > 20
        assert lk_data["room_name"] == f"pc_{room_id}"

        # 11. End room
        end_res = client.post(f"/api/rooms/{room_id}/end", headers=headers_a)
        assert end_res.status_code == 200
        assert end_res.json()["is_active"] is False

        # Joining ended room fails
        join_ended = client.post(
            "/api/rooms/join",
            headers=headers_b,
            json={"room_code": room_code},
        )
        assert join_ended.status_code == 404
