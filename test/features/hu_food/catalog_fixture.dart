import 'dart:convert';
import 'dart:io';

const _columns =
    'code\tname\tbrands\tquantity\tunit\tserving\tserving_text\tkcal\tfat\t'
    'saturated\tcarbs\tsugars\tfiber\tprotein\tsodium\tscans\timage';

String product(String code, String name, {String brand = '', int scans = 0}) =>
    '$code\t$name\t$brand\t330\tg\t30\t30 g\t206\t20\t\t3.5\t3.5\t\t2.8\t0.04\t'
    '$scans\tfront_hu.12';

/// A product list as `tool/hu_food/build_products.py` writes it.
List<int> catalogBytes(
  List<String> products, {
  String date = '2026-12-29',
}) => gzip.encode(
  utf8.encode(
    '${['#kalorianaplo-termekek\t1\t$date\t${products.length}', _columns, ...products].join('\n')}\n',
  ),
);
