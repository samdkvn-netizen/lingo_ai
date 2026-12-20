"""Seed `public.vocab_master` in Supabase from `content/vocab_en_a1_a2_beta_300.json`.

Security & moderation rules:
- Reads `SUPABASE_URL` and `SUPABASE_SERVICE_ROLE_KEY` from `.env` / environment
  only. NEVER hardcode keys and NEVER ship service role keys in `mobile/`.
- Keeps `is_verified` exactly as defined in the JSON file (`false` by default).
  Only sets `is_verified = true` when BOTH `--mark-verified` and
  `--confirm-reviewed` are passed explicitly after manual review.
- Upserts on `(language_code, word, part_of_speech)` so re-running never creates
  duplicate rows.
"""

from __future__ import annotations

import argparse
import json
import os
import sys
import urllib.error
import urllib.request
from pathlib import Path
from typing import Any

REPO_ROOT = Path(__file__).resolve().parent.parent
DEFAULT_VOCAB_PATH = REPO_ROOT / "content" / "vocab_en_a1_a2_beta_300.json"

REQUIRED_FIELDS = (
    "language_code",
    "cefr_level",
    "topic",
    "day_index",
    "word",
    "phonetic_ipa",
    "part_of_speech",
    "meaning_vi",
    "example_sentence",
    "example_translation_vi",
    "is_verified",
)
VALID_CEFR_LEVELS = {"A1", "A2", "B1", "B2", "C1", "C2"}


def load_dotenv_file(env_path: Path) -> dict[str, str]:
    """Minimal `.env` parser (no third-party dependencies required)."""
    values: dict[str, str] = {}
    if not env_path.is_file():
        return values
    for raw_line in env_path.read_text(encoding="utf-8").splitlines():
        line = raw_line.strip()
        if not line or line.startswith("#") or "=" not in line:
            continue
        key, val = line.split("=", 1)
        key = key.strip()
        val = val.strip().strip('"').strip("'")
        if key:
            values[key] = val
    return values


def resolve_supabase_config(env_file: Path | None = None) -> tuple[str, str]:
    """Read SUPABASE_URL and SUPABASE_SERVICE_ROLE_KEY from env or `.env`."""
    candidates = [env_file] if env_file else [
        REPO_ROOT / ".env",
        REPO_ROOT / "supabase" / ".env",
        REPO_ROOT / "backend" / ".env",
    ]
    merged: dict[str, str] = {}
    for candidate in candidates:
        if candidate and candidate.is_file():
            for k, v in load_dotenv_file(candidate).items():
                merged.setdefault(k, v)

    url = (os.environ.get("SUPABASE_URL") or merged.get("SUPABASE_URL") or "").strip().rstrip("/")
    key = (
        os.environ.get("SUPABASE_SERVICE_ROLE_KEY")
        or merged.get("SUPABASE_SERVICE_ROLE_KEY")
        or ""
    ).strip()

    if not url or "YOUR_PROJECT" in url:
        raise RuntimeError(
            "Missing valid SUPABASE_URL. Set it in `.env` or environment variables."
        )
    if not key or key == "your_service_role_key":
        raise RuntimeError(
            "Missing valid SUPABASE_SERVICE_ROLE_KEY. Set it in `.env` or environment variables."
        )
    return url, key


def load_and_validate_rows(
    vocab_path: Path,
    *,
    mark_verified: bool = False,
    confirm_reviewed: bool = False,
) -> list[dict[str, Any]]:
    """Parse JSON pack, check duplicates/required fields, and map to vocab_master rows."""
    if mark_verified and not confirm_reviewed:
        raise ValueError(
            "Refusing to set is_verified=true without explicit `--confirm-reviewed` "
            "confirmation after manual vocabulary review."
        )

    data = json.loads(vocab_path.read_text(encoding="utf-8"))
    if not isinstance(data, dict) or not isinstance(data.get("words"), list):
        raise ValueError("Invalid vocabulary JSON: expected object with 'words' list.")

    pack_lang = str(data.get("language_code", "en")).strip()
    pack_version = int(data.get("content_version", 1))

    seen: dict[tuple[str, str, str], str] = {}
    duplicates: list[str] = []
    rows: list[dict[str, Any]] = []

    for idx, item in enumerate(data["words"]):
        if not isinstance(item, dict):
            raise ValueError(f"Word entry #{idx} is not a JSON object.")
        for field in REQUIRED_FIELDS:
            if field not in item:
                raise ValueError(f"Word entry #{idx} ({item.get('id', '?')}) missing '{field}'.")

        lang = str(item.get("language_code") or pack_lang).strip()
        word = str(item["word"]).strip()
        pos = str(item["part_of_speech"]).strip()
        cefr = str(item["cefr_level"]).strip()

        if cefr not in VALID_CEFR_LEVELS:
            raise ValueError(f"Invalid cefr_level '{cefr}' for word '{word}'.")

        uniq = (lang.lower(), word.lower(), pos.lower())
        item_id = str(item.get("id", idx))
        if uniq in seen:
            duplicates.append(f"({lang}, '{word}', {pos}): {seen[uniq]} vs {item_id}")
            continue
        seen[uniq] = item_id

        is_verified = True if (mark_verified and confirm_reviewed) else bool(item["is_verified"])
        rows.append({
            "language_code": lang,
            "cefr_level": cefr,
            "topic": str(item["topic"]).strip(),
            "day_index": int(item["day_index"]),
            "word": word,
            "phonetic_ipa": str(item["phonetic_ipa"]).strip(),
            "part_of_speech": pos,
            "meaning_vi": str(item["meaning_vi"]).strip(),
            "example_sentence": str(item["example_sentence"]).strip(),
            "example_translation_vi": str(item["example_translation_vi"]).strip(),
            "audio_url": str(item.get("audio_url", "")).strip(),
            "content_version": int(item.get("content_version", pack_version)),
            "is_verified": is_verified,
        })

    if duplicates:
        raise ValueError(
            "Duplicate (language_code, word, part_of_speech) detected — aborting:\n  "
            + "\n  ".join(duplicates)
        )
    return rows


def upsert_batches(
    supabase_url: str,
    service_role_key: str,
    rows: list[dict[str, Any]],
    *,
    batch_size: int = 50,
) -> int:
    """Upsert rows into `public.vocab_master` via Supabase PostgREST."""
    endpoint = (
        f"{supabase_url}/rest/v1/vocab_master"
        "?on_conflict=language_code,word,part_of_speech"
    )
    headers = {
        "apikey": service_role_key,
        "Authorization": f"Bearer {service_role_key}",
        "Content-Type": "application/json",
        "Prefer": "resolution=merge-duplicates,return=minimal",
    }

    total_sent = 0
    for start in range(0, len(rows), batch_size):
        batch = rows[start : start + batch_size]
        payload = json.dumps(batch, ensure_ascii=False).encode("utf-8")
        req = urllib.request.Request(endpoint, data=payload, headers=headers, method="POST")
        try:
            with urllib.request.urlopen(req, timeout=30) as resp:
                if resp.status not in (200, 201, 204):
                    raise RuntimeError(f"Unexpected HTTP {resp.status} from Supabase.")
        except urllib.error.HTTPError as exc:
            body = exc.read().decode("utf-8", errors="replace")
            raise RuntimeError(
                f"Supabase upsert failed on batch {start}-{start + len(batch) - 1} "
                f"(HTTP {exc.code}): {body}"
            ) from exc
        total_sent += len(batch)
    return total_sent


def main(argv: list[str] | None = None) -> int:
    parser = argparse.ArgumentParser(
        description="Upsert A1–A2 vocabulary pack into Supabase public.vocab_master."
    )
    parser.add_argument(
        "--file",
        type=Path,
        default=DEFAULT_VOCAB_PATH,
        help="Path to vocabulary JSON pack.",
    )
    parser.add_argument(
        "--env-file",
        type=Path,
        default=None,
        help="Optional explicit .env file path.",
    )
    parser.add_argument(
        "--batch-size",
        type=int,
        default=50,
        help="Number of rows per PostgREST upsert request.",
    )
    parser.add_argument(
        "--dry-run",
        action="store_true",
        help="Validate JSON and print summary without calling Supabase.",
    )
    parser.add_argument(
        "--mark-verified",
        action="store_true",
        help="Set is_verified=true (requires --confirm-reviewed after manual review).",
    )
    parser.add_argument(
        "--confirm-reviewed",
        action="store_true",
        help="Explicit confirmation that all vocabulary items have been manually reviewed.",
    )
    args = parser.parse_args(argv)

    rows = load_and_validate_rows(
        args.file,
        mark_verified=args.mark_verified,
        confirm_reviewed=args.confirm_reviewed,
    )
    verified_count = sum(1 for r in rows if r["is_verified"])

    if args.dry_run:
        print(
            json.dumps(
                {
                    "mode": "dry_run",
                    "source": str(args.file),
                    "total_rows": len(rows),
                    "verified_rows": verified_count,
                    "unverified_rows": len(rows) - verified_count,
                    "sample_row": rows[0] if rows else None,
                },
                ensure_ascii=False,
                indent=2,
            )
        )
        return 0

    supabase_url, service_role_key = resolve_supabase_config(args.env_file)
    sent = upsert_batches(
        supabase_url,
        service_role_key,
        rows,
        batch_size=args.batch_size,
    )
    print(
        f"Successfully upserted {sent} vocabulary rows into public.vocab_master "
        f"(verified={verified_count}, unverified={sent - verified_count})."
    )
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
