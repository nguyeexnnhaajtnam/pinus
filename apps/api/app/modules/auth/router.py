from datetime import datetime
from typing import Annotated, Literal
from uuid import UUID

from fastapi import APIRouter, BackgroundTasks, Depends, HTTPException, Request
from fastapi.security import HTTPAuthorizationCredentials, HTTPBearer
from pydantic import AfterValidator, BaseModel, ConfigDict, Field, SecretStr
from sqlalchemy.ext.asyncio import AsyncSession

from app.core.database import get_session
from app.modules.auth import accounts
from app.modules.auth.deletion import request_deletion
from app.modules.auth.passwords import MAX_LENGTH, MIN_LENGTH, acceptable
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


def new_password(value: SecretStr) -> SecretStr:
    return SecretStr(acceptable(value.get_secret_value()))


def display_name(value: str) -> str:
    value = " ".join(value.split())
    if not value.isprintable() or not value:
        raise ValueError("Enter a name")
    return value


Email = Annotated[str, Field(max_length=320), AfterValidator(accounts.normalize_email)]
NewPassword = Annotated[
    SecretStr,
    Field(min_length=MIN_LENGTH, max_length=MAX_LENGTH),
    AfterValidator(new_password),
]
Secret = Annotated[str, Field(min_length=1, max_length=128)]
Code = Annotated[str, Field(min_length=1, max_length=32)]


class EmailRequest(BaseModel):
    model_config = ConfigDict(extra="forbid")
    email: Email


class Registration(EmailRequest):
    displayName: Annotated[str, Field(max_length=80), AfterValidator(display_name)]
    password: NewPassword


class PasswordLogin(EmailRequest):
    password: SecretStr = Field(min_length=1, max_length=MAX_LENGTH)


class Resend(BaseModel):
    model_config = ConfigDict(extra="forbid")
    requestToken: Secret
    purpose: Literal["verify", "reset"] = "verify"


class VerifyEmail(BaseModel):
    model_config = ConfigDict(extra="forbid")
    requestToken: Secret
    code: Code


class ResetPassword(VerifyEmail):
    password: NewPassword


class CodeRequested(BaseModel):
    """Identical whether or not the address has an account."""

    requestToken: str
    codeExpiresIn: int = int(accounts.CODE_LIFETIME.total_seconds())
    resendAfter: int = int(accounts.RESEND_DELAY.total_seconds())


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
    claims = await verifier.identify(
        body.identityToken, getattr(body, "rawNonce", None)
    )
    return TokenPair(**await provider_sign_in(db, provider, claims))


@router.post("/social/google")
async def google(body: GoogleLogin, db: Database, request: Request) -> TokenPair:
    return await exchange("google", body, db, request)


@router.post("/social/apple")
async def apple(body: AppleLogin, db: Database, request: Request) -> TokenPair:
    return await exchange("apple", body, db, request)


def email_enabled(request: Request) -> None:
    """Rejects email routes without SMTP and limits attempts per address."""
    if request.app.state.mailer is None:
        raise HTTPException(404)
    request.app.state.sign_in_limiter.check(
        request.client.host if request.client else "unknown"
    )


emails = APIRouter(dependencies=[Depends(email_enabled)])


def deliver(request: Request, tasks: BackgroundTasks, message: tuple | None) -> None:
    # Sent after the response, so timing does not reveal whether one was due.
    if message:
        kind, address, values = message
        tasks.add_task(request.app.state.mailer.send, kind, address, **values)


@emails.post("/register", status_code=202)
async def register(
    body: Registration, db: Database, request: Request, tasks: BackgroundTasks
) -> CodeRequested:
    secret, message = await accounts.register(
        db, body.email, body.password.get_secret_value(), body.displayName
    )
    deliver(request, tasks, message)
    return CodeRequested(requestToken=secret)


@emails.post("/email/verify")
async def verify_email(body: VerifyEmail, db: Database) -> TokenPair:
    return TokenPair(**await accounts.verify(db, body.requestToken, body.code))


@emails.post("/email/resend", status_code=202)
async def resend_email(
    body: Resend, db: Database, request: Request, tasks: BackgroundTasks
) -> CodeRequested:
    message = await accounts.resend(db, body.purpose, body.requestToken)
    deliver(request, tasks, message)
    return CodeRequested(requestToken=body.requestToken)


@emails.post("/login")
async def password_login(
    body: PasswordLogin, db: Database, request: Request
) -> TokenPair:
    request.app.state.password_limiter.check(body.email)
    return TokenPair(
        **await accounts.login(db, body.email, body.password.get_secret_value())
    )


@emails.post("/password/forgot", status_code=202)
async def forgot_password(
    body: EmailRequest, db: Database, request: Request, tasks: BackgroundTasks
) -> CodeRequested:
    secret, message = await accounts.begin(db, "reset", body.email)
    deliver(request, tasks, message)
    return CodeRequested(requestToken=secret)


@emails.post("/password/reset", status_code=204)
async def reset_password(body: ResetPassword, db: Database) -> None:
    await accounts.reset_password(
        db, body.requestToken, body.code, body.password.get_secret_value()
    )


router.include_router(emails)


class Deletion(BaseModel):
    eraseAfter: datetime


@router.delete("/account")
async def delete_account(
    db: Database, actor: Actor, request: Request, tasks: BackgroundTasks
) -> Deletion:
    """Signs out everywhere. Signing in again before the date keeps the account."""
    after, email = await request_deletion(db, actor)
    if email and request.app.state.mailer:
        date = f"{after:%B} {after.day}, {after.year}"
        deliver(request, tasks, ("deletion", email, {"date": date}))
    return Deletion(eraseAfter=after)


@router.post("/refresh")
async def refresh(body: Refresh, db: Database, request: Request) -> TokenPair:
    if not request.app.state.sign_in_enabled:
        raise Unauthorized
    return TokenPair(**await refresh_session(db, body.refreshToken))


@router.post("/sign-out", status_code=204)
async def logout(db: Database, token: Annotated[str, Depends(access_token)]) -> None:
    await sign_out(db, token)
