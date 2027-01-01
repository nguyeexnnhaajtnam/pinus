import asyncio
import json
import logging
from contextlib import asynccontextmanager
from pathlib import Path
from time import perf_counter
from traceback import extract_tb
from typing import Annotated
from uuid import uuid4

from fastapi import Depends, FastAPI, Request
from fastapi.exceptions import RequestValidationError
from fastapi.responses import JSONResponse
from sqlalchemy import text
from sqlalchemy.exc import IntegrityError, SQLAlchemyError
from sqlalchemy.ext.asyncio import AsyncSession, async_sessionmaker, create_async_engine
from starlette.exceptions import HTTPException

from app.core.database import get_session
from app.core.settings import Settings
from app.modules.auth.accounts import EmailRateLimited, InvalidCode
from app.modules.auth.mail import Mailer
from app.modules.auth.router import router as auth_router
from app.modules.auth.service import AccountConflict, Unauthorized
from app.modules.auth.social import (
    IdentityVerifier,
    ProviderUnavailable,
    SignInLimiter,
    SignInRateLimited,
)
from app.modules.content.router import router as content_router
from app.modules.content.service import InvalidContent, StaleMemory
from app.modules.media.router import router as media_router
from app.modules.media.service import UploadLimit
from app.modules.media.storage import InvalidMedia, Storage, StorageUnavailable
from app.modules.pairing.router import router as pairing_router
from app.modules.pairing.service import (
    EntitlementRequired,
    InvitationRateLimited,
    PairingConflict,
)
from app.modules.spaces.router import router as space_router
from app.modules.spaces.service import SpaceUnavailable

logger = logging.getLogger("uvicorn.error")
MAX_BODY = 512 * 1024


def error(request: Request, status: int, code: str, message: str, headers=None):
    return JSONResponse(
        {
            "error": {
                "code": code,
                "message": message,
                "request_id": request.state.request_id,
            }
        },
        status_code=status,
        headers=headers,
    )


def route_template(request: Request) -> str | None:
    """The route without its values, which can identify people's content."""
    return getattr(request.scope.get("route"), "path", None)


def log_failure(request: Request, exc: Exception) -> None:
    """Reports where a request failed. An error's text can hold private values.

    An error reporting service would be called from here.
    """
    logger.error(
        json.dumps(
            {
                "event": "failure",
                "request_id": request.state.request_id,
                "route": route_template(request),
                "error": type(exc).__name__,
                "at": [
                    f"{Path(frame.filename).name}:{frame.lineno}"
                    for frame in extract_tb(exc.__traceback__)[-8:]
                ],
            }
        )
    )


class BodyLimit:
    """Refuses bodies larger than any valid request. Files go to storage."""

    def __init__(self, app):
        self.app = app

    async def __call__(self, scope, receive, send):
        if scope["type"] != "http":
            return await self.app(scope, receive, send)
        messages, size = [], 0
        while True:
            message = await receive()
            messages.append(message)
            size += len(message.get("body", b""))
            if size > MAX_BODY:
                response = JSONResponse(
                    {
                        "error": {
                            "code": "body_too_large",
                            "message": "The request is too large",
                            "request_id": uuid4().hex,
                        }
                    },
                    status_code=413,
                    headers={"Connection": "close"},
                )
                return await response(scope, receive, send)
            if not message.get("more_body"):
                break

        async def replay():
            return messages.pop(0) if messages else await receive()

        await self.app(scope, replay, send)


def create_app(settings: Settings | None = None) -> FastAPI:
    config = settings if settings is not None else Settings()

    @asynccontextmanager
    async def lifespan(application: FastAPI):
        application.state.media_processing_slots = asyncio.Semaphore(2)
        engine = create_async_engine(
            config.database_url.get_secret_value(),
            pool_pre_ping=True,
            hide_parameters=True,
            connect_args={"timeout": config.database_timeout},
        )
        application.state.sessions = async_sessionmaker(engine, expire_on_commit=False)
        try:
            yield
        finally:
            await engine.dispose()

    documented = config.environment != "production"
    app = FastAPI(
        title="Pinus",
        lifespan=lifespan,
        openapi_url="/openapi.json" if documented else None,
    )
    app.state.settings = config
    app.state.storage = Storage(config) if config.media_bucket else None
    app.state.dev_credentials = (
        config.dev_credentials if config.environment != "production" else {}
    )
    app.state.identity_verifiers = {
        provider: IdentityVerifier(provider, audiences)
        for provider, audiences in (
            ("google", config.google_audiences),
            ("apple", config.apple_audiences),
        )
        if audiences
    }
    app.state.mailer = Mailer(config) if config.smtp_host else None
    app.state.sign_in_limiter = SignInLimiter()
    app.state.password_limiter = SignInLimiter(limit=10, window=300)
    app.state.sign_in_enabled = bool(
        app.state.dev_credentials or app.state.identity_verifiers or app.state.mailer
    )
    app.include_router(auth_router)
    app.include_router(space_router)
    app.include_router(content_router)
    app.include_router(media_router)
    app.include_router(pairing_router)

    @app.exception_handler(PairingConflict)
    async def pairing_conflict(request: Request, exc: PairingConflict):
        return error(
            request,
            409,
            "pairing_conflict",
            "Pairing state changed or action is unavailable",
        )

    @app.exception_handler(InvitationRateLimited)
    async def invitation_limited(request: Request, exc: InvitationRateLimited):
        return error(
            request,
            429,
            "invitation_rate_limited",
            "Too many invitations were made",
            {"Retry-After": str(exc.retry_after)},
        )

    @app.exception_handler(EntitlementRequired)
    async def entitlement_required(request: Request, exc: EntitlementRequired):
        return error(
            request,
            403,
            "restoration_unavailable",
            "Verified restoration is unavailable",
        )

    @app.exception_handler(InvalidContent)
    async def invalid_content(request: Request, exc: InvalidContent):
        return error(
            request, 422, "invalid_content", "Invalid memory, attachment, or cursor"
        )

    @app.exception_handler(StaleMemory)
    async def stale_memory(request: Request, exc: StaleMemory):
        return error(
            request, 409, "stale_memory", "The memory was changed by another request"
        )

    @app.exception_handler(InvalidMedia)
    async def invalid_media(request: Request, exc: InvalidMedia):
        return error(
            request, 422, "invalid_media", "The upload is invalid, missing, or expired"
        )

    @app.exception_handler(StorageUnavailable)
    async def unavailable_storage(request: Request, exc: StorageUnavailable):
        return error(
            request, 503, "storage_unavailable", "Media storage is unavailable"
        )

    @app.exception_handler(UploadLimit)
    async def upload_limit(request: Request, exc: UploadLimit):
        return error(request, 429, "upload_limit", "Too many outstanding uploads")

    @app.exception_handler(Unauthorized)
    async def unauthorized(request: Request, exc: Unauthorized):
        return error(
            request,
            401,
            "unauthorized",
            "Authentication required",
            {"WWW-Authenticate": "Bearer"},
        )

    @app.exception_handler(AccountConflict)
    async def account_conflict(request: Request, exc: AccountConflict):
        return error(
            request,
            409,
            "account_conflict",
            "This address already has an account with another sign-in method",
        )

    @app.exception_handler(InvalidCode)
    async def invalid_code(request: Request, exc: InvalidCode):
        return error(request, 400, "invalid_code", "The code is invalid or expired")

    @app.exception_handler(EmailRateLimited)
    async def email_limited(request: Request, exc: EmailRateLimited):
        return error(
            request,
            429,
            "email_rate_limited",
            "Too many messages were requested",
            {"Retry-After": "60"},
        )

    @app.exception_handler(ProviderUnavailable)
    async def provider_unavailable(request: Request, exc: ProviderUnavailable):
        return error(
            request, 503, "provider_unavailable", "Sign-in provider is unavailable"
        )

    @app.exception_handler(SignInRateLimited)
    async def sign_in_limited(request: Request, exc: SignInRateLimited):
        return error(
            request,
            429,
            "sign_in_rate_limited",
            "Try again later",
            {"Retry-After": "60"},
        )

    @app.exception_handler(SpaceUnavailable)
    async def unavailable(request: Request, exc: SpaceUnavailable):
        return error(request, 404, "space_not_found", "Space or request not found")

    @app.exception_handler(IntegrityError)
    async def integrity_conflict(request: Request, exc: IntegrityError):
        if getattr(exc.orig, "sqlstate", None) == "23505":
            return error(
                request, 409, "conflict", "Request conflicts with existing data"
            )
        log_failure(request, exc)
        return error(request, 500, "internal_error", "Internal server error")

    @app.middleware("http")
    async def identify_request(request: Request, call_next):
        request.state.request_id = uuid4().hex
        started = perf_counter()
        try:
            response = await call_next(request)
        except Exception as exc:  # noqa: BLE001 - sanitize failures at the HTTP boundary
            log_failure(request, exc)
            response = error(request, 500, "internal_error", "Internal server error")
        response.headers["X-Request-ID"] = request.state.request_id
        response.headers["Cache-Control"] = "no-store"
        response.headers["X-Content-Type-Options"] = "nosniff"
        logger.info(
            json.dumps(
                {
                    "event": "request",
                    "request_id": request.state.request_id,
                    "method": request.method,
                    "route": route_template(request),
                    "status": response.status_code,
                    "ms": round((perf_counter() - started) * 1000),
                }
            )
        )
        return response

    @app.exception_handler(HTTPException)
    async def http_error(request: Request, exc: HTTPException):
        return error(
            request, exc.status_code, "http_error", "Request failed", exc.headers
        )

    @app.exception_handler(RequestValidationError)
    async def validation_error(request: Request, exc: RequestValidationError):
        return error(request, 422, "validation_error", "Invalid request")

    @app.get("/health")
    async def health():
        return {"status": "healthy"}

    @app.get("/ready")
    async def ready(
        request: Request, session: Annotated[AsyncSession, Depends(get_session)]
    ):
        try:
            async with asyncio.timeout(config.database_timeout):
                await session.execute(text("SELECT 1"))
        except (SQLAlchemyError, OSError, TimeoutError):
            return error(request, 503, "database_unavailable", "Service is not ready")
        return {"status": "ready"}

    app.add_middleware(BodyLimit)
    return app
