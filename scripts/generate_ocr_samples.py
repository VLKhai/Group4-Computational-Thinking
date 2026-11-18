import csv
from pathlib import Path

from PIL import Image, ImageDraw, ImageEnhance, ImageFilter, ImageFont

OUT = Path("data/ocr_samples")


def _font(candidates: tuple[str, ...], size: int) -> ImageFont.FreeTypeFont | ImageFont.ImageFont:
    for candidate in candidates:
        path = Path(candidate)
        if path.is_file():
            return ImageFont.truetype(str(path), size)
    return ImageFont.load_default()


FONT = (
    "C:/Windows/Fonts/arial.ttf",
    "/System/Library/Fonts/Supplemental/Arial.ttf",
    "/usr/share/fonts/truetype/liberation2/LiberationSans-Regular.ttf",
)
BOLD = (
    "C:/Windows/Fonts/arialbd.ttf",
    "/System/Library/Fonts/Supplemental/Arial Bold.ttf",
    "/usr/share/fonts/truetype/liberation2/LiberationSans-Bold.ttf",
)

receipts = [
    {
        "merchant": "HIGHLANDS COFFEE",
        "date": "04/11/2026",
        "subtotal": "80.000 VND",
        "discount": "-15.000 VND",
        "label": "TOTAL",
        "amount": "65.000 VND",
    },
    {
        "merchant": "HIGHLANDS COFFEE",
        "date": "04-11-2026",
        "subtotal": "110.000 VND",
        "discount": "-18.000 VND",
        "label": "TỔNG CỘNG",
        "amount": "92.000đ",
    },
    {
        "merchant": "PHUC LONG COFFEE & TEA",
        "date": "03/11/2026",
        "subtotal": "88.000 VND",
        "discount": "-10.000 VND",
        "label": "TỔNG TIỀN THANH TOÁN",
        "amount": "78,000 VND",
    },
    {
        "merchant": "THE COFFEE HOUSE",
        "date": "02/11/2026",
        "subtotal": "55.000 VND",
        "discount": "0 VND",
        "label": "TOTAL:",
        "amount": "55.000 đ",
    },
    {
        "merchant": "CIRCLE K",
        "date": "01/11/2026",
        "subtotal": "45.500 VND",
        "discount": "0 VND",
        "label": "TỔNG CỘNG",
        "amount": "45.500đ",
    },
    {
        "merchant": "WINMART",
        "date": "31/10/2026",
        "subtotal": "140.300 VND",
        "discount": "-15.000 VND",
        "label": "TOTAL AMOUNT",
        "amount": "125,300 VND",
    },
    {
        "merchant": "BÁNH MÌ HUỲNH HOA",
        "date": "30/10/2026",
        "subtotal": "68.000 VND",
        "discount": "0 VND",
        "label": "Tổng cộng",
        "amount": "68.000đ",
    },
    {
        "merchant": "HIGHLANDS COFFEE",
        "date": "29-10-2026",
        "subtotal": "120.000 VND",
        "discount": "-16.000 VND",
        "label": "TOTAL (VND)",
        "amount": "104.000",
    },
]

regular = _font(FONT, 32)
small = _font(FONT, 27)
bold = _font(BOLD, 37)
total_font = _font(BOLD, 39)

for index, receipt in enumerate(receipts, start=1):
    width, height = 1000, 850
    image = Image.new("RGB", (width, height), (250, 249, 245))
    draw = ImageDraw.Draw(image)

    x = 65
    y = 45
    gap = 65

    def line(text, font=regular):
        global y
        draw.text((x, y), text, fill=(25, 25, 25), font=font)
        y += gap

    line(receipt["merchant"], bold)
    line("HOA DON BAN HANG / SALES RECEIPT", small)
    line(f"Ngay / Date: {receipt['date']}", small)

    y += 20
    draw.line((x, y, width - x, y), fill=(90, 90, 90), width=2)
    y += 30

    line("1 x Ca phe / Coffee", regular)
    line(f"Tam tinh / Subtotal: {receipt['subtotal']}", regular)
    line(f"Giam gia / Discount: {receipt['discount']}", regular)

    y += 15
    draw.line((x, y, width - x, y), fill=(90, 90, 90), width=2)
    y += 30

    line(receipt["label"], total_font)

    # One sample puts the amount on the line after the Total label.
    line(receipt["amount"], total_font)

    y += 20
    line("Cam on quy khach / Thank you!", small)

    image = image.crop((0, 0, width, y + 45))

    # Introduce small, controlled image-quality variations.
    if index == 5:
        image = ImageEnhance.Contrast(image).enhance(0.75)
    elif index == 6:
        image = image.filter(ImageFilter.GaussianBlur(radius=0.5))
    elif index == 8:
        image = image.rotate(1.0, expand=True, fillcolor=(250, 249, 245))

    path = OUT / f"receipt_{index:02d}.png"
    image.save(path)

with (OUT / "ground_truth.csv").open("w", newline="", encoding="utf-8") as f:
    writer = csv.DictWriter(
        f,
        fieldnames=["file", "merchant", "date", "label", "amount"],
    )
    writer.writeheader()
    for index, receipt in enumerate(receipts, start=1):
        writer.writerow({
            "file": f"receipt_{index:02d}.png",
            "merchant": receipt["merchant"],
            "date": receipt["date"],
            "label": receipt["label"],
            "amount": receipt["amount"],
        })

print(f"Generated {len(receipts)} synthetic receipts in {OUT}")
