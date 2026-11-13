"""Sign-up and sign-in for the app's front door (R6).

Accounts only unlock the app; they do not own separate data (one user per month stays the
scope, see docs/use-cases.md). Passwords are stored as salted PBKDF2 hashes, never as text.
"""

from __future__ import annotations

import hashlib
import hmac
import json
import re
import secrets
from pathlib import Path

ITERATIONS = 200_000
MIN_PASSWORD = 8
_EMAIL = re.compile(r"[^@\s]+@[^@\s]+\.[^@\s]+")


def _hash(password: str, salt: str) -> str:
    digest = hashlib.pbkdf2_hmac("sha256", password.encode(), bytes.fromhex(salt), ITERATIONS)
    return digest.hex()


def _load(path: Path) -> dict[str, dict]:
    return json.loads(path.read_text(encoding="utf-8")) if path.exists() else {}


def create_account(path: Path, name: str, email: str, password: str) -> str:
    """Save a new account and return its display name. Raises ValueError if input is invalid."""
    name, email = name.strip(), email.strip().lower()
    if not name:
        raise ValueError("Please enter your name.")
    if not _EMAIL.fullmatch(email):
        raise ValueError("Please enter a valid email address.")
    if len(password) < MIN_PASSWORD:
        raise ValueError(f"Password must be at least {MIN_PASSWORD} characters.")
    users = _load(path)
    if email in users:
        raise ValueError("An account with this email already exists. Sign in instead.")
    salt = secrets.token_hex(16)
    users[email] = {"name": name, "salt": salt, "hash": _hash(password, salt)}
    path.parent.mkdir(parents=True, exist_ok=True)
    path.write_text(json.dumps(users, indent=2, ensure_ascii=False), encoding="utf-8")
    return name


def sign_in(path: Path, email: str, password: str) -> str:
    """Return the account's display name. Raises ValueError on a wrong email or password."""
    user = _load(path).get(email.strip().lower())
    if user is None or not hmac.compare_digest(user["hash"], _hash(password, user["salt"])):
        raise ValueError("Wrong email or password.")
    return user["name"]
