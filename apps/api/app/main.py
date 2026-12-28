import asyncio
import json
import logging
from contextlib import asynccontextmanager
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
from app.modules.auth.router import router as auth_router
from app.modules.auth.service import Unauthorized
from app.modules.invitations.service import InvitationRateLimited, InvitationUnavailable
from app.modules.spaces.router import router as space_router
from app.modules.spaces.service import MembershipChangeUnavailable, SpaceUnavailable

logger = logging.getLogger("uvicorn.error")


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


def create_app(settings: Settings | None = None) -> FastAPI:
    config = settings if settings is not None else Settings()

    @asynccontextmanager
    async def lifespan(application: FastAPI):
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

    app = FastAPI(title="Pinus", lifespan=lifespan)
    app.state.dev_credentials = (
        config.dev_credentials if config.environment != "production" else {}
    )
    app.include_router(auth_router)
    app.include_router(space_router)

    @app.exception_handler(Unauthorized)
    async def unauthorized(request: Request, exc: Unauthorized):
        return error(
            request,
            401,
            "unauthorized",
            "Authentication required",
            {"WWW-Authenticate": "Bearer"},
        )

    @app.exception_handler(SpaceUnavailable)
    async def unavailable(request: Request, exc: SpaceUnavailable):
        return error(request, 404, "space_not_found", "Space or request not found")

    @app.exception_handler(InvitationUnavailable)
    async def invalid_invitation(request: Request, exc: InvitationUnavailable):
        return error(request, 404, "invitation_unavailable", "Invitation unavailable")

    @app.exception_handler(InvitationRateLimited)
    async def limited_invitation(request: Request, exc: InvitationRateLimited):
        return error(
            request,
            429,
            "invitation_rate_limited",
            "Try again later",
            {"Retry-After": "900"},
        )

    @app.exception_handler(MembershipChangeUnavailable)
    async def membership_conflict(request: Request, exc: MembershipChangeUnavailable):
        return error(
            request, 409, "membership_conflict", "Membership change unavailable"
        )

    @app.exception_handler(IntegrityError)
    async def integrity_conflict(request: Request, exc: IntegrityError):
        if getattr(exc.orig, "sqlstate", None) == "23505":
            return error(
                request, 409, "conflict", "Request conflicts with existing data"
            )
        return error(request, 500, "internal_error", "Internal server error")

    @app.middleware("http")
    async def identify_request(request: Request, call_next):
        request.state.request_id = uuid4().hex
        try:
            response = await call_next(request)
        except Exception:  # noqa: BLE001 - sanitize failures at the HTTP boundary
            response = error(request, 500, "internal_error", "Internal server error")
        response.headers["X-Request-ID"] = request.state.request_id
        response.headers["Cache-Control"] = "no-store"
        logger.info(
            json.dumps(
                {
                    "event": "request",
                    "request_id": request.state.request_id,
                    "status": response.status_code,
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

    return app
