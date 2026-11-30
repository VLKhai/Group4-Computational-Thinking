"""Shared text helpers: accent removal and VND amount shorthand (Report §3.2)."""

from __future__ import annotations

import re

from unidecode import unidecode

_AMOUNT_RE = re.compile(
    r"^(?P<num>\d+(?:[.,]\d+)*)\s*(?P<unit>k|nghin|ngan|tr|trieu|m|vnd|d)?$"
)
_UNIT = {"k": 1_000, "nghin": 1_000, "ngan": 1_000, "tr": 1_000_000, "trieu": 1_000_000,
         "m": 1_000_000}


# Short or lowercase bank names people type: 'vcb', 'vietcom' and 'Vietcombank' are one bank.
_BANK_ALIASES = {
    "Vietcombank": ("vcb", "vietcom", "vietcombank", "ngoai thuong"),
    "Techcombank": ("tcb", "techcom", "techcombank"),
    "MB Bank": ("mb", "mbb", "mbbank", "quan doi"),
    "BIDV": ("bidv",),
    "VietinBank": ("ctg", "vietin", "vietinbank"),
    "Agribank": ("agri", "agribank"),
    "ACB": ("acb",),
    "VPBank": ("vpb", "vpbank"),
    "TPBank": ("tpb", "tpbank"),
    "Sacombank": ("stb", "sacom", "sacombank"),
    "MoMo": ("momo", "vimomo"),
    "ZaloPay": ("zalopay",),
}
_BANK_LOOKUP = {alias: name for name, aliases in _BANK_ALIASES.items() for alias in aliases}


def canonical_bank(name: str) -> str:
    """'vietcom', 'VCB' or 'vietcombank' -> 'Vietcombank'. Unknown names come back trimmed."""
    key = normalize_text(name)
    return _BANK_LOOKUP.get(key) or _BANK_LOOKUP.get(key.replace(" ", "")) or name.strip()


def normalize_text(text: str) -> str:
    """Lowercase, strip Vietnamese accents, collapse spaces."""
    return " ".join(unidecode(text).lower().split())


def parse_amount(text: str) -> int | None:
    """'35k' -> 35000, '1.5tr' -> 1500000, '3,000,000' -> 3000000, '35 nghin' -> 35000."""
    m = _AMOUNT_RE.match(normalize_text(text).replace(" ", ""))
    if not m:
        return None
    num, unit = m["num"], m["unit"]
    if unit in _UNIT:
        # With a unit, '.' or ',' is a decimal separator: 1.5tr, 1,5tr
        value = float(num.replace(",", "."))
        return round(value * _UNIT[unit])
    # Without a unit, '.' and ',' are thousands separators: 3,000,000 / 45.000
    return int(num.replace(",", "").replace(".", ""))
