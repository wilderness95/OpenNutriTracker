import copy
import gzip
import json
import pathlib
import tempfile
import unittest

import build_products as b

OLD = {
    "code": "5990000000001",
    "lang": "hu",
    "product_name": "TEJFÖL  20%",
    "brands": "Mizo,mizo, Pöttyös",
    "countries_tags": ["en:hungary"],
    "product_quantity": "330",
    "product_quantity_unit": "g",
    "nutriments": {
        "energy-kcal_100g": 206,
        "fat_100g": 20,
        "saturated-fat_100g": "12,9",
        "carbohydrates_100g": 3.5,
        "proteins_100g": 2.8,
        "sodium_100g": 0.04,
    },
    "images": {"front_de": {"rev": "3"}, "front_hu": {"rev": 12}, "1": {}},
    "unique_scans_n": 7,
}
NEW = {
    "code": "20000001",
    "lang": "de",
    "product_name": "Vollmilch",
    "product_name_hu": "Teljes tej",
    "countries_tags": ["en:germany", "en:hungary"],
    "nutrition": {
        "aggregated_set": {
            "per": "100ml",
            "preparation": "as_sold",
            "nutrients": {
                "energy-kj": {"value": 268, "source": "packaging"},
                "fat": {"value": 3.5, "source": "packaging"},
                "carbohydrates": {"value": 4.8, "source": "packaging"},
                "proteins": {"value": 3.4, "source": "packaging"},
                "fiber": {"value": 9, "source": "estimate"},
            },
        }
    },
    "images": {"selected": {"front": {"de": {"rev": "5"}}}},
}


def row(product, **changes):
    product = copy.deepcopy(product)
    product.update(changes)
    columns = b.row_of(product)
    return columns and dict(zip(b.COLUMNS, columns))


class BuildProductsTest(unittest.TestCase):
    def test_old_layout(self):
        got = row(OLD)
        self.assertEqual(got["name"], "Tejföl 20%")
        self.assertEqual(got["brands"], "Mizo, Pöttyös")
        self.assertEqual((got["quantity"], got["unit"]), ("330", "g"))
        self.assertEqual((got["kcal"], got["saturated"], got["sodium"]), ("206", "12.9", "0.04"))
        self.assertEqual((got["sugars"], got["image"], got["scans"]), ("", "front_hu.12", "7"))

    def test_new_layout(self):
        got = row(NEW)
        self.assertEqual(got["name"], "Teljes tej")
        self.assertEqual((got["kcal"], got["unit"]), ("64", "ml"))
        self.assertEqual(got["fiber"], "", "an estimate is not a label")
        self.assertEqual(got["image"], "front_de.5")

    def test_numbers_keep_their_zeros(self):
        round_numbers = {
            "energy-kcal_100g": 240,
            "fat_100g": 20.0,
            "carbohydrates_100g": 10,
            "proteins_100g": 5.004,
            "sodium_100g": 0,
        }
        got = row(OLD, nutriments=round_numbers, product_quantity=1500, serving_quantity="100")
        self.assertEqual(
            [got[k] for k in ("kcal", "fat", "carbs", "protein", "sodium", "quantity", "serving")],
            ["240", "20", "10", "5", "0", "1500", "100"],
        )

    def test_left_out(self):
        self.assertIsNone(row(OLD, code="4000000000001", countries_tags=["en:germany"]))
        self.assertIsNotNone(row(OLD, countries_tags=["en:germany"]), "599 is enough")
        self.assertIsNone(row(OLD, obsolete="on"))
        self.assertIsNone(row(OLD, code="../../x"))
        self.assertIsNone(row(OLD, product_name=" "))
        for wrong in (
            {"energy-kcal_100g": 862},  # kJ in the kcal field
            {"proteins_100g": None},
            {"fat_100g": 98, "energy-kcal_100g": 900},  # more than 100 g
            {"saturated-fat_100g": 30},
        ):
            self.assertIsNone(row(OLD, nutriments={**OLD["nutriments"], **wrong}), wrong)

    def test_alcohol_and_zero_calories_pass(self):
        none = {"fat_100g": 0, "carbohydrates_100g": 0, "proteins_100g": 0}
        self.assertIsNotNone(row(OLD, nutriments={**none, "energy-kcal_100g": 0}))
        vodka = {**none, "energy-kcal_100g": 222, "alcohol_100g": 40}
        self.assertIsNotNone(row(OLD, nutriments=vodka))

    def test_file(self):
        lines = [json.dumps(p) for p in (OLD, NEW, OLD)] + ["{broken"]
        rows, seen = b.build(lines)
        self.assertEqual((len(rows), seen), (2, 3))
        with tempfile.TemporaryDirectory() as folder:
            path = pathlib.Path(folder, "a.gz")
            b.write(path, rows, "2026-12-29")
            written = gzip.decompress(path.read_bytes()).decode().split("\n")
        self.assertEqual(written[0], "#kalorianaplo-termekek\t1\t2026-12-29\t2")
        self.assertTrue(all(line.count("\t") == len(b.COLUMNS) - 1 for line in written[1:4]))


if __name__ == "__main__":
    unittest.main()
