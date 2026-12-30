#!/usr/bin/env python3
"""Builds assets/hu_food/basics.tsv.gz: foods without a brand and Hungarian dishes.

    pip install openpyxl
    python3 tool/hu_food/build_basics.py BLS_4_0_2025_DE.zip assets/hu_food/basics.tsv.gz

The zip is on https://blsdb.de/download. What goes into the list stands in
basics.txt, ingredients.txt and dishes.txt next to this script, each of which
begins with a description of its lines.

The nutrients are derived from the Bundeslebensmittelschlüssel, CC BY 4.0:
Max Rubner-Institut (2025): Bundeslebensmittelschlüssel (BLS), Version 4.0 –
Deutsche Nährstoffdatenbank. Karlsruhe. DOI: 10.25826/Data20251217-134202-0

The file is a gzipped table. Line 1: `#kalorianaplo-alapetelek`, the format and
the number of foods. Line 2: the columns. Then a food per line, nutrients per
100 g (or ml, see the column `unit`), empty where unknown.
"""

import argparse
import gzip
import io
import pathlib
import re
import sys
import zipfile

# Raised when a column changes: the app skips a file it does not understand.
FORMAT = 1
# The app's names for the nutrients, with the table's codes for them.
NUTRIENTS = {
    "energy_kcal": "ENERCC",
    "fat": "FAT",
    "saturated_fat": "FASAT",
    "monounsaturated_fat": "FAMS",
    "polyunsaturated_fat": "FAPU",
    "carbohydrates": "CHO",
    "sugars": "SUGAR",
    "fiber": "FIBT",
    "proteins": "PROT625",
    "cholesterol": "CHORL",
    "sodium": "NA",
    "potassium": "K",
    "magnesium": "MG",
    "calcium": "CA",
    "iron": "FE",
    "zinc": "ZN",
    "phosphorus": "P",
    "vitamin_a": "VITAA",
    "vitamin_c": "VITC",
    "vitamin_d": "VITD",
    "vitamin_b6": "VITB6",
    "vitamin_b12": "VITB12",
    "niacin": "NIA",
}
COLUMNS = ["id", "name", "aliases", "source", "unit", "portions", *NUTRIENTS]
LABEL = (
    "energy_kcal fat saturated_fat carbohydrates sugars fiber proteins sodium"
).split()
# Cooking destroys an amount nobody can tell from a recipe.
LOST_IN_COOKING = {"vitamin_a", "vitamin_c", "vitamin_b6", "niacin"}
# Carbohydrates with less energy than others.
SWEETENERS = {"Xilit"}
# Where the values come from; the app shows a name for each.
FOOD, LABELLED, DISH = "hu_basic", "hu_label", "hu_dish"
HERE = pathlib.Path(__file__).parent


def amount(value):
    """A cell of the table: "-" is unknown, "<LOQ" and "TR" too little to count."""
    if isinstance(value, (int, float)):
        return float(value)
    return 0.0 if value and value != "-" else None


def table(rows):
    """The nutrients of every food of the BLS by its code."""
    rows = iter(rows)
    codes = [str(cell or "").split(" ")[0] for cell in next(rows)]
    places = {name: codes.index(code) for name, code in NUTRIENTS.items()}
    foods = {}
    for row in rows:
        values = {name: amount(row[place]) for name, place in places.items()}
        if values["vitamin_b6"] is not None:
            values["vitamin_b6"] /= 1000  # in µg there, in mg here
        foods[row[0]] = values
    return foods


def read_bls(path):
    import openpyxl  # only needed here, so that the tests run without it

    with zipfile.ZipFile(path) as archive:
        [name] = [n for n in archive.namelist() if re.search(r"_Daten_\d+_DE\.xlsx$", n)]
        book = openpyxl.load_workbook(io.BytesIO(archive.read(name)), read_only=True)
        return table(book.worksheets[0].iter_rows(values_only=True))


def mix(parts, total, tolerance=0.0):
    """Nutrients of 100 g made of `parts`, pairs of values and grams.

    A nutrient is unknown if it is in more than `tolerance` of the weight.
    """
    result = {}
    for name in NUTRIENTS:
        unknown = sum(grams for values, grams in parts if values[name] is None)
        result[name] = (
            None
            if unknown > tolerance * total
            else sum((values[name] or 0) * grams for values, grams in parts) / total
        )
    return result


def values_of(text, bls):
    """The nutrients a line asks for, and which of the sources they are from."""
    if text.startswith("~"):
        numbers = [float(n) if n else None for n in text[1:].split(";")]
        if len(numbers) != len(LABEL):
            raise ValueError("%s: %d values" % (text, len(numbers)))
        values = dict.fromkeys(NUTRIENTS) | dict(zip(LABEL, numbers))
        # Labels state the salt in g; the app counts sodium in mg.
        values["sodium"] *= 400
        return values, LABELLED
    parts = []
    for part in text.split("+"):
        code, _, share = part.partition("*")
        parts.append((bls[code], float(share or 1)))
    return mix(parts, 1), FOOD


def lines_of(text, count):
    """The fields of every line that is not a heading or a comment."""
    for line in text.splitlines():
        if not line.strip() or line.startswith("#"):
            continue
        fields = [field.strip() for field in line.split("|")]
        if len(fields) != count or not all(fields[:1] + fields[-1:]):
            raise ValueError("Not %d fields: %s" % (count, line))
        yield fields


def portions_of(text):
    """The unit the food is counted in, and its portions without it."""
    unit = "ml" if re.search(r"\dml(;|$)", text) else "g"
    portions = text.replace("ml", "") if unit == "ml" else text
    for portion in portions.split(";"):
        if not re.fullmatch(r"[^=]+=\d+(\.\d+)?", portion):
            raise ValueError("Not a portion: %s" % text)
    return unit, portions


def plausible(n):
    """Physically possible, and not less energy than the macros give.

    More is possible: the table has no column for alcohol in the app.
    """
    expected = (
        9 * n["fat"] + 4 * (n["carbohydrates"] + n["proteins"]) + 2 * (n["fiber"] or 0)
    )
    return (
        0 <= n["energy_kcal"] <= 905
        and n["fat"] + n["carbohydrates"] + n["proteins"] <= 101
        and (n["sugars"] or 0) <= n["carbohydrates"] + 0.5
        and (n["saturated_fat"] or 0) <= n["fat"] + 0.5
        and expected - n["energy_kcal"] <= max(12, 0.12 * expected)
    )


def build(bls, basics, ingredients, dishes):
    foods = []
    for number, name, aliases, values, portions in lines_of(basics, 5):
        nutrients, source = values_of(values, bls)
        foods.append((number, name, aliases, source, portions, nutrients))
    known = {name: values_of(values, bls)[0] for name, values in lines_of(ingredients, 2)}
    for number, name, aliases, cooked, portions, recipe in lines_of(dishes, 6):
        parts = []
        for ingredient in recipe.split(","):
            what, grams = ingredient.strip().rsplit(" ", 1)
            parts.append((known[what], float(grams)))
        nutrients = mix(parts, float(cooked), tolerance=0.1)
        nutrients.update(dict.fromkeys(LOST_IN_COOKING))
        foods.append((number, name, aliases, DISH, portions, nutrients))

    rows, numbers, names = [], set(), set()
    for number, name, aliases, source, portions, nutrients in foods:
        if int(number) in numbers or name.lower() in names:
            raise ValueError("Twice in the list: %s %s" % (number, name))
        numbers.add(int(number))
        names.add(name.lower())
        if name not in SWEETENERS and not plausible(nutrients):
            raise ValueError("Hard to believe: %s %s" % (name, nutrients))
        unit, portions = portions_of(portions)
        rows.append(
            [number, name, aliases, source, unit, portions]
            + ["" if v is None else "%g" % float("%.3g" % v) for v in nutrients.values()]
        )
    return rows


def write(path, rows):
    header = "#kalorianaplo-alapetelek\t%d\t%d" % (FORMAT, len(rows))
    body = "\n".join([header, "\t".join(COLUMNS), *("\t".join(row) for row in rows)]) + "\n"
    with open(path, "wb") as file:
        # No name and no time inside, so that equal data gives equal bytes.
        with gzip.GzipFile(filename="", mode="wb", fileobj=file, mtime=0, compresslevel=9) as out:
            out.write(body.encode("utf-8"))


def main():
    parser = argparse.ArgumentParser(description=__doc__.split("\n")[0])
    parser.add_argument("bls", help="the downloaded BLS_4_0_2025_DE.zip")
    parser.add_argument("output")
    arguments = parser.parse_args()
    lists = [
        (HERE / name).read_text(encoding="utf-8")
        for name in ("basics.txt", "ingredients.txt", "dishes.txt")
    ]
    rows = build(read_bls(arguments.bls), *lists)
    print("%d foods" % len(rows))
    write(arguments.output, rows)


if __name__ == "__main__":
    sys.exit(main())
