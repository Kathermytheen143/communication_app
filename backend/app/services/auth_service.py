from datetime import datetime, timezone
from fastapi import HTTPException, status
from sqlalchemy import or_
from sqlalchemy.orm import Session

from app.models.user import User
from app.schemas.auth import (
    AuthTokenResponse,
    UserLoginRequest,
    UserProfileUpdateRequest,
    UserRegisterRequest,
    UserResponse,
)
from app.utils.security import create_access_token, hash_password, verify_password


def register_user(db: Session, payload: UserRegisterRequest) -> AuthTokenResponse:
    existing_username = db.query(User).filter(User.username == payload.username).first()
    if existing_username:
        raise HTTPException(
            status_code=status.HTTP_409_CONFLICT,
            detail="Username is already taken",
        )

    existing_email = db.query(User).filter(User.email == payload.email.lower()).first()
    if existing_email:
        raise HTTPException(
            status_code=status.HTTP_409_CONFLICT,
            detail="Email is already registered",
        )

    user = User(
        username=payload.username,
        display_name=payload.display_name,
        email=payload.email.lower(),
        password_hash=hash_password(payload.password),
        profile_image=payload.profile_image,
        is_online=True,
        last_seen_at=datetime.now(timezone.utc),
    )
    db.add(user)
    db.commit()
    db.refresh(user)

    token, expires_in = create_access_token(user.id, user.username)
    return AuthTokenResponse(
        access_token=token,
        expires_in=expires_in,
        user=UserResponse.model_validate(user),
    )


def login_user(db: Session, payload: UserLoginRequest) -> AuthTokenResponse:
    identifier = payload.username_or_email.strip().lower()
    user = (
        db.query(User)
        .filter(or_(User.username == identifier, User.email == identifier))
        .first()
    )
    if not user or not verify_password(payload.password, user.password_hash):
        raise HTTPException(
            status_code=status.HTTP_401_UNAUTHORIZED,
            detail="Invalid username/email or password",
        )
    if not user.is_active:
        raise HTTPException(
            status_code=status.HTTP_403_FORBIDDEN,
            detail="Account is deactivated",
        )

    user.is_online = True
    user.last_seen_at = datetime.now(timezone.utc)
    db.commit()
    db.refresh(user)

    token, expires_in = create_access_token(user.id, user.username)
    return AuthTokenResponse(
        access_token=token,
        expires_in=expires_in,
        user=UserResponse.model_validate(user),
    )


def update_user_profile(db: Session, user: User, payload: UserProfileUpdateRequest) -> UserResponse:
    if payload.display_name is not None:
        cleaned = payload.display_name.strip()
        if not cleaned:
            raise HTTPException(
                status_code=status.HTTP_400_BAD_REQUEST,
                detail="Display name cannot be blank",
            )
        user.display_name = cleaned

    if payload.profile_image is not None:
        user.profile_image = payload.profile_image.strip() or None

    if payload.is_online is not None:
        user.is_online = payload.is_online

    user.last_seen_at = datetime.now(timezone.utc)
    db.commit()
    db.refresh(user)
    return UserResponse.model_validate(user)


def logout_user(db: Session, user: User) -> None:
    user.is_online = False
    user.last_seen_at = datetime.now(timezone.utc)
    db.commit()
