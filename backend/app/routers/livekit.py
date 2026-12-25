from fastapi import APIRouter, Depends
from sqlalchemy.orm import Session

from app.database import get_db
from app.models.user import User
from app.schemas.room import LiveKitTokenRequest, LiveKitTokenResponse
from app.services import livekit_service, room_service
from app.utils.security import get_current_user
from app.websocket.connection_manager import manager
from app.websocket.events import WebSocketEvent

router = APIRouter(prefix="/api/livekit", tags=["LiveKit"])


@router.post("/token", response_model=LiveKitTokenResponse)
def create_livekit_token(
    payload: LiveKitTokenRequest,
    current_user: User = Depends(get_current_user),
    db: Session = Depends(get_db),
):
    return livekit_service.generate_livekit_token(db, payload.room_id, current_user)


@router.post("/join", response_model=LiveKitTokenResponse)
async def join_livekit_call(
    payload: LiveKitTokenRequest,
    current_user: User = Depends(get_current_user),
    db: Session = Depends(get_db),
):
    token_resp = livekit_service.generate_livekit_token(db, payload.room_id, current_user)
    await manager.broadcast_to_room(
        payload.room_id,
        WebSocketEvent.create(
            event="call_participant_joined",
            room_id=payload.room_id,
            sender_id=current_user.id,
            data={
                "user_id": current_user.id,
                "display_name": current_user.display_name,
            },
        ),
        exclude_user_id=current_user.id,
    )
    return token_resp


@router.post("/leave")
async def leave_livekit_call(
    payload: LiveKitTokenRequest,
    current_user: User = Depends(get_current_user),
    db: Session = Depends(get_db),
):
    room_service.require_active_room(db, payload.room_id)
    room_service.require_room_membership(db, payload.room_id, current_user.id)
    await manager.broadcast_to_room(
        payload.room_id,
        WebSocketEvent.create(
            event="call_participant_left",
            room_id=payload.room_id,
            sender_id=current_user.id,
            data={"user_id": current_user.id},
        ),
        exclude_user_id=current_user.id,
    )
    return {"status": "left", "room_id": payload.room_id}
