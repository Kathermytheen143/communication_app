from datetime import datetime
from typing import List, Literal, Optional
from pydantic import BaseModel


class PeerUserSummary(BaseModel):
    id: str
    username: str
    display_name: str
    profile_image: Optional[str] = None
    is_online: bool = False

    model_config = {"from_attributes": True}


class UserSearchItem(BaseModel):
    id: str
    username: str
    display_name: str
    profile_image: Optional[str] = None
    is_online: bool = False
    connection_status: Literal["none", "pending_sent", "pending_received", "accepted"] = "none"
    connection_id: Optional[str] = None
    direct_room_id: Optional[str] = None

    model_config = {"from_attributes": True}


class ConnectionRequestCreate(BaseModel):
    target_user_id: str


class ConnectionItem(BaseModel):
    id: str
    status: Literal["pending", "accepted", "declined"]
    direction: Literal["incoming", "outgoing"]
    peer: PeerUserSummary
    direct_room_id: Optional[str] = None
    created_at: datetime


class ConnectionsOverviewResponse(BaseModel):
    contacts: List[ConnectionItem]
    incoming_requests: List[ConnectionItem]
    outgoing_requests: List[ConnectionItem]


class DirectRoomResponse(BaseModel):
    room_id: str
    room_code: str
    peer: PeerUserSummary
