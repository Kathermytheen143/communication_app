from datetime import datetime
from typing import List, Optional
from pydantic import BaseModel, Field, field_validator


class MessageCreateRequest(BaseModel):
    message: str = Field(..., min_length=1, max_length=4000)
    message_type: str = Field(default="text", pattern=r"^(text|system)$")

    @field_validator("message")
    @classmethod
    def clean_message(cls, v: str) -> str:
        cleaned = v.strip()
        if not cleaned:
            raise ValueError("Message cannot be empty")
        return cleaned


class MessageResponse(BaseModel):
    id: str
    room_id: str
    sender_id: str
    sender_username: str
    sender_display_name: str
    sender_profile_image: Optional[str] = None
    message: str
    message_type: str
    created_at: datetime


class MessageListResponse(BaseModel):
    room_id: str
    messages: List[MessageResponse]
    has_more: bool = False
