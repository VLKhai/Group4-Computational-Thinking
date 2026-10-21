from datetime import date

from finance_assistant.readers.bank_message import parse_bank_message
from finance_assistant.readers.manual_entry import parse_manual_entry
from finance_assistant.readers.voice import parse_transcript

TODAY = date(2026, 10, 20)


def test_bank_message_vi():
    d = parse_bank_message("VCB: TK 0123xxx -45,000VND luc 08:12 05/10/2026. ND: HIGHLANDS COFFEE")
    assert (d.amount, d.date, d.description) == (-45_000, date(2026, 10, 5), "HIGHLANDS COFFEE")


def test_bank_message_en():
    d = parse_bank_message(
        "VCB: Account 0123xxx -80,000VND at 12:05 08/10/2026. Desc: chuyen tien an trua"
    )
    assert (d.amount, d.date) == (-80_000, date(2026, 10, 8))


def test_bank_message_income():
    d = parse_bank_message("VCB: TK 0123xxx +3,000,000VND luc 08:30 01/10/2026. ND: Me gui tien")
    assert d.amount == 3_000_000


def test_manual_entry():
    d = parse_manual_entry("12/10 | 35k | an trua can tin", TODAY)
    assert (d.amount, d.date, d.description) == (-35_000, date(2026, 10, 12), "an trua can tin")


def test_manual_entry_missing_date():
    d = parse_manual_entry(" | 40k | cafe", TODAY)
    assert d.amount == -40_000 and d.date is None


def test_manual_entry_bad_format():
    assert parse_manual_entry("35k an trua", TODAY).amount is None


def test_voice_transcript():
    d = parse_transcript("Hôm nay ăn trưa căn tin 35 nghìn", TODAY)
    assert d.amount == -35_000
    assert d.description == "an trua can tin"
