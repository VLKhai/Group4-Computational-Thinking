import pytest

from finance_assistant.text_utils import normalize_text, parse_amount


@pytest.mark.parametrize(
    "text, expected",
    [
        ("35k", 35_000),
        ("1tr", 1_000_000),
        ("1.5tr", 1_500_000),
        ("35 nghin", 35_000),
        ("35 nghìn", 35_000),
        ("3,000,000", 3_000_000),
        ("45.000", 45_000),
        ("abc", None),
    ],
)
def test_parse_amount(text, expected):
    assert parse_amount(text) == expected


def test_normalize_text_removes_accents():
    assert normalize_text("Hôm nay ăn trưa  Căn tin") == "hom nay an trua can tin"
