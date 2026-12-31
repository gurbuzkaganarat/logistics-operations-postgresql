"""Render field-level PNG diagrams from the PostgreSQL schema.

The table/field inventory below is checked against sql/001_schema.sql before
rendering so a renamed column cannot silently leave stale README images.
"""

from pathlib import Path
import re

from PIL import Image, ImageDraw, ImageFont


ROOT = Path(__file__).resolve().parents[1]
SCHEMA = ROOT / "sql" / "001_schema.sql"
OUT = ROOT / "docs" / "images"
OUT.mkdir(parents=True, exist_ok=True)

TABLES = {
    "customers": [
        ("customer_id", "PK"), ("customer_name", ""),
        ("customer_email", "UQ"), ("created_at", ""),
    ],
    "orders": [
        ("order_id", "PK"), ("customer_id", "FK"),
        ("ordered_at", ""), ("order_status", ""),
        ("recipient_name", ""), ("shipping_city", ""),
        ("shipping_district", ""), ("shipping_address", ""),
    ],
    "order_items": [
        ("order_item_id", "PK"), ("order_id", "FK"),
        ("product_sku", "FK"), ("quantity", ""),
        ("unit_price_try", ""),
    ],
    "products": [
        ("product_sku", "PK"), ("product_name", ""),
        ("active", ""),
    ],
    "product_prices": [
        ("product_sku", "PK/FK"), ("effective_from", "PK"),
        ("price_try", ""),
    ],
    "warehouses": [
        ("warehouse_code", "PK"), ("warehouse_name", ""),
        ("city", ""), ("active", ""),
    ],
    "inventory_balances": [
        ("warehouse_code", "PK/FK"), ("product_sku", "PK/FK"),
        ("on_hand", ""), ("reserved", ""),
    ],
    "stock_policies": [
        ("warehouse_code", "PK/FK"), ("product_sku", "PK/FK"),
        ("reorder_point", ""), ("target_stock", ""),
    ],
    "stock_movements": [
        ("stock_movement_id", "PK"), ("warehouse_code", "FK"),
        ("product_sku", "FK"), ("quantity_delta", ""),
        ("movement_type", ""), ("reference_code", ""),
        ("created_at", ""),
    ],
    "shipments": [
        ("shipment_id", "PK"), ("order_id", "FK"),
        ("warehouse_code", "FK"), ("carrier_code", "FK"),
        ("tracking_code", "UQ"), ("promised_delivery_at", ""),
        ("shipment_status", ""), ("created_at", ""),
        ("shipped_at", ""), ("delivered_at", ""),
    ],
    "carriers": [
        ("carrier_code", "PK"), ("carrier_name", ""),
    ],
    "shipment_items": [
        ("shipment_id", "PK/FK"), ("order_id", "FK"),
        ("order_item_id", "PK/FK"), ("quantity", ""),
    ],
    "packages": [
        ("package_code", "PK"), ("shipment_id", "FK"),
        ("weight_grams", ""), ("length_mm", ""),
        ("width_mm", ""), ("height_mm", ""),
    ],
    "tracking_events": [
        ("tracking_event_id", "PK"), ("shipment_id", "FK"),
        ("event_code", ""), ("occurred_at", ""),
        ("location", ""), ("event_note", ""),
    ],
    "returns": [
        ("return_id", "PK"), ("shipment_id", "FK"),
        ("order_id", "FK"), ("order_item_id", "FK"),
        ("quantity", ""), ("reason", ""),
        ("return_status", ""), ("created_at", ""),
    ],
}

GROUPS = [
    (
        "01 / Sipariş ve fiyat",
        "Müşteri, sipariş satırı ve gerçekleşen satış fiyatı",
        ["customers", "orders", "order_items", "products", "product_prices"],
        [
            "customers 1 → N orders",
            "orders 1 → N order_items",
            "products 1 → N order_items / product_prices",
            "unit_price_try: satış anındaki fiyat",
        ],
        "01-orders-and-pricing.png",
    ),
    (
        "02 / Depo ve sevkiyat",
        "Fiziksel stok, ayrılmış stok ve parçalı gönderim",
        ["warehouses", "inventory_balances", "stock_policies", "stock_movements", "shipments"],
        [
            "available = on_hand − reserved",
            "allocation: reserved artar",
            "dispatch: on_hand ve reserved azalır",
            "orders 1 → N shipments",
        ],
        "02-inventory-and-shipments.png",
    ),
    (
        "03 / Kargo takibi ve iade",
        "Paketler, takip olayları ve teslim edilen ürünün iadesi",
        ["carriers", "shipment_items", "packages", "tracking_events", "returns"],
        [
            "carriers 1 → N shipments",
            "shipments 1 → N shipment_items / packages",
            "shipments 1 → N tracking_events",
            "shipment_items 1 → N returns",
        ],
        "03-tracking-and-returns.png",
    ),
]


def schema_inventory() -> dict[str, list[str]]:
    source = SCHEMA.read_text(encoding="utf-8")
    inventory = {}
    for table, body in re.findall(r"CREATE TABLE (\w+) \((.*?)\n\);", source, re.S):
        inventory[table] = [
            match.group(1)
            for line in body.splitlines()
            if (match := re.match(r"    ([a-z][a-z0-9_]*)\s", line))
        ]
    return inventory


def font(name: str, size: int) -> ImageFont.FreeTypeFont:
    bold = "bd" in name
    candidates = [
        Path(f"C:/Windows/Fonts/{name}"),
        Path("/usr/share/fonts/truetype/dejavu")
        / ("DejaVuSans-Bold.ttf" if bold else "DejaVuSans.ttf"),
        Path("/System/Library/Fonts/Supplemental")
        / ("Arial Bold.ttf" if bold else "Arial.ttf"),
    ]
    for candidate in candidates:
        if candidate.exists():
            return ImageFont.truetype(str(candidate), size)
    raise RuntimeError("Arial or DejaVu Sans font is required to render diagrams")


FONT_TITLE = font("arialbd.ttf", 43)
FONT_SUB = font("arial.ttf", 22)
FONT_CARD = font("arialbd.ttf", 28)
FONT_FIELD = font("arial.ttf", 21)
FONT_BADGE = font("arialbd.ttf", 16)
FONT_FOOT = font("arial.ttf", 20)


def card(draw: ImageDraw.ImageDraw, x: int, y: int, table: str) -> None:
    width, height = 480, 400
    draw.rounded_rectangle((x + 5, y + 7, x + width + 5, y + height + 7), 18, fill="#060C18")
    draw.rounded_rectangle((x, y, x + width, y + height), 18, fill="#F8FAFC", outline="#CBD5E1", width=2)
    draw.rounded_rectangle((x, y, x + width, y + 63), 18, fill="#DCEBFF")
    draw.rectangle((x, y + 43, x + width, y + 63), fill="#DCEBFF")
    draw.text((x + 22, y + 15), table, font=FONT_CARD, fill="#102A4C")

    for index, (field, key) in enumerate(TABLES[table]):
        row_y = y + 82 + index * 29
        if key:
            color = "#D7A33D" if "PK" in key else "#4383CF"
            draw.rounded_rectangle((x + 18, row_y + 2, x + 81, row_y + 25), 6, fill=color)
            bbox = draw.textbbox((0, 0), key, font=FONT_BADGE)
            text_width = bbox[2] - bbox[0]
            draw.text((x + 49 - text_width / 2, row_y + 3), key, font=FONT_BADGE, fill="#FFFFFF")
        else:
            draw.ellipse((x + 43, row_y + 11, x + 50, row_y + 18), fill="#94A3B8")
        draw.text((x + 98, row_y), field, font=FONT_FIELD, fill="#1E293B")


def render(group: tuple) -> None:
    title, subtitle, tables, relations, filename = group
    image = Image.new("RGB", (1600, 1110), "#0B1425")
    draw = ImageDraw.Draw(image)
    draw.text((52, 38), title, font=FONT_TITLE, fill="#FFFFFF")
    draw.text((54, 96), subtitle, font=FONT_SUB, fill="#B9CBE3")

    positions = [(52, 150), (560, 150), (1068, 150),
                 (52, 576), (560, 576), (1068, 576)]
    for (x, y), table in zip(positions, tables):
        card(draw, x, y, table)

    x, y = positions[-1]
    draw.rounded_rectangle((x, y, x + 480, y + 400), 18, fill="#122944", outline="#315070", width=2)
    draw.text((x + 22, y + 18), "İlişkiler ve kurallar", font=FONT_CARD, fill="#E8F2FF")
    for index, relation in enumerate(relations):
        draw.text((x + 22, y + 82 + index * 58), relation, font=FONT_FOOT, fill="#D5E3F5")

    draw.text((54, 1021), "PK: birincil anahtar   FK: yabancı anahtar   UQ: benzersiz", font=FONT_FOOT, fill="#C4D7EC")
    draw.text((54, 1051), "Kaynak: sql/001_schema.sql  •  Otomatik alan eşleşmesi kontrolü", font=FONT_FOOT, fill="#8EABC9")
    image.save(OUT / filename, optimize=True)
    print(OUT / filename)


if __name__ == "__main__":
    actual = schema_inventory()
    expected = {table: [field for field, _ in fields] for table, fields in TABLES.items()}
    if actual != expected:
        raise SystemExit(f"Schema mismatch. Actual: {actual}; Expected: {expected}")
    for group in GROUPS:
        render(group)
