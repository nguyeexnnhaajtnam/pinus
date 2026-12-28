from typing import Literal
from uuid import UUID

from pydantic import Field, SecretStr, field_validator, model_validator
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
