from typing import List
from fastapi import APIRouter, Depends, Query, status
from sqlalchemy.orm import Session

from app.database import get_db
from app.models.user import User
from app.schemas.connection import (
    ConnectionItem,
    ConnectionRequestCreate,
    ConnectionsOverviewResponse,
    DirectRoomResponse,
    UserSearchItem,
)
from app.services import connection_service
from app.utils.security import get_current_user

router = APIRouter(prefix="/api/connections", tags=["Connections"])


@router.get("/search", response_model=List[UserSearchItem])
def search_users(
    q: str = Query(default="", max_length=64),
    current_user: User = Depends(get_current_user),
    db: Session = Depends(get_db),
):
    return connection_service.search_users(db, current_user, q)


@router.get("", response_model=ConnectionsOverviewResponse)
def list_connections(
    current_user: User = Depends(get_current_user),
    db: Session = Depends(get_db),
):
    return connection_service.list_connections(db, current_user)


@router.post("/request", response_model=ConnectionItem, status_code=status.HTTP_201_CREATED)
def send_connection_request(
    payload: ConnectionRequestCreate,
    current_user: User = Depends(get_current_user),
    db: Session = Depends(get_db),
):
    return connection_service.send_request(db, current_user, payload.target_user_id)


@router.post("/{connection_id}/accept", response_model=ConnectionItem)
def accept_connection_request(
    connection_id: str,
    current_user: User = Depends(get_current_user),
    db: Session = Depends(get_db),
):
    return connection_service.respond_to_request(db, current_user, connection_id, accept=True)


@router.post("/{connection_id}/decline", response_model=ConnectionItem)
def decline_connection_request(
    connection_id: str,
    current_user: User = Depends(get_current_user),
    db: Session = Depends(get_db),
):
    return connection_service.respond_to_request(db, current_user, connection_id, accept=False)


@router.delete("/{connection_id}", status_code=status.HTTP_204_NO_CONTENT)
def delete_connection(
    connection_id: str,
    current_user: User = Depends(get_current_user),
    db: Session = Depends(get_db),
):
    connection_service.remove_connection(db, current_user, connection_id)


@router.post("/{peer_user_id}/direct-room", response_model=DirectRoomResponse)
def open_direct_room(
    peer_user_id: str,
    current_user: User = Depends(get_current_user),
    db: Session = Depends(get_db),
):
    return connection_service.open_direct_room(db, current_user, peer_user_id)
