from datetime import date

import pytest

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


@pytest.mark.parametrize(
    ("transcript", "amount", "day", "description"),
    [
        ("Hôm qua ăn phở 35 nghìn", -35_000, date(2026, 10, 19), "an pho"),
        ("hôm kia đổ xăng 50k", -50_000, date(2026, 10, 18), "do xang"),
        ("Tôi uống cà phê 45.000 đồng", -45_000, None, "uong ca phe"),
        ("mua sách 120000", -120_000, None, "mua sach"),
        ("đóng học phí 1 triệu 2", -1_200_000, None, "dong hoc phi"),
        ("đóng học phí 1 triệu 200 nghìn", -1_200_000, None, "dong hoc phi"),
        ("mua giày 1.5tr", -1_500_000, None, "mua giay"),
        ("Hôm nay nhận lương 5 triệu", 5_000_000, TODAY, "nhan luong"),
        ("ngày 12 tháng 10 xem phim 90 nghìn", -90_000, date(2026, 10, 12), "xem phim"),
        ("đi đá banh 30k", -30_000, None, "di da banh"),
        # Whisper writes amounts with thousands separators and ends with a full stop
        ("Hôm qua ăn phở 35.000.", -35_000, date(2026, 10, 19), "an pho"),
        ("Đóng học phí 1 triệu 200.000.", -1_200_000, None, "dong hoc phi"),
    ],
)
def test_voice_transcript_dates_amounts_and_income(transcript, amount, day, description):
    d = parse_transcript(transcript, TODAY)
    assert (d.amount, d.date, d.description) == (amount, day, description)


def test_voice_recorded_date_anchors_relative_words():
    # Re-analysed weeks later, 'hom qua' still means the day before the recording.
    d = parse_transcript("@2026-10-05 hôm qua ăn trưa 35 nghìn", date(2026, 11, 16))
    assert d.date == date(2026, 10, 4)
    assert d.description == "an trua"
    later = date(2026, 11, 16)
    assert parse_transcript("@2026-10-05 hôm nay ăn trưa 35k", later).date == date(2026, 10, 5)


def test_voice_without_an_amount_is_unreadable():
    assert parse_transcript("hôm qua ăn phở", TODAY).amount is None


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
