from datetime import datetime, timezone
from typing import List
from sqlalchemy.orm import Session

from app.models.message import Message
from app.models.user import User
from app.schemas.message import MessageCreateRequest, MessageListResponse, MessageResponse
from app.services import room_service


def _to_response(msg: Message, sender: User) -> MessageResponse:
    return MessageResponse(
        id=msg.id,
        room_id=msg.room_id,
        sender_id=msg.sender_id,
        sender_username=sender.username,
        sender_display_name=sender.display_name,
        sender_profile_image=sender.profile_image,
        message=msg.message,
        message_type=msg.message_type,
        created_at=msg.created_at,
    )


def get_room_messages(
    db: Session,
    room_id: str,
    user: User,
    limit: int = 50,
    offset: int = 0,
) -> MessageListResponse:
    room_service.require_active_room(db, room_id)
    room_service.require_room_membership(db, room_id, user.id)

    rows = (
        db.query(Message, User)
        .join(User, Message.sender_id == User.id)
        .filter(Message.room_id == room_id)
        .order_by(Message.created_at.desc())
        .offset(offset)
        .limit(limit + 1)
        .all()
    )
    has_more = len(rows) > limit
    rows = rows[:limit]
    # Return chronological order for display
    rows.reverse()

    messages: List[MessageResponse] = [_to_response(msg, sender) for msg, sender in rows]
    return MessageListResponse(room_id=room_id, messages=messages, has_more=has_more)


def create_message(
    db: Session,
    room_id: str,
    sender: User,
    payload: MessageCreateRequest,
) -> MessageResponse:
    room_service.require_active_room(db, room_id)
    room_service.require_room_membership(db, room_id, sender.id)

    msg = Message(
        room_id=room_id,
        sender_id=sender.id,
        message=payload.message,
        message_type=payload.message_type,
        created_at=datetime.now(timezone.utc),
    )
    db.add(msg)
    db.commit()
    db.refresh(msg)
    return _to_response(msg, sender)
