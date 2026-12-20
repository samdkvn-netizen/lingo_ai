from __future__ import annotations

import json

import httpx

from app.config import get_settings
from app.services.feedback_service import send_telegram_feedback_alert


def test_feedback_submission_and_daily_limit(client, auth_headers) -> None:
    for i in range(5):
        resp = client.post(
            "/v1/feedback",
            headers=auth_headers,
            json={
                "category": ["bug", "feature", "ui_content"][i % 3],
                "message": f"Góp ý số {i + 1} từ Redmi 13C",
                "screen_name": "Learn",
                "app_version": "0.1.0",
                "theme_mode": "dark",
            },
        )
        assert resp.status_code == 200
        body = resp.json()
        assert body["accepted"] is True
        assert body["remaining_today"] == 4 - i
        assert "_record" not in body

    # 6th feedback same day -> 429 FEEDBACK_DAILY_LIMIT
    blocked = client.post(
        "/v1/feedback",
        headers=auth_headers,
        json={
            "category": "bug",
            "message": "Spam test",
            "screen_name": "Home",
        },
    )
    assert blocked.status_code == 429
    assert blocked.json()["detail"]["code"] == "FEEDBACK_DAILY_LIMIT"


def test_feedback_rejects_invalid_category(client, auth_headers) -> None:
    resp = client.post(
        "/v1/feedback",
        headers=auth_headers,
        json={"category": "invalid", "message": "Hello"},
    )
    assert resp.status_code == 400
    assert resp.json()["detail"]["code"] == "INVALID_FEEDBACK_CATEGORY"


def test_telegram_alert_sends_escaped_payload_when_configured() -> None:
    captured: list[tuple[str, dict]] = []

    def handler(request: httpx.Request) -> httpx.Response:
        captured.append((str(request.url), json.loads(request.content.decode("utf-8"))))
        return httpx.Response(200, json={"ok": True})

    mock_http = httpx.Client(transport=httpx.MockTransport(handler))
    ok = send_telegram_feedback_alert(
        {
            "category": "bug",
            "message": "Nút <Micro> bị trễ nhẹ trên Redmi 13C",
            "screen_name": "Learn",
            "app_version": "0.1.0",
            "theme_mode": "dark",
            "created_at": "2026-12-19T13:00:00+00:00",
        },
        bot_token="123456:TEST_TOKEN",
        chat_id="-100999888",
        client=mock_http,
    )

    assert ok is True
    assert len(captured) == 1
    url, payload = captured[0]
    assert url == "https://api.telegram.org/bot123456:TEST_TOKEN/sendMessage"
    assert payload["chat_id"] == "-100999888"
    assert payload["parse_mode"] == "HTML"
    assert "Báo lỗi / Chưa mượt" in payload["text"]
    assert "&lt;Micro&gt;" in payload["text"]
    assert "Learn" in payload["text"]
    assert "UTC+7" in payload["text"]


def test_telegram_alert_fail_open_on_timeout_and_router_still_returns_200(
    client, auth_headers, monkeypatch
) -> None:
    def failing_send(record, *, bot_token, chat_id, client=None, timeout=4.0):
        def timeout_handler(request: httpx.Request) -> httpx.Response:
            raise httpx.ReadTimeout("simulated timeout")

        bad_http = httpx.Client(transport=httpx.MockTransport(timeout_handler))
        return send_telegram_feedback_alert(
            record,
            bot_token=bot_token,
            chat_id=chat_id,
            client=bad_http,
        )

    monkeypatch.setenv("TELEGRAM_BOT_TOKEN", "fake-token")
    monkeypatch.setenv("TELEGRAM_FEEDBACK_CHAT_ID", "99999")
    get_settings.cache_clear()
    monkeypatch.setattr("app.routers.feedback.send_telegram_feedback_alert", failing_send)

    resp = client.post(
        "/v1/feedback",
        headers=auth_headers,
        json={
            "category": "feature",
            "message": "Thêm chế độ nghe thụ động rất hay!",
            "screen_name": "Home",
            "app_version": "0.1.0",
            "theme_mode": "light",
        },
    )
    assert resp.status_code == 200
    assert resp.json()["accepted"] is True


def test_telegram_alert_skips_quietly_when_unconfigured() -> None:
    called = False

    def handler(request: httpx.Request) -> httpx.Response:
        nonlocal called
        called = True
        return httpx.Response(200, json={"ok": True})

    mock_http = httpx.Client(transport=httpx.MockTransport(handler))
    ok = send_telegram_feedback_alert(
        {"category": "ui_content", "message": "Test", "screen_name": "Profile"},
        bot_token="",
        chat_id="",
        client=mock_http,
    )
    assert ok is False
    assert called is False
