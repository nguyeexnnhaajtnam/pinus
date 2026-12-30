"""Verifies Google and Apple identity tokens against the providers' keys."""

import asyncio
from collections import OrderedDict, deque
from datetime import UTC, datetime, timedelta
from hashlib import sha256
from hmac import compare_digest
from time import monotonic

import jwt

from app.modules.auth.accounts import normalize_email
from app.modules.auth.service import Claims, Unauthorized, token_hash

LEEWAY = timedelta(seconds=30)
PROVIDERS = {
    "google": (
        "https://www.googleapis.com/oauth2/v3/certs",
        ["https://accounts.google.com", "accounts.google.com"],
    ),
    "apple": (
        "https://appleid.apple.com/auth/keys",
        ["https://appleid.apple.com"],
    ),
}


class ProviderUnavailable(Exception):
    pass


class SignInRateLimited(Exception):
    pass


class IdentityVerifier:
    def __init__(self, provider: str, audiences: set[str], keys=None):
        url, self.issuers = PROVIDERS[provider]
        self.provider = provider
        self.audiences = sorted(audiences)
        self.keys = keys or jwt.PyJWKClient(url, lifespan=600, timeout=5)

    async def identify(self, token: str, raw_nonce: str | None = None) -> Claims:
        """Returns the verified identity, or raises if the token is not trusted."""
        # Key lookup can block on the network.
        claims = await asyncio.to_thread(self._claims, token)
        if self.provider == "apple":
            nonce = claims.get("nonce")
            expected = sha256((raw_nonce or "").encode()).hexdigest()
            if (
                not raw_nonce
                or not isinstance(nonce, str)
                or not compare_digest(nonce.encode(), expected.encode())
            ):
                raise Unauthorized
        subject = claims["sub"].strip()
        if not subject or len(subject) > 255:
            raise Unauthorized
        return Claims(
            subject=subject,
            # The signature's encoding can vary, so only the signed part counts.
            digest=token_hash(token.rpartition(".")[0]),
            expires_at=datetime.fromtimestamp(claims["exp"], UTC) + LEEWAY,
            email=self._email(claims),
            name=self._name(claims),
        )

    def _email(self, claims: dict) -> str | None:
        value = claims.get("email")
        if self.provider != "google" or claims.get("email_verified") is not True:
            return None
        try:
            return normalize_email(value) if isinstance(value, str) else None
        except ValueError:
            return None

    def _name(self, claims: dict) -> str | None:
        value = claims.get("name")
        return value.strip()[:80] or None if isinstance(value, str) else None

    def _claims(self, token: str) -> dict:
        try:
            key = self.keys.get_signing_key_from_jwt(token)
        except (jwt.PyJWKClientConnectionError, jwt.PyJWKSetError) as exc:
            raise ProviderUnavailable from exc
        except jwt.PyJWTError as exc:
            raise Unauthorized from exc
        except (ValueError, OSError) as exc:
            raise ProviderUnavailable from exc
        try:
            return jwt.decode(
                token,
                key,
                algorithms=["RS256"],
                audience=self.audiences,
                issuer=self.issuers,
                leeway=LEEWAY,
                options={"require": ["sub", "iat", "exp", "iss", "aud"]},
            )
        except jwt.PyJWTError as exc:
            raise Unauthorized from exc


class SignInLimiter:
    """Allows a number of attempts per minute per address, in this process."""

    def __init__(self, limit: int = 10, window: float = 60, addresses: int = 10_000):
        self.limit, self.window, self.addresses = limit, window, addresses
        self.attempts: OrderedDict[str, deque[float]] = OrderedDict()

    def check(self, address: str) -> None:
        now = monotonic()
        recent = self.attempts.setdefault(address, deque())
        self.attempts.move_to_end(address)
        while recent and recent[0] <= now - self.window:
            recent.popleft()
        if len(recent) >= self.limit:
            raise SignInRateLimited
        recent.append(now)
        if len(self.attempts) > self.addresses:
            self.attempts.popitem(last=False)
