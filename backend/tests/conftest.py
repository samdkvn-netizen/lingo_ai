from __future__ import annotations

import os
import sys
from pathlib import Path

# Ensure deterministic 0-cost mock stack before importing the app.
BACKEND_ROOT = Path(__file__).resolve().parents[1]
if str(BACKEND_ROOT) not in sys.path:
    sys.path.insert(0, str(BACKEND_ROOT))

os.environ["ENV"] = "dev"
os.environ["AUTH_MODE"] = "mock"
os.environ["DB_MODE"] = "memory"
os.environ["AI_PROVIDER_MODE"] = "mock"
os.environ["FREE_DAILY_CALL_SECONDS"] = "600"
os.environ["FREE_DAILY_CALL_MAX_COUNT"] = "3"
os.environ["SUPABASE_JWT_SECRET"] = ""

import pytest
from fastapi.testclient import TestClient

from app.config import get_settings
from app.main import app
from app.services import pipeline_registry


@pytest.fixture(autouse=True)
def fresh_state():
    get_settings.cache_clear()
    pipeline_registry.reset_registry()
    yield
    pipeline_registry.reset_registry()
    get_settings.cache_clear()


@pytest.fixture
def client():
    with TestClient(app) as test_client:
        yield test_client


@pytest.fixture
def auth_headers():
    return {"Authorization": "Bearer test-user-1"}


@pytest.fixture
def repo():
    return pipeline_registry.get_repository()
