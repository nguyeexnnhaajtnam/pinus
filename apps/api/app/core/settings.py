from typing import Literal
from uuid import UUID

from pydantic import AnyHttpUrl, Field, SecretStr, field_validator, model_validator
from pydantic_settings import BaseSettings, SettingsConfigDict
from sqlalchemy.engine import make_url
from sqlalchemy.exc import ArgumentError


class Settings(BaseSettings):
    model_config = SettingsConfigDict(
        env_prefix="PINUS_", env_file=".env.pinus", hide_input_in_errors=True
    )

    environment: Literal["development", "test", "production"] = "development"
    database_url: SecretStr
    database_timeout: float = Field(default=3, gt=0, le=30)
    dev_credentials: dict[UUID, SecretStr] = Field(default_factory=dict)
    google_audiences: set[str] = Field(default_factory=set)
    apple_audiences: set[str] = Field(default_factory=set)
    smtp_host: str | None = None
    smtp_port: int = Field(default=587, ge=1, le=65535)
    smtp_security: Literal["starttls", "tls", "plain"] = "starttls"
    smtp_sender: str | None = None
    smtp_username: str | None = None
    smtp_password: SecretStr | None = None
    media_bucket: str | None = None
    media_endpoint: AnyHttpUrl | None = None
    media_region: str = "us-east-1"
    media_access_key: SecretStr | None = None
    media_secret_key: SecretStr | None = None
    image_max_bytes: int = Field(default=10 * 1024**2, gt=0, le=32 * 1024**2)
    video_max_bytes: int = Field(default=40 * 1024**2, gt=0, le=128 * 1024**2)
    video_max_seconds: int = Field(default=90, gt=0, le=300)
    memory_max_attachments: int = Field(default=6, gt=0, le=20)
    media_formats: set[
        Literal["image/jpeg", "image/png", "image/webp", "video/mp4"]
    ] = {"image/jpeg", "image/png", "image/webp", "video/mp4"}

    @model_validator(mode="after")
    def validate_dev_credentials(self):
        secrets = [
            secret.get_secret_value() for secret in self.dev_credentials.values()
        ]
        if secrets and self.environment == "production":
            raise ValueError("Development credentials are forbidden in production")
        if any(len(value) < 32 or not value.isascii() for value in secrets):
            raise ValueError(
                "Development credentials require at least 32 ASCII characters"
            )
        if len(set(secrets)) != len(secrets):
            raise ValueError("Development credentials must be distinct")
        if any(
            not value.strip() for value in self.google_audiences | self.apple_audiences
        ):
            raise ValueError("Sign-in audiences must not be blank")
        if bool(self.media_access_key) != bool(self.media_secret_key):
            raise ValueError("Configure both storage credential fields or neither")
        if bool(self.smtp_host) != bool(self.smtp_sender):
            raise ValueError("Configure both SMTP host and sender")
        if bool(self.smtp_username) != bool(self.smtp_password):
            raise ValueError("Configure both SMTP username and password")
        if (
            self.smtp_host
            and self.smtp_security == "plain"
            and (
                self.environment == "production"
                or self.smtp_host not in {"localhost", "127.0.0.1", "::1"}
            )
        ):
            raise ValueError("Plain SMTP is limited to local development")
        if (
            self.environment == "production"
            and self.media_endpoint
            and self.media_endpoint.scheme != "https"
        ):
            raise ValueError("Production storage endpoints require HTTPS")
        return self

    @field_validator("database_url")
    @classmethod
    def validate_database_url(cls, value: SecretStr) -> SecretStr:
        try:
            url = make_url(value.get_secret_value())
            if url.drivername == "postgresql+asyncpg" and url.host and url.database:
                return value
        except (ArgumentError, ValueError):
            pass
        raise ValueError(
            "Database URL must specify PostgreSQL with asyncpg, host and database"
        )
