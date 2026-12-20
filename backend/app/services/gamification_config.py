from __future__ import annotations

from dataclasses import dataclass
from datetime import timedelta, timezone
from typing import Any

# Canonical Vietnam timezone (UTC+7) used for Daily Caps & Daily/Weekly Leaderboards.
VIETNAM_TZ = timezone(timedelta(hours=7))

# ---------------------------------------------------------------------------
# Authoritative XP Table (mirrors Stage A `gamification_config.dart`)
# ---------------------------------------------------------------------------
XP_BY_ACTIVITY: dict[str, int] = {
    "lesson_complete": 10,
    "first_try_correct": 2,
    "matching_pairs": 10,
    "word_scramble": 8,
    "sentence_builder": 12,
    "to_be_practice": 15,
    "srs_review": 1,
    "grammar_practice": 10,
    "ai_call_complete": 15,
    "topic_test_out": 25,
    "pronunciation_listen": 0,  # Tracks Pronunciation Explorer only (TTS != accuracy).
}

ALLOWED_ACTIVITIES: frozenset[str] = frozenset(XP_BY_ACTIVITY.keys())

SESSION_ACTIVITIES: frozenset[str] = frozenset(
    {
        "lesson_complete",
        "matching_pairs",
        "word_scramble",
        "sentence_builder",
        "to_be_practice",
        "grammar_practice",
        "ai_call_complete",
        "topic_test_out",
    }
)

# ---------------------------------------------------------------------------
# Daily Caps (UTC+7)
# ---------------------------------------------------------------------------
DAILY_TOTAL_XP_CAP = 120
DAILY_FIRST_TRY_XP_CAP = 20
DAILY_MATCHING_PAIRS_MAX_ROUNDS = 3
DAILY_WORD_SCRAMBLE_MAX_ROUNDS = 5
DAILY_SENTENCE_BUILDER_MAX_ROUNDS = 5
DAILY_TO_BE_MAX_LESSONS = 2
DAILY_AI_CALL_MAX_SESSIONS = 2
DAILY_SRS_XP_CAP = 20

# Anti-cheat guard for valid AI call XP (`ai_call_complete`).
AI_CALL_MIN_DURATION_SECONDS = 30
AI_CALL_MIN_USER_TURNS = 2

# Anti-cheat: reject event timestamps more than 5 minutes in the future.
MAX_FUTURE_SKEW_SECONDS = 300

# Offline sync grace window: accept `occurred_at` up to 48 hours in the past;
# older timestamps are clamped to server receive time to block clock backdating.
MAX_OFFLINE_SYNC_WINDOW_SECONDS = 48 * 3600

# Streak rules (UTC+7): >= 10 valid XP per day, max 2 Streak Freeze cards held.
STREAK_DAILY_MIN_XP = 10
STREAK_FREEZE_ITEM_ID = "streak_freeze"
STREAK_FREEZE_MAX_STACK = 2

# ---------------------------------------------------------------------------
# Level Formula (Level 1..50, `100 + 50 * (level - 1)`)
# ---------------------------------------------------------------------------
MIN_LEVEL = 1
MAX_LEVEL = 50


def xp_required_for_next_level(level: int) -> int:
    if level < MIN_LEVEL:
        return 100
    if level >= MAX_LEVEL:
        return 0
    return 100 + 50 * (level - 1)


def title_for_level(level: int) -> str:
    clamped = max(MIN_LEVEL, min(MAX_LEVEL, level))
    if clamped <= 5:
        return "Beginner"
    if clamped <= 10:
        return "Explorer"
    if clamped <= 20:
        return "Learner"
    if clamped <= 30:
        return "Achiever"
    if clamped <= 40:
        return "Advanced Learner"
    return "Language Master"


def compute_level_info(total_xp: int) -> dict[str, Any]:
    safe_xp = max(0, int(total_xp or 0))
    level = MIN_LEVEL
    remaining = safe_xp
    while level < MAX_LEVEL:
        needed = xp_required_for_next_level(level)
        if remaining < needed:
            break
        remaining -= needed
        level += 1
    next_req = xp_required_for_next_level(level)
    return {
        "level": level,
        "title": title_for_level(level),
        "total_xp": safe_xp,
        "xp_into_current_level": remaining,
        "xp_required_for_next_level": next_req,
        "is_max_level": level >= MAX_LEVEL,
    }


# ---------------------------------------------------------------------------
# Lifetime Rank (8 Non-Decaying Metallic Tiers based on real completed days)
# ---------------------------------------------------------------------------
LIFETIME_RANK_TIERS: tuple[dict[str, Any], ...] = (
    {"code": "khoi_hanh", "name_vi": "Khởi Hành", "min_days": 0, "color_hex": "#94A3B8"},
    {"code": "dong", "name_vi": "Đồng", "min_days": 7, "color_hex": "#CD7F32"},
    {"code": "bac", "name_vi": "Bạc", "min_days": 30, "color_hex": "#CBD5E1"},
    {"code": "vang", "name_vi": "Vàng", "min_days": 90, "color_hex": "#F59E0B"},
    {"code": "bach_kim", "name_vi": "Bạch Kim", "min_days": 180, "color_hex": "#38BDF8"},
    {"code": "kim_cuong", "name_vi": "Kim Cương", "min_days": 365, "color_hex": "#818CF8"},
    {"code": "cao_thu", "name_vi": "Cao Thủ", "min_days": 730, "color_hex": "#C084FC"},
    {"code": "huyen_thoai", "name_vi": "Huyền Thoại", "min_days": 1000, "color_hex": "#FACC15"},
)


def compute_lifetime_rank(total_completed_days: int) -> dict[str, Any]:
    """Computes non-decaying Lifetime Rank strictly from completed study days
    (>= 10 valid XP/day; frozen days are NEVER counted)."""
    days = max(0, int(total_completed_days or 0))
    current = LIFETIME_RANK_TIERS[0]
    next_tier: dict[str, Any] | None = None
    for idx, tier in enumerate(LIFETIME_RANK_TIERS):
        if days >= tier["min_days"]:
            current = tier
            next_tier = (
                LIFETIME_RANK_TIERS[idx + 1]
                if idx + 1 < len(LIFETIME_RANK_TIERS)
                else None
            )
        else:
            break
    return {
        "code": current["code"],
        "name_vi": current["name_vi"],
        "color_hex": current["color_hex"],
        "total_completed_days": days,
        "min_days": current["min_days"],
        "next_rank_name_vi": next_tier["name_vi"] if next_tier else None,
        "next_rank_min_days": next_tier["min_days"] if next_tier else None,
        "days_to_next_rank": max(0, next_tier["min_days"] - days) if next_tier else 0,
    }


# ---------------------------------------------------------------------------
# Achievement Definitions (5 groups, 19 milestones matching Stage A)
# ---------------------------------------------------------------------------
@dataclass(frozen=True)
class AchievementDef:
    achievement_id: str
    group_code: str
    title_vi: str
    description_vi: str
    target: int
    gem_reward: int
    note_vi: str | None = None


ACHIEVEMENT_DEFINITIONS: tuple[AchievementDef, ...] = (
    # A. Learning Journey
    AchievementDef("journey_first_lesson", "learning_journey", "Bài học đầu tiên", "Hoàn thành phiên học đầu tiên của bạn", 1, 20),
    AchievementDef("journey_streak_3", "learning_journey", "3 ngày liên tiếp", "Duy trì chuỗi học 3 ngày liên tiếp", 3, 30),
    AchievementDef("journey_streak_7", "learning_journey", "7 ngày liên tiếp", "Duy trì chuỗi học 7 ngày liên tiếp", 7, 50),
    AchievementDef("journey_streak_14", "learning_journey", "14 ngày liên tiếp", "Duy trì chuỗi học 14 ngày liên tiếp", 14, 75),
    AchievementDef("journey_streak_30", "learning_journey", "30 ngày liên tiếp", "Duy trì chuỗi học bền bỉ 30 ngày liên tiếp", 30, 100),
    AchievementDef("journey_streak_60", "learning_journey", "60 ngày liên tiếp", "Duy trì chuỗi học bền bỉ 60 ngày liên tiếp", 60, 150),
    AchievementDef("journey_streak_100", "learning_journey", "100 ngày liên tiếp", "Chinh phục cột mốc chuỗi học 100 ngày liên tiếp", 100, 250),
    AchievementDef("journey_sessions_100", "learning_journey", "100 phiên học", "Hoàn thành 100 phiên học trên LINGO AI", 100, 100),
    # B. Vocabulary Master (ONLY `status == mastered` per SRS)
    AchievementDef("vocab_master_25", "vocabulary_master", "Thành thạo 25 từ", "Đạt trạng thái thành thạo (mastered) 25 từ theo SRS", 25, 25),
    AchievementDef("vocab_master_50", "vocabulary_master", "Thành thạo 50 từ", "Đạt trạng thái thành thạo (mastered) 50 từ theo SRS", 50, 40),
    AchievementDef("vocab_master_100", "vocabulary_master", "Thành thạo 100 từ", "Đạt trạng thái thành thạo (mastered) 100 từ theo SRS", 100, 80),
    AchievementDef("vocab_master_300", "vocabulary_master", "Thành thạo 300 từ", "Đạt trạng thái thành thạo (mastered) toàn bộ 300 từ A1–A2", 300, 150),
    # C. Grammar Master
    AchievementDef("grammar_10_lessons", "grammar_master", "10 bài ngữ pháp", "Hoàn thành 10 bài luyện ngữ pháp A1", 10, 30),
    AchievementDef("grammar_to_be_done", "grammar_master", "Hoàn thành To Be", "Hoàn thành bài luyện động từ to be (am / is / are)", 1, 50),
    AchievementDef("grammar_sentence_50", "grammar_master", "50 Sentence Builder", "Hoàn thành 50 lượt sắp xếp câu (Sentence Builder)", 50, 100),
    AchievementDef("grammar_sentence_100", "grammar_master", "100 bài luyện câu", "Hoàn thành 100 lượt sắp xếp câu thành thạo", 100, 120),
    # D. Pronunciation Explorer
    AchievementDef("pron_explore_50", "pronunciation_explorer", "50 lượt nghe phát âm", "Nghe & luyện phát âm 50 lượt qua TTS", 50, 15, "Ghi chú: Nghe TTS ≠ chấm phát âm chính xác."),
    AchievementDef("pron_explore_100", "pronunciation_explorer", "100 lượt nghe phát âm", "Nghe & luyện phát âm 100 lượt qua TTS", 100, 30, "Ghi chú: Nghe TTS ≠ chấm phát âm chính xác."),
    AchievementDef("pron_explore_300", "pronunciation_explorer", "300 lượt nghe phát âm", "Nghe & luyện phát âm 300 lượt qua TTS", 300, 60, "Ghi chú: Nghe TTS ≠ chấm phát âm chính xác."),
    # E. SRS Master
    AchievementDef("srs_master_50", "srs_master", "50 lượt ôn SRS", "Hoàn thành 50 lượt ôn tập SRS hợp lệ", 50, 20),
    AchievementDef("srs_master_200", "srs_master", "200 lượt ôn SRS", "Hoàn thành 200 lượt ôn tập SRS hợp lệ", 200, 50),
    AchievementDef("srs_master_500", "srs_master", "500 lượt ôn SRS", "Hoàn thành 500 lượt ôn tập SRS hợp lệ", 500, 100),
)

# ---------------------------------------------------------------------------
# Reward Catalog Seed (ONLY Avatar Frames & Profile Themes — NO Outfits!)
# ---------------------------------------------------------------------------
DEFAULT_REWARD_CATALOG: tuple[dict[str, Any], ...] = (
    {
        "item_id": "frame_emerald_ring",
        "category": "avatar_frame",
        "name_vi": "Khung Ngọc Bích",
        "description_vi": "Viền tròn xanh ngọc thanh lịch quanh ảnh đại diện",
        "price_gems": 150,
        "is_unique": True,
        "style_json": {"tier": "basic", "borderHex": "#0F766E", "glowHex": "#2DD4BF"},
    },
    {
        "item_id": "frame_amber_glow",
        "category": "avatar_frame",
        "name_vi": "Khung Hổ Phách Ấm",
        "description_vi": "Viền cam ấm năng động lấy cảm hứng từ Rex",
        "price_gems": 150,
        "is_unique": True,
        "style_json": {"tier": "basic", "borderHex": "#D97706", "glowHex": "#F59E0B"},
    },
    {
        "item_id": "frame_royal_gold",
        "category": "avatar_frame",
        "name_vi": "Khung Vàng Hoàng Gia",
        "description_vi": "Khung ánh kim đặc biệt nổi bật khi học tập",
        "price_gems": 300,
        "is_unique": True,
        "style_json": {"tier": "special", "borderHex": "#CA8A04", "glowHex": "#FACC15"},
    },
    {
        "item_id": "frame_aurora_teal",
        "category": "avatar_frame",
        "name_vi": "Khung Cực Quang",
        "description_vi": "Khung chuyển sắc xanh ngọc – lam hiện đại",
        "price_gems": 300,
        "is_unique": True,
        "style_json": {"tier": "special", "borderHex": "#0284C7", "glowHex": "#2DD4BF"},
    },
    {
        "item_id": "theme_warm_espresso",
        "category": "profile_theme",
        "name_vi": "Warm Espresso",
        "description_vi": "Tông nâu cà phê trầm ấm, sang trọng trên cả nền Sáng và Tối",
        "price_gems": 300,
        "is_unique": True,
        "style_json": {"startHex": "#2C1B18", "endHex": "#7C4A33", "glowHex": "#F59E0B"},
    },
    {
        "item_id": "theme_nordic_sage",
        "category": "profile_theme",
        "name_vi": "Nordic Sage",
        "description_vi": "Tông xanh rừng Bắc Âu sâu lắng, dịu mắt khi học buổi tối",
        "price_gems": 300,
        "is_unique": True,
        "style_json": {"startHex": "#102A26", "endHex": "#2D6A5E", "glowHex": "#34D399"},
    },
    {
        "item_id": "theme_royal_plum",
        "category": "profile_theme",
        "name_vi": "Royal Plum",
        "description_vi": "Tông tím mận hoàng gia hiện đại, nổi bật cùng khung vàng",
        "price_gems": 350,
        "is_unique": True,
        "style_json": {"startHex": "#2B133A", "endHex": "#6D28D9", "glowHex": "#C084FC"},
    },
    {
        "item_id": "streak_freeze",
        "category": "consumable",
        "name_vi": "Thẻ Đóng băng chuỗi",
        "description_vi": "Tự động giữ nguyên chuỗi ngày học khi bạn lỡ quên 1 ngày (giữ tối đa 2 thẻ)",
        "price_gems": 100,
        "is_unique": False,
        "style_json": {"maxStack": 2, "icon": "ac_unit", "accentHex": "#38BDF8"},
    },
)

ALLOWED_REWARD_CATEGORIES: frozenset[str] = frozenset({"avatar_frame", "profile_theme", "consumable"})

# ---------------------------------------------------------------------------
# Weekly & 4-Week Season Reward Rules
# ---------------------------------------------------------------------------
WEEKLY_MIN_STUDY_DAYS = 3
WEEKLY_MIN_XP = 100


def weekly_gems_for_rank(rank: int) -> int:
    if rank == 1:
        return 300
    if rank == 2:
        return 200
    if rank == 3:
        return 150
    if 4 <= rank <= 10:
        return 80
    if 11 <= rank <= 20:
        return 40
    return 0


def season_reward_for_rank(rank: int) -> tuple[int, str | None]:
    """Returns `(gems, optional_avatar_frame_item_id)` for a 4-week season rank."""
    if rank == 1:
        return 500, "frame_royal_gold"
    if rank == 2:
        return 350, "frame_aurora_teal"
    if rank == 3:
        return 250, "frame_emerald_ring"
    if 4 <= rank <= 10:
        return 120, None
    if 11 <= rank <= 20:
        return 60, None
    return 0, None
