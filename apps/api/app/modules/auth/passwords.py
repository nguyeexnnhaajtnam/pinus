"""Password policy and Argon2id hashing."""

import asyncio
from concurrent.futures import ThreadPoolExecutor
from unicodedata import normalize

from argon2 import PasswordHasher
from argon2.exceptions import InvalidHashError, VerificationError

MIN_LENGTH, MAX_LENGTH = 10, 256

# argon2-cffi defaults to Argon2id with the RFC 9106 low-memory profile.
hasher = PasswordHasher()
# Each hash uses 64 MiB, so only a few run at once.
workers = ThreadPoolExecutor(max_workers=4, thread_name_prefix="argon2")
# Checked for unknown accounts so they take as long as real ones.
DECOY = hasher.hash("no account has this password")


def acceptable(password: str) -> str:
    """Returns the canonical form of a new password, or raises ValueError."""
    password = normalize("NFC", password)
    if not MIN_LENGTH <= len(password) <= MAX_LENGTH:
        raise ValueError("Unacceptable password length")
    return password


async def hash_password(password: str) -> str:
    return await asyncio.get_running_loop().run_in_executor(
        workers, hasher.hash, password
    )


def _matches(stored: str | None, password: str) -> bool:
    try:
        return hasher.verify(stored or DECOY, password) and stored is not None
    except (VerificationError, InvalidHashError):
        return False


async def verify_password(stored: str | None, password: str) -> bool:
    return await asyncio.get_running_loop().run_in_executor(
        workers, _matches, stored, normalize("NFC", password)
    )
