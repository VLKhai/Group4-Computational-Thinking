"""Changes from the lecturer's MVP feedback: comma-separated entries, loose/lowercase bank
messages ('vietcom'), asking for a missing date, and confirm-before-add (preview)."""

from datetime import date

import pytest
from fastapi.testclient import TestClient

from finance_assistant.api import app
from finance_assistant.logic.answers import canonical_category
from finance_assistant.logic.transfers import _is_own_account
from finance_assistant.pipeline import preview, remember_category
from finance_assistant.readers.bank_message import parse_bank_message
from finance_assistant.readers.manual_entry import parse_manual_entry, split_manual
from finance_assistant.router import detect_channel, route_item
from finance_assistant.text_utils import canonical_bank

TODAY = date(2026, 10, 20)
KEYWORDS = {"Food/Coffee": ["highlands", "cafe"], "Food/Meals": ["an trua"]}


@pytest.mark.parametrize(
    ("line", "amount", "day", "note"),
    [
        ("12/10, 35k, an trua can tin", -35_000, date(2026, 10, 12), "an trua can tin"),
        ("12/10/2026, 3,000,000, +me gui tien", 3_000_000, date(2026, 10, 12), "me gui tien"),
        ("12/10, 1,5tr, hoc phi", -1_500_000, date(2026, 10, 12), "hoc phi"),
        ("12/10, 45,000, cafe, voi ban", -45_000, date(2026, 10, 12), "cafe, voi ban"),
        ("12/10; 35k; an trua", -35_000, date(2026, 10, 12), "an trua"),
        ("12/10 | 35k | an trua", -35_000, date(2026, 10, 12), "an trua"),  # older form
        ("35k, an trua", -35_000, None, "an trua"),  # no date: asked later
        ("12/10/26, +500k, luong", 500_000, date(2026, 10, 12), "luong"),
    ],
)
def test_manual_entry_with_commas(line, amount, day, note):
    d = parse_manual_entry(line, TODAY)
    assert (d.amount, d.date, d.description) == (amount, day, note)


@pytest.mark.parametrize("line", ["an trua 35k", "hom nay, an trua", "a, b, c"])
def test_text_that_is_not_a_manual_entry(line):
    assert split_manual(line) is None


def test_auto_detects_comma_entries():
    assert detect_channel("12/10, 35k, an trua can tin") == "manual"
    assert detect_channel("35k, an trua can tin") == "manual"
    assert detect_channel("hom nay an trua can tin 35 nghin") == "voice"


@pytest.mark.parametrize(
    "text",
    [
        "vietcom: tk 0123xxx -45,000vnd luc 08:12 05/10/2026. nd: highlands coffee",
        "Vietcom: TK 0123xxx -45.000d 05/10/2026 ND: highlands coffee",
        "vcb: tk 0123xxx -45k 05/10 highlands coffee",
    ],
)
def test_lowercase_and_short_bank_messages(text):
    d = parse_bank_message(text, TODAY)
    assert (d.amount, d.date) == (-45_000, date(2026, 10, 5))
    assert "highlands coffee" in d.description.lower()
    assert d.account.startswith("Vietcombank")
    assert detect_channel(text) == "bank"


def test_bank_message_without_a_date_is_left_undated():
    d = parse_bank_message("vietcom: tk 0123 -45,000vnd nd: highlands", TODAY)
    assert d.amount == -45_000 and d.date is None


@pytest.mark.parametrize(
    ("name", "bank"),
    [("vietcom", "Vietcombank"), ("VCB", "Vietcombank"), ("techcom", "Techcombank"),
     ("Shinhan", "Shinhan")],
)
def test_bank_aliases(name, bank):
    assert canonical_bank(name) == bank


def test_own_account_named_vietcom_matches_a_vcb_message():
    own = [{"provider": "vietcom", "number_suffix": ""}]
    draft = parse_bank_message("VCB: TK 999 -45,000VND luc 08:12 05/10/2026. ND: x", TODAY)
    assert _is_own_account(draft.account, own)


@pytest.mark.parametrize(
    ("answer", "key"),
    [("food/coffee", "Food/Coffee"), (" TRANSPORT ", "Transport"), ("Food / meals", "Food/Meals"),
     ("transport/coffee", None), ("drinks", None)],
)
def test_category_answers_ignore_case(answer, key):
    assert canonical_category(answer) == key


def test_missing_date_answer_accepts_the_date_picker_format():
    from finance_assistant.logic.answers import _parse_date

    assert _parse_date("2026-10-12", 2026) == date(2026, 10, 12)
    assert _parse_date("12-10", 2026) == date(2026, 10, 12)


def test_preview_reads_without_adding():
    items = [
        ("auto", "12/10, 45k, highlands"),
        ("auto", "35k, tiem banh mai"),
        ("auto", "vcb: tk 0123 +150,000vnd 21/10 nd: tra tien"),
        ("auto", "khong doc duoc"),
    ]
    coffee, bakery, repay, unreadable = preview(items, KEYWORDS, TODAY, history={})

    assert (coffee.amount, coffee.type, coffee.category, coffee.needs_date) == (
        45_000, "Expense", "Food/Coffee", False
    )
    assert bakery.needs_date and bakery.date is None
    assert bakery.needs_category and bakery.category == "Other"
    assert repay.type == "Income" and repay.ambiguous
    assert not unreadable.readable


def test_remembered_category_is_used_next_time():
    history: dict[str, str] = {}
    assert remember_category("Tiem banh Mai", "food/meals", history) == "Food/Meals"
    (item,) = preview([("auto", "35k, tiem banh mai")], KEYWORDS, TODAY, history=history)
    assert (item.category, item.needs_category) == ("Food/Meals", False)
    with pytest.raises(ValueError):
        remember_category("Tiem banh Mai", "snacks", history)


def test_preview_and_remember_endpoints(monkeypatch, tmp_path):
    monkeypatch.setattr("finance_assistant.config.HISTORY_PATH", tmp_path / "history.json")
    client = TestClient(app)
    body = {"items": [{"channel": "auto", "content": "35k, quan moi"}], "today": "2026-10-20"}
    (item,) = client.post("/api/preview", json=body).json()["items"]
    assert item["needs_date"] and item["needs_category"] and item["amount"] == 35_000

    saved = client.post(
        "/api/remember-category", json={"merchant": "quan moi", "category": "food/meals"}
    )
    assert saved.json() == {"category": "Food/Meals"}
    (item,) = client.post("/api/preview", json=body).json()["items"]
    assert item["category"] == "Food/Meals" and not item["needs_category"]


def test_comma_receipt_from_the_app_is_read():
    routed = route_item("receipt", "5/10/2026, 45000, Highlands Coffee", TODAY)
    assert (routed.draft.amount, routed.draft.date) == (-45_000, date(2026, 10, 5))
