from typing import Annotated
from uuid import UUID

from fastapi import APIRouter, Depends, HTTPException, Request
from fastapi.security import HTTPAuthorizationCredentials, HTTPBearer
from pydantic import BaseModel, ConfigDict, Field
from sqlalchemy.ext.asyncio import AsyncSession

from app.core.database import get_session
from app.modules.auth.service import (
    Unauthorized,
    dev_sign_in,
    provider_sign_in,
    refresh_session,
    resolve_user,
    sign_out,
)

router = APIRouter(prefix="/auth")
Database = Annotated[AsyncSession, Depends(get_session)]
bearer = HTTPBearer(auto_error=False)
Bearer = Annotated[HTTPAuthorizationCredentials | None, Depends(bearer)]


class DevLogin(BaseModel):
    model_config = ConfigDict(extra="forbid")
    credential: str = Field(min_length=32, max_length=512)


class GoogleLogin(BaseModel):
    model_config = ConfigDict(extra="forbid")
    identityToken: str = Field(min_length=1, max_length=16_384)


class AppleLogin(GoogleLogin):
    rawNonce: str = Field(min_length=1, max_length=256)


class Refresh(BaseModel):
    model_config = ConfigDict(extra="forbid")
    refreshToken: str = Field(min_length=1, max_length=128)


class TokenPair(BaseModel):
    version: int = 1
    accessToken: str
    refreshToken: str


def access_token(request: Request, auth: Bearer) -> str:
    if (
        not request.app.state.sign_in_enabled
        or auth is None
        or len(auth.credentials) > 128
    ):
        raise Unauthorized
    return auth.credentials


async def current_user(
    db: Database, token: Annotated[str, Depends(access_token)]
) -> UUID:
    return await resolve_user(db, token)


Actor = Annotated[UUID, Depends(current_user)]


@router.post("/dev/sign-in")
async def login(body: DevLogin, db: Database, request: Request) -> TokenPair:
    credentials = request.app.state.dev_credentials
    if not credentials:
        raise HTTPException(404)
    return TokenPair(**await dev_sign_in(db, credentials, body.credential))


async def exchange(
    provider: str, body: GoogleLogin, db: AsyncSession, request: Request
) -> TokenPair:
    verifier = request.app.state.identity_verifiers.get(provider)
    if verifier is None:
        raise HTTPException(404)
    request.app.state.sign_in_limiter.check(
        request.client.host if request.client else "unknown"
    )
    subject = await verifier.subject(
        body.identityToken, getattr(body, "rawNonce", None)
    )
    return TokenPair(**await provider_sign_in(db, provider, subject))


@router.post("/social/google")
async def google(body: GoogleLogin, db: Database, request: Request) -> TokenPair:
    return await exchange("google", body, db, request)


@router.post("/social/apple")
async def apple(body: AppleLogin, db: Database, request: Request) -> TokenPair:
    return await exchange("apple", body, db, request)


@router.post("/refresh")
async def refresh(body: Refresh, db: Database, request: Request) -> TokenPair:
    if not request.app.state.sign_in_enabled:
        raise Unauthorized
    return TokenPair(**await refresh_session(db, body.refreshToken))


@router.post("/sign-out", status_code=204)
async def logout(db: Database, token: Annotated[str, Depends(access_token)]) -> None:
    await sign_out(db, token)
