from datetime import timedelta
from typing import List
from livekit import api as livekit_api
from sqlalchemy.orm import Session

from app.config import get_settings
from app.models.user import User
from app.schemas.room import LiveKitIceServer, LiveKitTokenResponse
from app.services import room_service

settings = get_settings()


def _build_ice_servers() -> List[LiveKitIceServer]:
    servers: List[LiveKitIceServer] = [
        LiveKitIceServer(urls=["stun:stun.l.google.com:19302", "stun:stun1.l.google.com:19302"]),
    ]
    turn_urls: List[str] = []
    if settings.TURN_URL:
        turn_urls.append(settings.TURN_URL)
    if settings.TURNS_URL:
        turn_urls.append(settings.TURNS_URL)
    if turn_urls:
        servers.append(
            LiveKitIceServer(
                urls=turn_urls,
                username=settings.TURN_USERNAME or None,
                credential=settings.TURN_PASSWORD or None,
            )
        )
    return servers


def generate_livekit_token(db: Session, room_id: str, user: User) -> LiveKitTokenResponse:
    room = room_service.require_active_room(db, room_id)
    room_service.require_room_membership(db, room.id, user.id)

    # Use room.id as LiveKit room name so 8-digit codes aren't leaked in WebRTC room names
    lk_room_name = f"pc_{room.id}"
    grants = livekit_api.VideoGrants(
        room_join=True,
        room=lk_room_name,
        can_publish=True,
        can_subscribe=True,
        can_publish_data=True,
    )

    token = (
        livekit_api.AccessToken(settings.LIVEKIT_API_KEY, settings.LIVEKIT_API_SECRET)
        .with_identity(user.id)
        .with_name(user.display_name)
        .with_metadata(user.username)
        .with_grants(grants)
        .with_ttl(timedelta(hours=4))
        .to_jwt()
    )

    return LiveKitTokenResponse(
        token=token,
        livekit_url=settings.LIVEKIT_PUBLIC_URL or settings.LIVEKIT_URL,
        room_name=lk_room_name,
        identity=user.id,
        display_name=user.display_name,
        ice_servers=_build_ice_servers(),
    )
