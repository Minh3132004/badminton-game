"""
Badminton Pro — Universal Global Online Relay, Matchmaking & Leaderboard Server
Works across ALL networks (4G/5G, CGNAT, Wi-Fi, Firewalls) & ALL devices (Windows, Mac, Linux, Android, iOS, Web)!

Features:
- WebSocket 60Hz Zero-Copy Binary Game Packet Relay (/ws)
- Global Quick-Match Queue (1v1 & 2v2 auto-pairing across the Internet)
- 6-Character Shareable Room Codes (e.g. K7M4P2) + Public Global Room Browser
- Live Lobby Roster, Hero/Racket Loadout Sync, Team Switch, Ready, Chat, Ping/Pong
- Built-in Zero-Dependency SQLite Global Leaderboard & Profile API (/v1/*)
- Serves HTML5 Web Game build automatically at / if dist/web/index.html is present (with COOP/COEP headers!)
"""
from __future__ import annotations

import asyncio
from contextlib import asynccontextmanager, closing
from datetime import datetime, timezone
import json
import os
from pathlib import Path
import random
import sqlite3
import struct
import threading
import time
from typing import Any

from fastapi import FastAPI, Header, HTTPException, Query, WebSocket, WebSocketDisconnect
from fastapi.middleware.cors import CORSMiddleware
from fastapi.middleware.gzip import GZipMiddleware
from fastapi.responses import FileResponse, HTMLResponse, JSONResponse, RedirectResponse
from fastapi.staticfiles import StaticFiles
from pydantic import BaseModel, Field

ROOM_CODE_ALPHABET = "ABCDEFGHJKLMNPQRSTUVWXYZ23456789"
_SERVER_DIR = Path(__file__).resolve().parent
_REPO_ROOT = _SERVER_DIR.parents[1] if len(_SERVER_DIR.parents) >= 2 else _SERVER_DIR
DATA_DIR = Path(os.getenv("BADMINTON_DATA_DIR") or (_SERVER_DIR / "data"))
DATA_DIR.mkdir(parents=True, exist_ok=True)
SQLITE_PATH = DATA_DIR / "badminton_global.db"
WEB_DIST_DIR = Path(os.getenv("BADMINTON_WEB_DIST") or (_REPO_ROOT / "dist" / "web"))
RELEASES_DIR = Path(os.getenv("BADMINTON_RELEASES_DIR") or (_REPO_ROOT / "releases"))
RELEASES_BASE_URL = os.getenv("BADMINTON_RELEASES_BASE_URL", "").strip().rstrip("/")
ALLOWED_DOWNLOADS = {
    "BadmintonPro.exe",
    "BadmintonPro-Windows-PC.zip",
    "BadmintonPro-Android.apk",
    "BadmintonPro-Web-HTML5.zip",
}


# ==============================================================================
# 1. BUILT-IN ZERO-DEPENDENCY SQLITE GLOBAL LEADERBOARD & PROFILE STORE
# ==============================================================================

_DB_LOCK = threading.Lock()


def _db_connect() -> sqlite3.Connection:
    conn = sqlite3.connect(SQLITE_PATH, timeout=10.0)
    conn.execute("PRAGMA busy_timeout=10000")
    conn.execute("PRAGMA synchronous=NORMAL")
    return conn


def _init_db() -> None:
    with _DB_LOCK, closing(_db_connect()) as conn:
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
                court_id TEXT NOT NULL DEFAULT 'indoor_maple',
                updated_at TEXT NOT NULL
            )
            """
        )
        conn.commit()


def _db_row_to_profile(row: sqlite3.Row) -> dict[str, Any]:
    return {
        "player_id": row["device_id"],
        "display_name": row["display_name"],
        "level": row["level"],
        "xp": row["xp"],
        "coins": row["coins"],
        "mmr": row["mmr_1v1"],
        "stats": {
            "matches_played": row["matches_played"],
            "wins": row["wins"],
            "losses": row["losses"],
            "smashes": row["smashes"],
            "drops": row["drops"],
            "trophies": 0,
            "peak_speed_kmh": 0,
        },
        "equipped": {
            "outfit_id": row["outfit_id"],
            "racket_id": row["racket_id"],
            "court_id": row["court_id"],
        },
    }


# ==============================================================================
# 2. UNIVERSAL 60Hz WEBSOCKET RELAY & GLOBAL MATCHMAKING ROOM MANAGER
# ==============================================================================

class ConnectedPeer:
    def __init__(self, peer_id: int, ws: WebSocket) -> None:
        self.peer_id = peer_id
        self.ws = ws
        self.name = f"Player_{peer_id}"
        self.outfit_id = "blaze_red"
        self.racket_id = "solar_flame"
        self.mmr = 1000
        self.platform = "pc"
        self.room_code: str | None = None
        self.team: int = 0
        self.role: int = 0
        self.ready: bool = False
        self.ping_ms: int = 0
        self.queue_mode: str | None = None
        self.connected_at: float = time.time()

    def to_roster_dict(self, host_peer_id: int) -> dict[str, Any]:
        return {
            "peer_id": self.peer_id,
            "name": self.name,
            "team": self.team,
            "role": self.role,
            "outfit_id": self.outfit_id,
            "racket_id": self.racket_id,
            "ready": self.ready,
            "ping_ms": self.ping_ms,
            "platform": self.platform,
            "mmr": self.mmr,
            "is_host": self.peer_id == host_peer_id,
        }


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
    ) -> None:
        self.code = code
        self.host_peer_id = host_peer.peer_id
        self.room_name = room_name[:36] if room_name.strip() else f"Phòng của {host_peer.name}"
        self.mode_id = mode_id if mode_id in ("1v1", "2v2", "2v2_coop") else "1v1"
        self.court_id = court_id or "indoor_maple"
        self.match_points = match_points if match_points in (7, 9, 11, 21) else 11
        self.ai_diff = ai_diff if ai_diff in ("easy", "normal", "pro") else "normal"
        self.is_public = is_public
        self.in_match = False
        self.created_at = time.time()
        self.peers: dict[int, ConnectedPeer] = {}

    @property
    def max_slots(self) -> int:
        # 2v2_coop holds 2 human teammates on Team 0 vs 2 AI Bots on Team 1!
        return 4 if self.mode_id == "2v2" else 2

    def find_slot_owner(self, team: int, role: int) -> ConnectedPeer | None:
        for p in self.peers.values():
            if p.team == team and p.role == role:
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
            "in_match": self.in_match,
            "players": len(self.peers),
            "max_players": self.max_slots,
        }

    def roster_dict(self) -> dict[str, Any]:
        # String keys for clean JSON; Godot OnlineManager converts back to int peer_id keys!
        return {str(pid): p.to_roster_dict(self.host_peer_id) for pid, p in self.peers.items()}


class RelayHub:
    def __init__(self) -> None:
        self._next_peer_id = 100
        self.peers: dict[int, ConnectedPeer] = {}
        self.rooms: dict[str, OnlineRoom] = {}
        self.queues: dict[str, list[int]] = {"1v1": [], "2v2": [], "2v2_coop": []}
        self._lock = asyncio.Lock()

    def _gen_room_code(self) -> str:
        for _ in range(64):
            code = "".join(random.choice(ROOM_CODE_ALPHABET) for _ in range(6))
            if code not in self.rooms:
                return code
        return f"R{random.randint(10000, 99999)}"

    async def safe_send_json(self, peer: ConnectedPeer, payload: dict[str, Any]) -> None:
        try:
            await asyncio.wait_for(peer.ws.send_text(json.dumps(payload, separators=(",", ":"))), timeout=2.0)
        except Exception:
            pass

    async def safe_send_bytes(self, peer: ConnectedPeer, data: bytes) -> None:
        try:
            await asyncio.wait_for(peer.ws.send_bytes(data), timeout=1.5)
        except Exception:
            pass

    async def broadcast_lobby_rooms(self) -> None:
        # Real-time push to all connected lobby users (not currently in a match) so Public Rooms & Online Count update instantly!
        msg = {"t": "rooms_list", "online_count": len(self.peers), "rooms": self.list_public_rooms()}
        targets = [p for p in list(self.peers.values()) if p.room_code is None]
        if targets:
            await asyncio.gather(*(self.safe_send_json(p, msg) for p in targets))

    async def register_connection(self, ws: WebSocket) -> ConnectedPeer:
        await ws.accept()
        async with self._lock:
            self._next_peer_id += 1
            pid = self._next_peer_id
            peer = ConnectedPeer(pid, ws)
            self.peers[pid] = peer
        await self.safe_send_json(
            peer,
            {
                "t": "welcome",
                "peer_id": peer.peer_id,
                "online_count": len(self.peers),
                "rooms": self.list_public_rooms(),
            },
        )
        await self.broadcast_lobby_rooms()
        return peer

    def list_public_rooms(self) -> list[dict[str, Any]]:
        out = []
        for room in self.rooms.values():
            if room.is_public and not room.in_match and len(room.peers) < room.max_slots:
                out.append(room.settings_dict())
        out.sort(key=lambda x: x["players"], reverse=True)
        return out

    async def _broadcast_room_state(self, room: OnlineRoom) -> None:
        msg = {
            "t": "room_state",
            "settings": room.settings_dict(),
            "roster": room.roster_dict(),
        }
        await asyncio.gather(*(self.safe_send_json(p, msg) for p in list(room.peers.values())))

    async def remove_from_queue(self, peer: ConnectedPeer) -> None:
        for q_list in self.queues.values():
            while peer.peer_id in q_list:
                q_list.remove(peer.peer_id)
        peer.queue_mode = None

    async def leave_room(self, peer: ConnectedPeer) -> None:
        if not peer.room_code:
            return
        code = peer.room_code
        peer.room_code = None
        peer.ready = False
        room = self.rooms.get(code)
        if not room:
            return
        room.peers.pop(peer.peer_id, None)
        if not room.peers:
            self.rooms.pop(code, None)
            await self.broadcast_lobby_rooms()
            return

        was_host = peer.peer_id == room.host_peer_id
        # Notify remaining peers
        leave_msg = {"t": "peer_left", "peer_id": peer.peer_id, "name": peer.name, "was_host": was_host}
        if was_host:
            # Promote next remaining peer to host cleanly!
            new_host = next(iter(room.peers.values()))
            room.host_peer_id = new_host.peer_id
            new_host.ready = True
            room.in_match = False
            leave_msg["new_host_id"] = new_host.peer_id
        elif len(room.peers) < 2:
            room.in_match = False
        await asyncio.gather(*(self.safe_send_json(p, leave_msg) for p in list(room.peers.values())))
        await self._broadcast_room_state(room)
        await self.broadcast_lobby_rooms()

    async def disconnect_peer(self, peer: ConnectedPeer) -> None:
        await self.remove_from_queue(peer)
        await self.leave_room(peer)
        self.peers.pop(peer.peer_id, None)
        await self.broadcast_lobby_rooms()

    async def handle_json(self, peer: ConnectedPeer, data: dict[str, Any]) -> None:
        msg_type = str(data.get("t", ""))

        if msg_type == "ping":
            await self.safe_send_json(peer, {"t": "pong", "ts": data.get("ts", 0), "online_count": len(self.peers)})
            return

        if msg_type == "report_ping":
            peer.ping_ms = max(1, min(999, int(data.get("ms", 0))))
            return

        if msg_type == "hello":
            peer.name = str(data.get("name", peer.name))[:20] or peer.name
            peer.outfit_id = str(data.get("outfit_id", peer.outfit_id))[:40]
            peer.racket_id = str(data.get("racket_id", peer.racket_id))[:40]
            peer.mmr = int(data.get("mmr", 1000))
            peer.platform = str(data.get("platform", "pc"))[:12]
            await self.safe_send_json(
                peer,
                {"t": "rooms_list", "online_count": len(self.peers), "rooms": self.list_public_rooms()},
            )
            return

        if msg_type == "list_rooms":
            await self.safe_send_json(
                peer,
                {"t": "rooms_list", "online_count": len(self.peers), "rooms": self.list_public_rooms()},
            )
            return

        if msg_type == "create_room":
            await self.remove_from_queue(peer)
            await self.leave_room(peer)
            if "name" in data:
                peer.name = str(data["name"])[:20] or peer.name
            if "outfit_id" in data:
                peer.outfit_id = str(data["outfit_id"])[:40]
            if "racket_id" in data:
                peer.racket_id = str(data["racket_id"])[:40]
            code = self._gen_room_code()
            room = OnlineRoom(
                code=code,
                host_peer=peer,
                room_name=str(data.get("room_name", "")),
                mode_id=str(data.get("mode_id", "1v1")),
                court_id=str(data.get("court_id", "indoor_maple")),
                match_points=int(data.get("match_points", 11)),
                is_public=bool(data.get("is_public", True)),
                ai_diff=str(data.get("ai_diff", "normal")),
            )
            peer.room_code = code
            peer.team = 0
            peer.role = 0
            peer.ready = True
            room.peers[peer.peer_id] = peer
            self.rooms[code] = room
            await self._broadcast_room_state(room)
            await self.broadcast_lobby_rooms()
            return

        if msg_type == "join_room":
            await self.remove_from_queue(peer)
            await self.leave_room(peer)
            if "name" in data:
                peer.name = str(data["name"])[:20] or peer.name
            if "outfit_id" in data:
                peer.outfit_id = str(data["outfit_id"])[:40]
            if "racket_id" in data:
                peer.racket_id = str(data["racket_id"])[:40]
            code = str(data.get("room_code", "")).strip().upper()
            room = self.rooms.get(code)
            if not room:
                await self.safe_send_json(peer, {"t": "error", "msg": f"Không tìm thấy phòng mã '{code}'!"})
                return
            if room.in_match:
                await self.safe_send_json(peer, {"t": "error", "msg": "Phòng này đang trong trận đấu!"})
                return
            slot = room.allocate_free_slot()
            if slot is None:
                await self.safe_send_json(peer, {"t": "error", "msg": "Phòng đã đầy!"})
                return
            peer.room_code = code
            peer.team, peer.role = slot
            peer.ready = False
            room.peers[peer.peer_id] = peer
            await self._broadcast_room_state(room)
            await self.broadcast_lobby_rooms()
            return

        if msg_type == "leave_room":
            await self.leave_room(peer)
            await self.safe_send_json(
                peer,
                {"t": "left_room", "rooms": self.list_public_rooms(), "online_count": len(self.peers)},
            )
            return

        if msg_type == "quickmatch":
            await self.leave_room(peer)
            await self.remove_from_queue(peer)
            if "name" in data:
                peer.name = str(data["name"])[:20] or peer.name
            if "outfit_id" in data:
                peer.outfit_id = str(data["outfit_id"])[:40]
            if "racket_id" in data:
                peer.racket_id = str(data["racket_id"])[:40]
            raw_mode = str(data.get("mode_id", "1v1"))
            mode_id = raw_mode if raw_mode in ("1v1", "2v2", "2v2_coop") else "1v1"
            needed = 4 if mode_id == "2v2" else 2
            q = self.queues[mode_id]
            # Prune disconnected peers from queue
            q[:] = [pid for pid in q if pid in self.peers and self.peers[pid].room_code is None]
            peer.queue_mode = mode_id
            if peer.peer_id not in q:
                q.append(peer.peer_id)

            if len(q) >= needed:
                matched_ids = [q.pop(0) for _ in range(needed)]
                matched_peers = [self.peers[pid] for pid in matched_ids if pid in self.peers]
                if len(matched_peers) >= 2:
                    host_p = matched_peers[0]
                    code = self._gen_room_code()
                    arenas = ["christmas_concert", "indoor_maple", "kyoto_sakura", "cyber_dome", "tokyo_night", "sunset_beach"]
                    mode_lbl = "2P vs 2 AI" if mode_id == "2v2_coop" else mode_id.upper()
                    room = OnlineRoom(
                        code=code,
                        host_peer=host_p,
                        room_name=f"Ghép Nhanh {mode_lbl}",
                        mode_id=mode_id,
                        court_id=random.choice(arenas),
                        match_points=11,
                        is_public=False,
                        ai_diff=str(data.get("ai_diff", "normal")),
                    )
                    slots = [(0, 0), (0, 1)] if mode_id == "2v2_coop" else [(0, 0), (1, 0), (0, 1), (1, 1)]
                    for idx, mp in enumerate(matched_peers):
                        mp.queue_mode = None
                        mp.room_code = code
                        mp.team, mp.role = slots[idx]
                        mp.ready = True
                        room.peers[mp.peer_id] = mp
                    room.in_match = True
                    self.rooms[code] = room
                    await self._broadcast_room_state(room)
                    launch_msg = {
                        "t": "launch_match",
                        "cfg": {
                            "mode_id": room.mode_id,
                            "court_id": room.court_id,
                            "match_points": room.match_points,
                            "ai_diff": room.ai_diff,
                            "roster": room.roster_dict(),
                            "room_code": room.code,
                            "host_peer_id": room.host_peer_id,
                            "dedicated": False,
                            "quickmatch": True,
                        },
                    }
                    await asyncio.gather(*(self.safe_send_json(p, launch_msg) for p in matched_peers))
                    return

            await self.safe_send_json(
                peer,
                {"t": "queue_status", "queued": True, "mode_id": mode_id, "in_queue": len(q), "needed": needed},
            )
            return

        if msg_type == "cancel_quickmatch":
            await self.remove_from_queue(peer)
            await self.safe_send_json(peer, {"t": "queue_status", "queued": False})
            return

        # Below actions require being inside an active room
        if not peer.room_code or peer.room_code not in self.rooms:
            return
        room = self.rooms[peer.room_code]

        if msg_type == "update_loadout":
            peer.outfit_id = str(data.get("outfit_id", peer.outfit_id))[:40]
            peer.racket_id = str(data.get("racket_id", peer.racket_id))[:40]
            if "name" in data:
                peer.name = str(data["name"])[:20] or peer.name
            await self._broadcast_room_state(room)
            return

        if msg_type == "toggle_ready":
            peer.ready = not peer.ready
            await self._broadcast_room_state(room)
            return

        if msg_type == "switch_team":
            if room.in_match or room.mode_id == "2v2_coop":
                return
            other_team = 1 - peer.team
            max_per_team = 2 if room.mode_id == "2v2" else 1
            for r in range(max_per_team):
                if room.find_slot_owner(other_team, r) is None:
                    peer.team = other_team
                    peer.role = r
                    await self._broadcast_room_state(room)
                    return
            return

        if msg_type == "update_settings":
            if peer.peer_id != room.host_peer_id or room.in_match:
                return
            raw_m = str(data.get("mode_id", room.mode_id))
            new_mode = raw_m if raw_m in ("1v1", "2v2", "2v2_coop") else room.mode_id
            if new_mode in ("1v1", "2v2_coop") and len(room.peers) > 2:
                lbl = "2P vs 2 AI" if new_mode == "2v2_coop" else "1v1"
                await self.safe_send_json(peer, {"t": "error", "msg": f"Không thể đổi sang {lbl} khi phòng đang có hơn 2 người!"})
                return
            prev_mode = room.mode_id
            room.mode_id = new_mode
            if new_mode == "2v2_coop":
                # Place both human teammates cleanly onto Team 0 (Đội Xanh)!
                slots_coop = [(0, 0), (0, 1)]
                for idx, rp in enumerate(room.peers.values()):
                    rp.team, rp.role = slots_coop[idx]
            elif new_mode == "1v1" or (prev_mode == "2v2_coop" and new_mode == "2v2"):
                # Split peers cleanly across both sides when switching back to PvP
                slots_pvp = [(0, 0), (1, 0), (0, 1), (1, 1)]
                for idx, rp in enumerate(room.peers.values()):
                    rp.team, rp.role = slots_pvp[idx]
            room.court_id = str(data.get("court_id", room.court_id))[:40]
            pts = int(data.get("match_points", room.match_points))
            room.match_points = pts if pts in (7, 9, 11, 21) else 11
            if "ai_diff" in data:
                d_val = str(data["ai_diff"])
                if d_val in ("easy", "normal", "pro"):
                    room.ai_diff = d_val
            if "is_public" in data:
                room.is_public = bool(data["is_public"])
            await self._broadcast_room_state(room)
            await self.broadcast_lobby_rooms()
            return

        if msg_type == "chat":
            text = str(data.get("text", "")).strip()[:120]
            if not text:
                return
            msg = {"t": "chat", "sender": peer.name, "text": text, "team": peer.team}
            await asyncio.gather(*(self.safe_send_json(p, msg) for p in list(room.peers.values())))
            return

        if msg_type == "start_match":
            if peer.peer_id != room.host_peer_id or room.in_match or len(room.peers) < 2:
                return
            room.in_match = True
            launch_msg = {
                "t": "launch_match",
                "cfg": {
                    "mode_id": room.mode_id,
                    "court_id": room.court_id,
                    "match_points": room.match_points,
                    "ai_diff": room.ai_diff,
                    "roster": room.roster_dict(),
                    "room_code": room.code,
                    "host_peer_id": room.host_peer_id,
                    "dedicated": False,
                },
            }
            await asyncio.gather(*(self.safe_send_json(p, launch_msg) for p in list(room.peers.values())))
            await self.broadcast_lobby_rooms()
            return

        if msg_type == "return_lobby":
            if peer.peer_id != room.host_peer_id:
                return
            room.in_match = False
            for rp in room.peers.values():
                rp.ready = (rp.peer_id == room.host_peer_id)
            msg = {"t": "return_lobby"}
            await asyncio.gather(*(self.safe_send_json(p, msg) for p in list(room.peers.values())))
            await self._broadcast_room_state(room)
            await self.broadcast_lobby_rooms()
            return

    async def handle_binary(self, peer: ConnectedPeer, raw: bytes) -> None:
        # Zero-Copy 60Hz Binary Packet Relay!
        # Wire format from sender: [route_mode: 1B][4B placeholder][payload...]
        #   route_mode == 0: Client -> Room Host only
        #   route_mode == 1: Host -> All OTHER peers in room
        #   route_mode == 2: Any peer -> ALL peers in room (including sender)
        if len(raw) < 6 or len(raw) > 65536 or not peer.room_code:
            return
        room = self.rooms.get(peer.room_code)
        if not room:
            return
        route_mode = raw[0]
        # Stamp authenticated sender_peer_id into bytes 1..5 (little-endian uint32)!
        framed = struct.pack("<BI", route_mode, peer.peer_id) + raw[5:]

        if route_mode == 0:
            host = room.peers.get(room.host_peer_id)
            if host and host.peer_id != peer.peer_id:
                await self.safe_send_bytes(host, framed)
        elif route_mode == 1:
            if peer.peer_id != room.host_peer_id:
                return
            targets = [p for pid, p in room.peers.items() if pid != peer.peer_id]
            if targets:
                await asyncio.gather(*(self.safe_send_bytes(p, framed) for p in targets))
        elif route_mode == 2:
            targets = list(room.peers.values())
            if targets:
                await asyncio.gather(*(self.safe_send_bytes(p, framed) for p in targets))


hub = RelayHub()


@asynccontextmanager
async def lifespan(_app: FastAPI):
    _init_db()
    yield


app = FastAPI(title="Badminton Pro Global Online Server", version="2.0.0", lifespan=lifespan)

app.add_middleware(
    CORSMiddleware,
    allow_origins=["*"],
    allow_credentials=False,
    allow_methods=["*"],
    allow_headers=["*"],
)
class SmartGZipMiddleware:
    """Apply GZip to web assets & JSON APIs, but skip already-compressed ZIP/APK downloads so browsers keep Content-Length."""
    def __init__(self, app: Any, minimum_size: int = 1024) -> None:
        self.app = app
        self.gzip_app = GZipMiddleware(app, minimum_size=minimum_size)

    async def __call__(self, scope: Any, receive: Any, send: Any) -> None:
        if scope.get("type") == "http" and str(scope.get("path", "")).startswith("/download/"):
            await self.app(scope, receive, send)
            return
        await self.gzip_app(scope, receive, send)


app.add_middleware(SmartGZipMiddleware, minimum_size=1024)


@app.middleware("http")
async def add_web_coop_coep_headers(request, call_next):
    # Required by Godot 4 HTML5/WASM exports (SharedArrayBuffer support on modern browsers)
    response = await call_next(request)
    if not request.url.path.startswith("/ws"):
        response.headers.setdefault("Cross-Origin-Opener-Policy", "same-origin")
        response.headers.setdefault("Cross-Origin-Embedder-Policy", "require-corp")
        if request.url.path in ("/", "/index.html", "/index.pck", "/index.js", "/index.service.worker.js"):
            response.headers["Cache-Control"] = "no-cache, no-store, must-revalidate"
    return response


# ==============================================================================
# 3. HTTP REST ENDPOINTS (HEALTH, ROOMS, LEADERBOARD, PROFILES)
# ==============================================================================

class GuestAuthReq(BaseModel):
    device_id: str = Field(min_length=3, max_length=128)
    display_name: str = Field(default="YunaPlayer", min_length=1, max_length=32)


class LockerUpdateReq(BaseModel):
    category: str = Field(min_length=1, max_length=24)
    item_id: str = Field(min_length=1, max_length=64)


class MatchReportReq(BaseModel):
    mode_id: str = "1v1"
    court_id: str = "indoor_maple"
    score_team_a: int = 0
    score_team_b: int = 0
    won: bool = True
    smashes: int = 0
    drops: int = 0
    duration_sec: int = 60


@app.get("/health")
def health() -> dict[str, Any]:
    return {
        "status": "ok",
        "service": "badminton-pro-global-online",
        "online_players": len(hub.peers),
        "active_rooms": len(hub.rooms),
        "queue_1v1": len(hub.queues["1v1"]),
        "queue_2v2": len(hub.queues["2v2"]),
        "queue_2v2_coop": len(hub.queues["2v2_coop"]),
        "web_client_ready": (WEB_DIST_DIR / "index.html").exists(),
        "windows_exe_ready": (RELEASES_DIR / "BadmintonPro.exe").exists(),
    }


@app.get("/v1/version")
def get_release_version() -> JSONResponse:
    vf = RELEASES_DIR / "version.json"
    if vf.exists():
        try:
            data = json.loads(vf.read_text(encoding="utf-8"))
            if isinstance(data, dict) and data.get("version"):
                data["available"] = True
                return JSONResponse(data, headers={"Cache-Control": "no-cache, no-store, must-revalidate"})
        except Exception:
            pass
    return JSONResponse(
        {"available": False, "version": ""},
        headers={"Cache-Control": "no-cache, no-store, must-revalidate"},
    )


@app.get("/index.service.worker.js")
def nuke_stale_service_worker() -> HTMLResponse:
    # Auto-purge any stale Godot PWA Service Worker cache on phones/PCs so players ALWAYS load the latest index.pck!
    js = (
        "self.addEventListener('install',()=>self.skipWaiting());"
        "self.addEventListener('activate',e=>e.waitUntil("
        "caches.keys().then(ks=>Promise.all(ks.map(k=>caches.delete(k))))"
        ".then(()=>self.registration.unregister())"
        ".then(()=>self.clients.matchAll({type:'window'})).then(cs=>cs.forEach(c=>{try{c.navigate(c.url);}catch(_){}}))));"
    )
    return HTMLResponse(content=js, media_type="application/javascript", headers={"Cache-Control": "no-cache, no-store, must-revalidate"})


@app.get("/download", response_class=HTMLResponse)
def download_portal() -> HTMLResponse:
    def _mb(name: str, fallback: str) -> str:
        p = RELEASES_DIR / name
        if p.exists():
            return f"{p.stat().st_size / 1048576:.1f} MB"
        return fallback if RELEASES_BASE_URL else "Chơi trực tiếp trên Web"

    ver_tag = ""
    vf = RELEASES_DIR / "version.json"
    if vf.exists():
        try:
            ver_tag = str(json.loads(vf.read_text(encoding="utf-8")).get("version", ""))
        except Exception:
            ver_tag = ""
    vq = f"?v={ver_tag}" if ver_tag else ""

    has_exe = (RELEASES_DIR / "BadmintonPro.exe").exists()
    has_zip = (RELEASES_DIR / "BadmintonPro-Windows-PC.zip").exists() or bool(RELEASES_BASE_URL)
    has_apk = (RELEASES_DIR / "BadmintonPro-Android.apk").exists() or bool(RELEASES_BASE_URL)
    exe_sz = _mb("BadmintonPro.exe", "~108 MB")
    zip_sz = _mb("BadmintonPro-Windows-PC.zip", "~44 MB")
    apk_sz = _mb("BadmintonPro-Android.apk", "~58 MB")
    win_meta = f"{exe_sz} • Chạy trực tiếp · Tự động cập nhật" + (f" · bản {ver_tag}" if ver_tag else "") if has_exe else f"{zip_sz} • Có sẵn BadmintonPro.exe (Portable)"
    if has_exe:
        win_btn = f'<a class="btn btn-win" href="/download/BadmintonPro.exe{vq}">⬇ TẢI TRỰC TIẾP BadmintonPro.exe</a>'
        if has_zip:
            win_btn += f'<a class="btn" style="background:rgba(255,255,255,.08);color:#b7d6ff;font-size:12px;padding:8px 12px;" href="/download/BadmintonPro-Windows-PC.zip{vq}">📦 Bản nén .ZIP nhẹ hơn ({zip_sz})</a>'
    elif has_zip:
        win_btn = f'<a class="btn btn-win" href="/download/BadmintonPro-Windows-PC.zip{vq}">⬇ TẢI WINDOWS PC (.ZIP)</a>'
    else:
        win_btn = '<a class="btn btn-web" href="/">⚡ CHƠI NGAY TRÊN WEB PC</a>'
    apk_btn = '<a class="btn btn-apk" href="/download/BadmintonPro-Android.apk">⬇ TẢI ANDROID (.APK)</a>' if has_apk else '<a class="btn btn-web" href="/">⚡ CHƠI NGAY TRÊN WEB MOBILE</a>'
    html = f"""<!doctype html>
<html lang="vi">
<head>
  <meta charset="utf-8" />
  <meta name="viewport" content="width=device-width,initial-scale=1" />
  <title>Badminton Pro — Tải Game & Hướng Dẫn Cài Đặt</title>
  <style>
    * {{ box-sizing: border-box; }}
    body {{
      margin: 0; font-family: system-ui, -apple-system, Segoe UI, Roboto, sans-serif;
      background: radial-gradient(circle at top, #12284a 0%, #070d19 65%);
      color: #f4f8ff; min-height: 100vh; padding: 24px 16px 48px;
    }}
    .wrap {{ max-width: 920px; margin: 0 auto; }}
    .hero {{ text-align: center; margin-bottom: 28px; }}
    .badge {{
      display: inline-block; padding: 6px 14px; border-radius: 999px;
      background: rgba(36, 224, 176, .16); border: 1px solid rgba(36, 224, 176, .45);
      color: #36f0bf; font-weight: 800; font-size: 12px; letter-spacing: .5px;
    }}
    h1 {{ margin: 12px 0 8px; font-size: clamp(26px, 5vw, 40px); }}
    .sub {{ color: #a7bdd9; margin: 0; font-size: 15px; }}
    .grid {{ display: grid; grid-template-columns: repeat(auto-fit, minmax(260px, 1fr)); gap: 16px; margin-top: 24px; }}
    .card {{
      background: rgba(14, 24, 42, .86); border: 1px solid rgba(255,255,255,.14);
      border-radius: 18px; padding: 20px; display: flex; flex-direction: column; gap: 10px;
      box-shadow: 0 12px 32px rgba(0,0,0,.35);
    }}
    .card h2 {{ margin: 0; font-size: 19px; }}
    .meta {{ color: #67d7ff; font-size: 13px; font-weight: 700; }}
    .card p {{ margin: 0; color: #b7c8df; font-size: 13.5px; line-height: 1.5; flex: 1; }}
    .btn {{
      display: block; text-align: center; text-decoration: none; font-weight: 800;
      padding: 13px 16px; border-radius: 12px; font-size: 14px; margin-top: 6px;
      transition: transform .12s ease, filter .12s ease;
    }}
    .btn:hover {{ transform: translateY(-1px); filter: brightness(1.08); }}
    .btn-web {{ background: linear-gradient(135deg, #24e09e, #12b8e0); color: #05161a; }}
    .btn-win {{ background: linear-gradient(135deg, #2896ff, #1464e8); color: #fff; }}
    .btn-apk {{ background: linear-gradient(135deg, #ffb428, #f27814); color: #161006; }}
    .guide {{
      margin-top: 26px; background: rgba(12, 20, 36, .84);
      border: 1px solid rgba(103, 215, 255, .28); border-radius: 18px; padding: 20px 22px;
    }}
    .guide h3 {{ margin: 0 0 12px; color: #ffcf56; font-size: 17px; }}
    .guide ol {{ margin: 0; padding-left: 20px; color: #d5e2f4; line-height: 1.7; font-size: 14px; }}
    .guide li {{ margin-bottom: 6px; }}
    code {{ background: rgba(255,255,255,.1); padding: 2px 6px; border-radius: 6px; color: #67f0d2; }}
  </style>
</head>
<body>
  <div class="wrap">
    <div class="hero">
      <span class="badge">BADMINTON PRO ONLINE • 10 TƯỚNG • CHÉO PC · MOBILE · WEB</span>
      <h1>Tải Game &amp; Tham Gia Đấu Trường</h1>
      <p class="sub">Chơi mượt trên mọi mạng 4G/5G/Wi-Fi — không cần cài phức tạp, hỗ trợ 1v1, 2v2 &amp; Mã Phòng 6 ký tự!</p>
    </div>

    <div class="grid">
      <div class="card">
        <h2>🌐 Chơi Ngay Trên Web</h2>
        <div class="meta">0 MB cài đặt • iPhone / Android / Mac / PC</div>
        <p>Nhanh nhất! Mở trực tiếp trên Chrome hoặc Safari là vào trận ngay. Trên iPhone có thể chọn <b>Chia sẻ → Thêm vào Màn hình chính</b> như app thật.</p>
        <a class="btn btn-web" href="/">⚡ CHƠI NGAY TRÊN TRÌNH DUYỆT</a>
      </div>

      <div class="card">
        <h2>🖥️ Tải Bản Windows PC</h2>
        <div class="meta">{win_meta}</div>
        <p>Đồ họa cao nhất (MSAA + 60 FPS). Chỉ cần tải 1 file <code>BadmintonPro.exe</code> duy nhất về nhấp đúp chơi ngay — <b>mở game sẽ tự động cập nhật</b> mỗi khi có bản mới!</p>
        {win_btn}
      </div>

      <div class="card">
        <h2>📱 Tải Bản Android</h2>
        <div class="meta">{apk_sz} • File APK đã ký (arm64 + armv7)</div>
        <p>Cài thẳng lên điện thoại Android, tối ưu sẵn điều khiển cảm ứng 2 ngón tay (Joystick + 4 nút đánh/tuyệt kỹ) và chế độ đồ họa Mượt.</p>
        {apk_btn}
      </div>
    </div>

    <div class="guide">
      <h3>📋 Hướng Dẫn Cài Đặt &amp; Vào Phòng Chơi Chung (30 giây)</h3>
      <ol>
        <li><b>Windows PC:</b> Tải trực tiếp <code>BadmintonPro.exe</code> về nhấp đúp để chơi ngay (không cần giải nén). Nếu Windows SmartScreen hiện bảng xanh, bấm <b>More info (Thông tin thêm) → Run anyway (Vẫn chạy)</b>. Các bản mới sau này game sẽ <b>tự động cập nhật khi mở</b>!</li>
        <li><b>Android:</b> Tải <code>BadmintonPro-Android.apk</code> → bấm mở file → cho phép <b>Cài đặt ứng dụng không rõ nguồn gốc</b> (nếu máy hỏi) → bấm <b>Cài đặt</b>.</li>
        <li><b>iPhone / iPad / Mac:</b> Không cần tải file, bấm nút <b>⚡ CHƠI NGAY TRÊN TRÌNH DUYỆT</b> ở trên.</li>
        <li><b>Vào chơi chung Online:</b> Mở game → bấm <b>ONLINE</b> → chọn <b>⚡ GHÉP NHANH 1v1/2v2</b> hoặc nhập <b>Mã phòng 6 ký tự</b> chủ phòng gửi là vào trận!</li>
      </ol>
    </div>
  </div>
</body>
</html>"""
    return HTMLResponse(content=html, headers={"Cache-Control": "no-cache"})


@app.api_route("/download/{filename}", methods=["GET", "HEAD"])
def download_release_file(filename: str):
    if filename not in ALLOWED_DOWNLOADS:
        raise HTTPException(status_code=404, detail="File not found")
    target = RELEASES_DIR / filename
    if target.exists():
        if filename.endswith(".exe"):
            media = "application/octet-stream"
        elif filename.endswith(".apk"):
            media = "application/vnd.android.package-archive"
        else:
            media = "application/zip"
        return FileResponse(
            path=str(target),
            filename=filename,
            media_type=media,
            headers={"Cache-Control": "no-cache, no-store, must-revalidate"},
        )
    if RELEASES_BASE_URL:
        return RedirectResponse(url=f"{RELEASES_BASE_URL}/{filename}", status_code=302)
    raise HTTPException(status_code=404, detail="Release not built yet")


@app.get("/v1/online/rooms")
def get_public_rooms() -> dict[str, Any]:
    return {"online_players": len(hub.peers), "rooms": hub.list_public_rooms()}


@app.post("/v1/auth/guest")
def auth_guest(req: GuestAuthReq) -> dict[str, Any]:
    now = datetime.now(timezone.utc).isoformat()
    clean_name = req.display_name.strip()[:20] or "YunaPlayer"
    with _DB_LOCK, closing(_db_connect()) as conn:
        conn.row_factory = sqlite3.Row
        cur = conn.execute("SELECT * FROM players WHERE device_id = ?", (req.device_id,))
        row = cur.fetchone()
        if not row:
            conn.execute(
                "INSERT INTO players (device_id, display_name, updated_at) VALUES (?, ?, ?)",
                (req.device_id, clean_name, now),
            )
            conn.commit()
            row = conn.execute("SELECT * FROM players WHERE device_id = ?", (req.device_id,)).fetchone()
        elif clean_name != row["display_name"] and (clean_name != "YunaPlayer" or row["display_name"] == ""):
            conn.execute(
                "UPDATE players SET display_name = ?, updated_at = ? WHERE device_id = ?",
                (clean_name, now, req.device_id),
            )
            conn.commit()
            row = conn.execute("SELECT * FROM players WHERE device_id = ?", (req.device_id,)).fetchone()
        return {"access_token": req.device_id, "token_type": "bearer", "profile": _db_row_to_profile(row)}


@app.post("/v1/locker/equip")
@app.post("/v1/locker/purchase")
def locker_sync(
    req: LockerUpdateReq,
    authorization: str = Header(default=""),
) -> dict[str, Any]:
    eff_device = authorization[7:].strip() if authorization.lower().startswith("bearer ") else ""
    if not eff_device:
        raise HTTPException(status_code=401, detail="Missing token")
    col_map = {"outfits": "outfit_id", "rackets": "racket_id", "courts": "court_id"}
    col = col_map.get(req.category)
    if not col:
        raise HTTPException(status_code=400, detail="Invalid category")
    now = datetime.now(timezone.utc).isoformat()
    with _DB_LOCK, closing(_db_connect()) as conn:
        conn.row_factory = sqlite3.Row
        conn.execute(
            "INSERT OR IGNORE INTO players (device_id, display_name, updated_at) VALUES (?, ?, ?)",
            (eff_device, "YunaPlayer", now),
        )
        conn.execute(f"UPDATE players SET {col} = ?, updated_at = ? WHERE device_id = ?", (req.item_id[:48], now, eff_device))
        conn.commit()
        row = conn.execute("SELECT * FROM players WHERE device_id = ?", (eff_device,)).fetchone()
        return _db_row_to_profile(row)


@app.get("/v1/leaderboard")
def leaderboard(mode_id: str = Query(default="1v1"), limit: int = Query(default=20, ge=1, le=100)) -> dict[str, Any]:
    col = "mmr_2v2" if mode_id == "2v2" else "mmr_1v1"
    with closing(_db_connect()) as conn:
        conn.row_factory = sqlite3.Row
        rows = conn.execute(
            f"SELECT display_name, level, {col} AS mmr, wins, losses FROM players ORDER BY {col} DESC LIMIT ?",
            (limit,),
        ).fetchall()
    return {"mode_id": mode_id, "entries": [dict(r) for r in rows]}


@app.post("/v1/matches/report")
def report_match(
    req: MatchReportReq,
    device_id: str = Query(default=""),
    authorization: str = Header(default=""),
) -> dict[str, Any]:
    eff_device = device_id.strip()
    if not eff_device and authorization.lower().startswith("bearer "):
        eff_device = authorization[7:].strip()
    if not eff_device:
        raise HTTPException(status_code=400, detail="Missing device_id")
    coins_gain = 75 if req.won else 25
    xp_gain = 95 if req.won else 35
    mmr_delta = 24 if req.won else -14
    col = "mmr_2v2" if req.mode_id in ("2v2", "2v2_coop") else "mmr_1v1"
    now = datetime.now(timezone.utc).isoformat()
    with _DB_LOCK, closing(_db_connect()) as conn:
        conn.row_factory = sqlite3.Row
        conn.execute(
            "INSERT OR IGNORE INTO players (device_id, display_name, updated_at) VALUES (?, ?, ?)",
            (eff_device, "YunaPlayer", now),
        )
        conn.execute(
            f"""
            UPDATE players
            SET coins = coins + ?, xp = xp + ?, level = 1 + ((xp + ?) / 200),
                {col} = MAX(0, {col} + ?), matches_played = matches_played + 1,
                wins = wins + ?, losses = losses + ?, smashes = smashes + ?, drops = drops + ?, updated_at = ?
            WHERE device_id = ?
            """,
            (coins_gain, xp_gain, xp_gain, mmr_delta, 1 if req.won else 0, 0 if req.won else 1, req.smashes, req.drops, now, eff_device),
        )
        conn.commit()
        row = conn.execute("SELECT * FROM players WHERE device_id = ?", (eff_device,)).fetchone()
        return _db_row_to_profile(row)


# ==============================================================================
# 4. UNIVERSAL WEBSOCKET ENDPOINT (/ws)
# ==============================================================================

@app.websocket("/ws")
async def websocket_online_endpoint(ws: WebSocket) -> None:
    peer = await hub.register_connection(ws)
    try:
        while True:
            msg = await ws.receive()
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
    except WebSocketDisconnect:
        pass
    except Exception:
        pass
    finally:
        await hub.disconnect_peer(peer)


# ==============================================================================
# 5. OPTIONAL STATIC WEB/HTML5 GAME HOSTING (1 URL TO PLAY ON ANY BROWSER!)
# ==============================================================================

if WEB_DIST_DIR.exists() and (WEB_DIST_DIR / "index.html").exists():
    app.mount("/", StaticFiles(directory=str(WEB_DIST_DIR), html=True), name="web_game")
else:
    @app.get("/")
    def landing() -> JSONResponse:
        return JSONResponse(
            {
                "game": "Badminton Pro — Universal Online Edition",
                "status": "ONLINE",
                "ws_endpoint": "/ws",
                "health": "/health",
                "online_players": len(hub.peers),
                "active_rooms": len(hub.rooms),
                "hint": "Paste this server's wss://<domain>/ws URL into the game's Online Lobby to play across ANY network & ANY device!",
            }
        )


if __name__ == "__main__":
    import uvicorn

    port = int(os.getenv("PORT", os.getenv("BADMINTON_ONLINE_PORT", "8765")))
    print(f"[BadmintonGlobalServer] Listening on 0.0.0.0:{port} (WebSocket /ws + REST /health)")
    uvicorn.run(app, host="0.0.0.0", port=port, log_level="warning", proxy_headers=True, forwarded_allow_ips="*")
