from functools import lru_cache
from typing import List
from pydantic_settings import BaseSettings, SettingsConfigDict


class Settings(BaseSettings):
    model_config = SettingsConfigDict(
        env_file=".env",
        env_file_encoding="utf-8",
        extra="ignore",
    )

    APP_NAME: str = "Private Connect"
    APP_ENV: str = "development"
    DEBUG: bool = True
    HOST: str = "0.0.0.0"
    PORT: int = 8000

    # Security & JWT
    JWT_SECRET_KEY: str = "CHANGE_ME_DEV_ONLY_SECRET_KEY_NOT_FOR_PRODUCTION"
    JWT_ALGORITHM: str = "HS256"
    ACCESS_TOKEN_EXPIRE_MINUTES: int = 60 * 24 * 7  # 7 days

    # Database
    DATABASE_URL: str = "sqlite:///./data/private_connect.db"

    # CORS
    CORS_ORIGINS: str = "*"

    # LiveKit
    LIVEKIT_API_KEY: str = "devkey"
    LIVEKIT_API_SECRET: str = "secret_change_me_to_32_plus_chars_long"
    LIVEKIT_URL: str = "ws://localhost:7880"
    LIVEKIT_PUBLIC_URL: str = "ws://localhost:7880"

    # TURN / coturn
    TURN_URL: str = ""
    TURNS_URL: str = ""
    TURN_USERNAME: str = ""
    TURN_PASSWORD: str = ""

    # Room Policies
    ROOM_DEFAULT_TTL_HOURS: int = 24
    ROOM_MAX_PARTICIPANTS: int = 16

    # Rate Limiting
    LOGIN_RATE_LIMIT_ATTEMPTS: int = 10
    LOGIN_RATE_LIMIT_WINDOW_SECONDS: int = 300
    JOIN_CODE_RATE_LIMIT_ATTEMPTS: int = 15
    JOIN_CODE_RATE_LIMIT_WINDOW_SECONDS: int = 300

    @property
    def cors_origin_list(self) -> List[str]:
        if self.CORS_ORIGINS.strip() == "*":
            return ["*"]
        return [origin.strip() for origin in self.CORS_ORIGINS.split(",") if origin.strip()]


@lru_cache
def get_settings() -> Settings:
    return Settings()
