from datetime import datetime
from typing import List, Optional
from pydantic import BaseModel, Field, field_validator


class RoomCreateRequest(BaseModel):
    room_name: str = Field(..., min_length=1, max_length=100)
    is_private: bool = True
    ttl_hours: Optional[int] = Field(default=None, ge=1, le=168)

    @field_validator("room_name")
    @classmethod
    def clean_room_name(cls, v: str) -> str:
        cleaned = v.strip()
        if not cleaned:
            raise ValueError("Room name cannot be blank")
        return cleaned


class RoomJoinRequest(BaseModel):
    room_code: str = Field(..., min_length=8, max_length=8, pattern=r"^\d{8}$")


class RoomLockRequest(BaseModel):
    is_locked: bool


class RemoveParticipantRequest(BaseModel):
    user_id: str = Field(..., min_length=1)


class RoomMemberResponse(BaseModel):
    id: str
    room_id: str
    user_id: str
    username: str
    display_name: str
    profile_image: Optional[str] = None
    is_online: bool
    role: str
    joined_at: datetime
    left_at: Optional[datetime] = None


class RoomResponse(BaseModel):
    id: str
    room_code: str
    room_name: str
    owner_id: str
    owner_name: str
    is_private: bool
    is_locked: bool
    is_active: bool
    created_at: datetime
    expires_at: datetime
    member_count: int = 0
    members: List[RoomMemberResponse] = []


class LiveKitTokenRequest(BaseModel):
    room_id: str = Field(..., min_length=1)


class LiveKitIceServer(BaseModel):
    urls: List[str]
    username: Optional[str] = None
    credential: Optional[str] = None


class LiveKitTokenResponse(BaseModel):
    token: str
    livekit_url: str
    room_name: str
    identity: str
    display_name: str
    ice_servers: List[LiveKitIceServer] = []
