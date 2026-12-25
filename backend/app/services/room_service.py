from datetime import datetime, timedelta, timezone
from typing import List
from fastapi import HTTPException, status
from sqlalchemy.orm import Session

from app.config import get_settings
from app.models.room import Room
from app.models.room_member import RoomMember
from app.models.user import User
from app.schemas.room import (
    RoomCreateRequest,
    RoomMemberResponse,
    RoomResponse,
)
from app.utils.security import generate_8_digit_room_code

settings = get_settings()


def _ensure_utc(dt: datetime) -> datetime:
    if dt.tzinfo is None:
        return dt.replace(tzinfo=timezone.utc)
    return dt


def cleanup_expired_rooms(db: Session) -> int:
    """Marks expired rooms as inactive so their 8-digit codes can eventually be recycled."""
    now = datetime.now(timezone.utc)
    expired = (
        db.query(Room)
        .filter(Room.is_active == True, Room.expires_at <= now)  # noqa: E712
        .all()
    )
    for room in expired:
        room.is_active = False
    if expired:
        db.commit()
    return len(expired)


def _generate_unique_room_code(db: Session) -> str:
    for _ in range(25):
        code = generate_8_digit_room_code()
        exists = (
            db.query(Room.id)
            .filter(Room.room_code == code, Room.is_active == True)  # noqa: E712
            .first()
        )
        if not exists:
            return code
    raise HTTPException(
        status_code=status.HTTP_500_INTERNAL_SERVER_ERROR,
        detail="Could not allocate a unique 8-digit room code",
    )


def get_active_members(db: Session, room_id: str) -> List[RoomMemberResponse]:
    rows = (
        db.query(RoomMember, User)
        .join(User, RoomMember.user_id == User.id)
        .filter(RoomMember.room_id == room_id, RoomMember.left_at.is_(None))
        .order_by(RoomMember.joined_at.asc())
        .all()
    )
    return [
        RoomMemberResponse(
            id=member.id,
            room_id=member.room_id,
            user_id=user.id,
            username=user.username,
            display_name=user.display_name,
            profile_image=user.profile_image,
            is_online=user.is_online,
            role=member.role,
            joined_at=member.joined_at,
            left_at=member.left_at,
        )
        for member, user in rows
    ]


def build_room_response(db: Session, room: Room, include_members: bool = True) -> RoomResponse:
    owner = db.query(User).filter(User.id == room.owner_id).first()
    members = get_active_members(db, room.id) if include_members else []
    member_count = (
        len(members)
        if include_members
        else db.query(RoomMember)
        .filter(RoomMember.room_id == room.id, RoomMember.left_at.is_(None))
        .count()
    )
    return RoomResponse(
        id=room.id,
        room_code=room.room_code,
        room_name=room.room_name,
        owner_id=room.owner_id,
        owner_name=owner.display_name if owner else "Unknown",
        is_private=room.is_private,
        is_locked=room.is_locked,
        is_active=room.is_active,
        created_at=room.created_at,
        expires_at=room.expires_at,
        member_count=member_count,
        members=members,
    )


def require_active_room(db: Session, room_id: str) -> Room:
    cleanup_expired_rooms(db)
    room = db.query(Room).filter(Room.id == room_id).first()
    if not room:
        raise HTTPException(status_code=status.HTTP_404_NOT_FOUND, detail="Room not found")
    if not room.is_active or _ensure_utc(room.expires_at) <= datetime.now(timezone.utc):
        if room.is_active:
            room.is_active = False
            db.commit()
        raise HTTPException(status_code=status.HTTP_410_GONE, detail="Room has ended or expired")
    return room


def require_room_membership(db: Session, room_id: str, user_id: str) -> RoomMember:
    member = (
        db.query(RoomMember)
        .filter(
            RoomMember.room_id == room_id,
            RoomMember.user_id == user_id,
            RoomMember.left_at.is_(None),
        )
        .first()
    )
    if not member:
        raise HTTPException(
            status_code=status.HTTP_403_FORBIDDEN,
            detail="You are not an active member of this room",
        )
    return member


def create_room(db: Session, owner: User, payload: RoomCreateRequest) -> RoomResponse:
    cleanup_expired_rooms(db)
    ttl_hours = payload.ttl_hours or settings.ROOM_DEFAULT_TTL_HOURS
    now = datetime.now(timezone.utc)
    room = Room(
        room_code=_generate_unique_room_code(db),
        room_name=payload.room_name,
        owner_id=owner.id,
        is_private=payload.is_private,
        is_locked=False,
        is_active=True,
        created_at=now,
        expires_at=now + timedelta(hours=ttl_hours),
    )
    db.add(room)
    db.flush()

    owner_member = RoomMember(
        room_id=room.id,
        user_id=owner.id,
        joined_at=now,
        role="owner",
    )
    db.add(owner_member)
    db.commit()
    db.refresh(room)
    return build_room_response(db, room)


def join_room_by_code(db: Session, user: User, room_code: str) -> tuple[RoomResponse, bool]:
    """Returns (RoomResponse, newly_joined)."""
    cleanup_expired_rooms(db)
    room = (
        db.query(Room)
        .filter(Room.room_code == room_code, Room.is_active == True)  # noqa: E712
        .first()
    )
    if not room:
        raise HTTPException(
            status_code=status.HTTP_404_NOT_FOUND,
            detail="Invalid or expired 8-digit room code",
        )
    if _ensure_utc(room.expires_at) <= datetime.now(timezone.utc):
        room.is_active = False
        db.commit()
        raise HTTPException(
            status_code=status.HTTP_410_GONE,
            detail="This room has expired",
        )

    existing_member = (
        db.query(RoomMember)
        .filter(
            RoomMember.room_id == room.id,
            RoomMember.user_id == user.id,
            RoomMember.left_at.is_(None),
        )
        .first()
    )
    if existing_member:
        # Prevent duplicate membership; return current room state cleanly
        return build_room_response(db, room), False

    if room.is_locked and room.owner_id != user.id:
        raise HTTPException(
            status_code=status.HTTP_423_LOCKED,
            detail="This room is currently locked by the owner",
        )

    active_count = (
        db.query(RoomMember)
        .filter(RoomMember.room_id == room.id, RoomMember.left_at.is_(None))
        .count()
    )
    if active_count >= settings.ROOM_MAX_PARTICIPANTS:
        raise HTTPException(
            status_code=status.HTTP_409_CONFLICT,
            detail="Room has reached maximum participant capacity",
        )

    role = "owner" if room.owner_id == user.id else "member"
    member = RoomMember(
        room_id=room.id,
        user_id=user.id,
        joined_at=datetime.now(timezone.utc),
        role=role,
    )
    db.add(member)
    db.commit()
    return build_room_response(db, room), True


def get_room_details(db: Session, room_id: str, user: User) -> RoomResponse:
    room = require_active_room(db, room_id)
    require_room_membership(db, room.id, user.id)
    return build_room_response(db, room)


def get_my_rooms(db: Session, user: User) -> List[RoomResponse]:
    cleanup_expired_rooms(db)
    rows = (
        db.query(Room)
        .join(RoomMember, RoomMember.room_id == Room.id)
        .filter(RoomMember.user_id == user.id, RoomMember.left_at.is_(None))
        .order_by(Room.created_at.desc())
        .all()
    )
    return [build_room_response(db, room, include_members=False) for room in rows]


def leave_room(db: Session, room_id: str, user: User) -> None:
    room = require_active_room(db, room_id)
    member = require_room_membership(db, room.id, user.id)
    member.left_at = datetime.now(timezone.utc)
    db.commit()


def end_room(db: Session, room_id: str, user: User) -> RoomResponse:
    room = require_active_room(db, room_id)
    if room.owner_id != user.id:
        raise HTTPException(
            status_code=status.HTTP_403_FORBIDDEN,
            detail="Only the room owner can end the room",
        )
    now = datetime.now(timezone.utc)
    room.is_active = False
    active_members = (
        db.query(RoomMember)
        .filter(RoomMember.room_id == room.id, RoomMember.left_at.is_(None))
        .all()
    )
    for m in active_members:
        m.left_at = now
    db.commit()
    db.refresh(room)
    return build_room_response(db, room)


def lock_room(db: Session, room_id: str, user: User, is_locked: bool) -> RoomResponse:
    room = require_active_room(db, room_id)
    if room.owner_id != user.id:
        raise HTTPException(
            status_code=status.HTTP_403_FORBIDDEN,
            detail="Only the room owner can lock or unlock the room",
        )
    room.is_locked = is_locked
    db.commit()
    db.refresh(room)
    return build_room_response(db, room)


def remove_participant(db: Session, room_id: str, owner: User, target_user_id: str) -> None:
    room = require_active_room(db, room_id)
    if room.owner_id != owner.id:
        raise HTTPException(
            status_code=status.HTTP_403_FORBIDDEN,
            detail="Only the room owner can remove participants",
        )
    if target_user_id == owner.id:
        raise HTTPException(
            status_code=status.HTTP_400_BAD_REQUEST,
            detail="Owner cannot remove themselves; use end room instead",
        )
    member = (
        db.query(RoomMember)
        .filter(
            RoomMember.room_id == room.id,
            RoomMember.user_id == target_user_id,
            RoomMember.left_at.is_(None),
        )
        .first()
    )
    if not member:
        raise HTTPException(
            status_code=status.HTTP_404_NOT_FOUND,
            detail="Participant not found in room",
        )
    member.left_at = datetime.now(timezone.utc)
    db.commit()
