import asyncio
from contextlib import asynccontextmanager
from datetime import datetime, timezone

from fastapi import FastAPI, Query, WebSocket, WebSocketDisconnect, status
from fastapi.middleware.cors import CORSMiddleware

from app.config import get_settings
from app.database import Base, SessionLocal, engine
from app.routers import auth, connections, livekit, messages, rooms
from app.schemas.message import MessageCreateRequest
from app.services import message_service, room_service
from app.utils.security import get_user_from_token
from app.websocket.connection_manager import manager
from app.websocket.events import WebSocketEvent

settings = get_settings()


async def _room_cleanup_loop():
    while True:
        try:
            db = SessionLocal()
            try:
                room_service.cleanup_expired_rooms(db)
            finally:
                db.close()
        except Exception:
            pass
        await asyncio.sleep(300)


@asynccontextmanager
async def lifespan(_app: FastAPI):
    Base.metadata.create_all(bind=engine)
    cleanup_task = asyncio.create_task(_room_cleanup_loop())
    try:
        yield
    finally:
        cleanup_task.cancel()


app = FastAPI(
    title=settings.APP_NAME,
    version="1.0.0",
    description="Self-hosted real-time communication backend for Private Connect",
    lifespan=lifespan,
)

app.add_middleware(
    CORSMiddleware,
    allow_origins=settings.cors_origin_list,
    allow_credentials=True,
    allow_methods=["*"],
    allow_headers=["*"],
)

app.include_router(auth.router)
app.include_router(connections.router)
app.include_router(rooms.router)
app.include_router(messages.router)
app.include_router(livekit.router)


@app.get("/health", tags=["Health"])
def health_check():
    return {
        "status": "ok",
        "app": settings.APP_NAME,
        "timestamp": datetime.now(timezone.utc).isoformat(),
    }


@app.websocket("/ws/rooms/{room_id}")
async def room_websocket(
    websocket: WebSocket,
    room_id: str,
    token: str = Query(...),
):
    db = SessionLocal()
    try:
        user = get_user_from_token(token, db)
        if not user:
            await websocket.close(code=status.WS_1008_POLICY_VIOLATION, reason="Invalid token")
            return

        try:
            room_service.require_active_room(db, room_id)
            room_service.require_room_membership(db, room_id, user.id)
        except Exception:
            await websocket.close(code=status.WS_1008_POLICY_VIOLATION, reason="Unauthorized room access")
            return

        user.is_online = True
        user.last_seen_at = datetime.now(timezone.utc)
        db.commit()
        db.refresh(user)
        db.expunge(user)
        user_id = user.id
        user_display_name = user.display_name
    finally:
        db.close()

    await manager.connect(room_id, user_id, websocket)
    await manager.broadcast_to_room(
        room_id,
        WebSocketEvent.create(
            event="presence",
            room_id=room_id,
            sender_id=user_id,
            data={"user_id": user_id, "is_online": True},
        ),
        exclude_user_id=user_id,
    )

    try:
        while True:
            payload = await websocket.receive_json()
            event_type = payload.get("event")

            if event_type == "ping":
                await websocket.send_json(
                    WebSocketEvent.create(event="pong", room_id=room_id, sender_id=user_id)
                )
            elif event_type == "typing":
                is_typing = bool(payload.get("is_typing", False))
                await manager.broadcast_to_room(
                    room_id,
                    WebSocketEvent.create(
                        event="typing",
                        room_id=room_id,
                        sender_id=user_id,
                        data={
                            "user_id": user_id,
                            "display_name": user_display_name,
                            "is_typing": is_typing,
                        },
                    ),
                    exclude_user_id=user_id,
                )
            elif event_type == "send_message":
                text = str(payload.get("message", "")).strip()
                if not text:
                    continue
                msg_db = SessionLocal()
                try:
                    msg = message_service.create_message(
                        msg_db,
                        room_id,
                        user,
                        MessageCreateRequest(message=text, message_type="text"),
                    )
                finally:
                    msg_db.close()

                await manager.broadcast_to_room(
                    room_id,
                    WebSocketEvent.create(
                        event="new_message",
                        room_id=room_id,
                        sender_id=user_id,
                        data=msg.model_dump(mode="json"),
                    ),
                )
    except WebSocketDisconnect:
        manager.disconnect(room_id, websocket)
        await manager.broadcast_to_room(
            room_id,
            WebSocketEvent.create(
                event="presence",
                room_id=room_id,
                sender_id=user_id,
                data={"user_id": user_id, "is_online": False},
            ),
        )
    except Exception:
        manager.disconnect(room_id, websocket)
