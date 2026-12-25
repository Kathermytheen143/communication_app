from datetime import datetime, timezone
from typing import Any, Optional
from pydantic import BaseModel


class WebSocketEvent(BaseModel):
    event: str
    room_id: str
    data: dict[str, Any] = {}
    sender_id: Optional[str] = None
    timestamp: str = ""

    @classmethod
    def create(
        cls,
        event: str,
        room_id: str,
        data: Optional[dict[str, Any]] = None,
        sender_id: Optional[str] = None,
    ) -> dict[str, Any]:
        return {
            "event": event,
            "room_id": room_id,
            "data": data or {},
            "sender_id": sender_id,
            "timestamp": datetime.now(timezone.utc).isoformat(),
        }
