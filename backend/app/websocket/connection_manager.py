from collections import defaultdict
from typing import Any, Dict, List
from fastapi import WebSocket


class ConnectionManager:
    """Manages active WebSocket connections grouped by room_id and user_id."""

    def __init__(self) -> None:
        # room_id -> list of (user_id, WebSocket)
        self._rooms: Dict[str, List[tuple[str, WebSocket]]] = defaultdict(list)

    async def connect(self, room_id: str, user_id: str, websocket: WebSocket) -> None:
        await websocket.accept()
        self._rooms[room_id].append((user_id, websocket))

    def disconnect(self, room_id: str, websocket: WebSocket) -> None:
        connections = self._rooms.get(room_id)
        if not connections:
            return
        self._rooms[room_id] = [(uid, ws) for uid, ws in connections if ws is not websocket]
        if not self._rooms[room_id]:
            del self._rooms[room_id]

    async def broadcast_to_room(
        self,
        room_id: str,
        payload: dict[str, Any],
        exclude_user_id: str | None = None,
    ) -> None:
        connections = list(self._rooms.get(room_id, []))
        dead: list[WebSocket] = []
        for uid, ws in connections:
            if exclude_user_id and uid == exclude_user_id:
                continue
            try:
                await ws.send_json(payload)
            except Exception:
                dead.append(ws)
        for ws in dead:
            self.disconnect(room_id, ws)

    async def send_to_user(self, room_id: str, user_id: str, payload: dict[str, Any]) -> None:
        connections = list(self._rooms.get(room_id, []))
        dead: list[WebSocket] = []
        for uid, ws in connections:
            if uid != user_id:
                continue
            try:
                await ws.send_json(payload)
            except Exception:
                dead.append(ws)
        for ws in dead:
            self.disconnect(room_id, ws)

    def get_connected_user_ids(self, room_id: str) -> set[str]:
        return {uid for uid, _ in self._rooms.get(room_id, [])}


manager = ConnectionManager()
