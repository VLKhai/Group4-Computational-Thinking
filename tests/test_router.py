from datetime import date

import pytest

from finance_assistant.models import Source
from finance_assistant.router import detect_channel, route_item

TODAY = date(2026, 10, 20)
BANK = "VCB: TK 0123xxx -45,000VND luc 08:12 05/10/2026. ND: HIGHLANDS COFFEE"
BAD_BANK = "VCB: TK 0123xxx -45,000VND luc 08:12 99/99/2026. ND: an 30k"
MANUAL = "12/10 | 35k | an trua can tin"
VOICE = "hom nay an trua can tin 35 nghin"


@pytest.mark.parametrize(
    ("text", "expected"),
    [
        (BANK, "bank"),
        (BAD_BANK, "bank"),
        (MANUAL, "manual"),
        (VOICE, "voice"),
        ("Hôm nay ăn trưa căn tin 35 nghìn", "voice"),
        ("12/10 35k an trua", None),
        ("an trua 35k cafe 20k", None),
        ("xin chao", None),
    ],
)
def test_detect_channel_by_shape(text, expected):
    assert detect_channel(text) == expected


@pytest.mark.parametrize(
    ("text", "used", "amount", "source"),
    [
        (BANK, "bank", -45_000, Source.BANK),
        (MANUAL, "manual", -35_000, Source.MANUAL),
        (VOICE, "voice", -35_000, Source.VOICE),
    ],
)
def test_auto_uses_the_reader_for_the_shape(text, used, amount, source):
    routed = route_item("auto", text, TODAY)
    assert routed.route.used == used
    assert routed.route.fallback is False
    assert routed.draft.amount == amount
    assert routed.draft.source is source


def test_declared_channel_that_reads_is_kept():
    routed = route_item("manual", MANUAL, TODAY)
    assert (routed.route.used, routed.route.fallback) == ("manual", False)


@pytest.mark.parametrize(
    ("channel", "text", "used", "amount"),
    [("manual", BANK, "bank", -45_000), ("bank", MANUAL, "manual", -35_000)],
)
def test_wrong_channel_falls_back(channel, text, used, amount):
    routed = route_item(channel, text, TODAY)
    assert routed.route.requested == channel
    assert routed.route.used == used
    assert routed.route.fallback is True
    assert routed.draft.amount == amount


def test_broken_bank_message_never_borrows_a_number_from_its_text():
    routed = route_item("bank", BAD_BANK, TODAY)
    assert routed.route.used is None
    assert routed.draft.amount is None


@pytest.mark.parametrize("text", ["12/10 35k an trua", "an trua 35k cafe 20k", "xin chao"])
def test_auto_without_a_clear_shape_is_unread(text):
    routed = route_item("auto", text, TODAY)
    assert routed.route.used is None
    assert routed.draft.amount is None
    assert routed.draft.raw == text


def test_confirmed_receipt_has_no_fallback():
    routed = route_item("receipt", BANK, TODAY)
    assert routed.route.used is None
    assert routed.route.fallback is False
    assert routed.draft.amount is None


def test_receipt_keeps_its_source():
    routed = route_item("receipt", "05/10 | 45000 | Highlands Coffee", TODAY)
    assert routed.route.used == "receipt"
    assert routed.draft.source is Source.RECEIPT


def test_unknown_channel_is_an_error():
    with pytest.raises(ValueError, match="Unknown channel"):
        route_item("fax", "hello", TODAY)
