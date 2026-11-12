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


def test_receipt_ocr_parses_total_date_and_merchant():
    from finance_assistant.readers.ocr import parse_receipt_text

    text = """HIGHLANDS COFFEE
HOA DON BAN HANG / SALES RECEIPT
Ngay / Date: 04/11/2026
Tam tinh / Subtotal: 80.000 VND
Giam gia / Discount: -15.000 VND
TOTAL
65.000 VND
Cam on quy khach / Thank you!
"""
    draft = parse_receipt_text(text)

    assert draft.description == "HIGHLANDS COFFEE"
    assert draft.date == date(2026, 11, 4)
    assert draft.amount == -65_000
    assert draft.raw == text


def test_receipt_ocr_parses_vietnamese_total_label():
    from finance_assistant.readers.ocr import parse_receipt_text

    text = """BÁNH MÌ HUỲNH HOA
Ngay / Date: 30/10/2026
Tam tinh / Subtotal: 68.000 VND
Tổng cộng
68.000đ
"""
    draft = parse_receipt_text(text)

    assert draft.description == "BÁNH MÌ HUỲNH HOA"
    assert draft.date == date(2026, 10, 30)
    assert draft.amount == -68_000


def test_receipt_ocr_does_not_guess_missing_total():
    from finance_assistant.readers.ocr import parse_receipt_text

    draft = parse_receipt_text("HIGHLANDS COFFEE\nNgay / Date: 04/11/2026\nThank you!")

    assert draft.description == "HIGHLANDS COFFEE"
    assert draft.date == date(2026, 11, 4)
    assert draft.amount is None
