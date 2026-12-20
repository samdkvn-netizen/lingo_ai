from __future__ import annotations

from dataclasses import dataclass

import jwt
from fastapi import Header, HTTPException

from .config import get_settings


@dataclass(frozen=True)
class AuthUser:
    """Authenticated user (only the fields the API needs)."""

    id: str
    email: str = ""


def _bearer_token(authorization: str) -> str:
    if not authorization or not authorization.startswith("Bearer "):
        raise HTTPException(status_code=401, detail={"code": "MISSING_BEARER_TOKEN"})
    token = authorization.removeprefix("Bearer ").strip()
    if not token:
        raise HTTPException(status_code=401, detail={"code": "MISSING_BEARER_TOKEN"})
    return token


def verify_supabase_jwt(token: str) -> AuthUser:
    """Verify a Supabase access token using the project JWT secret.

    The secret is read from the environment. If it is missing we fail closed
    instead of falling back to a hardcoded development secret.
    """
    settings = get_settings()
    if not settings.SUPABASE_JWT_SECRET:
        raise HTTPException(status_code=500, detail={"code": "JWT_SECRET_NOT_CONFIGURED"})

    try:
        payload = jwt.decode(
            token,
            settings.SUPABASE_JWT_SECRET,
            algorithms=[settings.SUPABASE_JWT_ALGORITHM],
            audience=settings.SUPABASE_JWT_AUDIENCE or None,
            options={"verify_aud": bool(settings.SUPABASE_JWT_AUDIENCE)},
        )
    except jwt.PyJWTError as exc:
        raise HTTPException(status_code=401, detail={"code": "INVALID_TOKEN"}) from exc

    user_id = payload.get("sub")
    if not user_id:
        raise HTTPException(status_code=401, detail={"code": "INVALID_TOKEN"})
    return AuthUser(id=str(user_id), email=str(payload.get("email", "")))


def get_current_user(authorization: str = Header(default="")) -> AuthUser:
    """FastAPI dependency for `Authorization: Bearer <token>`.

    Mock auth is ONLY available when `ENV=dev` AND `AUTH_MODE=mock`.
    In every other combination a real Supabase JWT is required.
    """
    settings = get_settings()
    token = _bearer_token(authorization)

    if settings.AUTH_MODE == "mock":
        if not settings.is_dev:
            raise HTTPException(status_code=500, detail={"code": "MOCK_AUTH_DISABLED"})
        # `mock:<id>` lets tests/Postman choose an explicit user id.
        user_id = token.removeprefix("mock:") if token.startswith("mock:") else token
        if not user_id:
            raise HTTPException(status_code=401, detail={"code": "INVALID_TOKEN"})
        return AuthUser(id=user_id, email=f"{user_id}@mock.local")

    if settings.AUTH_MODE == "supabase":
        return verify_supabase_jwt(token)

    raise HTTPException(status_code=500, detail={"code": "UNKNOWN_AUTH_MODE"})
