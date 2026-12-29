#!/usr/bin/env python3
"""Builds assets/hu_food/products.tsv.gz, the product list the app searches offline.

Reads Open Food Facts' full export (one JSON object per line) from stdin and
keeps the products sold in Hungary, or carrying a Hungarian barcode, whose
nutrition is complete and adds up:

    curl -sS "$EXPORT" | gzip -dc |
      LC_ALL=C grep -aF -e '"en:hungary"' -e '"code":"599' |
      python3 tool/hu_food/build_products.py assets/hu_food/products.tsv.gz

EXPORT=https://openfoodfacts-ds.s3.eu-west-3.amazonaws.com/openfoodfacts-products.jsonl.gz
(14 GB, about 20 minutes). The grep only saves time; this script decides.

The result is a database derived from Open Food Facts and stays under its
licence, the ODbL: https://opendatacommons.org/licenses/odbl/1-0/
"""

import argparse
import datetime
import gzip
import html
import json
import re
import sys
import unicodedata

# Raised when a column changes: the app skips a file it does not understand.
FORMAT = 1
COLUMNS = (
    "code name brands quantity unit serving serving_text kcal fat saturated carbs "
    "sugars fiber protein sodium scans image"
).split()

NUTRIENTS = {
    "kcal": "energy-kcal",
    "fat": "fat",
    "saturated": "saturated-fat",
    "carbs": "carbohydrates",
    "sugars": "sugars",
    "fiber": "fiber",
    "protein": "proteins",
    "sodium": "sodium",
}


def number(value):
    try:
        result = float(str(value).replace(",", "."))
    except ValueError:
        return None
    return result if 0 <= result < 1e6 else None


def text(value):
    """One clean line; brands arrive as "Mizo,Pöttyös"."""
    clean = unicodedata.normalize("NFC", html.unescape(str(value or "")))
    return re.sub(r"\s+", " ", clean).strip()


def nutrition(product):
    """Nutrients per 100 g or ml as sold, and whether that is "ml".

    The export mixes two layouts: `nutriments`, and since 2026 `nutrition`.
    What Open Food Facts only estimated from the ingredients is left out.
    """
    aggregated = (product.get("nutrition") or {}).get("aggregated_set")
    if aggregated:
        if aggregated.get("preparation") != "as_sold":
            return {}, False
        found = {
            key: value.get("value")
            for key, value in (aggregated.get("nutrients") or {}).items()
            if value.get("source") != "estimate"
        }
        liquid = aggregated.get("per") == "100ml"
    else:
        old = product.get("nutriments") or {}
        found = {key[:-5]: value for key, value in old.items() if key.endswith("_100g")}
        liquid = product.get("nutrition_data_per") == "100ml"
    values = {name: number(found.get(key)) for name, key in NUTRIENTS.items()}
    if values["kcal"] is None:
        kilojoules = number(found.get("energy-kj", found.get("energy")))
        if kilojoules is not None:
            values["kcal"] = kilojoules / 4.184
    values["alcohol"] = number(found.get("alcohol")) or 0
    return values, liquid


def plausible(n):
    """Complete, physically possible, and the energy matches the macros."""
    if any(n.get(key) is None for key in ("kcal", "fat", "carbs", "protein")):
        return False
    if n["kcal"] > 905 or n["fat"] + n["carbs"] + n["protein"] > 101:
        return False
    if (n["sugars"] or 0) > n["carbs"] + 1 or (n["saturated"] or 0) > n["fat"] + 1:
        return False
    # Alcohol is given in percent by volume: 0.79 g/ml at 7 kcal/g.
    expected = 9 * n["fat"] + 4 * (n["carbs"] + n["protein"]) + 5.5 * n["alcohol"]
    # Sweeteners in the carbohydrates give fewer calories, fibre beside them
    # more; hence the wide margin. It still catches kJ entered as kcal.
    return abs(n["kcal"] - expected) <= max(30, 0.3 * max(n["kcal"], expected))


def name_of(product):
    main = product.get("product_name")
    candidates = [product.get("product_name_hu")]
    if product.get("lang") == "hu":
        candidates.append(main)
    candidates += [product.get("product_name_en"), main, product.get("generic_name_hu")]
    for candidate in candidates:
        name = text(candidate)
        if len(name) > 1:
            # Shouted names read badly in a list.
            return name.capitalize() if name.isupper() and len(name) > 5 else name
    return ""


def brands_of(product):
    seen, result = set(), []
    for brand in text(product.get("brands")).split(","):
        brand = brand.strip()
        if brand and brand.lower() not in seen:
            seen.add(brand.lower())
            result.append(brand)
    return ", ".join(result[:3])


def image_of(product):
    """`front_hu.12`, the part of the picture's address that is not the code."""
    images = product.get("images") or {}
    if "selected" in images:
        fronts = {
            "front_" + language: image
            for language, image in ((images["selected"] or {}).get("front") or {}).items()
        }
    else:
        fronts = {k: v for k, v in images.items() if re.fullmatch("front_[a-z]{2}", k)}
    order = ["front_hu", "front_%s" % product.get("lang"), *sorted(fronts)]
    for key in order:
        rev = (fronts.get(key) or {}).get("rev")
        if rev:
            return "%s.%s" % (key, rev)
    return ""


def unit_of(product, liquid):
    for key in ("serving_quantity_unit", "product_quantity_unit"):
        unit = str(product.get(key) or "").lower()
        if unit in ("g", "ml"):
            return unit
    return "ml" if liquid else "g"


def row_of(product):
    """The product's columns, or None when it does not belong in the list."""
    code = str(product.get("code") or "")
    if not re.fullmatch(r"\d{8,14}", code) or product.get("obsolete"):
        return None
    sold_here = "en:hungary" in (product.get("countries_tags") or [])
    if not sold_here and not (len(code) == 13 and code.startswith("599")):
        return None
    name = name_of(product)
    values, liquid = nutrition(product)
    if not name or not values or not plausible(values):
        return None

    def short(value, digits=2):
        return "" if value is None else "%g" % round(value, digits)

    row = {key: short(values[key], 4 if key == "sodium" else 2) for key in NUTRIENTS}
    row.update(
        code=code,
        name=name,
        brands=brands_of(product),
        quantity=short(number(product.get("product_quantity"))) or "",
        unit=unit_of(product, liquid),
        serving=short(number(product.get("serving_quantity")) or None),
        serving_text=text(product.get("serving_size"))[:60],
        kcal=short(values["kcal"], 0),
        scans=str(int(number(product.get("unique_scans_n")) or 0)),
        image=image_of(product),
    )
    return [row[column] for column in COLUMNS]


def build(lines):
    rows, seen = {}, 0
    for line in lines:
        try:
            product = json.loads(line)
        except ValueError:
            continue
        seen += 1
        row = row_of(product)
        if row:
            rows[row[0]] = row
    return [rows[code] for code in sorted(rows)], seen


def write(path, rows, date):
    header = "#kalorianaplo-termekek\t%d\t%s\t%d" % (FORMAT, date, len(rows))
    body = "\n".join([header, "\t".join(COLUMNS), *("\t".join(row) for row in rows)]) + "\n"
    with open(path, "wb") as file:
        # No name and no time inside, so that equal data gives equal bytes.
        with gzip.GzipFile(filename="", mode="wb", fileobj=file, mtime=0, compresslevel=9) as out:
            out.write(body.encode("utf-8"))


def main():
    parser = argparse.ArgumentParser(description=__doc__.split("\n")[0])
    parser.add_argument("output")
    parser.add_argument("--date", default=datetime.date.today().isoformat())
    parser.add_argument("--minimum", type=int, default=10000, help="fail below this many products")
    arguments = parser.parse_args()
    rows, seen = build(sys.stdin.buffer)
    print("%d products read, %d kept" % (seen, len(rows)))
    if len(rows) < arguments.minimum:
        sys.exit("Too few products: the export was cut short or its layout changed.")
    write(arguments.output, rows, arguments.date)


if __name__ == "__main__":
    main()
