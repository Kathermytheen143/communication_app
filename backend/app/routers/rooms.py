from typing import List
from fastapi import APIRouter, Depends, Request, status
from sqlalchemy.orm import Session

from app.config import get_settings
from app.database import get_db
from app.models.user import User
from app.schemas.room import (
    RemoveParticipantRequest,
    RoomCreateRequest,
    RoomJoinRequest,
    RoomLockRequest,
    RoomMemberResponse,
    RoomResponse,
)
from app.services import room_service
from app.utils.rate_limit import get_client_ip, rate_limiter
from app.utils.security import get_current_user
from app.websocket.connection_manager import manager
from app.websocket.events import WebSocketEvent

router = APIRouter(prefix="/api/rooms", tags=["Rooms"])
settings = get_settings()


@router.post("/create", response_model=RoomResponse, status_code=status.HTTP_201_CREATED)
def create_room(
    payload: RoomCreateRequest,
    current_user: User = Depends(get_current_user),
    db: Session = Depends(get_db),
):
    return room_service.create_room(db, current_user, payload)


@router.post("/join", response_model=RoomResponse)
async def join_room(
    payload: RoomJoinRequest,
    request: Request,
    current_user: User = Depends(get_current_user),
    db: Session = Depends(get_db),
):
    ip = get_client_ip(request)
    rate_limiter.check(
        key=f"join_code:{ip}:{current_user.id}",
        max_attempts=settings.JOIN_CODE_RATE_LIMIT_ATTEMPTS,
        window_seconds=settings.JOIN_CODE_RATE_LIMIT_WINDOW_SECONDS,
        message="Too many room join attempts.",
    )
    room_resp, newly_joined = room_service.join_room_by_code(db, current_user, payload.room_code)
    rate_limiter.reset(f"join_code:{ip}:{current_user.id}")

    if newly_joined:
        await manager.broadcast_to_room(
            room_resp.id,
            WebSocketEvent.create(
                event="member_joined",
                room_id=room_resp.id,
                sender_id=current_user.id,
                data={
                    "user_id": current_user.id,
                    "username": current_user.username,
                    "display_name": current_user.display_name,
                    "profile_image": current_user.profile_image,
                },
            ),
            exclude_user_id=current_user.id,
        )
    return room_resp


@router.get("/my-rooms", response_model=List[RoomResponse])
def get_my_rooms(
    current_user: User = Depends(get_current_user),
    db: Session = Depends(get_db),
):
    return room_service.get_my_rooms(db, current_user)


@router.get("/{room_id}", response_model=RoomResponse)
def get_room(
    room_id: str,
    current_user: User = Depends(get_current_user),
    db: Session = Depends(get_db),
):
    return room_service.get_room_details(db, room_id, current_user)


@router.get("/{room_id}/members", response_model=List[RoomMemberResponse])
def get_room_members(
    room_id: str,
    current_user: User = Depends(get_current_user),
    db: Session = Depends(get_db),
):
    room_service.require_active_room(db, room_id)
    room_service.require_room_membership(db, room_id, current_user.id)
    return room_service.get_active_members(db, room_id)


@router.post("/{room_id}/leave", status_code=status.HTTP_204_NO_CONTENT)
async def leave_room(
    room_id: str,
    current_user: User = Depends(get_current_user),
    db: Session = Depends(get_db),
):
    room_service.leave_room(db, room_id, current_user)
    await manager.broadcast_to_room(
        room_id,
        WebSocketEvent.create(
            event="member_left",
            room_id=room_id,
            sender_id=current_user.id,
            data={"user_id": current_user.id, "display_name": current_user.display_name},
        ),
        exclude_user_id=current_user.id,
    )


@router.post("/{room_id}/end", response_model=RoomResponse)
async def end_room(
    room_id: str,
    current_user: User = Depends(get_current_user),
    db: Session = Depends(get_db),
):
    room_resp = room_service.end_room(db, room_id, current_user)
    await manager.broadcast_to_room(
        room_id,
        WebSocketEvent.create(
            event="room_ended",
            room_id=room_id,
            sender_id=current_user.id,
            data={"ended_by": current_user.id},
        ),
    )
    return room_resp


@router.post("/{room_id}/lock", response_model=RoomResponse)
async def lock_room(
    room_id: str,
    payload: RoomLockRequest,
    current_user: User = Depends(get_current_user),
    db: Session = Depends(get_db),
):
    room_resp = room_service.lock_room(db, room_id, current_user, payload.is_locked)
    await manager.broadcast_to_room(
        room_id,
        WebSocketEvent.create(
            event="room_lock_changed",
            room_id=room_id,
            sender_id=current_user.id,
            data={"is_locked": room_resp.is_locked},
        ),
    )
    return room_resp


@router.post("/{room_id}/remove-participant", status_code=status.HTTP_204_NO_CONTENT)
async def remove_participant(
    room_id: str,
    payload: RemoveParticipantRequest,
    current_user: User = Depends(get_current_user),
    db: Session = Depends(get_db),
):
    room_service.remove_participant(db, room_id, current_user, payload.user_id)
    await manager.send_to_user(
        room_id,
        payload.user_id,
        WebSocketEvent.create(
            event="removed_from_room",
            room_id=room_id,
            sender_id=current_user.id,
            data={"user_id": payload.user_id},
        ),
    )
    await manager.broadcast_to_room(
        room_id,
        WebSocketEvent.create(
            event="member_left",
            room_id=room_id,
            sender_id=current_user.id,
            data={"user_id": payload.user_id, "removed": True},
        ),
    )
