from datetime import datetime, timedelta, timezone
from typing import List, Optional
from fastapi import HTTPException, status
from sqlalchemy import or_
from sqlalchemy.orm import Session

from app.models.connection import Connection
from app.models.room import Room
from app.models.room_member import RoomMember
from app.models.user import User
from app.schemas.connection import (
    ConnectionItem,
    ConnectionsOverviewResponse,
    DirectRoomResponse,
    PeerUserSummary,
    UserSearchItem,
)
from app.services import room_service


def _find_pair_connection(db: Session, user_a_id: str, user_b_id: str) -> Optional[Connection]:
    return (
        db.query(Connection)
        .filter(
            or_(
                (Connection.requester_id == user_a_id) & (Connection.addressee_id == user_b_id),
                (Connection.requester_id == user_b_id) & (Connection.addressee_id == user_a_id),
            )
        )
        .first()
    )


def _create_direct_room(db: Session, user_a: User, user_b: User) -> Room:
    code = room_service._generate_unique_room_code(db)
    room = Room(
        room_code=code,
        room_name=f"{user_a.display_name} & {user_b.display_name}",
        owner_id=user_a.id,
        is_private=True,
        is_locked=True,
        is_active=True,
        expires_at=datetime.now(timezone.utc) + timedelta(days=3650),
    )
    db.add(room)
    db.flush()

    db.add(RoomMember(room_id=room.id, user_id=user_a.id, role="owner"))
    db.add(RoomMember(room_id=room.id, user_id=user_b.id, role="member"))
    db.flush()
    return room


def _ensure_direct_room(db: Session, conn: Connection) -> Room:
    if conn.direct_room_id:
        existing = (
            db.query(Room)
            .filter(Room.id == conn.direct_room_id, Room.is_active == True)  # noqa: E712
            .first()
        )
        if existing:
            return existing

    requester = db.query(User).filter(User.id == conn.requester_id).first()
    addressee = db.query(User).filter(User.id == conn.addressee_id).first()
    if not requester or not addressee:
        raise HTTPException(status_code=status.HTTP_404_NOT_FOUND, detail="User not found")

    room = _create_direct_room(db, requester, addressee)
    conn.direct_room_id = room.id
    db.commit()
    db.refresh(room)
    return room


def _to_connection_item(db: Session, conn: Connection, current_user_id: str) -> ConnectionItem:
    is_outgoing = conn.requester_id == current_user_id
    peer_id = conn.addressee_id if is_outgoing else conn.requester_id
    peer = db.query(User).filter(User.id == peer_id).first()
    if not peer:
        raise HTTPException(status_code=status.HTTP_404_NOT_FOUND, detail="Peer user not found")

    return ConnectionItem(
        id=conn.id,
        status=conn.status,
        direction="outgoing" if is_outgoing else "incoming",
        peer=PeerUserSummary.model_validate(peer),
        direct_room_id=conn.direct_room_id,
        created_at=conn.created_at,
    )


def search_users(db: Session, current_user: User, query: str) -> List[UserSearchItem]:
    q = query.strip()
    base_query = db.query(User).filter(
        User.id != current_user.id,
        User.is_active == True,  # noqa: E712
    )

    if q:
        pattern = f"%{q}%"
        base_query = base_query.filter(
            or_(User.username.ilike(pattern), User.display_name.ilike(pattern))
        )

    users = (
        base_query
        .order_by(User.is_online.desc(), User.display_name.asc(), User.username.asc())
        .limit(50)
        .all()
    )

    if q and users:
        q_lower = q.lower()
        users.sort(
            key=lambda u: (
                0
                if (
                    u.username.lower().startswith(q_lower)
                    or u.display_name.lower().startswith(q_lower)
                )
                else 1,
                0 if u.is_online else 1,
                u.display_name.lower(),
            )
        )

    if not users:
        return []

    user_ids = [u.id for u in users]
    conns = (
        db.query(Connection)
        .filter(
            or_(
                (Connection.requester_id == current_user.id) & (Connection.addressee_id.in_(user_ids)),
                (Connection.addressee_id == current_user.id) & (Connection.requester_id.in_(user_ids)),
            )
        )
        .all()
    )
    conn_by_peer = {}
    for c in conns:
        peer_id = c.addressee_id if c.requester_id == current_user.id else c.requester_id
        conn_by_peer[peer_id] = c

    results: List[UserSearchItem] = []
    for u in users:
        conn = conn_by_peer.get(u.id)
        conn_status = "none"
        conn_id = None
        direct_room_id = None
        if conn:
            conn_id = conn.id
            if conn.status == "accepted":
                conn_status = "accepted"
                direct_room_id = conn.direct_room_id
            elif conn.status == "pending":
                conn_status = (
                    "pending_sent" if conn.requester_id == current_user.id else "pending_received"
                )
        results.append(
            UserSearchItem(
                id=u.id,
                username=u.username,
                display_name=u.display_name,
                profile_image=u.profile_image,
                is_online=u.is_online,
                connection_status=conn_status,
                connection_id=conn_id,
                direct_room_id=direct_room_id,
            )
        )
    return results


def send_request(db: Session, current_user: User, target_user_id: str) -> ConnectionItem:
    if target_user_id == current_user.id:
        raise HTTPException(
            status_code=status.HTTP_400_BAD_REQUEST,
            detail="You cannot send a connection request to yourself",
        )

    target = (
        db.query(User)
        .filter(User.id == target_user_id, User.is_active == True)  # noqa: E712
        .first()
    )
    if not target:
        raise HTTPException(status_code=status.HTTP_404_NOT_FOUND, detail="User not found")

    existing = _find_pair_connection(db, current_user.id, target_user_id)
    if existing:
        if existing.status == "accepted":
            _ensure_direct_room(db, existing)
            return _to_connection_item(db, existing, current_user.id)
        if existing.status == "pending":
            if existing.addressee_id == current_user.id:
                # Mutual request -> auto-accept
                existing.status = "accepted"
                _ensure_direct_room(db, existing)
                db.commit()
                db.refresh(existing)
                return _to_connection_item(db, existing, current_user.id)
            raise HTTPException(
                status_code=status.HTTP_409_CONFLICT,
                detail="Connection request already sent",
            )
        # Re-activate declined connection with current user as requester
        existing.requester_id = current_user.id
        existing.addressee_id = target_user_id
        existing.status = "pending"
        db.commit()
        db.refresh(existing)
        return _to_connection_item(db, existing, current_user.id)

    conn = Connection(
        requester_id=current_user.id,
        addressee_id=target_user_id,
        status="pending",
    )
    db.add(conn)
    db.commit()
    db.refresh(conn)
    return _to_connection_item(db, conn, current_user.id)


def list_connections(db: Session, current_user: User) -> ConnectionsOverviewResponse:
    rows = (
        db.query(Connection)
        .filter(
            or_(
                Connection.requester_id == current_user.id,
                Connection.addressee_id == current_user.id,
            ),
            Connection.status.in_(["accepted", "pending"]),
        )
        .order_by(Connection.updated_at.desc())
        .all()
    )

    contacts: List[ConnectionItem] = []
    incoming: List[ConnectionItem] = []
    outgoing: List[ConnectionItem] = []

    for c in rows:
        item = _to_connection_item(db, c, current_user.id)
        if c.status == "accepted":
            contacts.append(item)
        elif c.addressee_id == current_user.id:
            incoming.append(item)
        else:
            outgoing.append(item)

    return ConnectionsOverviewResponse(
        contacts=contacts,
        incoming_requests=incoming,
        outgoing_requests=outgoing,
    )


def respond_to_request(
    db: Session, current_user: User, connection_id: str, accept: bool
) -> ConnectionItem:
    conn = db.query(Connection).filter(Connection.id == connection_id).first()
    if not conn:
        raise HTTPException(status_code=status.HTTP_404_NOT_FOUND, detail="Request not found")
    if conn.addressee_id != current_user.id:
        raise HTTPException(
            status_code=status.HTTP_403_FORBIDDEN,
            detail="Only the recipient can respond to this request",
        )
    if conn.status != "pending":
        raise HTTPException(
            status_code=status.HTTP_400_BAD_REQUEST,
            detail=f"Request is already {conn.status}",
        )

    conn.status = "accepted" if accept else "declined"
    if accept:
        _ensure_direct_room(db, conn)
    db.commit()
    db.refresh(conn)
    return _to_connection_item(db, conn, current_user.id)


def remove_connection(db: Session, current_user: User, connection_id: str) -> None:
    conn = db.query(Connection).filter(Connection.id == connection_id).first()
    if not conn:
        raise HTTPException(status_code=status.HTTP_404_NOT_FOUND, detail="Connection not found")
    if current_user.id not in (conn.requester_id, conn.addressee_id):
        raise HTTPException(status_code=status.HTTP_403_FORBIDDEN, detail="Not authorized")
    db.delete(conn)
    db.commit()


def open_direct_room(db: Session, current_user: User, peer_user_id: str) -> DirectRoomResponse:
    conn = _find_pair_connection(db, current_user.id, peer_user_id)
    if not conn or conn.status != "accepted":
        raise HTTPException(
            status_code=status.HTTP_403_FORBIDDEN,
            detail="You must be connected with this user first",
        )

    room = _ensure_direct_room(db, conn)
    peer = db.query(User).filter(User.id == peer_user_id).first()
    if not peer:
        raise HTTPException(status_code=status.HTTP_404_NOT_FOUND, detail="User not found")

    return DirectRoomResponse(
        room_id=room.id,
        room_code=room.room_code,
        peer=PeerUserSummary.model_validate(peer),
    )
