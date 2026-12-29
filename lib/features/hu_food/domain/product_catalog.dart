import 'dart:convert';
import 'dart:io' show gzip;
import 'dart:math' show log;

import 'package:opennutritracker/features/add_meal/domain/entity/meal_entity.dart';
import 'package:opennutritracker/features/add_meal/domain/entity/meal_nutriments_entity.dart';
import 'package:opennutritracker/features/hu_food/domain/fold_accents.dart';

/// Products sold in Hungary, searchable without a network.
///
/// Made from Open Food Facts by `tool/hu_food/build_products.py`, which also
/// describes the file. Everything stays in memory: some 12,000 short lines,
/// which a plain scan answers from in a few milliseconds.
class ProductCatalog {
  static const _magic = '#kalorianaplo-termekek';
  static const _format = '1';
  static const _columns =
      'code name brands quantity unit serving serving_text kcal fat saturated '
      'carbs sugars fiber protein sodium scans image';

  static final empty = ProductCatalog._(DateTime(0), const [], const []);

  /// The day of the Open Food Facts export.
  final DateTime date;

  /// The file's lines, sorted by barcode.
  final List<String> _rows;

  /// What the search reads: `| tejfol 20 | mizo |`, name before brand.
  final List<String> _texts;

  ProductCatalog._(this.date, this._rows, this._texts);

  int get length => _rows.length;

  /// Reads the gzipped file. Throws a [FormatException] for one this version
  /// of the app does not understand.
  factory ProductCatalog.decode(List<int> bytes) {
    final lines = const LineSplitter().convert(utf8.decode(gzip.decode(bytes)));
    final header = lines.isEmpty ? const <String>[] : lines.first.split('\t');
    if (header.length != 4 ||
        header[0] != _magic ||
        header[1] != _format ||
        int.tryParse(header[3]) != lines.length - 2 ||
        lines[1] != _columns.replaceAll(' ', '\t')) {
      throw const FormatException('Not a product list this app can read');
    }
    final rows = lines.sublist(2);
    return ProductCatalog._(DateTime.parse(header[2]), rows, [
      for (final row in rows) _searchText(row),
    ]);
  }

  static String _searchText(String row) {
    final fields = row.split('\t');
    return '| ${_words(fields[1]).join(' ')} | ${_words(fields[2]).join(' ')} |';
  }

  static final _separators = RegExp('[^a-z0-9]+');

  static List<String> _words(String text) => [
    for (final word in foldAccents(text).split(_separators))
      if (word.isNotEmpty) word,
  ];

  /// Products containing every word of [query], best first: whole words
  /// before beginnings before fragments, the name before the brand, and
  /// among equals what people scan most.
  List<MealEntity> search(String query, {int limit = 30}) {
    final words = _words(query);
    if (words.isEmpty) return const [];
    final hits = <(double, int)>[];
    for (var i = 0; i < _texts.length; i++) {
      final score = _score(_texts[i], words);
      if (score == null) continue;
      hits.add((score + _popularity(_rows[i]), i));
    }
    hits.sort((a, b) {
      final byScore = b.$1.compareTo(a.$1);
      return byScore != 0 ? byScore : a.$2.compareTo(b.$2);
    });
    return [for (final (_, i) in hits.take(limit)) _meal(_rows[i])];
  }

  static double? _score(String text, List<String> words) {
    final nameEnd = text.indexOf('|', 1);
    var score = 0.0;
    for (final word in words) {
      var at = text.indexOf(' $word ');
      double worth = 6;
      if (at < 0) {
        at = text.indexOf(' $word');
        worth = 4;
      }
      if (at < 0) {
        // One or two letters inside a word say nothing.
        if (word.length < 3) return null;
        at = text.indexOf(word);
        worth = 2;
      }
      if (at < 0) return null;
      score += at < nameEnd ? worth : worth * 0.6;
    }
    score /= words.length;
    if (text.startsWith('| ${words.first}')) score += 1;
    // "Tejföl 20%" before "Tejfölös-hagymás burgonyachips".
    return score - nameEnd / 100;
  }

  static double _popularity(String row) {
    final end = row.lastIndexOf('\t');
    final scans = int.parse(
      row.substring(row.lastIndexOf('\t', end - 1) + 1, end),
    );
    return log(1 + scans) / 3;
  }

  /// The product with this barcode. Shops' scanners and Open Food Facts
  /// disagree about leading zeros, so those do not count.
  MealEntity? byBarcode(String barcode) {
    final code = barcode.trim();
    if (code.isEmpty) return null;
    final stripped = code.replaceFirst(RegExp('^0+'), '');
    for (final candidate in {
      code,
      stripped,
      for (final length in const [8, 12, 13, 14])
        if (stripped.length < length) stripped.padLeft(length, '0'),
    }) {
      final row = _find(candidate);
      if (row != null) return _meal(row);
    }
    return null;
  }

  String? _find(String code) {
    final prefix = '$code\t';
    var low = 0;
    var high = _rows.length;
    while (low < high) {
      final middle = (low + high) >> 1;
      if (_rows[middle].compareTo(prefix) < 0) {
        low = middle + 1;
      } else {
        high = middle;
      }
    }
    return low < _rows.length && _rows[low].startsWith(prefix)
        ? _rows[low]
        : null;
  }

  /// Marked as not detailed: the app then fetches the current record with its
  /// vitamins and minerals when the product is opened, if there is a network.
  static MealEntity _meal(String row) {
    final f = row.split('\t');
    String? text(int i) => f[i].isEmpty ? null : f[i];
    double? value(int i) => double.tryParse(f[i]);
    final sodium = value(14);
    final image = text(16);
    final imageBase = image == null
        ? null
        : 'https://images.openfoodfacts.org/images/products/'
              '${_imageFolder(f[0])}/$image';
    return MealEntity(
      code: f[0],
      name: f[1],
      brands: text(2),
      thumbnailImageUrl: imageBase == null ? null : '$imageBase.100.jpg',
      mainImageUrl: imageBase == null ? null : '$imageBase.400.jpg',
      url: 'https://world.openfoodfacts.org/product/${f[0]}',
      mealQuantity: text(3),
      mealUnit: f[4],
      servingQuantity: value(5),
      servingUnit: f[4],
      servingSize: text(6),
      nutriments: MealNutrimentsEntity(
        energyKcal100: value(7),
        fat100: value(8),
        saturatedFat100: value(9),
        carbohydrates100: value(10),
        sugars100: value(11),
        fiber100: value(12),
        proteins100: value(13),
        // The entity counts minerals in milligrams.
        sodium100: sodium == null ? null : sodium * 1000,
      ),
      source: MealSourceEntity.off,
    );
  }

  static String _imageFolder(String code) {
    final c = code.padLeft(13, '0');
    return '${c.substring(0, 3)}/${c.substring(3, 6)}/${c.substring(6, 9)}/'
        '${c.substring(9)}';
  }
}
