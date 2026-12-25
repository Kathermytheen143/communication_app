from fastapi import APIRouter, Depends, Query, status
from sqlalchemy.orm import Session

from app.database import get_db
from app.models.user import User
from app.schemas.message import MessageCreateRequest, MessageListResponse, MessageResponse
from app.services import message_service
from app.utils.security import get_current_user
from app.websocket.connection_manager import manager
from app.websocket.events import WebSocketEvent

router = APIRouter(prefix="/api/rooms", tags=["Messages"])


@router.get("/{room_id}/messages", response_model=MessageListResponse)
def get_messages(
    room_id: str,
    limit: int = Query(default=50, ge=1, le=200),
    offset: int = Query(default=0, ge=0),
    current_user: User = Depends(get_current_user),
    db: Session = Depends(get_db),
):
    return message_service.get_room_messages(db, room_id, current_user, limit=limit, offset=offset)


@router.post("/{room_id}/messages", response_model=MessageResponse, status_code=status.HTTP_201_CREATED)
async def send_message(
    room_id: str,
    payload: MessageCreateRequest,
    current_user: User = Depends(get_current_user),
    db: Session = Depends(get_db),
):
    msg = message_service.create_message(db, room_id, current_user, payload)
    await manager.broadcast_to_room(
        room_id,
        WebSocketEvent.create(
            event="new_message",
            room_id=room_id,
            sender_id=current_user.id,
            data=msg.model_dump(mode="json"),
        ),
    )
    return msg
