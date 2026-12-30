import gzip
import pathlib
import tempfile
import unittest

import build_basics as b


def sheet(*foods):
    """The BLS table: a column per nutrient and one the script has no use for."""
    codes = ["Code", "Name", "Name EN", "ASH", *b.NUTRIENTS.values()]
    head = [code if len(code) > 4 and code.islower() else code + " x [g/100g]" for code in codes]
    head[0] = "BLS Code"
    return [head] + [[code, "", "", 1, *values] for code, values in foods]


def values(**given):
    return [given.get(name, 0) for name in b.NUTRIENTS]


FLOUR = values(energy_kcal=350, fat=1, carbohydrates=72, proteins=10, fiber=4, vitamin_c="-")
OIL = values(energy_kcal=900, fat=100, vitamin_b6=500, sodium="<LOQ")
WATER = values()
BLS = b.table(sheet(("C1", FLOUR), ("Q1", OIL), ("N1", WATER)))

INGREDIENTS = """
# a comment
liszt|C1
olaj|Q1
víz|N1
ismeretlen|~100;0;0;25;0;;0;1
"""


def build(basics="", dishes=""):
    rows = b.build(BLS, basics, INGREDIENTS, dishes)
    return [dict(zip(b.COLUMNS, row)) for row in rows]


class TableTest(unittest.TestCase):
    def test_cells(self):
        self.assertEqual(b.amount(1.5), 1.5)
        self.assertEqual(b.amount("TR"), 0)
        self.assertEqual(b.amount("<LOD or <LOQ"), 0)
        self.assertIsNone(b.amount("-"))
        self.assertIsNone(b.amount(None))
        self.assertIsNone(BLS["C1"]["vitamin_c"])
        self.assertEqual(BLS["Q1"]["vitamin_b6"], 0.5)


class BasicsTest(unittest.TestCase):
    def test_food_of_the_table(self):
        [row] = build("## Heading\n1|Liszt|finomliszt|C1|1 evőkanál=10;1 bögre=130\n")
        self.assertEqual(row["name"], "Liszt")
        self.assertEqual(row["aliases"], "finomliszt")
        self.assertEqual(row["source"], b.FOOD)
        self.assertEqual(row["unit"], "g")
        self.assertEqual(row["portions"], "1 evőkanál=10;1 bögre=130")
        self.assertEqual(row["energy_kcal"], "350")
        self.assertEqual(row["vitamin_c"], "")

    def test_drink_and_mix(self):
        [row] = build("1|Leves||C1*0.1+Q1*0.05|1 pohár=200ml\n")
        self.assertEqual(row["unit"], "ml")
        self.assertEqual(row["portions"], "1 pohár=200")
        self.assertEqual(row["energy_kcal"], "80")
        self.assertEqual(row["fat"], "5.1")

    def test_label(self):
        [row] = build("1|Párizsi||~207;17;7;1.4;0.5;;11;2|1 szelet=15\n")
        self.assertEqual(row["source"], b.LABELLED)
        self.assertEqual(row["sodium"], "800")
        self.assertEqual(row["fiber"], "")
        self.assertEqual(row["iron"], "")

    def test_mistakes_stop_the_build(self):
        good = "1|Liszt||C1|1 evőkanál=10\n"
        for bad in (
            good + "1|Olaj||Q1|1 evőkanál=10\n",
            good + "2|liszt||Q1|1 evőkanál=10\n",
            "1|Liszt||C1\n",
            "1|Liszt||C1|\n",
            "1|Liszt||C1|1 evőkanál\n",
            "1|Liszt||~350;1\n",
            "1|Párizsi||~20;17;7;1.4;0.5;;11;2|1 szelet=15\n",
        ):
            with self.assertRaises(ValueError, msg=bad):
                build(bad)
        with self.assertRaises(KeyError):
            build("1|Liszt||X9|1 evőkanál=10\n")


class DishTest(unittest.TestCase):
    def test_cooking_takes_water_and_vitamins(self):
        [row] = build(dishes="900001|Lepény|laska|200|1 darab=50|liszt 100, olaj 10, víz 150\n")
        self.assertEqual(row["source"], b.DISH)
        self.assertEqual(row["energy_kcal"], "220")
        self.assertEqual(row["carbohydrates"], "36")
        self.assertEqual(row["vitamin_b6"], "")

    def test_little_of_an_unknown_value_does_not_matter(self):
        recipe = "900001|Lepény||100|1 darab=50|liszt 60, ismeretlen %d\n"
        self.assertEqual(build(dishes=recipe % 5)[0]["iron"], "0")
        self.assertEqual(build(dishes=recipe % 40)[0]["iron"], "")

    def test_unknown_ingredient(self):
        with self.assertRaises(KeyError):
            build(dishes="900001|Lepény||100|1 darab=50|korpa 60\n")


class ListsTest(unittest.TestCase):
    """The lists next to the script, as far as that goes without the table."""

    def test_read_and_match(self):
        def lines(name, count):
            return list(b.lines_of((b.HERE / name).read_text(encoding="utf-8"), count))

        basics, dishes = lines("basics.txt", 5), lines("dishes.txt", 6)
        ingredients = {line[0] for line in lines("ingredients.txt", 2)}
        numbers = [int(line[0]) for line in basics + dishes]
        self.assertEqual(len(numbers), len(set(numbers)))
        self.assertTrue(all(number < 900000 for number in numbers[: len(basics)]))
        used = {part.strip().rsplit(" ", 1)[0] for line in dishes for part in line[5].split(",")}
        self.assertEqual(used, ingredients)


class WriteTest(unittest.TestCase):
    def test_file(self):
        rows = b.build(BLS, "1|Liszt||C1|1 evőkanál=10\n", INGREDIENTS, "")
        with tempfile.TemporaryDirectory() as folder:
            path = pathlib.Path(folder) / "basics.tsv.gz"
            b.write(path, rows)
            first = path.read_bytes()
            b.write(path, rows)
            self.assertEqual(path.read_bytes(), first)
            lines = gzip.decompress(first).decode("utf-8").splitlines()
        self.assertEqual(lines[0], "#kalorianaplo-alapetelek\t1\t1")
        self.assertEqual(lines[1].split("\t"), b.COLUMNS)
        self.assertEqual(len(lines), 3)


if __name__ == "__main__":
    unittest.main()
