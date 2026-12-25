"""
Badminton Pro — Universal Global Online Relay, Account Auth, Admin Control & Leaderboard Server
Works across ALL networks (4G/5G, CGNAT, Wi-Fi, Firewalls) & ALL devices (Windows, Mac, Linux, Android, iOS, Web)!

Features:
- Account Registration, Login, Logout, Password Change & Guest-to-Account Upgrade (PBKDF2-SHA256 + HMAC-SHA256 tokens)
- User Control & Admin API: Search Users, Ban/Unban (instant WS kick + token revocation), Mute/Unmute, Live Online Inspector
- Server-Authoritative Economy & Inventory (/v1/catalog, /v1/locker/purchase, /v1/locker/equip) + Anti-Spam Match Reports
- Hardened WebSocket 60Hz Zero-Copy Binary Game Packet Relay (/ws) with lock-safe state, rate limits & debounced lobby broadcasts
- Global Quick-Match Queue (1v1, 2v2, 2v2_coop) + 6-Char Room Codes + Public Room Browser
- Optional HTML5 Web fallback hosting when not fronted by Caddy static file server
"""
from __future__ import annotations

import asyncio
import base64
from contextlib import asynccontextmanager, contextmanager
from datetime import datetime, timezone
from email.utils import formatdate
import hashlib
import hmac
import json
import os
from pathlib import Path
import random
import re
import secrets
import sqlite3
import struct
import threading
import time
from typing import Any

from fastapi import FastAPI, Header, HTTPException, Query, WebSocket, WebSocketDisconnect
from fastapi.middleware.cors import CORSMiddleware
from fastapi.middleware.gzip import GZipMiddleware
from fastapi.responses import FileResponse, HTMLResponse, JSONResponse, RedirectResponse, Response
from fastapi.staticfiles import StaticFiles
from pydantic import BaseModel, Field

ROOM_CODE_ALPHABET = "ABCDEFGHJKLMNPQRSTUVWXYZ23456789"
USERNAME_RE = re.compile(r"^[a-zA-Z0-9_]{3,20}$")
_SERVER_DIR = Path(__file__).resolve().parent
_REPO_ROOT = _SERVER_DIR.parents[1] if len(_SERVER_DIR.parents) >= 2 else _SERVER_DIR
DATA_DIR = Path(os.getenv("BADMINTON_DATA_DIR") or (_SERVER_DIR / "data"))
DATA_DIR.mkdir(parents=True, exist_ok=True)
SQLITE_PATH = DATA_DIR / "badminton_global.db"
WEB_DIST_DIR = Path(os.getenv("BADMINTON_WEB_DIST") or (_REPO_ROOT / "dist" / "web"))
RELEASES_DIR = Path(os.getenv("BADMINTON_RELEASES_DIR") or (_REPO_ROOT / "releases"))
PORTAL_STATIC_DIR = _SERVER_DIR / "static"
DEFAULT_RELEASES_BASE_URL = "https://github.com/Minh3132004/badminton-game/releases/latest/download"
RELEASES_BASE_URL = (os.getenv("BADMINTON_RELEASES_BASE_URL", "").strip() or DEFAULT_RELEASES_BASE_URL).rstrip("/")
ADMIN_KEY = os.getenv("BADMINTON_ADMIN_KEY", "").strip()
ADMIN_USERNAME = os.getenv("BADMINTON_ADMIN_USERNAME", "").strip().lower()
REQUIRE_LOGIN = os.getenv("BADMINTON_REQUIRE_LOGIN", "1").strip() in ("1", "true", "yes")
MATCH_REPORT_COOLDOWN_SEC = float(os.getenv("BADMINTON_MATCH_COOLDOWN_SEC", "12.0"))
MAX_ROOMS = 200
MAX_PEERS = 2000
TOKEN_TTL_SEC = 30 * 86400
SEED_DATA_PATH = (
    (_SERVER_DIR / "seed_game_data.json")
    if (_SERVER_DIR / "seed_game_data.json").exists()
    else (_REPO_ROOT / "data" / "game_bootstrap_seed.json")
)

ALLOWED_DOWNLOADS = {
    "BadmintonPro.exe",
    "BadmintonPro-Windows-PC.zip",
    "BadmintonPro-Android.apk",
    "BadmintonPro-Android.pck",
    "BadmintonPro-Web-HTML5.zip",
}

_REMOTE_VERSION_CACHE: dict[str, Any] = {"ts": 0.0, "data": None}

_GAME_DATA_CACHE: dict[str, Any] | None = None


def _invalidate_game_data_cache() -> None:
    global _GAME_DATA_CACHE
    _GAME_DATA_CACHE = None


def _load_seed_json() -> dict[str, Any]:
    if not SEED_DATA_PATH.exists():
        raise RuntimeError(f"Missing initial DB seed file: {SEED_DATA_PATH}")
    return json.loads(SEED_DATA_PATH.read_text(encoding="utf-8"))


def _seed_game_tables_if_empty(conn: sqlite3.Connection) -> None:
    """Seed normalized game tables ONCE from JSON if empty. After seeding, SQLite is the sole source of truth."""
    seed: dict[str, Any] | None = None

    def _get_seed() -> dict[str, Any]:
        nonlocal seed
        if seed is None:
            seed = _load_seed_json()
        return seed

    now = datetime.now(timezone.utc).isoformat()
    if conn.execute("SELECT COUNT(*) FROM catalog_items").fetchone()[0] == 0:
        cat_seed = _get_seed().get("catalog", {})
        for cat in ("outfits", "rackets", "courts", "modes"):
            for idx, item in enumerate(cat_seed.get(cat, [])):
                item_copy = dict(item)
                iid = str(item_copy.pop("id"))
                dname = str(item_copy.pop("display_name", iid))
                rarity = str(item_copy.pop("rarity", "starter"))
                price = int(item_copy.pop("price_coins", 0))
                def_unlk = 1 if bool(item_copy.pop("is_default_unlocked", cat == "modes")) else 0
                enabled = 1 if bool(item_copy.pop("enabled", True)) else 0
                conn.execute(
                    """
                    INSERT OR IGNORE INTO catalog_items
                    (category, id, sort_order, display_name, rarity, price_coins, is_default_unlocked, enabled, meta_json)
                    VALUES (?, ?, ?, ?, ?, ?, ?, ?, ?)
                    """,
                    (cat, iid, idx, dname, rarity, price, def_unlk, enabled, json.dumps(item_copy, ensure_ascii=False)),
                )

    if conn.execute("SELECT COUNT(*) FROM hero_skills").fetchone()[0] == 0:
        for idx, sk in enumerate(_get_seed().get("hero_skills", [])):
            sk_copy = dict(sk)
            oid = str(sk_copy["outfit_id"])
            sid = str(sk_copy["skill_id"])
            hk = str(sk_copy["hero_key"])
            hname = str(sk_copy["hero_name"])
            conn.execute(
                """
                INSERT OR IGNORE INTO hero_skills (outfit_id, sort_order, skill_id, hero_key, hero_name, data_json)
                VALUES (?, ?, ?, ?, ?, ?)
                """,
                (oid, idx, sid, hk, hname, json.dumps(sk_copy, ensure_ascii=False)),
            )

    if conn.execute("SELECT COUNT(*) FROM quick_emotes").fetchone()[0] == 0:
        for idx, em in enumerate(_get_seed().get("quick_emotes", [])):
            conn.execute(
                "INSERT OR IGNORE INTO quick_emotes (id, sort_order, text, icon, tip) VALUES (?, ?, ?, ?, ?)",
                (int(em.get("id", idx)), idx, str(em["text"]), str(em["icon"]), str(em.get("tip", ""))),
            )

    if conn.execute("SELECT COUNT(*) FROM rank_tiers").fetchone()[0] == 0:
        for idx, rt in enumerate(_get_seed().get("rank_tiers", [])):
            conn.execute(
                """
                INSERT OR IGNORE INTO rank_tiers
                (id, sort_order, name, badge, icon, min_mmr, max_mmr, range_text, color_hex)
                VALUES (?, ?, ?, ?, ?, ?, ?, ?, ?)
                """,
                (
                    str(rt["id"]),
                    idx,
                    str(rt["name"]),
                    str(rt["badge"]),
                    str(rt.get("icon", "")),
                    int(rt["min_mmr"]),
                    int(rt["max_mmr"]) if rt.get("max_mmr") is not None else None,
                    str(rt.get("range_text", "")),
                    str(rt.get("color_hex", "#ffffff")),
                ),
            )

    if conn.execute("SELECT COUNT(*) FROM achievement_defs").fetchone()[0] == 0:
        for idx, ad in enumerate(_get_seed().get("achievement_defs", [])):
            conn.execute(
                """
                INSERT OR IGNORE INTO achievement_defs (id, sort_order, title, desc, reward_coins, icon)
                VALUES (?, ?, ?, ?, ?, ?)
                """,
                (str(ad["id"]), idx, str(ad["title"]), str(ad["desc"]), int(ad.get("reward_coins", 100)), str(ad.get("icon", "🏅"))),
            )

    for cfg_key in ("economy", "tournament", "physics"):
        exists = conn.execute("SELECT 1 FROM game_config WHERE key = ?", (cfg_key,)).fetchone()
        if not exists:
            conn.execute(
                "INSERT INTO game_config (key, value_json, updated_at) VALUES (?, ?, ?)",
                (cfg_key, json.dumps(_get_seed().get(cfg_key, {}), ensure_ascii=False), now),
            )

    if not conn.execute("SELECT 1 FROM game_config WHERE key = 'config_version'").fetchone():
        conn.execute(
            "INSERT INTO game_config (key, value_json, updated_at) VALUES ('config_version', '1', ?)",
            (now,),
        )


def _bump_config_version(conn: sqlite3.Connection) -> int:
    row = conn.execute("SELECT value_json FROM game_config WHERE key = 'config_version'").fetchone()
    ver = int(json.loads(row["value_json"])) + 1 if row else 1
    now = datetime.now(timezone.utc).isoformat()
    conn.execute(
        "INSERT OR REPLACE INTO game_config (key, value_json, updated_at) VALUES ('config_version', ?, ?)",
        (json.dumps(ver), now),
    )
    return ver


def _load_game_data_from_db() -> dict[str, Any]:
    global _GAME_DATA_CACHE
    if _GAME_DATA_CACHE is not None:
        return _GAME_DATA_CACHE
    with _DB_LOCK, _db_conn() as conn:
        catalog: dict[str, list[dict[str, Any]]] = {"outfits": [], "rackets": [], "courts": [], "modes": []}
        catalog_all: dict[str, list[dict[str, Any]]] = {"outfits": [], "rackets": [], "courts": [], "modes": []}
        default_unlocked: dict[str, list[str]] = {"outfits": [], "rackets": [], "courts": []}
        prices: dict[str, dict[str, int]] = {"outfits": {}, "rackets": {}, "courts": {}}

        for r in conn.execute("SELECT * FROM catalog_items ORDER BY category, sort_order, id").fetchall():
            cat = str(r["category"])
            if cat not in catalog:
                continue
            meta = json.loads(r["meta_json"] or "{}")
            item = {
                "id": str(r["id"]),
                "display_name": str(r["display_name"]),
                "rarity": str(r["rarity"]),
                "price_coins": int(r["price_coins"]),
                "is_default_unlocked": bool(r["is_default_unlocked"]),
                "enabled": bool(r["enabled"]),
                **meta,
            }
            catalog_all[cat].append(item)
            if bool(r["enabled"]):
                catalog[cat].append(item)
                if cat in prices:
                    prices[cat][str(r["id"])] = int(r["price_coins"])
                if cat in default_unlocked and bool(r["is_default_unlocked"]):
                    default_unlocked[cat].append(str(r["id"]))

        hero_skills = [
            json.loads(r["data_json"])
            for r in conn.execute("SELECT data_json FROM hero_skills ORDER BY sort_order, outfit_id").fetchall()
        ]
        quick_emotes = [
            {"id": int(r["id"]), "text": str(r["text"]), "icon": str(r["icon"]), "tip": str(r["tip"])}
            for r in conn.execute("SELECT * FROM quick_emotes ORDER BY sort_order, id").fetchall()
        ]
        rank_tiers = [
            {
                "id": str(r["id"]),
                "name": str(r["name"]),
                "badge": str(r["badge"]),
                "icon": str(r["icon"]),
                "min_mmr": int(r["min_mmr"]),
                "max_mmr": int(r["max_mmr"]) if r["max_mmr"] is not None else None,
                "range_text": str(r["range_text"]),
                "color_hex": str(r["color_hex"]),
            }
            for r in conn.execute("SELECT * FROM rank_tiers ORDER BY sort_order, min_mmr").fetchall()
        ]
        achievement_defs = [
            {
                "id": str(r["id"]),
                "title": str(r["title"]),
                "desc": str(r["desc"]),
                "reward_coins": int(r["reward_coins"]),
                "icon": str(r["icon"]),
            }
            for r in conn.execute("SELECT * FROM achievement_defs ORDER BY sort_order, id").fetchall()
        ]
        cfg_map: dict[str, Any] = {}
        for r in conn.execute("SELECT key, value_json FROM game_config").fetchall():
            cfg_map[str(r["key"])] = json.loads(r["value_json"])

    ver = int(cfg_map.get("config_version", 1))
    _GAME_DATA_CACHE = {
        "version": ver,
        "catalog": catalog,
        "catalog_all": catalog_all,
        "prices": prices,
        "default_unlocked": default_unlocked,
        "hero_skills": hero_skills,
        "quick_emotes": quick_emotes,
        "rank_tiers": rank_tiers,
        "achievement_defs": achievement_defs,
        "achievement_map": {a["id"]: a for a in achievement_defs},
        "economy": cfg_map.get("economy", {}),
        "tournament": cfg_map.get("tournament", {}),
        "physics": cfg_map.get("physics", {}),
    }
    return _GAME_DATA_CACHE


def _get_bootstrap_payload() -> dict[str, Any]:
    gd = _load_game_data_from_db()
    return {
        "version": gd["version"],
        "catalog": gd["catalog"],
        "default_unlocked": gd["default_unlocked"],
        "hero_skills": gd["hero_skills"],
        "quick_emotes": gd["quick_emotes"],
        "rank_tiers": gd["rank_tiers"],
        "achievement_defs": gd["achievement_defs"],
        "economy": gd["economy"],
        "tournament": gd["tournament"],
        "physics": gd["physics"],
    }


def _get_rank_tier(mmr: int) -> dict[str, Any]:
    tiers = _load_game_data_from_db()["rank_tiers"]
    if not tiers:
        return {"id": "bronze", "name": "ĐỒNG", "badge": "🥉 ĐỒNG", "min_mmr": 0, "max_mmr": None, "range_text": "0+"}
    tier = tiers[0]
    for t in tiers:
        if mmr >= int(t["min_mmr"]):
            tier = t
    return dict(tier)


# ==============================================================================
# 0. CRYPTOGRAPHIC AUTH & SIGNED TOKEN HELPERS (ZERO EXTERNAL DEPS)
# ==============================================================================

def _load_auth_secret() -> bytes:
    env_sec = os.getenv("BADMINTON_AUTH_SECRET", "").strip()
    if env_sec:
        return env_sec.encode("utf-8")
    sec_file = DATA_DIR / ".auth_secret"
    if sec_file.exists():
        raw = sec_file.read_text(encoding="utf-8").strip()
        if len(raw) >= 32:
            return raw.encode("utf-8")
    generated = secrets.token_hex(32)
    try:
        sec_file.write_text(generated, encoding="utf-8")
    except Exception:
        pass
    return generated.encode("utf-8")


_AUTH_SECRET: bytes = _load_auth_secret()


def _b64url_encode(raw: bytes) -> str:
    return base64.urlsafe_b64encode(raw).rstrip(b"=").decode("ascii")


def _b64url_decode(txt: str) -> bytes:
    pad = "=" * ((4 - len(txt) % 4) % 4)
    return base64.urlsafe_b64decode(txt + pad)


def _hash_password(password: str, salt_hex: str | None = None) -> tuple[str, str]:
    salt = bytes.fromhex(salt_hex) if salt_hex else secrets.token_bytes(16)
    dk = hashlib.pbkdf2_hmac("sha256", password.encode("utf-8"), salt, 120_000)
    return dk.hex(), salt.hex()


def _verify_password(password: str, expected_hash: str, salt_hex: str) -> bool:
    try:
        actual_hash, _ = _hash_password(password, salt_hex)
        return hmac.compare_digest(actual_hash, expected_hash)
    except Exception:
        return False


def _issue_token(player_key: str, *, account_id: str = "", username: str = "", role: str = "player", is_guest: bool = True, token_version: int = 1) -> str:
    payload = {
        "sub": player_key,
        "acc": account_id,
        "u": username,
        "r": role,
        "g": bool(is_guest),
        "tv": int(token_version),
        "exp": int(time.time()) + TOKEN_TTL_SEC,
    }
    body = _b64url_encode(json.dumps(payload, separators=(",", ":")).encode("utf-8"))
    sig = _b64url_encode(hmac.new(_AUTH_SECRET, body.encode("ascii"), hashlib.sha256).digest())
    return f"{body}.{sig}"


def _verify_token(token: str) -> dict[str, Any] | None:
    if not token or "." not in token:
        return None
    parts = token.split(".", 1)
    if len(parts) != 2:
        return None
    body, sig = parts
    expected_sig = _b64url_encode(hmac.new(_AUTH_SECRET, body.encode("ascii"), hashlib.sha256).digest())
    if not hmac.compare_digest(sig, expected_sig):
        return None
    try:
        payload = json.loads(_b64url_decode(body).decode("utf-8"))
        if not isinstance(payload, dict):
            return None
        if int(payload.get("exp", 0)) < int(time.time()):
            return None
        if not str(payload.get("sub", "")):
            return None
        return payload
    except Exception:
        return None


def _extract_bearer(authorization: str) -> str:
    if authorization and authorization.lower().startswith("bearer "):
        return authorization[7:].strip()
    return ""


def _issue_match_token(room_code: str, mode_id: str, players_meta: list[dict[str, Any]]) -> str:
    """HMAC-signed server token authorizing Ranked Elo calculation for this exact match."""
    payload = {
        "rc": room_code,
        "m": mode_id,
        "p": players_meta,
        "exp": int(time.time()) + 3600,
    }
    body = _b64url_encode(json.dumps(payload, separators=(",", ":")).encode("utf-8"))
    sig = _b64url_encode(hmac.new(_AUTH_SECRET, (b"mt:" + body.encode("ascii")), hashlib.sha256).digest())
    return f"{body}.{sig}"


def _verify_match_token(token: str) -> dict[str, Any] | None:
    if not token or "." not in token:
        return None
    parts = token.split(".", 1)
    if len(parts) != 2:
        return None
    body, sig = parts
    expected_sig = _b64url_encode(hmac.new(_AUTH_SECRET, (b"mt:" + body.encode("ascii")), hashlib.sha256).digest())
    if not hmac.compare_digest(sig, expected_sig):
        return None
    try:
        payload = json.loads(_b64url_decode(body).decode("utf-8"))
        if not isinstance(payload, dict) or int(payload.get("exp", 0)) < int(time.time()):
            return None
        return payload
    except Exception:
        return None


def _compute_elo_delta(my_mmr: int, opp_mmr: int, won: bool) -> int:
    expected = 1.0 / (1.0 + 10.0 ** ((opp_mmr - my_mmr) / 400.0))
    raw = round(32.0 * ((1.0 if won else 0.0) - expected))
    if won:
        return max(12, min(40, int(raw)))
    return max(-32, min(-10, int(raw)))


# ==============================================================================
# 1. SQLITE ACCOUNTS, PROFILES, INVENTORY & MATCH AUDIT STORE
# ==============================================================================

_DB_LOCK = threading.Lock()
_DB_LOCAL = threading.local()


def _db_connect() -> sqlite3.Connection:
    conn = sqlite3.connect(SQLITE_PATH, timeout=10.0)
    conn.execute("PRAGMA busy_timeout=10000")
    conn.execute("PRAGMA synchronous=NORMAL")
    conn.row_factory = sqlite3.Row
    return conn


@contextmanager
def _db_conn():
    """Persistent thread-local SQLite connection (zero per-request open/close overhead)."""
    target_path = str(SQLITE_PATH)
    conn: sqlite3.Connection | None = getattr(_DB_LOCAL, "conn", None)
    cached_path: str = getattr(_DB_LOCAL, "path", "")
    if conn is None or cached_path != target_path:
        if conn is not None:
            try:
                conn.close()
            except Exception:
                pass
        conn = _db_connect()
        _DB_LOCAL.conn = conn
        _DB_LOCAL.path = target_path
    try:
        yield conn
    except sqlite3.Error:
        try:
            conn.close()
        except Exception:
            pass
        _DB_LOCAL.conn = None
        _DB_LOCAL.path = ""
        raise


def _init_db() -> None:
    with _DB_LOCK, _db_conn() as conn:
        conn.execute("PRAGMA journal_mode=WAL")
        conn.execute(
            """
            CREATE TABLE IF NOT EXISTS players (
                device_id TEXT PRIMARY KEY,
                display_name TEXT NOT NULL DEFAULT 'YunaPlayer',
                level INTEGER NOT NULL DEFAULT 1,
                xp INTEGER NOT NULL DEFAULT 0,
                coins INTEGER NOT NULL DEFAULT 1500,
                mmr_1v1 INTEGER NOT NULL DEFAULT 1000,
                mmr_2v2 INTEGER NOT NULL DEFAULT 1000,
                matches_played INTEGER NOT NULL DEFAULT 0,
                wins INTEGER NOT NULL DEFAULT 0,
                losses INTEGER NOT NULL DEFAULT 0,
                smashes INTEGER NOT NULL DEFAULT 0,
                drops INTEGER NOT NULL DEFAULT 0,
                outfit_id TEXT NOT NULL DEFAULT 'blaze_red',
                racket_id TEXT NOT NULL DEFAULT 'solar_flame',
                court_id TEXT NOT NULL DEFAULT 'christmas_concert',
                updated_at TEXT NOT NULL
            )
            """
        )

        # Zero-downtime additive column migration for existing VPS databases
        existing_cols = {row["name"] for row in conn.execute("PRAGMA table_info(players)").fetchall()}
        migrations = [
            ("account_id", "TEXT"),
            ("unlocked_json", "TEXT NOT NULL DEFAULT ''"),
            ("achievements_json", "TEXT NOT NULL DEFAULT '{}'"),
            ("trophies", "INTEGER NOT NULL DEFAULT 0"),
            ("peak_speed_kmh", "INTEGER NOT NULL DEFAULT 0"),
            ("last_match_report_at", "REAL NOT NULL DEFAULT 0"),
        ]
        for col_name, col_def in migrations:
            if col_name not in existing_cols:
                conn.execute(f"ALTER TABLE players ADD COLUMN {col_name} {col_def}")

        conn.execute(
            """
            CREATE TABLE IF NOT EXISTS accounts (
                id TEXT PRIMARY KEY,
                username TEXT UNIQUE NOT NULL COLLATE NOCASE,
                password_hash TEXT NOT NULL,
                salt TEXT NOT NULL,
                display_name TEXT NOT NULL,
                role TEXT NOT NULL DEFAULT 'player',
                is_banned INTEGER NOT NULL DEFAULT 0,
                ban_reason TEXT NOT NULL DEFAULT '',
                is_muted INTEGER NOT NULL DEFAULT 0,
                token_version INTEGER NOT NULL DEFAULT 1,
                last_device_id TEXT NOT NULL DEFAULT '',
                created_at TEXT NOT NULL,
                last_login_at TEXT NOT NULL
            )
            """
        )
        conn.execute(
            """
            CREATE TABLE IF NOT EXISTS match_reports (
                match_uid TEXT PRIMARY KEY,
                player_key TEXT NOT NULL,
                mode_id TEXT NOT NULL,
                court_id TEXT NOT NULL,
                score_a INTEGER NOT NULL,
                score_b INTEGER NOT NULL,
                won INTEGER NOT NULL,
                mmr_delta INTEGER NOT NULL,
                reported_at TEXT NOT NULL
            )
            """
        )
        conn.execute(
            """
            CREATE TABLE IF NOT EXISTS catalog_items (
                category TEXT NOT NULL,
                id TEXT NOT NULL,
                sort_order INTEGER NOT NULL DEFAULT 0,
                display_name TEXT NOT NULL,
                rarity TEXT NOT NULL DEFAULT 'starter',
                price_coins INTEGER NOT NULL DEFAULT 0,
                is_default_unlocked INTEGER NOT NULL DEFAULT 0,
                enabled INTEGER NOT NULL DEFAULT 1,
                meta_json TEXT NOT NULL DEFAULT '{}',
                PRIMARY KEY (category, id)
            )
            """
        )
        conn.execute(
            """
            CREATE TABLE IF NOT EXISTS hero_skills (
                outfit_id TEXT PRIMARY KEY,
                sort_order INTEGER NOT NULL DEFAULT 0,
                skill_id TEXT NOT NULL,
                hero_key TEXT NOT NULL,
                hero_name TEXT NOT NULL,
                data_json TEXT NOT NULL
            )
            """
        )
        conn.execute(
            """
            CREATE TABLE IF NOT EXISTS quick_emotes (
                id INTEGER PRIMARY KEY,
                sort_order INTEGER NOT NULL DEFAULT 0,
                text TEXT NOT NULL,
                icon TEXT NOT NULL,
                tip TEXT NOT NULL DEFAULT ''
            )
            """
        )
        conn.execute(
            """
            CREATE TABLE IF NOT EXISTS rank_tiers (
                id TEXT PRIMARY KEY,
                sort_order INTEGER NOT NULL DEFAULT 0,
                name TEXT NOT NULL,
                badge TEXT NOT NULL,
                icon TEXT NOT NULL DEFAULT '',
                min_mmr INTEGER NOT NULL,
                max_mmr INTEGER,
                range_text TEXT NOT NULL DEFAULT '',
                color_hex TEXT NOT NULL DEFAULT '#ffffff'
            )
            """
        )
        conn.execute(
            """
            CREATE TABLE IF NOT EXISTS achievement_defs (
                id TEXT PRIMARY KEY,
                sort_order INTEGER NOT NULL DEFAULT 0,
                title TEXT NOT NULL,
                desc TEXT NOT NULL,
                reward_coins INTEGER NOT NULL DEFAULT 100,
                icon TEXT NOT NULL DEFAULT '🏅'
            )
            """
        )
        conn.execute(
            """
            CREATE TABLE IF NOT EXISTS game_config (
                key TEXT PRIMARY KEY,
                value_json TEXT NOT NULL,
                updated_at TEXT NOT NULL
            )
            """
        )
        conn.execute(
            """
            CREATE TABLE IF NOT EXISTS tournament_runs (
                player_key TEXT PRIMARY KEY,
                state_json TEXT NOT NULL,
                updated_at TEXT NOT NULL
            )
            """
        )
        conn.execute(
            """
            CREATE TABLE IF NOT EXISTS tournament_claims (
                claim_uid TEXT PRIMARY KEY,
                player_key TEXT NOT NULL,
                round_idx INTEGER NOT NULL,
                coins_bonus INTEGER NOT NULL,
                xp_bonus INTEGER NOT NULL,
                is_champion INTEGER NOT NULL DEFAULT 0,
                claimed_at TEXT NOT NULL
            )
            """
        )
        conn.execute("CREATE INDEX IF NOT EXISTS idx_players_mmr_1v1 ON players (mmr_1v1 DESC)")
        conn.execute("CREATE INDEX IF NOT EXISTS idx_players_mmr_2v2 ON players (mmr_2v2 DESC)")
        conn.execute("CREATE UNIQUE INDEX IF NOT EXISTS idx_players_account_id ON players (account_id) WHERE account_id IS NOT NULL AND account_id != ''")
        conn.execute("CREATE INDEX IF NOT EXISTS idx_accounts_username ON accounts (username)")
        conn.execute("CREATE INDEX IF NOT EXISTS idx_match_reports_player ON match_reports (player_key, reported_at DESC)")
        _seed_game_tables_if_empty(conn)
        conn.commit()
    _invalidate_game_data_cache()
    _load_game_data_from_db()


def _parse_unlocked(raw_json: str | None) -> dict[str, list[str]]:
    def_u = _load_game_data_from_db()["default_unlocked"]
    base = {k: list(v) for k, v in def_u.items()}
    if not raw_json:
        return base
    try:
        parsed = json.loads(raw_json)
        if isinstance(parsed, dict):
            for cat in ("outfits", "rackets", "courts"):
                arr = parsed.get(cat, [])
                if isinstance(arr, list):
                    for iid in arr:
                        s = str(iid)
                        if s and s not in base[cat]:
                            base[cat].append(s)
    except Exception:
        pass
    return base


def _parse_achievements(raw_json: str | None) -> dict[str, bool]:
    if not raw_json:
        return {}
    try:
        parsed = json.loads(raw_json)
        if isinstance(parsed, dict):
            return {str(k): bool(v) for k, v in parsed.items() if bool(v)}
    except Exception:
        pass
    return {}


def _db_row_to_profile(row: sqlite3.Row, acc: sqlite3.Row | None = None) -> dict[str, Any]:
    unlocked = _parse_unlocked(row["unlocked_json"] if "unlocked_json" in row.keys() else "")
    achievements = _parse_achievements(row["achievements_json"] if "achievements_json" in row.keys() else "{}")
    trophies = int(row["trophies"]) if "trophies" in row.keys() and row["trophies"] is not None else 0
    peak_spd = int(row["peak_speed_kmh"]) if "peak_speed_kmh" in row.keys() and row["peak_speed_kmh"] is not None else 0
    return {
        "player_id": row["device_id"],
        "account_id": acc["id"] if acc else (row["account_id"] or ""),
        "username": acc["username"] if acc else "",
        "role": acc["role"] if acc else "player",
        "is_guest": acc is None,
        "display_name": acc["display_name"] if acc else row["display_name"],
        "level": int(row["level"]),
        "xp": int(row["xp"]),
        "coins": int(row["coins"]),
        "mmr": int(row["mmr_1v1"]),
        "mmr_2v2": int(row["mmr_2v2"]),
        "stats": {
            "matches_played": int(row["matches_played"]),
            "wins": int(row["wins"]),
            "losses": int(row["losses"]),
            "smashes": int(row["smashes"]),
            "drops": int(row["drops"]),
            "trophies": trophies,
            "peak_speed_kmh": peak_spd,
        },
        "achievements": achievements,
        "equipped": {
            "outfit_id": row["outfit_id"],
            "racket_id": row["racket_id"],
            "court_id": row["court_id"],
        },
        "unlocked": unlocked,
    }


def _acc_row_to_dict(acc: sqlite3.Row) -> dict[str, Any]:
    return {
        "id": acc["id"],
        "username": acc["username"],
        "display_name": acc["display_name"],
        "role": acc["role"],
        "is_banned": bool(acc["is_banned"]),
        "ban_reason": acc["ban_reason"] or "",
        "is_muted": bool(acc["is_muted"]),
        "created_at": acc["created_at"],
        "last_login_at": acc["last_login_at"],
    }


def _resolve_auth_context(authorization: str, allow_legacy_device: str = "") -> tuple[str, sqlite3.Row | None, dict[str, Any]]:
    """Verify Bearer token (and account ban/token_version status). Returns (player_key, account_row_or_None, token_payload)."""
    raw_tok = _extract_bearer(authorization)
    payload = _verify_token(raw_tok)
    if payload is None:
        if allow_legacy_device:
            return allow_legacy_device, None, {"sub": allow_legacy_device, "g": True, "r": "player"}
        raise HTTPException(status_code=401, detail="Phiên đăng nhập không hợp lệ hoặc đã hết hạn")

    player_key = str(payload["sub"])
    acc_id = str(payload.get("acc", ""))
    if acc_id:
        with _DB_LOCK, _db_conn() as conn:
            acc = conn.execute("SELECT * FROM accounts WHERE id = ?", (acc_id,)).fetchone()
        if not acc:
            raise HTTPException(status_code=401, detail="Tài khoản không tồn tại")
        if int(acc["token_version"]) != int(payload.get("tv", 0)):
            raise HTTPException(status_code=401, detail="Phiên đăng nhập đã hết hạn, vui lòng đăng nhập lại")
        if bool(acc["is_banned"]):
            reason = acc["ban_reason"] or "Vi phạm quy định cộng đồng"
            raise HTTPException(status_code=403, detail=f"Tài khoản đã bị khóa: {reason}")
        return player_key, acc, payload
    return player_key, None, payload


def _require_admin(authorization: str, x_admin_key: str) -> None:
    if ADMIN_KEY and x_admin_key and hmac.compare_digest(x_admin_key.strip(), ADMIN_KEY):
        return
    _pk, acc, _payload = _resolve_auth_context(authorization)
    if acc is not None and str(acc["role"]) == "admin":
        return
    raise HTTPException(status_code=403, detail="Yêu cầu quyền Quản trị viên (Admin)")


# ==============================================================================
# 2. HARDENED 60Hz WEBSOCKET RELAY & GLOBAL MATCHMAKING ROOM MANAGER
# ==============================================================================

RECONNECT_GRACE_SEC = 15.0


class ConnectedPeer:
    def __init__(self, peer_id: int, ws: WebSocket) -> None:
        self.peer_id = peer_id
        self.ws = ws
        self.reconnect_token = secrets.token_urlsafe(18)
        self.name = f"Player_{peer_id}"
        self.username = ""
        self.account_id = ""
        self.role = "player"
        self.is_authenticated = False
        self.is_muted = False
        self.outfit_id = "blaze_red"
        self.racket_id = "solar_flame"
        self.mmr = 1000
        self.platform = "pc"
        self.room_code: str | None = None
        self.is_spectator: bool = False
        self.team: int = 0
        self.slot_role: int = 0
        self.ready: bool = False
        self.ping_ms: int = 0
        self.queue_mode: str | None = None
        self.queued_at: float = 0.0
        self.connected_at: float = time.time()
        self.last_active_at: float = time.time()
        # Lightweight per-peer sliding-window rate limiters
        self._json_win_start: float = time.monotonic()
        self._json_count: int = 0
        self._bin_win_start: float = time.monotonic()
        self._bin_count: int = 0
        self._last_chat_at: float = 0.0
        # Non-blocking per-peer outgoing writer queue + latest-only snapshot slot
        # (eliminates spectator head-of-line blocking inside the Host's 60Hz receive loop!)
        self._out_queue: asyncio.Queue[tuple[str, str | bytes]] = asyncio.Queue(maxsize=128)
        self._latest_snapshot: bytes | None = None
        self._wake_event: asyncio.Event = asyncio.Event()
        self._writer_closed: bool = False
        self._writer_task: asyncio.Task[Any] | None = None

    def start_writer(self) -> None:
        if self._writer_task is None or self._writer_task.done():
            self._writer_closed = False
            self._writer_task = asyncio.create_task(self._writer_loop())

    def stop_writer(self) -> None:
        self._writer_closed = True
        self._latest_snapshot = None
        self._wake_event.set()
        if self._writer_task is not None and not self._writer_task.done():
            self._writer_task.cancel()

    def enqueue_text(self, raw_text: str) -> None:
        if self._writer_closed:
            return
        if self._out_queue.full():
            try:
                self._out_queue.get_nowait()
            except asyncio.QueueEmpty:
                pass
        try:
            self._out_queue.put_nowait(("t", raw_text))
            self._wake_event.set()
        except asyncio.QueueFull:
            pass

    def enqueue_bytes(self, data: bytes, is_snapshot: bool = False) -> None:
        if self._writer_closed:
            return
        if is_snapshot:
            # Latest-only snapshot coalescing: slow peers always receive the freshest state, never stale lag backlog!
            self._latest_snapshot = data
            self._wake_event.set()
            return
        if self._out_queue.full():
            try:
                self._out_queue.get_nowait()
            except asyncio.QueueEmpty:
                pass
        try:
            self._out_queue.put_nowait(("b", data))
            self._wake_event.set()
        except asyncio.QueueFull:
            pass

    async def _writer_loop(self) -> None:
        try:
            while not self._writer_closed:
                while not self._out_queue.empty():
                    kind, payload = self._out_queue.get_nowait()
                    if kind == "t":
                        await asyncio.wait_for(self.ws.send_text(payload), timeout=1.2)
                    else:
                        await asyncio.wait_for(self.ws.send_bytes(payload), timeout=0.6)
                snap = self._latest_snapshot
                if snap is not None:
                    self._latest_snapshot = None
                    await asyncio.wait_for(self.ws.send_bytes(snap), timeout=0.6)
                    continue
                self._wake_event.clear()
                if not self._out_queue.empty() or self._latest_snapshot is not None:
                    continue
                await self._wake_event.wait()
        except asyncio.CancelledError:
            pass
        except Exception:
            self._writer_closed = True
            try:
                await self.ws.close(code=1001)
            except Exception:
                pass

    def allow_json(self) -> bool:
        now = time.monotonic()
        if now - self._json_win_start >= 1.0:
            self._json_win_start = now
            self._json_count = 0
        self._json_count += 1
        return self._json_count <= 30

    def allow_binary(self) -> bool:
        now = time.monotonic()
        if now - self._bin_win_start >= 1.0:
            self._bin_win_start = now
            self._bin_count = 0
        self._bin_count += 1
        return self._bin_count <= 140

    def to_roster_dict(self, host_peer_id: int) -> dict[str, Any]:
        return {
            "peer_id": self.peer_id,
            "name": self.name,
            "username": self.username,
            "verified": self.is_authenticated,
            "team": self.team,
            "role": self.slot_role,
            "outfit_id": self.outfit_id,
            "racket_id": self.racket_id,
            "ready": self.ready,
            "ping_ms": self.ping_ms,
            "platform": self.platform,
            "mmr": self.mmr,
            "is_host": self.peer_id == host_peer_id,
        }


MAX_SPECTATORS_PER_ROOM = 12


class OnlineRoom:
    def __init__(
        self,
        code: str,
        host_peer: ConnectedPeer,
        room_name: str,
        mode_id: str,
        court_id: str,
        match_points: int,
        is_public: bool = True,
        ai_diff: str = "normal",
        is_ranked: bool = False,
        is_quickmatch: bool = False,
    ) -> None:
        self.code = code
        self.host_peer_id = host_peer.peer_id
        self.room_name = room_name[:36] if room_name.strip() else f"Phòng của {host_peer.name}"
        self.mode_id = mode_id if mode_id in ("1v1", "2v2", "2v2_coop") else "1v1"
        self.court_id = court_id or "indoor_maple"
        self.match_points = match_points if match_points in (7, 9, 11, 21) else 11
        self.ai_diff = ai_diff if ai_diff in ("easy", "normal", "pro") else "normal"
        self.is_public = is_public
        self.is_ranked = bool(is_ranked) and self.mode_id in ("1v1", "2v2")
        self.is_quickmatch = bool(is_quickmatch)
        self.in_match = False
        self.created_at = time.time()
        self.last_activity_at = time.time()
        self.peers: dict[int, ConnectedPeer] = {}
        self.spectators: dict[int, ConnectedPeer] = {}
        self.disconnected_slots: dict[str, dict[str, Any]] = {}

    def all_members(self) -> list[ConnectedPeer]:
        return list(self.peers.values()) + list(self.spectators.values())

    @property
    def max_slots(self) -> int:
        return 4 if self.mode_id == "2v2" else 2

    def find_slot_owner(self, team: int, role: int) -> ConnectedPeer | None:
        for p in self.peers.values():
            if p.team == team and p.slot_role == role:
                return p
        return None

    def allocate_free_slot(self) -> tuple[int, int] | None:
        if self.mode_id == "2v2_coop":
            order = [(0, 0), (0, 1)]
        elif self.mode_id == "2v2":
            order = [(0, 0), (1, 0), (0, 1), (1, 1)]
        else:
            order = [(0, 0), (1, 0)]
        for t, r in order:
            if self.find_slot_owner(t, r) is None:
                return (t, r)
        return None

    def settings_dict(self) -> dict[str, Any]:
        host = self.peers.get(self.host_peer_id)
        return {
            "room_code": self.code,
            "room_name": self.room_name,
            "host_name": host.name if host else "Host",
            "host_peer_id": self.host_peer_id,
            "mode_id": self.mode_id,
            "court_id": self.court_id,
            "match_points": self.match_points,
            "ai_diff": self.ai_diff,
            "is_public": self.is_public,
            "is_ranked": self.is_ranked,
            "in_match": self.in_match,
            "players": len(self.peers),
            "max_players": self.max_slots,
            "spectators": len(self.spectators),
            "max_spectators": MAX_SPECTATORS_PER_ROOM,
            "can_spectate": bool(len(self.spectators) < MAX_SPECTATORS_PER_ROOM),
        }

    def roster_dict(self) -> dict[str, Any]:
        return {str(pid): p.to_roster_dict(self.host_peer_id) for pid, p in self.peers.items()}

    def spectators_list(self) -> list[dict[str, Any]]:
        return [
            {
                "peer_id": sp.peer_id,
                "name": sp.name,
                "username": sp.username,
                "verified": sp.is_authenticated,
                "outfit_id": sp.outfit_id,
                "platform": sp.platform,
            }
            for sp in self.spectators.values()
        ]

    def room_state_payload(self) -> dict[str, Any]:
        return {
            "t": "room_state",
            "settings": self.settings_dict(),
            "roster": self.roster_dict(),
            "spectators": self.spectators_list(),
        }


class RelayHub:
    def __init__(self) -> None:
        self._next_peer_id = 100
        self.peers: dict[int, ConnectedPeer] = {}
        self.rooms: dict[str, OnlineRoom] = {}
        self.queues: dict[str, list[int]] = {
            "casual:1v1": [],
            "casual:2v2": [],
            "casual:2v2_coop": [],
            "ranked:1v1": [],
            "ranked:2v2": [],
        }
        self._lock = asyncio.Lock()
        self._lobby_bcast_task: asyncio.Task[Any] | None = None
        self._lobby_bcast_dirty: bool = False

    def _gen_room_code(self) -> str:
        for _ in range(64):
            code = "".join(random.choice(ROOM_CODE_ALPHABET) for _ in range(6))
            if code not in self.rooms:
                return code
        return f"R{random.randint(10000, 99999)}"

    async def safe_send_raw_text(self, peer: ConnectedPeer, text: str) -> None:
        peer.enqueue_text(text)

    async def safe_send_json(self, peer: ConnectedPeer, payload: dict[str, Any]) -> None:
        raw = json.dumps(payload, separators=(",", ":"))
        peer.enqueue_text(raw)

    async def safe_send_bytes(self, peer: ConnectedPeer, data: bytes, is_snapshot: bool = False) -> None:
        peer.enqueue_bytes(data, is_snapshot=is_snapshot)

    async def _send_json_many(self, targets: list[ConnectedPeer], payload: dict[str, Any]) -> None:
        if not targets:
            return
        raw = json.dumps(payload, separators=(",", ":"))
        for p in targets:
            p.enqueue_text(raw)

    def schedule_lobby_broadcast(self) -> None:
        """Coalesce rapid connect/room events into at most 1 serialized lobby broadcast per 200ms."""
        self._lobby_bcast_dirty = True
        if self._lobby_bcast_task is None or self._lobby_bcast_task.done():
            try:
                loop = asyncio.get_running_loop()
                self._lobby_bcast_task = loop.create_task(self._run_debounced_lobby_broadcast())
            except RuntimeError:
                pass

    async def _run_debounced_lobby_broadcast(self) -> None:
        while self._lobby_bcast_dirty:
            self._lobby_bcast_dirty = False
            await asyncio.sleep(0.18)
            async with self._lock:
                msg = {"t": "rooms_list", "online_count": len(self.peers), "rooms": self._list_public_rooms_unlocked()}
                targets = [p for p in self.peers.values() if p.room_code is None]
            await self._send_json_many(targets, msg)

    def _list_public_rooms_unlocked(self) -> list[dict[str, Any]]:
        out = []
        for room in self.rooms.values():
            if not room.peers:
                continue
            if room.is_public or (room.in_match and room.is_quickmatch and len(room.peers) >= 2):
                out.append(room.settings_dict())
        out.sort(key=lambda x: (
            2 if x["in_match"] else (1 if x["players"] >= x["max_players"] else 0),
            -x["players"],
            -x.get("spectators", 0),
        ))
        return out

    def list_public_rooms(self) -> list[dict[str, Any]]:
        return self._list_public_rooms_unlocked()

    async def register_connection(self, ws: WebSocket) -> ConnectedPeer | None:
        await ws.accept()
        async with self._lock:
            if len(self.peers) >= MAX_PEERS:
                await ws.close(code=1013, reason="Server busy")
                return None
            self._next_peer_id += 1
            pid = self._next_peer_id
            peer = ConnectedPeer(pid, ws)
            peer.start_writer()
            self.peers[pid] = peer
            welcome_payload = {
                "t": "welcome",
                "peer_id": peer.peer_id,
                "reconnect_token": peer.reconnect_token,
                "online_count": len(self.peers),
                "rooms": self._list_public_rooms_unlocked(),
                "require_login": REQUIRE_LOGIN,
            }
        await self.safe_send_json(peer, welcome_payload)
        self.schedule_lobby_broadcast()
        return peer

    async def kick_account(self, account_id: str, reason: str) -> int:
        async with self._lock:
            victims = [p for p in self.peers.values() if p.account_id == account_id]
        for v in victims:
            await self.safe_send_json(v, {"t": "banned", "msg": f"Tài khoản đã bị khóa: {reason}"})
            try:
                await v.ws.close(code=4003, reason="Banned")
            except Exception:
                pass
        return len(victims)

    async def set_account_muted(self, account_id: str, muted: bool) -> None:
        async with self._lock:
            for p in self.peers.values():
                if p.account_id == account_id:
                    p.is_muted = muted

    async def reap_stale_rooms(self) -> None:
        now = time.time()
        removed = False
        async with self._lock:
            stale_codes = [
                code
                for code, rm in self.rooms.items()
                if (not rm.peers and not rm.disconnected_slots) or (now - rm.last_activity_at > 1800.0)
            ]
            for code in stale_codes:
                rm = self.rooms.pop(code, None)
                if rm:
                    for p in rm.peers.values():
                        p.room_code = None
                        p.is_spectator = False
                        p.ready = False
                    for sp in rm.spectators.values():
                        sp.room_code = None
                        sp.is_spectator = False
                        sp.ready = False
                    removed = True
        if removed:
            self.schedule_lobby_broadcast()

    def _remove_from_queue_unlocked(self, peer: ConnectedPeer) -> None:
        for q_list in self.queues.values():
            while peer.peer_id in q_list:
                q_list.remove(peer.peer_id)
        peer.queue_mode = None
        peer.queued_at = 0.0

    @staticmethod
    def _platform_host_rank(platform: str) -> int:
        p = (platform or "pc").lower()
        if p == "pc":
            return 0
        if p == "web_pc":
            return 1
        if p == "mobile":
            return 2
        return 3

    def _select_quickmatch_group_unlocked(self, q_key: str, needed: int, is_ranked: bool) -> list[ConnectedPeer] | None:
        q = self.queues[q_key]
        q[:] = [pid for pid in q if pid in self.peers and self.peers[pid].room_code is None]
        if len(q) < needed:
            return None
        if not is_ranked:
            picked_ids = [q.pop(0) for _ in range(needed)]
            return [self.peers[pid] for pid in picked_ids if pid in self.peers]

        # MMR-band Ranked matchmaking: expand acceptable delta with wait time (100 + 12/sec, uncapped after 35s)
        now = time.monotonic()
        cands = [self.peers[pid] for pid in q]
        cands.sort(key=lambda p: p.queued_at)
        for anchor in cands:
            wait_s = max(0.0, now - anchor.queued_at)
            band = 100000 if wait_s >= 35.0 else int(100 + wait_s * 12.0)
            eligible = [p for p in cands if abs(p.mmr - anchor.mmr) <= band]
            if len(eligible) >= needed:
                eligible.sort(key=lambda p: (abs(p.mmr - anchor.mmr), p.queued_at))
                chosen = eligible[:needed]
                for cp in chosen:
                    if cp.peer_id in q:
                        q.remove(cp.peer_id)
                return chosen
        return None

    def _build_quickmatch_room_unlocked(
        self, matched_peers: list[ConnectedPeer], mode_id: str, is_ranked: bool, ai_diff: str
    ) -> tuple[list[ConnectedPeer], dict[str, Any], dict[str, Any]]:
        # Smart Host Selection: prefer desktop PC > web PC > native mobile > web mobile, tiebreak by lowest ping!
        ordered = sorted(
            matched_peers,
            key=lambda p: (self._platform_host_rank(p.platform), p.ping_ms if p.ping_ms > 0 else 999),
        )
        host_p = ordered[0]
        code = self._gen_room_code()
        db_courts = [c["id"] for c in _load_game_data_from_db()["catalog"].get("courts", [])]
        arenas = db_courts or ["indoor_maple"]
        mode_lbl = "2P vs 2 MÁY" if mode_id == "2v2_coop" else mode_id.upper()
        prefix = "Xếp Hạng" if is_ranked else "Đấu Thường"
        room = OnlineRoom(
            code=code,
            host_peer=host_p,
            room_name=f"{prefix} {mode_lbl}",
            mode_id=mode_id,
            court_id=random.choice(arenas),
            match_points=11,
            is_public=False,
            ai_diff=ai_diff,
            is_ranked=is_ranked,
            is_quickmatch=True,
        )
        slots = [(0, 0), (0, 1)] if mode_id == "2v2_coop" else [(0, 0), (1, 0), (0, 1), (1, 1)]
        for idx, mp in enumerate(ordered):
            mp.queue_mode = None
            mp.queued_at = 0.0
            mp.room_code = code
            mp.is_spectator = False
            mp.team, mp.slot_role = slots[idx]
            mp.ready = True
            room.peers[mp.peer_id] = mp
        room.in_match = True
        self.rooms[code] = room
        match_token = ""
        if room.is_ranked:
            p_meta = [{"acc": mp.account_id, "team": mp.team, "mmr": mp.mmr} for mp in ordered if mp.account_id]
            match_token = _issue_match_token(room.code, room.mode_id, p_meta)
        room_state = room.room_state_payload()
        launch_msg = {
            "t": "launch_match",
            "cfg": {
                "mode_id": room.mode_id,
                "court_id": room.court_id,
                "match_points": room.match_points,
                "ai_diff": room.ai_diff,
                "is_ranked": room.is_ranked,
                "match_token": match_token,
                "roster": room.roster_dict(),
                "room_code": room.code,
                "host_peer_id": room.host_peer_id,
                "dedicated": False,
                "quickmatch": True,
            },
        }
        return ordered, room_state, launch_msg

    async def tick_ranked_matchmaker(self) -> None:
        dispatches: list[tuple[list[ConnectedPeer], dict[str, Any], dict[str, Any]]] = []
        async with self._lock:
            for mode_id, needed in (("1v1", 2), ("2v2", 4)):
                q_key = f"ranked:{mode_id}"
                while True:
                    grp = self._select_quickmatch_group_unlocked(q_key, needed, True)
                    if not grp:
                        break
                    dispatches.append(self._build_quickmatch_room_unlocked(grp, mode_id, True, "normal"))
        for matched_peers, room_state, launch_msg in dispatches:
            await self._send_json_many(matched_peers, room_state)
            await self._send_json_many(matched_peers, launch_msg)
        if dispatches:
            self.schedule_lobby_broadcast()

    def _detach_spectators_unlocked(self, room: OnlineRoom, reason: str) -> tuple[list[ConnectedPeer], dict[str, Any]]:
        specs = list(room.spectators.values())
        room.spectators.clear()
        for sp in specs:
            sp.room_code = None
            sp.is_spectator = False
            sp.team = 0
            sp.slot_role = 0
            sp.ready = False
        return specs, {
            "t": "spectate_ended",
            "msg": reason,
            "rooms": self._list_public_rooms_unlocked(),
            "online_count": len(self.peers),
        }

    def _leave_room_unlocked(
        self, peer: ConnectedPeer
    ) -> tuple[list[ConnectedPeer], dict[str, Any] | None, dict[str, Any] | None, list[ConnectedPeer], dict[str, Any] | None]:
        if not peer.room_code:
            peer.is_spectator = False
            return [], None, None, [], None
        code = peer.room_code
        was_spec = peer.is_spectator
        peer.room_code = None
        peer.is_spectator = False
        peer.ready = False
        room = self.rooms.get(code)
        if not room:
            return [], None, None, [], None
        if was_spec or peer.peer_id in room.spectators:
            room.spectators.pop(peer.peer_id, None)
            room.last_activity_at = time.time()
            spec_msg = {"t": "spectator_count", "count": len(room.spectators)}
            lobby_state = None if room.in_match else room.room_state_payload()
            return room.all_members(), spec_msg, lobby_state, [], None

        room.peers.pop(peer.peer_id, None)
        room.last_activity_at = time.time()
        if not room.peers:
            self.rooms.pop(code, None)
            spec_targets, spec_end = self._detach_spectators_unlocked(room, "Phòng đấu đã đóng.")
            return [], None, None, spec_targets, spec_end

        was_host = peer.peer_id == room.host_peer_id
        was_in_match = room.in_match
        leave_msg: dict[str, Any] = {"t": "peer_left", "peer_id": peer.peer_id, "name": peer.name, "was_host": was_host}
        spec_targets: list[ConnectedPeer] = []
        spec_end: dict[str, Any] | None = None
        if was_host:
            new_host = next(iter(room.peers.values()))
            room.host_peer_id = new_host.peer_id
            new_host.ready = True
            room.in_match = False
            leave_msg["new_host_id"] = new_host.peer_id
            if was_in_match and room.spectators:
                spec_targets, spec_end = self._detach_spectators_unlocked(room, "Chủ phòng đã rời trận đấu.")
        elif len(room.peers) < 2:
            room.in_match = False
            if was_in_match and room.spectators:
                spec_targets, spec_end = self._detach_spectators_unlocked(room, f"{peer.name} đã rời trận đấu.")
        targets = room.all_members()
        state_msg = room.room_state_payload()
        return targets, leave_msg, state_msg, spec_targets, spec_end

    async def leave_room(self, peer: ConnectedPeer) -> None:
        async with self._lock:
            targets, leave_msg, state_msg, spec_targets, spec_end = self._leave_room_unlocked(peer)
        if targets and leave_msg:
            await self._send_json_many(targets, leave_msg)
        if targets and state_msg:
            await self._send_json_many(targets, state_msg)
        if spec_targets and spec_end:
            await self._send_json_many(spec_targets, spec_end)
        self.schedule_lobby_broadcast()

    async def disconnect_peer(self, peer: ConnectedPeer) -> None:
        peer.stop_writer()
        grace_targets: list[ConnectedPeer] = []
        grace_msg: dict[str, Any] | None = None
        targets: list[ConnectedPeer] = []
        leave_msg: dict[str, Any] | None = None
        state_msg: dict[str, Any] | None = None
        spec_targets: list[ConnectedPeer] = []
        spec_end: dict[str, Any] | None = None
        async with self._lock:
            self._remove_from_queue_unlocked(peer)
            self.peers.pop(peer.peer_id, None)
            room = self.rooms.get(peer.room_code) if peer.room_code else None
            # Mid-match drop -> hold slot for 15s Reconnect Grace so Wi-Fi/4G blips don't kill the match!
            if (
                room is not None
                and room.in_match
                and not peer.is_spectator
                and peer.peer_id in room.peers
                and len(room.peers) >= 2
            ):
                room.peers.pop(peer.peer_id, None)
                room.last_activity_at = time.time()
                slot_key = peer.reconnect_token
                task = asyncio.create_task(self._expire_disconnected_slot(room.code, slot_key))
                room.disconnected_slots[slot_key] = {
                    "peer_id": peer.peer_id,
                    "name": peer.name,
                    "username": peer.username,
                    "account_id": peer.account_id,
                    "role": peer.role,
                    "is_authenticated": peer.is_authenticated,
                    "is_muted": peer.is_muted,
                    "outfit_id": peer.outfit_id,
                    "racket_id": peer.racket_id,
                    "platform": peer.platform,
                    "mmr": peer.mmr,
                    "team": peer.team,
                    "slot_role": peer.slot_role,
                    "was_host": peer.peer_id == room.host_peer_id,
                    "reconnect_token": peer.reconnect_token,
                    "task": task,
                }
                peer.room_code = None
                grace_targets = room.all_members()
                grace_msg = {
                    "t": "peer_reconnecting",
                    "peer_id": peer.peer_id,
                    "name": peer.name,
                    "grace_sec": int(RECONNECT_GRACE_SEC),
                }
            else:
                targets, leave_msg, state_msg, spec_targets, spec_end = self._leave_room_unlocked(peer)
        if grace_targets and grace_msg:
            await self._send_json_many(grace_targets, grace_msg)
        if targets and leave_msg:
            await self._send_json_many(targets, leave_msg)
        if targets and state_msg:
            await self._send_json_many(targets, state_msg)
        if spec_targets and spec_end:
            await self._send_json_many(spec_targets, spec_end)
        self.schedule_lobby_broadcast()

    async def _expire_disconnected_slot(self, room_code: str, slot_key: str) -> None:
        try:
            await asyncio.sleep(RECONNECT_GRACE_SEC)
        except asyncio.CancelledError:
            return
        targets: list[ConnectedPeer] = []
        leave_msg: dict[str, Any] | None = None
        state_msg: dict[str, Any] | None = None
        spec_targets: list[ConnectedPeer] = []
        spec_end: dict[str, Any] | None = None
        async with self._lock:
            room = self.rooms.get(room_code)
            if not room:
                return
            slot = room.disconnected_slots.pop(slot_key, None)
            if not slot:
                return
            room.last_activity_at = time.time()
            if not room.peers:
                if not room.disconnected_slots:
                    self.rooms.pop(room_code, None)
                spec_targets, spec_end = self._detach_spectators_unlocked(room, "Phòng đấu đã đóng.")
            else:
                was_host = bool(slot.get("was_host", False))
                was_in_match = room.in_match
                leave_msg = {
                    "t": "peer_left",
                    "peer_id": int(slot["peer_id"]),
                    "name": str(slot["name"]),
                    "was_host": was_host,
                }
                if was_host:
                    new_host = next(iter(room.peers.values()))
                    room.host_peer_id = new_host.peer_id
                    new_host.ready = True
                    room.in_match = False
                    leave_msg["new_host_id"] = new_host.peer_id
                    if was_in_match and room.spectators:
                        spec_targets, spec_end = self._detach_spectators_unlocked(room, "Chủ phòng đã rời trận đấu.")
                elif len(room.peers) + len(room.disconnected_slots) < 2:
                    room.in_match = False
                    if was_in_match and room.spectators:
                        spec_targets, spec_end = self._detach_spectators_unlocked(room, f"{slot['name']} đã rời trận đấu.")
                targets = room.all_members()
                state_msg = room.room_state_payload()
        if targets and leave_msg:
            await self._send_json_many(targets, leave_msg)
        if targets and state_msg:
            await self._send_json_many(targets, state_msg)
        if spec_targets and spec_end:
            await self._send_json_many(spec_targets, spec_end)
        self.schedule_lobby_broadcast()

    def _apply_ws_token(self, peer: ConnectedPeer, token_str: str) -> str | None:
        """Verify optional Bearer token in hello. Returns ban reason string if banned."""
        if not token_str:
            peer.account_id = ""
            peer.username = ""
            peer.role = "player"
            peer.is_authenticated = False
            peer.is_muted = False
            return None
        payload = _verify_token(token_str)
        if not payload:
            return None
        acc_id = str(payload.get("acc", ""))
        if not acc_id:
            peer.is_authenticated = False
            return None
        with _DB_LOCK, _db_conn() as conn:
            acc = conn.execute("SELECT * FROM accounts WHERE id = ?", (acc_id,)).fetchone()
            if not acc or int(acc["token_version"]) != int(payload.get("tv", 0)):
                return None
            if bool(acc["is_banned"]):
                return acc["ban_reason"] or "Vi phạm quy định cộng đồng"
            prow = conn.execute("SELECT mmr_1v1, outfit_id, racket_id FROM players WHERE account_id = ?", (acc_id,)).fetchone()
        peer.account_id = str(acc["id"])
        peer.username = str(acc["username"])
        peer.role = str(acc["role"])
        peer.name = str(acc["display_name"])[:20] or peer.username
        peer.is_authenticated = True
        peer.is_muted = bool(acc["is_muted"])
        if prow:
            peer.mmr = int(prow["mmr_1v1"])
        return None

    async def handle_json(self, peer: ConnectedPeer, data: dict[str, Any]) -> None:
        if not peer.allow_json():
            return
        peer.last_active_at = time.time()
        msg_type = str(data.get("t", ""))

        if msg_type == "ping":
            await self.safe_send_json(peer, {"t": "pong", "ts": data.get("ts", 0), "online_count": len(self.peers)})
            return

        if msg_type == "report_ping":
            peer.ping_ms = max(1, min(999, int(data.get("ms", 0))))
            return

        if msg_type == "hello":
            tok = str(data.get("token", "")).strip()
            ban_reason = await asyncio.to_thread(self._apply_ws_token, peer, tok)
            if ban_reason is not None:
                await self.safe_send_json(peer, {"t": "banned", "msg": f"Tài khoản đã bị khóa: {ban_reason}"})
                try:
                    await peer.ws.close(code=4003, reason="Banned")
                except Exception:
                    pass
                return
            if not peer.is_authenticated:
                peer.name = str(data.get("name", peer.name))[:20] or peer.name
                peer.mmr = int(data.get("mmr", 1000))
            peer.outfit_id = str(data.get("outfit_id", peer.outfit_id))[:40]
            peer.racket_id = str(data.get("racket_id", peer.racket_id))[:40]
            peer.platform = str(data.get("platform", "pc"))[:12]

            # Check mid-match Reconnect Grace restoration
            rc_room_code = str(data.get("reconnect_room", "")).strip().upper()
            rc_tok = str(data.get("reconnect_token", "")).strip()
            if rc_room_code and rc_tok:
                restored_payload: dict[str, Any] | None = None
                notify_others: list[ConnectedPeer] = []
                notify_msg: dict[str, Any] | None = None
                async with self._lock:
                    rm = self.rooms.get(rc_room_code)
                    if rm and rm.in_match:
                        matched_key: str | None = None
                        if rc_tok in rm.disconnected_slots:
                            matched_key = rc_tok
                        elif peer.account_id:
                            for sk, sdata in rm.disconnected_slots.items():
                                if sdata.get("account_id") and sdata["account_id"] == peer.account_id:
                                    matched_key = sk
                                    break
                        if matched_key is not None:
                            slot = rm.disconnected_slots.pop(matched_key)
                            t_task = slot.get("task")
                            if t_task and not t_task.done():
                                t_task.cancel()
                            old_pid = int(slot["peer_id"])
                            if old_pid != peer.peer_id:
                                self.peers.pop(peer.peer_id, None)
                                peer.peer_id = old_pid
                                self.peers[old_pid] = peer
                            peer.room_code = rm.code
                            peer.is_spectator = False
                            peer.team = int(slot["team"])
                            peer.slot_role = int(slot["slot_role"])
                            peer.ready = True
                            peer.reconnect_token = str(slot["reconnect_token"])
                            rm.peers[peer.peer_id] = peer
                            rm.last_activity_at = time.time()
                            restored_payload = {
                                "t": "reconnected",
                                "peer_id": peer.peer_id,
                                "reconnect_token": peer.reconnect_token,
                                "room_code": rm.code,
                                "host_peer_id": rm.host_peer_id,
                                "roster": rm.roster_dict(),
                            }
                            notify_others = [p for p in rm.all_members() if p.peer_id != peer.peer_id]
                            notify_msg = {"t": "peer_reconnected", "peer_id": peer.peer_id, "name": peer.name}
                if restored_payload is not None:
                    await self.safe_send_json(peer, restored_payload)
                    if notify_others and notify_msg:
                        await self._send_json_many(notify_others, notify_msg)
                    return
                await self.safe_send_json(peer, {"t": "reconnect_failed"})
                return

            async with self._lock:
                rooms_payload = {
                    "t": "rooms_list",
                    "online_count": len(self.peers),
                    "verified": peer.is_authenticated,
                    "username": peer.username,
                    "rooms": self._list_public_rooms_unlocked(),
                }
            await self.safe_send_json(peer, rooms_payload)
            return

        if msg_type == "list_rooms":
            async with self._lock:
                rooms_payload = {
                    "t": "rooms_list",
                    "online_count": len(self.peers),
                    "verified": peer.is_authenticated,
                    "username": peer.username,
                    "rooms": self._list_public_rooms_unlocked(),
                }
            await self.safe_send_json(peer, rooms_payload)
            return

        if msg_type in ("create_room", "join_room", "quickmatch", "toggle_ready", "ready", "start_match", "switch_team", "update_settings", "update_loadout", "return_lobby", "chat") and REQUIRE_LOGIN and not peer.is_authenticated:
            await self.safe_send_json(peer, {"t": "error", "msg": "Vui lòng ĐĂNG NHẬP tài khoản để tham gia đấu Online!"})
            return

        if msg_type == "create_room":
            async with self._lock:
                self._remove_from_queue_unlocked(peer)
                old_targets, old_leave, old_state, old_spec_targets, old_spec_end = self._leave_room_unlocked(peer)
                if len(self.rooms) >= MAX_ROOMS:
                    err_msg = {"t": "error", "msg": "Máy chủ đang đạt giới hạn phòng, vui lòng thử lại sau!"}
                    room_targets, room_state = [], None
                else:
                    err_msg = None
                    if not peer.is_authenticated and "name" in data:
                        peer.name = str(data["name"])[:20] or peer.name
                    if "outfit_id" in data:
                        peer.outfit_id = str(data["outfit_id"])[:40]
                    if "racket_id" in data:
                        peer.racket_id = str(data["racket_id"])[:40]
                    code = self._gen_room_code()
                    # Custom rooms are strictly Casual (unranked) to prevent MMR boosting; Ranked is Quickmatch-only!
                    room = OnlineRoom(
                        code=code,
                        host_peer=peer,
                        room_name=str(data.get("room_name", "")),
                        mode_id=str(data.get("mode_id", "1v1")),
                        court_id=str(data.get("court_id", "indoor_maple")),
                        match_points=int(data.get("match_points", 11)),
                        is_public=bool(data.get("is_public", True)),
                        ai_diff=str(data.get("ai_diff", "normal")),
                        is_ranked=False,
                    )
                    peer.room_code = code
                    peer.is_spectator = False
                    peer.team = 0
                    peer.slot_role = 0
                    peer.ready = True
                    room.peers[peer.peer_id] = peer
                    self.rooms[code] = room
                    room_targets = room.all_members()
                    room_state = room.room_state_payload()
            if old_targets and old_leave:
                await self._send_json_many(old_targets, old_leave)
            if old_targets and old_state:
                await self._send_json_many(old_targets, old_state)
            if old_spec_targets and old_spec_end:
                await self._send_json_many(old_spec_targets, old_spec_end)
            if err_msg:
                await self.safe_send_json(peer, err_msg)
                return
            if room_targets and room_state:
                await self._send_json_many(room_targets, room_state)
            self.schedule_lobby_broadcast()
            return

        if msg_type == "join_room":
            async with self._lock:
                self._remove_from_queue_unlocked(peer)
                old_targets, old_leave, old_state, old_spec_targets, old_spec_end = self._leave_room_unlocked(peer)
                if not peer.is_authenticated and "name" in data:
                    peer.name = str(data["name"])[:20] or peer.name
                if "outfit_id" in data:
                    peer.outfit_id = str(data["outfit_id"])[:40]
                if "racket_id" in data:
                    peer.racket_id = str(data["racket_id"])[:40]
                code = str(data.get("room_code", "")).strip().upper()
                room = self.rooms.get(code)
                err_msg = None
                room_targets: list[ConnectedPeer] = []
                room_state: dict[str, Any] | None = None
                auto_spec_launch: dict[str, Any] | None = None
                auto_spec_count: dict[str, Any] | None = None
                if not room:
                    err_msg = {"t": "error", "msg": f"Không tìm thấy phòng mã '{code}'!"}
                else:
                    slot = None if room.in_match else room.allocate_free_slot()
                    if slot is not None:
                        peer.room_code = code
                        peer.is_spectator = False
                        peer.team, peer.slot_role = slot
                        peer.ready = False
                        room.peers[peer.peer_id] = peer
                        room.last_activity_at = time.time()
                        room_targets = room.all_members()
                        room_state = room.room_state_payload()
                    elif len(room.spectators) < MAX_SPECTATORS_PER_ROOM:
                        # Room is full or already in match -> seamlessly seat on Spectator Bench / Live Spectate!
                        peer.room_code = code
                        peer.is_spectator = True
                        peer.team = -1
                        peer.slot_role = -1
                        peer.ready = False
                        room.spectators[peer.peer_id] = peer
                        room.last_activity_at = time.time()
                        room_targets = room.all_members()
                        room_state = room.room_state_payload()
                        if room.in_match:
                            auto_spec_launch = {
                                "t": "launch_match",
                                "cfg": {
                                    "mode_id": room.mode_id,
                                    "court_id": room.court_id,
                                    "match_points": room.match_points,
                                    "ai_diff": room.ai_diff,
                                    "is_ranked": room.is_ranked,
                                    "roster": room.roster_dict(),
                                    "room_code": room.code,
                                    "host_peer_id": room.host_peer_id,
                                    "dedicated": False,
                                    "is_spectator": True,
                                    "spectator_count": len(room.spectators),
                                },
                            }
                            auto_spec_count = {"t": "spectator_count", "count": len(room.spectators), "joined_name": peer.name}
                    else:
                        err_msg = {"t": "error", "msg": "Phòng và khán đài đều đã đầy!"}
            if old_targets and old_leave:
                await self._send_json_many(old_targets, old_leave)
            if old_targets and old_state:
                await self._send_json_many(old_targets, old_state)
            if old_spec_targets and old_spec_end:
                await self._send_json_many(old_spec_targets, old_spec_end)
            if err_msg:
                await self.safe_send_json(peer, err_msg)
                return
            if room_targets and room_state:
                await self._send_json_many(room_targets, room_state)
            if auto_spec_launch:
                await self.safe_send_json(peer, auto_spec_launch)
            if room_targets and auto_spec_count:
                await self._send_json_many(room_targets, auto_spec_count)
            self.schedule_lobby_broadcast()
            return

        if msg_type == "spectate_room":
            async with self._lock:
                self._remove_from_queue_unlocked(peer)
                old_targets, old_leave, old_state, old_spec_targets, old_spec_end = self._leave_room_unlocked(peer)
                if not peer.is_authenticated and "name" in data:
                    peer.name = str(data["name"])[:20] or peer.name
                if "outfit_id" in data:
                    peer.outfit_id = str(data["outfit_id"])[:40]
                code = str(data.get("room_code", "")).strip().upper()
                room = self.rooms.get(code)
                err_msg = None
                room_targets = []
                room_state = None
                spec_launch = None
                spec_count_msg = None
                if not room:
                    err_msg = {"t": "error", "msg": f"Không tìm thấy phòng mã '{code}'!"}
                elif len(room.spectators) >= MAX_SPECTATORS_PER_ROOM:
                    err_msg = {"t": "error", "msg": "Khán đài phòng này đã đầy người xem!"}
                else:
                    peer.room_code = code
                    peer.is_spectator = True
                    peer.team = -1
                    peer.slot_role = -1
                    peer.ready = False
                    room.spectators[peer.peer_id] = peer
                    room.last_activity_at = time.time()
                    room_targets = room.all_members()
                    room_state = room.room_state_payload()
                    if room.in_match:
                        spec_launch = {
                            "t": "launch_match",
                            "cfg": {
                                "mode_id": room.mode_id,
                                "court_id": room.court_id,
                                "match_points": room.match_points,
                                "ai_diff": room.ai_diff,
                                "is_ranked": room.is_ranked,
                                "roster": room.roster_dict(),
                                "room_code": room.code,
                                "host_peer_id": room.host_peer_id,
                                "dedicated": False,
                                "is_spectator": True,
                                "spectator_count": len(room.spectators),
                            },
                        }
                        spec_count_msg = {"t": "spectator_count", "count": len(room.spectators), "joined_name": peer.name}
            if old_targets and old_leave:
                await self._send_json_many(old_targets, old_leave)
            if old_targets and old_state:
                await self._send_json_many(old_targets, old_state)
            if old_spec_targets and old_spec_end:
                await self._send_json_many(old_spec_targets, old_spec_end)
            if err_msg:
                await self.safe_send_json(peer, err_msg)
                return
            if room_targets and room_state:
                await self._send_json_many(room_targets, room_state)
            if spec_launch:
                await self.safe_send_json(peer, spec_launch)
            if room_targets and spec_count_msg:
                await self._send_json_many(room_targets, spec_count_msg)
            self.schedule_lobby_broadcast()
            return

        if msg_type == "leave_room":
            await self.leave_room(peer)
            async with self._lock:
                left_payload = {"t": "left_room", "rooms": self._list_public_rooms_unlocked(), "online_count": len(self.peers)}
            await self.safe_send_json(peer, left_payload)
            return

        if msg_type == "quickmatch":
            matched_peers: list[ConnectedPeer] = []
            room_state = None
            launch_msg = None
            q_status = None
            async with self._lock:
                old_targets, old_leave, old_state, old_spec_targets, old_spec_end = self._leave_room_unlocked(peer)
                self._remove_from_queue_unlocked(peer)
                if not peer.is_authenticated and "name" in data:
                    peer.name = str(data["name"])[:20] or peer.name
                if "outfit_id" in data:
                    peer.outfit_id = str(data["outfit_id"])[:40]
                if "racket_id" in data:
                    peer.racket_id = str(data["racket_id"])[:40]
                raw_mode = str(data.get("mode_id", "1v1"))
                mode_id = raw_mode if raw_mode in ("1v1", "2v2", "2v2_coop") else "1v1"
                is_ranked = bool(data.get("is_ranked", False)) and mode_id in ("1v1", "2v2")
                needed = 4 if mode_id == "2v2" else 2
                q_key = f"{'ranked' if is_ranked else 'casual'}:{mode_id}"
                q = self.queues[q_key]
                q[:] = [pid for pid in q if pid in self.peers and self.peers[pid].room_code is None]
                peer.queue_mode = q_key
                peer.queued_at = time.monotonic()
                if peer.peer_id not in q:
                    q.append(peer.peer_id)

                grp = self._select_quickmatch_group_unlocked(q_key, needed, is_ranked)
                if grp and len(grp) >= 2:
                    matched_peers, room_state, launch_msg = self._build_quickmatch_room_unlocked(
                        grp, mode_id, is_ranked, str(data.get("ai_diff", "normal"))
                    )
                if launch_msg is None:
                    q_status = {"t": "queue_status", "queued": True, "mode_id": mode_id, "is_ranked": is_ranked, "in_queue": len(q), "needed": needed}
            if old_targets and old_leave:
                await self._send_json_many(old_targets, old_leave)
            if old_targets and old_state:
                await self._send_json_many(old_targets, old_state)
            if old_spec_targets and old_spec_end:
                await self._send_json_many(old_spec_targets, old_spec_end)
            if matched_peers and room_state and launch_msg:
                await self._send_json_many(matched_peers, room_state)
                await self._send_json_many(matched_peers, launch_msg)
                self.schedule_lobby_broadcast()
                return
            if q_status:
                await self.safe_send_json(peer, q_status)
            return

        if msg_type == "cancel_quickmatch":
            async with self._lock:
                self._remove_from_queue_unlocked(peer)
            await self.safe_send_json(peer, {"t": "queue_status", "queued": False})
            return

        # Below actions require being inside an active room
        spec_launch_targets: list[ConnectedPeer] = []
        spec_launch_payload: dict[str, Any] | None = None
        async with self._lock:
            if not peer.room_code or peer.room_code not in self.rooms:
                return
            room = self.rooms[peer.room_code]
            room.last_activity_at = time.time()

            if msg_type == "join_team":
                if room.in_match:
                    return
                target_team = int(data.get("team", -1))
                if target_team not in (0, 1):
                    return
                if room.mode_id == "2v2_coop" and target_team != 0:
                    return
                req_role = data.get("role", None)
                max_per_team = 2 if room.mode_id in ("2v2", "2v2_coop") else 1
                if not peer.is_spectator and peer.team == target_team and (req_role is None or int(req_role) == peer.slot_role):
                    return
                if peer.is_spectator and REQUIRE_LOGIN and not peer.is_authenticated:
                    targets = [peer]
                    payload = {"t": "error", "msg": "Vui lòng ĐĂNG NHẬP tài khoản để lên sân thi đấu!"}
                    need_lobby = False
                else:
                    chosen_role: int | None = None
                    if req_role is not None:
                        rr = int(req_role)
                        if 0 <= rr < max_per_team and room.find_slot_owner(target_team, rr) is None:
                            chosen_role = rr
                    if chosen_role is None:
                        for r in range(max_per_team):
                            if room.find_slot_owner(target_team, r) is None:
                                chosen_role = r
                                break
                    if chosen_role is None:
                        targets = [peer]
                        payload = {"t": "error", "msg": "Đội này đã đầy!"}
                        need_lobby = False
                    else:
                        if peer.is_spectator:
                            room.spectators.pop(peer.peer_id, None)
                            peer.is_spectator = False
                            peer.ready = False
                            room.peers[peer.peer_id] = peer
                        peer.team = target_team
                        peer.slot_role = chosen_role
                        targets = room.all_members()
                        payload = room.room_state_payload()
                        need_lobby = True
            elif msg_type == "toggle_spectator":
                if room.in_match:
                    return
                if not peer.is_spectator:
                    if len(room.spectators) >= MAX_SPECTATORS_PER_ROOM:
                        targets = [peer]
                        payload = {"t": "error", "msg": "Khán đài phòng này đã đầy người xem!"}
                        need_lobby = False
                    elif peer.peer_id == room.host_peer_id and len(room.peers) < 2:
                        targets = [peer]
                        payload = {"t": "error", "msg": "Cần ít nhất 1 người chơi khác trên sân trước khi Chủ phòng xuống xem!"}
                        need_lobby = False
                    else:
                        room.peers.pop(peer.peer_id, None)
                        if peer.peer_id == room.host_peer_id:
                            new_host = next(iter(room.peers.values()))
                            room.host_peer_id = new_host.peer_id
                            new_host.ready = True
                        peer.is_spectator = True
                        peer.team = -1
                        peer.slot_role = -1
                        peer.ready = False
                        room.spectators[peer.peer_id] = peer
                        targets = room.all_members()
                        payload = room.room_state_payload()
                        need_lobby = True
                else:
                    if REQUIRE_LOGIN and not peer.is_authenticated:
                        targets = [peer]
                        payload = {"t": "error", "msg": "Vui lòng ĐĂNG NHẬP tài khoản để lên sân thi đấu!"}
                        need_lobby = False
                    else:
                        slot = room.allocate_free_slot()
                        if slot is None:
                            targets = [peer]
                            payload = {"t": "error", "msg": "Các vị trí thi đấu đã đầy!"}
                            need_lobby = False
                        else:
                            room.spectators.pop(peer.peer_id, None)
                            peer.is_spectator = False
                            peer.team, peer.slot_role = slot
                            peer.ready = False
                            room.peers[peer.peer_id] = peer
                            targets = room.all_members()
                            payload = room.room_state_payload()
                            need_lobby = True
            elif msg_type == "chat":
                if peer.is_muted:
                    targets = [peer]
                    payload = {"t": "error", "msg": "Tài khoản của bạn đang bị tắt chat."}
                    need_lobby = False
                else:
                    now_m = time.monotonic()
                    if now_m - peer._last_chat_at < 0.65:
                        return
                    peer._last_chat_at = now_m
                    text = str(data.get("text", "")).strip()[:120]
                    if not text:
                        return
                    targets = room.all_members()
                    payload = {"t": "chat", "sender": peer.name, "text": text, "team": (-1 if peer.is_spectator else peer.team)}
                    need_lobby = False
            elif peer.is_spectator:
                return
            elif msg_type == "update_loadout":
                peer.outfit_id = str(data.get("outfit_id", peer.outfit_id))[:40]
                peer.racket_id = str(data.get("racket_id", peer.racket_id))[:40]
                if not peer.is_authenticated and "name" in data:
                    peer.name = str(data["name"])[:20] or peer.name
                targets = room.all_members()
                payload = room.room_state_payload()
                need_lobby = False
            elif msg_type == "toggle_ready":
                peer.ready = not peer.ready
                targets = room.all_members()
                payload = room.room_state_payload()
                need_lobby = False
            elif msg_type == "switch_team":
                if room.in_match or room.mode_id == "2v2_coop":
                    return
                other_team = 1 - peer.team
                max_per_team = 2 if room.mode_id == "2v2" else 1
                switched = False
                for r in range(max_per_team):
                    if room.find_slot_owner(other_team, r) is None:
                        peer.team = other_team
                        peer.slot_role = r
                        switched = True
                        break
                if not switched:
                    return
                targets = room.all_members()
                payload = room.room_state_payload()
                need_lobby = False
            elif msg_type == "update_settings":
                if peer.peer_id != room.host_peer_id or room.in_match:
                    return
                raw_m = str(data.get("mode_id", room.mode_id))
                new_mode = raw_m if raw_m in ("1v1", "2v2", "2v2_coop") else room.mode_id
                if new_mode in ("1v1", "2v2_coop") and len(room.peers) > 2:
                    lbl = "2P vs 2 MÁY" if new_mode == "2v2_coop" else "1v1"
                    targets = [peer]
                    payload = {"t": "error", "msg": f"Không thể đổi sang {lbl} khi phòng đang có hơn 2 người!"}
                    need_lobby = False
                else:
                    prev_mode = room.mode_id
                    room.mode_id = new_mode
                    if new_mode == "2v2_coop":
                        room.is_ranked = False
                        slots_coop = [(0, 0), (0, 1)]
                        for idx, rp in enumerate(room.peers.values()):
                            rp.team, rp.slot_role = slots_coop[idx]
                    elif new_mode == "1v1" or (prev_mode == "2v2_coop" and new_mode == "2v2"):
                        slots_pvp = [(0, 0), (1, 0), (0, 1), (1, 1)]
                        for idx, rp in enumerate(room.peers.values()):
                            rp.team, rp.slot_role = slots_pvp[idx]
                    room.court_id = str(data.get("court_id", room.court_id))[:40]
                    pts = int(data.get("match_points", room.match_points))
                    room.match_points = pts if pts in (7, 9, 11, 21) else 11
                    if "ai_diff" in data:
                        d_val = str(data["ai_diff"])
                        if d_val in ("easy", "normal", "pro"):
                            room.ai_diff = d_val
                    if "is_public" in data:
                        room.is_public = bool(data["is_public"])
                    targets = room.all_members()
                    payload = room.room_state_payload()
                    need_lobby = True
            elif msg_type == "start_match":
                if peer.peer_id != room.host_peer_id or room.in_match or len(room.peers) < 2:
                    return
                room.in_match = True
                base_cfg = {
                    "mode_id": room.mode_id,
                    "court_id": room.court_id,
                    "match_points": room.match_points,
                    "ai_diff": room.ai_diff,
                    "is_ranked": room.is_ranked,
                    "roster": room.roster_dict(),
                    "room_code": room.code,
                    "host_peer_id": room.host_peer_id,
                    "dedicated": False,
                    "spectator_count": len(room.spectators),
                }
                targets = list(room.peers.values())
                payload = {"t": "launch_match", "cfg": {**base_cfg, "is_spectator": False}}
                if room.spectators:
                    spec_launch_targets = list(room.spectators.values())
                    spec_launch_payload = {"t": "launch_match", "cfg": {**base_cfg, "is_spectator": True}}
                need_lobby = True
            elif msg_type == "return_lobby":
                if peer.peer_id != room.host_peer_id:
                    return
                room.in_match = False
                for rp in room.peers.values():
                    rp.ready = (rp.peer_id == room.host_peer_id)
                targets = room.all_members()
                payload = {"t": "return_lobby"}
                extra_state = room.room_state_payload()
                need_lobby = True
            else:
                return

        await self._send_json_many(targets, payload)
        if spec_launch_targets and spec_launch_payload:
            await self._send_json_many(spec_launch_targets, spec_launch_payload)
        if msg_type == "return_lobby":
            await self._send_json_many(targets, extra_state)
        if need_lobby:
            self.schedule_lobby_broadcast()

    async def handle_binary(self, peer: ConnectedPeer, raw: bytes) -> None:
        # Zero-Copy Non-Blocking 60Hz Binary Packet Relay!
        # Wire format from sender: [route_mode: 1B][4B placeholder][pkt_kind: 1B][payload...]
        if len(raw) < 6 or len(raw) > 32768 or not peer.room_code or not peer.allow_binary():
            return
        room = self.rooms.get(peer.room_code)
        if not room:
            return
        room.last_activity_at = time.time()
        route_mode = raw[0]
        is_snapshot = raw[5] == 3 # NetPkt.WORLD_SNAPSHOT
        framed = struct.pack("<BI", route_mode, peer.peer_id) + raw[5:]

        if route_mode == 0:
            if peer.is_spectator:
                return
            host = room.peers.get(room.host_peer_id)
            if host and host.peer_id != peer.peer_id:
                host.enqueue_bytes(framed, is_snapshot=False)
        elif route_mode == 1:
            if peer.peer_id != room.host_peer_id:
                return
            for pid, p in list(room.peers.items()):
                if pid != peer.peer_id:
                    p.enqueue_bytes(framed, is_snapshot=is_snapshot)
            for sp in list(room.spectators.values()):
                sp.enqueue_bytes(framed, is_snapshot=is_snapshot)
        elif route_mode == 2:
            if peer.is_spectator or peer.is_muted:
                return
            for m in room.all_members():
                m.enqueue_bytes(framed, is_snapshot=False)


hub = RelayHub()


async def _reaper_loop() -> None:
    while True:
        await asyncio.sleep(60.0)
        try:
            await hub.reap_stale_rooms()
        except Exception:
            pass


async def _matchmaker_loop() -> None:
    while True:
        await asyncio.sleep(1.0)
        try:
            await hub.tick_ranked_matchmaker()
        except Exception:
            pass


@asynccontextmanager
async def lifespan(_app: FastAPI):
    _init_db()
    reaper = asyncio.create_task(_reaper_loop())
    matchmaker = asyncio.create_task(_matchmaker_loop())
    try:
        yield
    finally:
        reaper.cancel()
        matchmaker.cancel()


app = FastAPI(title="Badminton Pro Global Online Server", version="3.0.0", lifespan=lifespan)

app.add_middleware(
    CORSMiddleware,
    allow_origins=["*"],
    allow_credentials=False,
    allow_methods=["*"],
    allow_headers=["*"],
)


class SmartGZipMiddleware:
    """Apply GZip to JSON APIs & HTML, skipping /download/*, precompressed Web binaries, and media/archives."""
    _SKIP_EXTS = (".png", ".jpg", ".jpeg", ".webp", ".ogg", ".zip", ".apk", ".exe", ".br", ".gz", ".wasm", ".pck")

    def __init__(self, app: Any, minimum_size: int = 1024) -> None:
        self.app = app
        self.gzip_app = GZipMiddleware(app, minimum_size=minimum_size)

    async def __call__(self, scope: Any, receive: Any, send: Any) -> None:
        if scope.get("type") == "http":
            path = str(scope.get("path", "")).lower()
            if path.startswith("/download/") or path.endswith(self._SKIP_EXTS):
                await self.app(scope, receive, send)
                return
        await self.gzip_app(scope, receive, send)


app.add_middleware(SmartGZipMiddleware, minimum_size=1024)


@app.middleware("http")
async def add_web_coop_coep_headers(request, call_next):
    response = await call_next(request)
    p = request.url.path
    if not p.startswith("/ws"):
        response.headers.setdefault("Cross-Origin-Opener-Policy", "same-origin")
        response.headers.setdefault("Cross-Origin-Embedder-Policy", "require-corp")
        # Allow ETag / 304 conditional browser caching (no-cache WITHOUT no-store!) so returning players don't re-download 9MB PCK!
        if p in ("/", "/index.html", "/index.pck", "/index.js", "/index.wasm", "/index.service.worker.js"):
            response.headers["Cache-Control"] = "no-cache"
    return response


# ==============================================================================
# 3. REQUEST SCHEMAS
# ==============================================================================

class GuestAuthReq(BaseModel):
    device_id: str = Field(min_length=3, max_length=128)
    display_name: str = Field(default="YunaPlayer", min_length=1, max_length=32)


class RegisterReq(BaseModel):
    username: str = Field(min_length=3, max_length=20)
    password: str = Field(min_length=6, max_length=128)
    display_name: str = Field(default="", max_length=24)
    device_id: str = Field(default="", max_length=128)


class LoginReq(BaseModel):
    username: str = Field(min_length=3, max_length=20)
    password: str = Field(min_length=1, max_length=128)
    device_id: str = Field(default="", max_length=128)


class ChangePasswordReq(BaseModel):
    current_password: str = Field(min_length=1, max_length=128)
    new_password: str = Field(min_length=6, max_length=128)


class UpdateProfileReq(BaseModel):
    display_name: str = Field(min_length=1, max_length=20)


class LogoutReq(BaseModel):
    all_devices: bool = False


class LockerUpdateReq(BaseModel):
    category: str = Field(min_length=1, max_length=24)
    item_id: str = Field(min_length=1, max_length=64)


class MatchReportReq(BaseModel):
    mode_id: str = "1v1"
    court_id: str = "indoor_maple"
    score_team_a: int = Field(default=0, ge=0, le=30)
    score_team_b: int = Field(default=0, ge=0, le=30)
    won: bool = True
    smashes: int = Field(default=0, ge=0, le=150)
    drops: int = Field(default=0, ge=0, le=150)
    duration_sec: int = Field(default=60, ge=1, le=7200)
    match_uid: str = Field(default="", max_length=64)
    is_ranked: bool = False
    match_token: str = Field(default="", max_length=2048)
    peak_speed_kmh: int = Field(default=0, ge=0, le=600)


class AchievementUnlockReq(BaseModel):
    achievement_id: str = Field(min_length=1, max_length=64)


class TournamentStateReq(BaseModel):
    state: dict[str, Any] = Field(default_factory=dict)


class TournamentRewardReq(BaseModel):
    round_idx: int = Field(ge=0, le=5)
    won: bool = True
    is_champion: bool = False
    claim_uid: str = Field(default="", max_length=64)
    state: dict[str, Any] | None = None


class AdminCatalogItemReq(BaseModel):
    display_name: str = Field(min_length=1, max_length=64)
    rarity: str = Field(default="starter", max_length=24)
    price_coins: int = Field(default=0, ge=0, le=1_000_000)
    is_default_unlocked: bool = False
    enabled: bool = True
    sort_order: int = 0
    meta: dict[str, Any] = Field(default_factory=dict)


class AdminSectionUpdateReq(BaseModel):
    data: Any


class AdminBanReq(BaseModel):
    banned: bool = True
    reason: str = Field(default="", max_length=160)


class AdminMuteReq(BaseModel):
    muted: bool = True


class AdminCoinsReq(BaseModel):
    delta: int = Field(default=0, ge=-1_000_000, le=1_000_000)
    set_coins: int | None = Field(default=None, ge=0, le=10_000_000)


class AdminResetPwReq(BaseModel):
    new_password: str = Field(min_length=6, max_length=128)


# ==============================================================================
# 4. HEALTH, CATALOG, PORTAL & VERSION ENDPOINTS
# ==============================================================================

@app.get("/health")
def health() -> dict[str, Any]:
    return {
        "status": "ok",
        "service": "badminton-pro-global-online",
        "version": "3.0.0",
        "online_players": len(hub.peers),
        "active_rooms": len(hub.rooms),
        "queue_1v1": len(hub.queues["casual:1v1"]) + len(hub.queues["ranked:1v1"]),
        "queue_2v2": len(hub.queues["casual:2v2"]) + len(hub.queues["ranked:2v2"]),
        "queue_2v2_coop": len(hub.queues["casual:2v2_coop"]),
        "queue_ranked_1v1": len(hub.queues["ranked:1v1"]),
        "queue_ranked_2v2": len(hub.queues["ranked:2v2"]),
        "web_client_ready": (WEB_DIST_DIR / "index.html").exists(),
        "windows_exe_ready": (RELEASES_DIR / "BadmintonPro.exe").exists(),
        "android_apk_ready": _resolve_release_file("BadmintonPro-Android.apk") is not None,
        "auth_enabled": True,
    }


@app.get("/v1/bootstrap")
def get_bootstrap(if_none_match: str = Header(default="")) -> Response:
    payload = _get_bootstrap_payload()
    etag = f'"cfg-v{payload["version"]}"'
    hdrs = {"Cache-Control": "no-cache", "ETag": etag}
    if if_none_match and if_none_match.strip().removeprefix("W/").strip() == etag:
        return Response(status_code=304, headers=hdrs)
    return JSONResponse(payload, headers=hdrs)


@app.get("/v1/catalog")
def get_catalog() -> JSONResponse:
    gd = _load_game_data_from_db()
    return JSONResponse(gd["catalog"], headers={"Cache-Control": "no-cache", "ETag": f'"cfg-v{gd["version"]}"'})


def _fetch_remote_version_json() -> dict[str, Any]:
    if not RELEASES_BASE_URL:
        return {}
    now = time.time()
    if _REMOTE_VERSION_CACHE["data"] is not None and (now - float(_REMOTE_VERSION_CACHE["ts"])) < 60.0:
        return dict(_REMOTE_VERSION_CACHE["data"])
    try:
        import urllib.request
        req = urllib.request.Request(
            f"{RELEASES_BASE_URL}/version.json",
            headers={"User-Agent": "BadmintonPro-Server/1.0", "Cache-Control": "no-cache"},
        )
        with urllib.request.urlopen(req, timeout=4.0) as resp:
            raw = resp.read().decode("utf-8-sig")
            parsed = json.loads(raw)
            if isinstance(parsed, dict) and (parsed.get("version") or parsed.get("android_pck_version")):
                _REMOTE_VERSION_CACHE["ts"] = now
                _REMOTE_VERSION_CACHE["data"] = parsed
                return dict(parsed)
    except Exception:
        pass
    return {}


@app.get("/v1/version")
def get_release_version() -> JSONResponse:
    data: dict[str, Any] = {}
    vf = RELEASES_DIR / "version.json"
    if vf.exists():
        try:
            local_d = json.loads(vf.read_text(encoding="utf-8-sig"))
            if isinstance(local_d, dict):
                data.update(local_d)
        except Exception:
            pass
    # Merge Android OTA metadata from GitHub Releases if local VPS version.json only built Windows PC!
    if not data.get("android_pck_version"):
        remote_d = _fetch_remote_version_json()
        if remote_d:
            if not data:
                data.update(remote_d)
            else:
                for k in ("android_pck_version", "android_pck_url", "android_pck_sha256", "android_pck_size", "android_min_engine"):
                    if k in remote_d and not data.get(k):
                        data[k] = remote_d[k]
    if data.get("version") or data.get("android_pck_version"):
        data["available"] = True
        return JSONResponse(data, headers={"Cache-Control": "no-cache"})
    return JSONResponse({"available": False, "version": ""}, headers={"Cache-Control": "no-cache"})


@app.get("/manifest.webmanifest")
def web_app_manifest() -> JSONResponse:
    return JSONResponse(
        {
            "name": "Badminton Pro — Cầu Lông 3D",
            "short_name": "Badminton Pro",
            "description": "Game cầu lông 3D anime chibi 1v1 / 2v2 / Online đa nền tảng.",
            "start_url": "/",
            "scope": "/",
            "display": "fullscreen",
            "orientation": "landscape",
            "background_color": "#EAF6FF",
            "theme_color": "#7BD3FF",
            "icons": [
                {"src": "/index.144x144.png", "sizes": "144x144", "type": "image/png"},
                {"src": "/index.180x180.png", "sizes": "180x180", "type": "image/png"},
                {"src": "/index.512x512.png", "sizes": "512x512", "type": "image/png", "purpose": "any maskable"},
                {"src": "/portal-assets/logo.png", "sizes": "512x512", "type": "image/png"},
            ],
        },
        media_type="application/manifest+json",
        headers={"Cache-Control": "public, max-age=3600"},
    )


@app.get("/index.service.worker.js")
def nuke_stale_service_worker() -> HTMLResponse:
    js = (
        "self.addEventListener('install',()=>self.skipWaiting());"
        "self.addEventListener('activate',e=>e.waitUntil("
        "caches.keys().then(ks=>Promise.all(ks.map(k=>caches.delete(k))))"
        ".then(()=>self.registration.unregister())"
        ".then(()=>self.clients.matchAll({type:'window'})).then(cs=>cs.forEach(c=>{try{c.navigate(c.url);}catch(_){}}))));"
    )
    return HTMLResponse(content=js, media_type="application/javascript", headers={"Cache-Control": "no-cache"})


PORTAL_ASSET_TYPES: dict[str, str] = {
    "court_hero.jpg": "image/jpeg",
    "logo.svg": "image/svg+xml",
    "logo.png": "image/png",
    "chibi_logo.png": "image/png",
    "chibi_arena_bg.jpg": "image/jpeg",
    "chibi_hero.png": "image/png",
    "chibi_shuttle.png": "image/png",
    "mascot_wave.png": "image/png",
    "mascot_cheer.png": "image/png",
    "mascot_win.png": "image/png",
    "mascot_sleep.png": "image/png",
    "ui_mode_1v1.png": "image/png",
    "ui_mode_2v2.png": "image/png",
    "ui_online_pvp.png": "image/png",
    "ui_tournament.png": "image/png",
    "hero_yuna.jpg": "image/jpeg",
    "hero_mei.jpg": "image/jpeg",
    "hero_kai.jpg": "image/jpeg",
    "hero_yuki.jpg": "image/jpeg",
    "hero_raiden.jpg": "image/jpeg",
    "hero_hana.jpg": "image/jpeg",
}


@app.get("/portal-assets/{filename}")
def portal_asset(filename: str):
    media_type = PORTAL_ASSET_TYPES.get(filename)
    if not media_type:
        raise HTTPException(status_code=404, detail="Asset not found")
    target = PORTAL_STATIC_DIR / filename
    if not target.exists():
        raise HTTPException(status_code=404, detail="Asset not found")
    return FileResponse(path=str(target), media_type=media_type, headers={"Cache-Control": "public, max-age=86400"})


def _resolve_release_file(filename: str) -> Optional[Path]:
    p = RELEASES_DIR / filename
    if p.is_file():
        return p
    if filename == "BadmintonPro-Android.apk":
        alt = _REPO_ROOT / "dist" / "android" / "BadmintonMobile.apk"
        if alt.is_file():
            return alt
    elif filename == "BadmintonPro-Android.pck":
        alt_pck = _REPO_ROOT / "dist" / "android" / "BadmintonPro-Android.pck"
        if alt_pck.is_file():
            return alt_pck
    return None


@app.get("/download", response_class=HTMLResponse)
def download_portal() -> HTMLResponse:
    def _mb(name: str, fallback: str) -> str:
        p = _resolve_release_file(name)
        return f"{p.stat().st_size / 1048576:.1f}&nbsp;MB" if p is not None else fallback

    ver_tag = ""
    vf = RELEASES_DIR / "version.json"
    if vf.exists():
        try:
            ver_tag = str(json.loads(vf.read_text(encoding="utf-8-sig")).get("version", "")).strip()
        except Exception:
            ver_tag = ""
    vq = f"?v={ver_tag}" if ver_tag else ""

    has_exe = _resolve_release_file("BadmintonPro.exe") is not None or bool(RELEASES_BASE_URL)
    has_apk = _resolve_release_file("BadmintonPro-Android.apk") is not None or bool(RELEASES_BASE_URL)
    has_hero = (PORTAL_STATIC_DIR / "court_hero.jpg").exists()

    exe_sz = _mb("BadmintonPro.exe", "108&nbsp;MB")
    apk_sz = _mb("BadmintonPro-Android.apk", "39.3&nbsp;MB")

    if has_exe:
        win_href, win_label, win_sub = f"/download/BadmintonPro.exe{vq}", "Tải cho Windows", f"Windows PC (.EXE) · {exe_sz}"
    else:
        win_href, win_label, win_sub = "", "", ""

    if win_href:
        win_cta = (
            f'<a class="btn btn-primary btn-win" id="cta-win" href="{win_href}">'
            '<span class="btn-icon" aria-hidden="true">'
            '<svg width="20" height="20" viewBox="0 0 24 24" fill="none" stroke="currentColor" stroke-width="2.6" stroke-linecap="round" stroke-linejoin="round">'
            '<path d="M12 3v12"/><path d="m7 10 5 5 5-5"/><path d="M5 21h14"/>'
            '</svg></span>'
            f'<span class="btn-text"><span class="btn-title">{win_label}</span>'
            f'<span class="btn-meta">{win_sub}</span></span></a>'
        )
        foot_win_link = f'<a href="{win_href}">Tải Windows</a>'
    else:
        win_cta = ""
        foot_win_link = ""

    if has_apk:
        apk_href = f"/download/BadmintonPro-Android.apk{vq}"
        apk_btn_class = "btn-secondary btn-android" if win_href else "btn-primary btn-android"
        android_cta = (
            f'<a class="btn {apk_btn_class}" id="cta-android" href="{apk_href}" download="BadmintonPro-Android.apk">'
            '<span class="btn-icon" aria-hidden="true">'
            '<svg width="20" height="20" viewBox="0 0 24 24" fill="currentColor">'
            '<path d="M17.6 9.48l1.84-3.18c.16-.31.04-.69-.26-.85a.637.637 0 0 0-.83.22l-1.88 3.24a11.46 11.46 0 0 0-8.94 0L5.65 5.67a.643.643 0 0 0-.87-.2c-.28.18-.37.54-.22.83L6.4 9.48A10.78 10.78 0 0 0 1 18h22a10.78 10.78 0 0 0-5.4-8.52zM7 15.25a1.25 1.25 0 1 1 0-2.5 1.25 1.25 0 0 1 0 2.5zm10 0a1.25 1.25 0 1 1 0-2.5 1.25 1.25 0 0 1 0 2.5z"/>'
            '</svg></span>'
            f'<span class="btn-text"><span class="btn-title">Tải cho Android</span>'
            f'<span class="btn-meta">File cài .APK · {apk_sz}</span></span></a>'
        )
        foot_android_link = f'<a href="{apk_href}" download="BadmintonPro-Android.apk">Tải Android (.APK)</a>'
    else:
        android_cta = ""
        foot_android_link = ""

    web_btn_class = "btn-secondary btn-web" if (win_href or has_apk) else "btn-primary btn-web"

    hero_media = (
        f'<img class="stage-live-img" src="/portal-assets/court_hero.jpg{vq}" alt="Trận đấu cầu lông 3D Badminton Pro" width="1280" height="720" loading="lazy" decoding="async" />'
        if has_hero
        else '<div class="stage-fallback" aria-hidden="true"></div>'
    )

    tpl_path = PORTAL_STATIC_DIR / "download.html"
    if not tpl_path.exists():
        return HTMLResponse(content="<h1>Badminton Pro</h1><p><a href='/'>Play Web</a></p>")
    html = tpl_path.read_text(encoding="utf-8")
    replacements = {
        "__VER_Q__": vq,
        "__WIN_CTA__": win_cta,
        "__ANDROID_CTA__": android_cta,
        "__WEB_BTN_CLASS__": web_btn_class,
        "__FOOT_WIN_LINK__": foot_win_link,
        "__FOOT_ANDROID_LINK__": foot_android_link,
        "__HERO_MEDIA__": hero_media,
    }
    for k, v in replacements.items():
        html = html.replace(k, v)
    return HTMLResponse(content=html, headers={"Cache-Control": "no-cache"})


@app.api_route("/download/{filename}", methods=["GET", "HEAD"])
def download_release_file(filename: str):
    if filename not in ALLOWED_DOWNLOADS:
        raise HTTPException(status_code=404, detail="File not found")
    target = _resolve_release_file(filename)
    if target is not None:
        if filename.endswith(".exe") or filename.endswith(".pck"):
            media = "application/octet-stream"
        elif filename.endswith(".apk"):
            media = "application/vnd.android.package-archive"
        else:
            media = "application/zip"
        return FileResponse(path=str(target), filename=filename, media_type=media, headers={"Cache-Control": "no-cache"})
    if RELEASES_BASE_URL:
        return RedirectResponse(url=f"{RELEASES_BASE_URL}/{filename}", status_code=302)
    raise HTTPException(status_code=404, detail="Release not built yet")


@app.get("/v1/online/rooms")
def get_public_rooms() -> dict[str, Any]:
    return {"online_players": len(hub.peers), "rooms": hub.list_public_rooms()}


# ==============================================================================
# 5. ACCOUNT AUTHENTICATION & USER PROFILE ENDPOINTS (/v1/auth/*)
# ==============================================================================

@app.post("/v1/auth/register")
def auth_register(req: RegisterReq) -> dict[str, Any]:
    uname = req.username.strip()
    if not USERNAME_RE.match(uname):
        raise HTTPException(status_code=400, detail="Tên đăng nhập gồm 3-20 ký tự (chữ cái, số hoặc _)")
    if len(req.password) < 6:
        raise HTTPException(status_code=400, detail="Mật khẩu phải có ít nhất 6 ký tự")
    clean_display = (req.display_name.strip() or uname)[:20]
    dev_id = req.device_id.strip()[:128]
    now = datetime.now(timezone.utc).isoformat()
    acc_id = f"acc_{secrets.token_hex(12)}"
    pw_hash, salt_hex = _hash_password(req.password)
    role = "admin" if (ADMIN_USERNAME and uname.lower() == ADMIN_USERNAME) else "player"

    with _DB_LOCK, _db_conn() as conn:
        exists = conn.execute("SELECT 1 FROM accounts WHERE username = ?", (uname,)).fetchone()
        if exists:
            raise HTTPException(status_code=409, detail="Tên đăng nhập đã tồn tại, hãy chọn tên khác")

        conn.execute(
            """
            INSERT INTO accounts (id, username, password_hash, salt, display_name, role, last_device_id, created_at, last_login_at)
            VALUES (?, ?, ?, ?, ?, ?, ?, ?, ?)
            """,
            (acc_id, uname, pw_hash, salt_hex, clean_display, role, dev_id, now, now),
        )

        # Seamless Guest-to-Account upgrade: if current device has an unbound guest row, bind it so player keeps all progress!
        gd = _load_game_data_from_db()
        econ = gd["economy"]
        acc_start_coins = int(econ.get("account_start_coins", 1500))
        def_unlocked_json = json.dumps(gd["default_unlocked"])
        def_outfit = str(econ.get("default_outfit_id", "blaze_red"))
        def_racket = str(econ.get("default_racket_id", "solar_flame"))
        def_court = str(econ.get("default_court_id", "christmas_concert"))
        player_key = f"acc:{acc_id}"
        if dev_id:
            guest_row = conn.execute(
                "SELECT device_id FROM players WHERE device_id = ? AND (account_id IS NULL OR account_id = '')",
                (dev_id,),
            ).fetchone()
            if guest_row:
                player_key = str(guest_row["device_id"])
                conn.execute(
                    "UPDATE players SET account_id = ?, display_name = ?, coins = MAX(coins, ?), updated_at = ? WHERE device_id = ?",
                    (acc_id, clean_display, acc_start_coins, now, player_key),
                )
            else:
                conn.execute(
                    "INSERT INTO players (device_id, account_id, display_name, coins, outfit_id, racket_id, court_id, unlocked_json, updated_at) VALUES (?, ?, ?, ?, ?, ?, ?, ?, ?)",
                    (player_key, acc_id, clean_display, acc_start_coins, def_outfit, def_racket, def_court, def_unlocked_json, now),
                )
        else:
            conn.execute(
                "INSERT INTO players (device_id, account_id, display_name, coins, outfit_id, racket_id, court_id, unlocked_json, updated_at) VALUES (?, ?, ?, ?, ?, ?, ?, ?, ?)",
                (player_key, acc_id, clean_display, acc_start_coins, def_outfit, def_racket, def_court, def_unlocked_json, now),
            )
        conn.commit()
        acc_row = conn.execute("SELECT * FROM accounts WHERE id = ?", (acc_id,)).fetchone()
        p_row = conn.execute("SELECT * FROM players WHERE device_id = ?", (player_key,)).fetchone()

    tok = _issue_token(player_key, account_id=acc_id, username=uname, role=role, is_guest=False, token_version=1)
    return {
        "access_token": tok,
        "token_type": "bearer",
        "account": _acc_row_to_dict(acc_row),
        "profile": _db_row_to_profile(p_row, acc_row),
    }


@app.post("/v1/auth/login")
def auth_login(req: LoginReq) -> dict[str, Any]:
    uname = req.username.strip()
    now = datetime.now(timezone.utc).isoformat()
    dev_id = req.device_id.strip()[:128]

    with _DB_LOCK, _db_conn() as conn:
        acc_row = conn.execute("SELECT * FROM accounts WHERE username = ?", (uname,)).fetchone()
        if not acc_row or not _verify_password(req.password, acc_row["password_hash"], acc_row["salt"]):
            raise HTTPException(status_code=401, detail="Sai tên đăng nhập hoặc mật khẩu")
        if bool(acc_row["is_banned"]):
            reason = acc_row["ban_reason"] or "Vi phạm quy định cộng đồng"
            raise HTTPException(status_code=403, detail=f"Tài khoản đã bị khóa: {reason}")

        acc_id = str(acc_row["id"])
        conn.execute("UPDATE accounts SET last_login_at = ?, last_device_id = ? WHERE id = ?", (now, dev_id or acc_row["last_device_id"], acc_id))
        p_row = conn.execute("SELECT * FROM players WHERE account_id = ?", (acc_id,)).fetchone()
        if not p_row:
            gd = _load_game_data_from_db()
            econ = gd["economy"]
            player_key = f"acc:{acc_id}"
            conn.execute(
                """
                INSERT OR IGNORE INTO players
                (device_id, account_id, display_name, coins, outfit_id, racket_id, court_id, unlocked_json, updated_at)
                VALUES (?, ?, ?, ?, ?, ?, ?, ?, ?)
                """,
                (
                    player_key,
                    acc_id,
                    acc_row["display_name"],
                    int(econ.get("account_start_coins", 1500)),
                    str(econ.get("default_outfit_id", "blaze_red")),
                    str(econ.get("default_racket_id", "solar_flame")),
                    str(econ.get("default_court_id", "christmas_concert")),
                    json.dumps(gd["default_unlocked"]),
                    now,
                ),
            )
            p_row = conn.execute("SELECT * FROM players WHERE device_id = ?", (player_key,)).fetchone()
        conn.commit()
        acc_row = conn.execute("SELECT * FROM accounts WHERE id = ?", (acc_id,)).fetchone()

    player_key = str(p_row["device_id"])
    tok = _issue_token(
        player_key,
        account_id=str(acc_row["id"]),
        username=str(acc_row["username"]),
        role=str(acc_row["role"]),
        is_guest=False,
        token_version=int(acc_row["token_version"]),
    )
    return {
        "access_token": tok,
        "token_type": "bearer",
        "account": _acc_row_to_dict(acc_row),
        "profile": _db_row_to_profile(p_row, acc_row),
    }


@app.get("/v1/auth/me")
def auth_me(authorization: str = Header(default="")) -> dict[str, Any]:
    player_key, acc_row, _payload = _resolve_auth_context(authorization)
    with _DB_LOCK, _db_conn() as conn:
        p_row = conn.execute("SELECT * FROM players WHERE device_id = ?", (player_key,)).fetchone()
        if not p_row:
            raise HTTPException(status_code=404, detail="Không tìm thấy hồ sơ người chơi")
    return {
        "account": _acc_row_to_dict(acc_row) if acc_row else None,
        "profile": _db_row_to_profile(p_row, acc_row),
    }


@app.post("/v1/auth/logout")
def auth_logout(req: LogoutReq = LogoutReq(), authorization: str = Header(default="")) -> dict[str, Any]:
    _player_key, acc_row, _payload = _resolve_auth_context(authorization)
    if acc_row and req.all_devices:
        with _DB_LOCK, _db_conn() as conn:
            conn.execute("UPDATE accounts SET token_version = token_version + 1 WHERE id = ?", (acc_row["id"],))
            conn.commit()
    return {"ok": True}


@app.post("/v1/auth/change-password")
def auth_change_password(req: ChangePasswordReq, authorization: str = Header(default="")) -> dict[str, Any]:
    player_key, acc_row, _payload = _resolve_auth_context(authorization)
    if acc_row is None:
        raise HTTPException(status_code=400, detail="Chỉ tài khoản đã đăng ký mới có thể đổi mật khẩu")
    if not _verify_password(req.current_password, acc_row["password_hash"], acc_row["salt"]):
        raise HTTPException(status_code=401, detail="Mật khẩu hiện tại không đúng")
    new_hash, new_salt = _hash_password(req.new_password)
    new_tv = int(acc_row["token_version"]) + 1
    with _DB_LOCK, _db_conn() as conn:
        conn.execute(
            "UPDATE accounts SET password_hash = ?, salt = ?, token_version = ? WHERE id = ?",
            (new_hash, new_salt, new_tv, acc_row["id"]),
        )
        conn.commit()
    fresh_tok = _issue_token(
        player_key,
        account_id=str(acc_row["id"]),
        username=str(acc_row["username"]),
        role=str(acc_row["role"]),
        is_guest=False,
        token_version=new_tv,
    )
    return {"ok": True, "access_token": fresh_tok, "token_type": "bearer"}


@app.post("/v1/auth/profile")
def auth_update_profile(req: UpdateProfileReq, authorization: str = Header(default="")) -> dict[str, Any]:
    player_key, acc_row, _payload = _resolve_auth_context(authorization)
    clean_name = req.display_name.strip()[:20]
    if not clean_name:
        raise HTTPException(status_code=400, detail="Tên hiển thị không được trống")
    now = datetime.now(timezone.utc).isoformat()
    with _DB_LOCK, _db_conn() as conn:
        conn.execute("UPDATE players SET display_name = ?, updated_at = ? WHERE device_id = ?", (clean_name, now, player_key))
        if acc_row is not None:
            conn.execute("UPDATE accounts SET display_name = ? WHERE id = ?", (clean_name, acc_row["id"]))
        conn.commit()
        p_row = conn.execute("SELECT * FROM players WHERE device_id = ?", (player_key,)).fetchone()
        acc_new = conn.execute("SELECT * FROM accounts WHERE id = ?", (acc_row["id"],)).fetchone() if acc_row else None
    return {"profile": _db_row_to_profile(p_row, acc_new)}


@app.post("/v1/auth/guest")
def auth_guest(req: GuestAuthReq) -> dict[str, Any]:
    now = datetime.now(timezone.utc).isoformat()
    clean_name = req.display_name.strip()[:20] or "Khách"
    with _DB_LOCK, _db_conn() as conn:
        guest_key = req.device_id
        row = conn.execute("SELECT * FROM players WHERE device_id = ?", (guest_key,)).fetchone()
        # NEVER leak or hand out a guest token for a device_id already bound to a registered account!
        if row and row["account_id"]:
            guest_key = f"guest:{req.device_id}"
            row = conn.execute("SELECT * FROM players WHERE device_id = ?", (guest_key,)).fetchone()
        if not row:
            gd = _load_game_data_from_db()
            econ = gd["economy"]
            conn.execute(
                "INSERT INTO players (device_id, display_name, coins, outfit_id, racket_id, court_id, unlocked_json, updated_at) VALUES (?, ?, ?, ?, ?, ?, ?, ?)",
                (
                    guest_key,
                    clean_name,
                    int(econ.get("guest_start_coins", 200)),
                    str(econ.get("default_outfit_id", "blaze_red")),
                    str(econ.get("default_racket_id", "solar_flame")),
                    str(econ.get("default_court_id", "christmas_concert")),
                    json.dumps(gd["default_unlocked"]),
                    now,
                ),
            )
            conn.commit()
            row = conn.execute("SELECT * FROM players WHERE device_id = ?", (guest_key,)).fetchone()
        elif not row["account_id"] and clean_name != row["display_name"] and (clean_name not in ("YunaPlayer", "Khách") or row["display_name"] == ""):
            conn.execute(
                "UPDATE players SET display_name = ?, updated_at = ? WHERE device_id = ?",
                (clean_name, now, guest_key),
            )
            conn.commit()
            row = conn.execute("SELECT * FROM players WHERE device_id = ?", (guest_key,)).fetchone()
    tok = _issue_token(guest_key, is_guest=True)
    return {"access_token": tok, "token_type": "bearer", "profile": _db_row_to_profile(row)}


# ==============================================================================
# 6. LOCKER ECONOMY, LEADERBOARD & ANTI-SPAM MATCH REPORTS
# ==============================================================================

@app.post("/v1/locker/purchase")
def locker_purchase(req: LockerUpdateReq, authorization: str = Header(default="")) -> dict[str, Any]:
    player_key, acc_row, _payload = _resolve_auth_context(authorization)
    col_map = {"outfits": "outfit_id", "rackets": "racket_id", "courts": "court_id"}
    col = col_map.get(req.category)
    if not col:
        raise HTTPException(status_code=400, detail="Danh mục vật phẩm không hợp lệ")
    cat_prices = _load_game_data_from_db()["prices"].get(req.category, {})
    if req.item_id not in cat_prices:
        raise HTTPException(status_code=404, detail="Không tìm thấy vật phẩm")
    price = int(cat_prices[req.item_id])
    now = datetime.now(timezone.utc).isoformat()

    with _DB_LOCK, _db_conn() as conn:
        row = conn.execute("SELECT * FROM players WHERE device_id = ?", (player_key,)).fetchone()
        if not row:
            raise HTTPException(status_code=404, detail="Không tìm thấy người chơi")
        unlocked = _parse_unlocked(row["unlocked_json"])
        coins = int(row["coins"])
        if req.item_id not in unlocked[req.category]:
            if coins < price:
                raise HTTPException(status_code=400, detail="Không đủ Xu để mở khóa vật phẩm này")
            coins -= price
            unlocked[req.category].append(req.item_id)
        conn.execute(
            f"UPDATE players SET coins = ?, unlocked_json = ?, {col} = ?, updated_at = ? WHERE device_id = ?",
            (coins, json.dumps(unlocked), req.item_id[:48], now, player_key),
        )
        conn.commit()
        row = conn.execute("SELECT * FROM players WHERE device_id = ?", (player_key,)).fetchone()
    return _db_row_to_profile(row, acc_row)


@app.post("/v1/locker/equip")
def locker_equip(req: LockerUpdateReq, authorization: str = Header(default="")) -> dict[str, Any]:
    player_key, acc_row, _payload = _resolve_auth_context(authorization)
    col_map = {"outfits": "outfit_id", "rackets": "racket_id", "courts": "court_id"}
    col = col_map.get(req.category)
    if not col:
        raise HTTPException(status_code=400, detail="Danh mục vật phẩm không hợp lệ")
    if req.item_id not in _load_game_data_from_db()["prices"].get(req.category, {}):
        raise HTTPException(status_code=404, detail="Không tìm thấy vật phẩm")
    now = datetime.now(timezone.utc).isoformat()

    with _DB_LOCK, _db_conn() as conn:
        row = conn.execute("SELECT * FROM players WHERE device_id = ?", (player_key,)).fetchone()
        if not row:
            raise HTTPException(status_code=404, detail="Không tìm thấy người chơi")
        unlocked = _parse_unlocked(row["unlocked_json"])
        if req.item_id not in unlocked[req.category]:
            raise HTTPException(status_code=403, detail="Bạn chưa sở hữu vật phẩm này")
        conn.execute(f"UPDATE players SET {col} = ?, updated_at = ? WHERE device_id = ?", (req.item_id[:48], now, player_key))
        conn.commit()
        row = conn.execute("SELECT * FROM players WHERE device_id = ?", (player_key,)).fetchone()
    return _db_row_to_profile(row, acc_row)


@app.get("/v1/leaderboard")
def leaderboard(mode_id: str = Query(default="1v1"), limit: int = Query(default=20, ge=1, le=100)) -> dict[str, Any]:
    col = "mmr_2v2" if mode_id == "2v2" else "mmr_1v1"
    with _db_conn() as conn:
        rows = conn.execute(
            f"""
            SELECT p.display_name, p.level, p.{col} AS mmr, p.wins, p.losses,
                   a.username AS username
            FROM players p
            INNER JOIN accounts a ON a.id = p.account_id
            WHERE a.is_banned = 0
            ORDER BY p.{col} DESC
            LIMIT ?
            """,
            (limit,),
        ).fetchall()
    return {"mode_id": mode_id, "entries": [dict(r) for r in rows]}


@app.post("/v1/matches/report")
def report_match(
    req: MatchReportReq,
    authorization: str = Header(default=""),
) -> dict[str, Any]:
    player_key, acc_row, _payload = _resolve_auth_context(authorization)
    econ = _load_game_data_from_db()["economy"]
    eff_ranked = bool(req.is_ranked) and acc_row is not None and req.mode_id in ("1v1", "2v2")
    if eff_ranked:
        coins_gain = int(econ.get("ranked_win_coins", 100) if req.won else econ.get("ranked_loss_coins", 35))
        xp_gain = int(econ.get("ranked_win_xp", 120) if req.won else econ.get("ranked_loss_xp", 45))
    else:
        coins_gain = int(econ.get("casual_win_coins", 75) if req.won else econ.get("casual_loss_coins", 25))
        xp_gain = int(econ.get("casual_win_xp", 95) if req.won else econ.get("casual_loss_xp", 35))
    xp_per_level = max(50, int(econ.get("xp_per_level", 200)))
    mmr_delta = (25 if req.won else -15) if eff_ranked else 0
    if eff_ranked and req.match_token:
        mt = _verify_match_token(req.match_token)
        if mt and str(mt.get("m", "")) == req.mode_id:
            parts_meta = mt.get("p", [])
            my_acc_id = str(acc_row["id"])
            my_entry = next((x for x in parts_meta if str(x.get("acc", "")) == my_acc_id), None)
            if my_entry is not None:
                my_t = int(my_entry.get("team", 0))
                opp_mmrs = [int(x.get("mmr", 1000)) for x in parts_meta if int(x.get("team", -1)) != my_t]
                if opp_mmrs:
                    avg_opp = int(round(sum(opp_mmrs) / len(opp_mmrs)))
                    mmr_delta = _compute_elo_delta(int(my_entry.get("mmr", 1000)), avg_opp, req.won)
    col = "mmr_2v2" if req.mode_id in ("2v2", "2v2_coop") else "mmr_1v1"
    now_iso = datetime.now(timezone.utc).isoformat()
    now_ts = time.time()
    match_uid = req.match_uid.strip()[:64]

    with _DB_LOCK, _db_conn() as conn:
        row = conn.execute("SELECT * FROM players WHERE device_id = ?", (player_key,)).fetchone()
        if not row:
            raise HTTPException(status_code=404, detail="Không tìm thấy hồ sơ người chơi")

        # Idempotency check if match_uid was provided
        if match_uid:
            dup = conn.execute("SELECT 1 FROM match_reports WHERE match_uid = ?", (match_uid,)).fetchone()
            if dup:
                return _db_row_to_profile(row, acc_row)

        # Rate-limit match reports to block automated MMR/coin farming
        last_ts = float(row["last_match_report_at"] or 0.0)
        if MATCH_REPORT_COOLDOWN_SEC > 0 and (now_ts - last_ts) < MATCH_REPORT_COOLDOWN_SEC:
            raise HTTPException(status_code=429, detail="Gửi kết quả trận đấu quá nhanh, vui lòng thử lại sau")

        conn.execute(
            f"""
            UPDATE players
            SET coins = coins + ?, xp = xp + ?, level = 1 + ((xp + ?) / ?),
                {col} = MAX(0, {col} + ?), matches_played = matches_played + 1,
                wins = wins + ?, losses = losses + ?, smashes = smashes + ?, drops = drops + ?,
                peak_speed_kmh = MAX(COALESCE(peak_speed_kmh, 0), ?),
                last_match_report_at = ?, updated_at = ?
            WHERE device_id = ?
            """,
            (
                coins_gain,
                xp_gain,
                xp_gain,
                xp_per_level,
                mmr_delta,
                1 if req.won else 0,
                0 if req.won else 1,
                req.smashes,
                req.drops,
                int(req.peak_speed_kmh),
                now_ts,
                now_iso,
                player_key,
            ),
        )
        uid_key = match_uid or f"auto_{secrets.token_hex(8)}"
        conn.execute(
            """
            INSERT OR IGNORE INTO match_reports (match_uid, player_key, mode_id, court_id, score_a, score_b, won, mmr_delta, reported_at)
            VALUES (?, ?, ?, ?, ?, ?, ?, ?, ?)
            """,
            (uid_key, player_key, req.mode_id, req.court_id, req.score_team_a, req.score_team_b, 1 if req.won else 0, mmr_delta, now_iso),
        )
        conn.commit()
        row = conn.execute("SELECT * FROM players WHERE device_id = ?", (player_key,)).fetchone()
    prof = _db_row_to_profile(row, acc_row)
    cur_mmr = int(prof["mmr_2v2"] if req.mode_id == "2v2" else prof["mmr"])
    prof["mmr_delta"] = mmr_delta
    prof["is_ranked"] = eff_ranked
    prof["rank_tier"] = _get_rank_tier(cur_mmr) if acc_row is not None else None
    return prof


@app.get("/v1/matches/history")
def match_history(limit: int = Query(default=20, ge=1, le=50), authorization: str = Header(default="")) -> dict[str, Any]:
    player_key, _acc_row, _payload = _resolve_auth_context(authorization)
    with _db_conn() as conn:
        rows = conn.execute(
            """
            SELECT match_uid, mode_id, court_id, score_a, score_b, won, mmr_delta, reported_at
            FROM match_reports
            WHERE player_key = ?
            ORDER BY reported_at DESC
            LIMIT ?
            """,
            (player_key, limit),
        ).fetchall()
    return {"matches": [dict(r) for r in rows]}


@app.post("/v1/achievements/unlock")
def unlock_achievement(req: AchievementUnlockReq, authorization: str = Header(default="")) -> dict[str, Any]:
    player_key, acc_row, _payload = _resolve_auth_context(authorization)
    ach_id = req.achievement_id.strip()
    ach_def = _load_game_data_from_db()["achievement_map"].get(ach_id)
    if not ach_def:
        raise HTTPException(status_code=404, detail="Không tìm thấy thành tựu")
    now = datetime.now(timezone.utc).isoformat()
    newly_unlocked = False
    reward_coins = 0

    with _DB_LOCK, _db_conn() as conn:
        row = conn.execute("SELECT * FROM players WHERE device_id = ?", (player_key,)).fetchone()
        if not row:
            raise HTTPException(status_code=404, detail="Không tìm thấy hồ sơ người chơi")
        achs = _parse_achievements(row["achievements_json"])
        if not achs.get(ach_id):
            achs[ach_id] = True
            newly_unlocked = True
            reward_coins = int(ach_def.get("reward_coins", 100))
            conn.execute(
                "UPDATE players SET achievements_json = ?, coins = coins + ?, updated_at = ? WHERE device_id = ?",
                (json.dumps(achs), reward_coins, now, player_key),
            )
            conn.commit()
            row = conn.execute("SELECT * FROM players WHERE device_id = ?", (player_key,)).fetchone()
    return {
        "newly_unlocked": newly_unlocked,
        "reward_coins": reward_coins,
        "achievement": ach_def,
        "profile": _db_row_to_profile(row, acc_row),
    }


@app.get("/v1/tournament/state")
def get_tournament_state(authorization: str = Header(default="")) -> dict[str, Any]:
    player_key, _acc_row, _payload = _resolve_auth_context(authorization)
    with _db_conn() as conn:
        row = conn.execute("SELECT state_json, updated_at FROM tournament_runs WHERE player_key = ?", (player_key,)).fetchone()
    if not row:
        return {"has_state": False, "state": {}}
    try:
        st = json.loads(row["state_json"])
    except Exception:
        st = {}
    return {"has_state": bool(st), "state": st, "updated_at": row["updated_at"]}


@app.put("/v1/tournament/state")
def save_tournament_state(req: TournamentStateReq, authorization: str = Header(default="")) -> dict[str, Any]:
    player_key, _acc_row, _payload = _resolve_auth_context(authorization)
    now = datetime.now(timezone.utc).isoformat()
    raw = json.dumps(req.state, ensure_ascii=False)
    if len(raw) > 65536:
        raise HTTPException(status_code=400, detail="Trạng thái giải đấu vượt quá giới hạn")
    with _DB_LOCK, _db_conn() as conn:
        conn.execute(
            "INSERT OR REPLACE INTO tournament_runs (player_key, state_json, updated_at) VALUES (?, ?, ?)",
            (player_key, raw, now),
        )
        conn.commit()
    return {"ok": True}


@app.post("/v1/tournament/reward")
def claim_tournament_reward(req: TournamentRewardReq, authorization: str = Header(default="")) -> dict[str, Any]:
    player_key, acc_row, _payload = _resolve_auth_context(authorization)
    gd = _load_game_data_from_db()
    tcfg = gd["tournament"]
    econ = gd["economy"]
    xp_per_level = max(50, int(econ.get("xp_per_level", 200)))
    r_idx = max(0, min(2, int(req.round_idx)))
    if not req.won:
        coins_bonus = int(tcfg.get("elim_base_coins", 40)) + r_idx * int(tcfg.get("elim_per_round_coins", 35))
        xp_bonus = int(tcfg.get("elim_base_xp", 50)) + r_idx * int(tcfg.get("elim_per_round_xp", 40))
    elif req.is_champion or r_idx >= 2:
        coins_bonus = int(tcfg.get("champion_coins", 350))
        xp_bonus = int(tcfg.get("champion_xp", 400))
    else:
        next_r = r_idx + 1
        coins_bonus = int(tcfg.get("advance_base_coins", 60)) + next_r * int(tcfg.get("advance_per_round_coins", 40))
        xp_bonus = int(tcfg.get("advance_base_xp", 80)) + next_r * int(tcfg.get("advance_per_round_xp", 45))

    claim_uid = req.claim_uid.strip()[:64] or f"tc_{secrets.token_hex(8)}"
    now = datetime.now(timezone.utc).isoformat()
    trophy_inc = 1 if (req.won and req.is_champion) else 0

    with _DB_LOCK, _db_conn() as conn:
        row = conn.execute("SELECT * FROM players WHERE device_id = ?", (player_key,)).fetchone()
        if not row:
            raise HTTPException(status_code=404, detail="Không tìm thấy hồ sơ người chơi")
        dup = conn.execute("SELECT coins_bonus, xp_bonus FROM tournament_claims WHERE claim_uid = ?", (claim_uid,)).fetchone()
        if dup:
            return {
                "already_claimed": True,
                "coins_bonus": int(dup["coins_bonus"]),
                "xp_bonus": int(dup["xp_bonus"]),
                "profile": _db_row_to_profile(row, acc_row),
            }
        conn.execute(
            """
            UPDATE players
            SET coins = coins + ?, xp = xp + ?, level = 1 + ((xp + ?) / ?),
                trophies = COALESCE(trophies, 0) + ?, updated_at = ?
            WHERE device_id = ?
            """,
            (coins_bonus, xp_bonus, xp_bonus, xp_per_level, trophy_inc, now, player_key),
        )
        conn.execute(
            """
            INSERT INTO tournament_claims (claim_uid, player_key, round_idx, coins_bonus, xp_bonus, is_champion, claimed_at)
            VALUES (?, ?, ?, ?, ?, ?, ?)
            """,
            (claim_uid, player_key, r_idx, coins_bonus, xp_bonus, trophy_inc, now),
        )
        if req.state is not None:
            raw_st = json.dumps(req.state, ensure_ascii=False)
            if len(raw_st) <= 65536:
                conn.execute(
                    "INSERT OR REPLACE INTO tournament_runs (player_key, state_json, updated_at) VALUES (?, ?, ?)",
                    (player_key, raw_st, now),
                )
        conn.commit()
        row = conn.execute("SELECT * FROM players WHERE device_id = ?", (player_key,)).fetchone()

    return {
        "already_claimed": False,
        "coins_bonus": coins_bonus,
        "xp_bonus": xp_bonus,
        "profile": _db_row_to_profile(row, acc_row),
    }


# ==============================================================================
# 7. ADMIN USER & LIVE DATABASE CONFIG ENDPOINTS (/v1/admin/*)
# ==============================================================================

@app.get("/v1/admin/config")
def admin_get_config(
    authorization: str = Header(default=""),
    x_admin_key: str = Header(default=""),
) -> dict[str, Any]:
    _require_admin(authorization, x_admin_key)
    gd = _load_game_data_from_db()
    return {
        "version": gd["version"],
        "catalog": gd["catalog_all"],
        "hero_skills": gd["hero_skills"],
        "quick_emotes": gd["quick_emotes"],
        "rank_tiers": gd["rank_tiers"],
        "achievement_defs": gd["achievement_defs"],
        "economy": gd["economy"],
        "tournament": gd["tournament"],
        "physics": gd["physics"],
    }


@app.put("/v1/admin/config/catalog/{category}/{item_id}")
def admin_upsert_catalog_item(
    category: str,
    item_id: str,
    req: AdminCatalogItemReq,
    authorization: str = Header(default=""),
    x_admin_key: str = Header(default=""),
) -> dict[str, Any]:
    _require_admin(authorization, x_admin_key)
    if category not in ("outfits", "rackets", "courts", "modes"):
        raise HTTPException(status_code=400, detail="Danh mục không hợp lệ")
    clean_id = item_id.strip()[:48]
    with _DB_LOCK, _db_conn() as conn:
        existing = conn.execute(
            "SELECT sort_order, meta_json FROM catalog_items WHERE category = ? AND id = ?",
            (category, clean_id),
        ).fetchone()
        meta = json.loads(existing["meta_json"]) if existing else {}
        if req.meta:
            meta.update(req.meta)
        sort_ord = req.sort_order if (existing is None or req.sort_order != 0) else int(existing["sort_order"])
        conn.execute(
            """
            INSERT OR REPLACE INTO catalog_items
            (category, id, sort_order, display_name, rarity, price_coins, is_default_unlocked, enabled, meta_json)
            VALUES (?, ?, ?, ?, ?, ?, ?, ?, ?)
            """,
            (
                category,
                clean_id,
                sort_ord,
                req.display_name.strip(),
                req.rarity.strip(),
                int(req.price_coins),
                1 if req.is_default_unlocked else 0,
                1 if req.enabled else 0,
                json.dumps(meta, ensure_ascii=False),
            ),
        )
        ver = _bump_config_version(conn)
        conn.commit()
    _invalidate_game_data_cache()
    return {"ok": True, "version": ver, "category": category, "id": clean_id}


@app.delete("/v1/admin/config/catalog/{category}/{item_id}")
def admin_delete_catalog_item(
    category: str,
    item_id: str,
    authorization: str = Header(default=""),
    x_admin_key: str = Header(default=""),
) -> dict[str, Any]:
    _require_admin(authorization, x_admin_key)
    if category not in ("outfits", "rackets", "courts", "modes"):
        raise HTTPException(status_code=400, detail="Danh mục không hợp lệ")
    with _DB_LOCK, _db_conn() as conn:
        conn.execute("DELETE FROM catalog_items WHERE category = ? AND id = ?", (category, item_id.strip()))
        ver = _bump_config_version(conn)
        conn.commit()
    _invalidate_game_data_cache()
    return {"ok": True, "version": ver}


@app.put("/v1/admin/config/section/{section}")
def admin_update_config_section(
    section: str,
    req: AdminSectionUpdateReq,
    authorization: str = Header(default=""),
    x_admin_key: str = Header(default=""),
) -> dict[str, Any]:
    _require_admin(authorization, x_admin_key)
    now = datetime.now(timezone.utc).isoformat()
    payload = req.data
    with _DB_LOCK, _db_conn() as conn:
        try:
            if section in ("economy", "tournament", "physics"):
                if not isinstance(payload, dict):
                    raise HTTPException(status_code=400, detail="Dữ liệu phải là JSON object")
                conn.execute(
                    "INSERT OR REPLACE INTO game_config (key, value_json, updated_at) VALUES (?, ?, ?)",
                    (section, json.dumps(payload, ensure_ascii=False), now),
                )
            elif section == "rank_tiers":
                if not isinstance(payload, list) or not payload:
                    raise HTTPException(status_code=400, detail="rank_tiers phải là danh sách không rỗng")
                conn.execute("DELETE FROM rank_tiers")
                for idx, rt in enumerate(payload):
                    conn.execute(
                        """
                        INSERT INTO rank_tiers (id, sort_order, name, badge, icon, min_mmr, max_mmr, range_text, color_hex)
                        VALUES (?, ?, ?, ?, ?, ?, ?, ?, ?)
                        """,
                        (
                            str(rt["id"]), idx, str(rt["name"]), str(rt["badge"]), str(rt.get("icon", "")),
                            int(rt["min_mmr"]), int(rt["max_mmr"]) if rt.get("max_mmr") is not None else None,
                            str(rt.get("range_text", "")), str(rt.get("color_hex", "#ffffff")),
                        ),
                    )
            elif section == "achievement_defs":
                if not isinstance(payload, list):
                    raise HTTPException(status_code=400, detail="achievement_defs phải là danh sách")
                conn.execute("DELETE FROM achievement_defs")
                for idx, ad in enumerate(payload):
                    conn.execute(
                        "INSERT INTO achievement_defs (id, sort_order, title, desc, reward_coins, icon) VALUES (?, ?, ?, ?, ?, ?)",
                        (str(ad["id"]), idx, str(ad["title"]), str(ad["desc"]), int(ad.get("reward_coins", 100)), str(ad.get("icon", "🏅"))),
                    )
            elif section == "quick_emotes":
                if not isinstance(payload, list):
                    raise HTTPException(status_code=400, detail="quick_emotes phải là danh sách")
                conn.execute("DELETE FROM quick_emotes")
                for idx, em in enumerate(payload):
                    conn.execute(
                        "INSERT INTO quick_emotes (id, sort_order, text, icon, tip) VALUES (?, ?, ?, ?, ?)",
                        (int(em.get("id", idx)), idx, str(em["text"]), str(em["icon"]), str(em.get("tip", ""))),
                    )
            elif section == "hero_skills":
                if not isinstance(payload, list) or not payload:
                    raise HTTPException(status_code=400, detail="hero_skills phải là danh sách không rỗng")
                conn.execute("DELETE FROM hero_skills")
                for idx, sk in enumerate(payload):
                    conn.execute(
                        """
                        INSERT INTO hero_skills (outfit_id, sort_order, skill_id, hero_key, hero_name, data_json)
                        VALUES (?, ?, ?, ?, ?, ?)
                        """,
                        (
                            str(sk["outfit_id"]), idx, str(sk["skill_id"]), str(sk["hero_key"]),
                            str(sk["hero_name"]), json.dumps(sk, ensure_ascii=False),
                        ),
                    )
            else:
                raise HTTPException(status_code=400, detail=f"Mục cấu hình không hợp lệ: {section}")
        except HTTPException:
            raise
        except (KeyError, TypeError, ValueError) as exc:
            conn.rollback()
            raise HTTPException(status_code=400, detail=f"Thiếu trường bắt buộc hoặc sai kiểu dữ liệu: {exc}")
        ver = _bump_config_version(conn)
        conn.commit()
    _invalidate_game_data_cache()
    return {"ok": True, "version": ver, "section": section}


@app.post("/v1/admin/config/reset/{section}")
def admin_reset_config_section(
    section: str,
    authorization: str = Header(default=""),
    x_admin_key: str = Header(default=""),
) -> dict[str, Any]:
    _require_admin(authorization, x_admin_key)
    valid = {"catalog", "economy", "tournament", "physics", "rank_tiers", "achievement_defs", "quick_emotes", "hero_skills", "all"}
    if section not in valid:
        raise HTTPException(status_code=400, detail=f"Mục khôi phục không hợp lệ: {section}")
    with _DB_LOCK, _db_conn() as conn:
        if section in ("catalog", "all"):
            conn.execute("DELETE FROM catalog_items")
        if section in ("hero_skills", "all"):
            conn.execute("DELETE FROM hero_skills")
        if section in ("quick_emotes", "all"):
            conn.execute("DELETE FROM quick_emotes")
        if section in ("rank_tiers", "all"):
            conn.execute("DELETE FROM rank_tiers")
        if section in ("achievement_defs", "all"):
            conn.execute("DELETE FROM achievement_defs")
        if section in ("economy", "tournament", "physics"):
            conn.execute("DELETE FROM game_config WHERE key = ?", (section,))
        elif section == "all":
            conn.execute("DELETE FROM game_config WHERE key IN ('economy', 'tournament', 'physics')")
        _seed_game_tables_if_empty(conn)
        ver = _bump_config_version(conn)
        conn.commit()
    _invalidate_game_data_cache()
    return {"ok": True, "version": ver, "section": section}


@app.get("/v1/admin/users")
def admin_list_users(
    q: str = Query(default="", max_length=40),
    limit: int = Query(default=50, ge=1, le=200),
    authorization: str = Header(default=""),
    x_admin_key: str = Header(default=""),
) -> dict[str, Any]:
    _require_admin(authorization, x_admin_key)
    online_acc_ids = {p.account_id for p in hub.peers.values() if p.account_id}
    like_q = f"%{q.strip()}%"
    with _db_conn() as conn:
        rows = conn.execute(
            """
            SELECT a.id, a.username, a.display_name, a.role, a.is_banned, a.ban_reason, a.is_muted,
                   a.created_at, a.last_login_at,
                   COALESCE(p.level, 1) AS level, COALESCE(p.coins, 0) AS coins,
                   COALESCE(p.mmr_1v1, 1000) AS mmr_1v1, COALESCE(p.wins, 0) AS wins, COALESCE(p.losses, 0) AS losses,
                   COALESCE(p.trophies, 0) AS trophies, COALESCE(p.peak_speed_kmh, 0) AS peak_speed_kmh,
                   COALESCE(p.achievements_json, '{}') AS achievements_json
            FROM accounts a
            LEFT JOIN players p ON p.account_id = a.id
            WHERE (? = '%%' OR a.username LIKE ? OR a.display_name LIKE ?)
            ORDER BY a.last_login_at DESC
            LIMIT ?
            """,
            (like_q, like_q, like_q, limit),
        ).fetchall()
    users = []
    for r in rows:
        d = dict(r)
        d["is_banned"] = bool(d["is_banned"])
        d["is_muted"] = bool(d["is_muted"])
        d["online"] = d["id"] in online_acc_ids
        achs = _parse_achievements(d.pop("achievements_json", "{}"))
        d["achievements_count"] = len(achs)
        users.append(d)
    return {"total": len(users), "users": users}


def _db_admin_ban(username: str, banned: bool, reason: str) -> tuple[str, str]:
    with _DB_LOCK, _db_conn() as conn:
        acc = conn.execute("SELECT id, username FROM accounts WHERE username = ?", (username.strip(),)).fetchone()
        if not acc:
            raise HTTPException(status_code=404, detail="Không tìm thấy tài khoản")
        acc_id = str(acc["id"])
        conn.execute(
            "UPDATE accounts SET is_banned = ?, ban_reason = ?, token_version = token_version + 1 WHERE id = ?",
            (1 if banned else 0, reason.strip() if banned else "", acc_id),
        )
        conn.commit()
        return acc_id, str(acc["username"])


@app.post("/v1/admin/users/{username}/ban")
async def admin_ban_user(
    username: str,
    req: AdminBanReq,
    authorization: str = Header(default=""),
    x_admin_key: str = Header(default=""),
) -> dict[str, Any]:
    await asyncio.to_thread(_require_admin, authorization, x_admin_key)
    acc_id, uname = await asyncio.to_thread(_db_admin_ban, username, req.banned, req.reason)
    kicked = 0
    if req.banned:
        kicked = await hub.kick_account(acc_id, req.reason.strip() or "Vi phạm quy định")
    return {"ok": True, "username": uname, "banned": req.banned, "kicked_sessions": kicked}


def _db_admin_mute(username: str, muted: bool) -> tuple[str, str]:
    with _DB_LOCK, _db_conn() as conn:
        acc = conn.execute("SELECT id, username FROM accounts WHERE username = ?", (username.strip(),)).fetchone()
        if not acc:
            raise HTTPException(status_code=404, detail="Không tìm thấy tài khoản")
        acc_id = str(acc["id"])
        conn.execute("UPDATE accounts SET is_muted = ? WHERE id = ?", (1 if muted else 0, acc_id))
        conn.commit()
        return acc_id, str(acc["username"])


@app.post("/v1/admin/users/{username}/mute")
async def admin_mute_user(
    username: str,
    req: AdminMuteReq,
    authorization: str = Header(default=""),
    x_admin_key: str = Header(default=""),
) -> dict[str, Any]:
    await asyncio.to_thread(_require_admin, authorization, x_admin_key)
    acc_id, uname = await asyncio.to_thread(_db_admin_mute, username, req.muted)
    await hub.set_account_muted(acc_id, req.muted)
    return {"ok": True, "username": uname, "muted": req.muted}


@app.get("/admin", response_class=HTMLResponse)
def admin_dashboard_page() -> HTMLResponse:
    target = PORTAL_STATIC_DIR / "admin.html"
    if not target.exists():
        raise HTTPException(status_code=404, detail="Admin UI not found")
    return HTMLResponse(
        content=target.read_text(encoding="utf-8"),
        headers={"Cache-Control": "no-store"},
    )


@app.post("/v1/admin/users/{username}/coins")
def admin_adjust_coins(
    username: str,
    req: AdminCoinsReq,
    authorization: str = Header(default=""),
    x_admin_key: str = Header(default=""),
) -> dict[str, Any]:
    _require_admin(authorization, x_admin_key)
    now = datetime.now(timezone.utc).isoformat()
    with _DB_LOCK, _db_conn() as conn:
        acc = conn.execute("SELECT id, username FROM accounts WHERE username = ?", (username.strip(),)).fetchone()
        if not acc:
            raise HTTPException(status_code=404, detail="Không tìm thấy tài khoản")
        prow = conn.execute("SELECT device_id, coins FROM players WHERE account_id = ?", (acc["id"],)).fetchone()
        if not prow:
            raise HTTPException(status_code=404, detail="Không tìm thấy hồ sơ người chơi")
        cur_coins = int(prow["coins"])
        new_coins = int(req.set_coins) if req.set_coins is not None else max(0, cur_coins + int(req.delta))
        conn.execute("UPDATE players SET coins = ?, updated_at = ? WHERE device_id = ?", (new_coins, now, prow["device_id"]))
        conn.commit()
    return {"ok": True, "username": acc["username"], "coins": new_coins}


def _db_admin_reset_password(username: str, new_password: str) -> str:
    new_hash, new_salt = _hash_password(new_password)
    with _DB_LOCK, _db_conn() as conn:
        acc = conn.execute("SELECT id, username FROM accounts WHERE username = ?", (username.strip(),)).fetchone()
        if not acc:
            raise HTTPException(status_code=404, detail="Không tìm thấy tài khoản")
        conn.execute(
            "UPDATE accounts SET password_hash = ?, salt = ?, token_version = token_version + 1 WHERE id = ?",
            (new_hash, new_salt, acc["id"]),
        )
        conn.commit()
        return str(acc["username"])


@app.post("/v1/admin/users/{username}/reset-password")
async def admin_reset_password(
    username: str,
    req: AdminResetPwReq,
    authorization: str = Header(default=""),
    x_admin_key: str = Header(default=""),
) -> dict[str, Any]:
    await asyncio.to_thread(_require_admin, authorization, x_admin_key)
    uname = await asyncio.to_thread(_db_admin_reset_password, username, req.new_password)
    return {"ok": True, "username": uname}


@app.get("/v1/admin/online")
def admin_online_snapshot(
    authorization: str = Header(default=""),
    x_admin_key: str = Header(default=""),
) -> dict[str, Any]:
    _require_admin(authorization, x_admin_key)
    peers_out = [
        {
            "peer_id": p.peer_id,
            "username": p.username,
            "name": p.name,
            "verified": p.is_authenticated,
            "platform": p.platform,
            "ping_ms": p.ping_ms,
            "room_code": p.room_code,
            "queue_mode": p.queue_mode,
        }
        for p in list(hub.peers.values())
    ]
    rooms_out = [rm.settings_dict() for rm in list(hub.rooms.values())]
    return {"online_count": len(peers_out), "peers": peers_out, "rooms": rooms_out}


# ==============================================================================
# 8. UNIVERSAL WEBSOCKET ENDPOINT (/ws)
# ==============================================================================

@app.websocket("/ws")
async def websocket_online_endpoint(ws: WebSocket) -> None:
    peer = await hub.register_connection(ws)
    if peer is None:
        return
    try:
        while True:
            msg = await asyncio.wait_for(ws.receive(), timeout=35.0)
            if msg["type"] == "websocket.disconnect":
                break
            if msg.get("text") is not None:
                raw_text = msg["text"]
                if len(raw_text) <= 16384:
                    try:
                        data = json.loads(raw_text)
                        if isinstance(data, dict):
                            await hub.handle_json(peer, data)
                    except json.JSONDecodeError:
                        pass
            elif msg.get("bytes") is not None:
                await hub.handle_binary(peer, msg["bytes"])
    except (WebSocketDisconnect, asyncio.TimeoutError):
        pass
    except Exception:
        pass
    finally:
        await hub.disconnect_peer(peer)


# ==============================================================================
# 9. STATIC WEB/HTML5 GAME HOSTING (PRECOMPRESSED .br / .gz + ETAG 304 + HTML RAM CACHE!)
# ==============================================================================

class PrecompressedStaticFiles(StaticFiles):
    """Serve precompressed .br / .gz sidecars (index.wasm, index.pck, index.js) with full ETag / 304 Not Modified."""
    _PRECOMPRESSED_TYPES = {
        ".wasm": "application/wasm",
        ".js": "application/javascript; charset=utf-8",
        ".pck": "application/octet-stream",
    }

    _SPLASH_DL_PILL = (
        '\n\t\t\t<a id="bp-dl-pill" href="/download" title="Tải Badminton Pro cho Android (.apk) & Windows PC (.exe)" '
        'style="position:fixed;right:20px;top:18px;z-index:35;'
        'display:inline-flex;align-items:center;gap:8px;padding:10px 18px;border-radius:999px;'
        'background:linear-gradient(180deg,#FFE270 0%,#FFCA3A 100%);color:#2D2345;'
        'font:800 13.5px/1 \'Baloo 2\',system-ui,-apple-system,Segoe UI,sans-serif;text-decoration:none;'
        'border:2.5px solid #2D2345;'
        'box-shadow:0 4px 0 #C78C14,0 10px 24px rgba(45,35,69,0.18)">'
        '<img src="/portal-assets/mascot_wave.png" alt="" width="22" height="22" style="display:block;flex-shrink:0">'
        'Tải App (PC / Android)</a>'
    )

    def __init__(self, *args: Any, **kwargs: Any) -> None:
        super().__init__(*args, **kwargs)
        self._html_cache_mtime: int = -1
        self._html_cache_body: str = ""
        self._html_cache_etag: str = ""

    @staticmethod
    def _etag_matches(inm_header: str, etag: str) -> bool:
        if not inm_header:
            return False
        if inm_header.strip() == "*":
            return True
        clean_target = etag.strip().removeprefix("W/").strip()
        for part in inm_header.split(","):
            cand = part.strip().removeprefix("W/").strip()
            if cand == clean_target:
                return True
        return False

    async def get_response(self, path: str, scope: Any):
        req_path = path.lstrip("/")
        method = scope.get("method", "GET")
        headers = {k.lower(): v for k, v in scope.get("headers", [])}
        inm = headers.get(b"if-none-match", b"").decode("latin-1")

        if req_path in ("", ".", "index.html") and method in ("GET", "HEAD"):
            idx_file = Path(self.directory) / "index.html"
            if idx_file.is_file():
                st = idx_file.stat()
                if st.st_mtime_ns != self._html_cache_mtime:
                    html = idx_file.read_text(encoding="utf-8", errors="replace")
                    marker = '<div id="status-notice"></div>'
                    if marker in html and 'id="bp-dl-pill"' not in html:
                        html = html.replace(marker, marker + self._SPLASH_DL_PILL, 1)
                    self._html_cache_mtime = st.st_mtime_ns
                    self._html_cache_body = html
                    self._html_cache_etag = f'"{st.st_mtime_ns:x}-{len(html):x}"'
                resp_headers = {
                    "Cache-Control": "no-cache",
                    "ETag": self._html_cache_etag,
                    "Last-Modified": formatdate(st.st_mtime, usegmt=True),
                }
                if self._etag_matches(inm, self._html_cache_etag):
                    return Response(status_code=304, headers=resp_headers)
                if method == "HEAD":
                    return Response(status_code=200, media_type="text/html; charset=utf-8", headers=resp_headers)
                return HTMLResponse(content=self._html_cache_body, headers=resp_headers)

        if req_path and not req_path.endswith("/") and method in ("GET", "HEAD"):
            ext = Path(req_path).suffix.lower()
            if ext in self._PRECOMPRESSED_TYPES:
                accept_enc = headers.get(b"accept-encoding", b"").decode("latin-1").lower()
                base_full = (Path(self.directory) / req_path).resolve()
                root_dir = Path(self.directory).resolve()
                if base_full.is_relative_to(root_dir):
                    for enc, suffix in (("br", ".br"), ("gzip", ".gz")):
                        if enc in accept_enc:
                            cand = Path(str(base_full) + suffix)
                            if cand.is_file():
                                st = cand.stat()
                                etag = f'"{st.st_mtime_ns:x}-{st.st_size:x}-{enc}"'
                                resp_headers = {
                                    "Content-Encoding": enc,
                                    "Vary": "Accept-Encoding",
                                    "Cache-Control": "no-cache",
                                    "ETag": etag,
                                    "Last-Modified": formatdate(st.st_mtime, usegmt=True),
                                }
                                if self._etag_matches(inm, etag):
                                    return Response(status_code=304, headers=resp_headers)
                                return FileResponse(
                                    path=str(cand),
                                    media_type=self._PRECOMPRESSED_TYPES[ext],
                                    headers=resp_headers,
                                    stat_result=st,
                                )
        return await super().get_response(path, scope)


if WEB_DIST_DIR.exists() and (WEB_DIST_DIR / "index.html").exists():
    app.mount("/", PrecompressedStaticFiles(directory=str(WEB_DIST_DIR), html=True), name="web_game")
else:
    @app.get("/")
    def landing() -> JSONResponse:
        return JSONResponse(
            {
                "game": "Badminton Pro — Universal Online Edition",
                "status": "ONLINE",
                "ws_endpoint": "/ws",
                "health": "/health",
                "admin_url": "/admin",
                "online_players": len(hub.peers),
                "active_rooms": len(hub.rooms),
            }
        )


if __name__ == "__main__":
    import uvicorn

    port = int(os.getenv("PORT", os.getenv("BADMINTON_ONLINE_PORT", "8765")))
    print(f"[BadmintonGlobalServer] Listening on 0.0.0.0:{port} (WebSocket /ws + Auth + REST /health)")
    uvicorn.run(app, host="0.0.0.0", port=port, log_level="warning", proxy_headers=True, forwarded_allow_ips="*")
