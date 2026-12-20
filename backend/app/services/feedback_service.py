from __future__ import annotations

import html
import logging
import threading
import uuid
from datetime import datetime, timedelta, timezone
from typing import Any

import httpx

from .gamification_service import GamificationError

logger = logging.getLogger(__name__)

UTC_PLUS_7 = timezone(timedelta(hours=7))
VALID_FEEDBACK_CATEGORIES = frozenset({"bug", "feature", "ui_content"})
MAX_FEEDBACK_PER_DAY = 5
MAX_MESSAGE_LEN = 500

_CATEGORY_LABELS: dict[str, str] = {
    "bug": "🐛 Báo lỗi / Chưa mượt",
    "feature": "✨ Đề xuất tính năng mới",
    "ui_content": "🎨 Cải thiện giao diện / nội dung",
}


def format_telegram_feedback_message(record: dict[str, Any]) -> str:
    """Formats a Mini Boss feedback entry as safe HTML for Telegram Bot API."""
    cat_code = str(record.get("category") or "bug")
    cat_label = _CATEGORY_LABELS.get(cat_code, "👑 Góp ý Mini Boss")
    message = html.escape(str(record.get("message") or "").strip())
    screen = html.escape(str(record.get("screen_name") or "unknown"))
    version = html.escape(str(record.get("app_version") or "0.1.0"))
    theme_raw = str(record.get("theme_mode") or "system").strip().lower()
    theme_vi = "Tối (Midnight)" if theme_raw == "dark" else ("Sáng (Ivory)" if theme_raw == "light" else "Hệ thống")

    created_raw = str(record.get("created_at") or "")
    try:
        dt = datetime.fromisoformat(created_raw)
        if dt.tzinfo is None:
            dt = dt.replace(tzinfo=timezone.utc)
        time_vn = dt.astimezone(UTC_PLUS_7).strftime("%d/%m/%Y %H:%M UTC+7")
    except ValueError:
        time_vn = datetime.now(UTC_PLUS_7).strftime("%d/%m/%Y %H:%M UTC+7")

    return (
        f"👑 <b>Mini Boss báo cáo mới!</b>\n"
        f"<b>Loại:</b> {html.escape(cat_label)}\n\n"
        f"💬 <i>\"{message}\"</i>\n\n"
        f"📱 <b>Màn hình:</b> {screen}\n"
        f"📦 <b>Phiên bản:</b> v{version} · <b>Giao diện:</b> {html.escape(theme_vi)}\n"
        f"🕒 <b>Thời gian:</b> {time_vn}"
    )


def send_telegram_feedback_alert(
    record: dict[str, Any],
    *,
    bot_token: str,
    chat_id: str,
    client: httpx.Client | None = None,
    timeout: float = 4.0,
) -> bool:
    """Fail-open Telegram notification for Mini Boss feedback.

    - Skips quietly when `bot_token` or `chat_id` is empty.
    - Uses a short timeout (~4s) and catches all network/HTTP exceptions so
      user-facing `POST /v1/feedback` is NEVER disrupted.
    - Never logs `bot_token`.
    """
    token = (bot_token or "").strip()
    target_chat = (chat_id or "").strip()
    if not token or not target_chat:
        return False

    url = f"https://api.telegram.org/bot{token}/sendMessage"
    payload = {
        "chat_id": target_chat,
        "text": format_telegram_feedback_message(record),
        "parse_mode": "HTML",
        "disable_web_page_preview": True,
    }
    http = client or httpx.Client(timeout=timeout)
    try:
        resp = http.post(url, json=payload)
        if resp.status_code >= 400:
            logger.warning(
                "Telegram feedback notification returned HTTP %s",
                resp.status_code,
            )
            return False
        return True
    except Exception as exc:
        logger.warning(
            "Telegram feedback notification failed (fail-open): %s",
            type(exc).__name__,
        )
        return False
    finally:
        if client is None:
            http.close()


class FeedbackService:
    """Stateless-friendly Closed Beta feedback collector with daily anti-spam cap.

    Stores only safe UI context (screen_name, app_version, theme_mode) + user
    message (max 500 chars), rate-limited to 5 submissions/user/day (UTC+7).
    """

    def __init__(self) -> None:
        self._lock = threading.RLock()
        self._items: list[dict[str, Any]] = []

    @staticmethod
    def _day_key(now_utc: datetime | None = None) -> str:
        ref = now_utc or datetime.now(timezone.utc)
        if ref.tzinfo is None:
            ref = ref.replace(tzinfo=timezone.utc)
        return ref.astimezone(UTC_PLUS_7).date().isoformat()

    def submit_feedback(
        self,
        user_id: str,
        *,
        category: str,
        message: str,
        screen_name: str = "unknown",
        app_version: str = "0.1.0",
        theme_mode: str = "system",
        now_utc: datetime | None = None,
    ) -> dict[str, Any]:
        cat = (category or "").strip().lower()
        if cat not in VALID_FEEDBACK_CATEGORIES:
            raise GamificationError(
                "INVALID_FEEDBACK_CATEGORY",
                "Loại góp ý không hợp lệ (bug | feature | ui_content).",
                400,
            )

        cleaned = (message or "").strip()
        if not cleaned or len(cleaned) > MAX_MESSAGE_LEN:
            raise GamificationError(
                "INVALID_FEEDBACK_MESSAGE",
                f"Nội dung góp ý cần từ 1 đến {MAX_MESSAGE_LEN} ký tự.",
                400,
            )

        day_key = self._day_key(now_utc)
        with self._lock:
            today_count = sum(
                1
                for item in self._items
                if item["user_id"] == user_id and item["day_key"] == day_key
            )
            if today_count >= MAX_FEEDBACK_PER_DAY:
                raise GamificationError(
                    "FEEDBACK_DAILY_LIMIT",
                    "Bạn đã gửi tối đa 5 góp ý hôm nay. Mini Boss hẹn gặp bạn ngày mai nhé!",
                    429,
                )

            record = {
                "id": str(uuid.uuid4()),
                "user_id": user_id,
                "category": cat,
                "message": cleaned,
                "screen_name": (screen_name or "unknown").strip()[:48],
                "app_version": (app_version or "0.1.0").strip()[:24],
                "theme_mode": (theme_mode or "system").strip()[:16],
                "day_key": day_key,
                "created_at": (now_utc or datetime.now(timezone.utc)).isoformat(),
            }
            self._items.append(record)
            return {
                "id": record["id"],
                "accepted": True,
                "remaining_today": MAX_FEEDBACK_PER_DAY - (today_count + 1),
                "_record": record,
            }
