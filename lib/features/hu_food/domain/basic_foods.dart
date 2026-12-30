import 'dart:convert';
import 'dart:io' show gzip;

import 'package:collection/collection.dart';
import 'package:opennutritracker/features/add_meal/data/dto/sp/sp_const.dart';
import 'package:opennutritracker/features/add_meal/data/dto/sp/sp_food_dto.dart';
import 'package:opennutritracker/features/add_meal/domain/entity/meal_portion_entity.dart';
import 'package:opennutritracker/features/hu_food/domain/phone_search.dart';

/// Unbranded foods and Hungarian dishes under their Hungarian names,
/// searchable without a network.
///
/// Made by `tool/hu_food/build_basics.py`, which also describes the file. The
/// rows come out as the records of upstream's food backend, which this fork
/// has none of, so that everything built on those works with them.
class BasicFoods {
  static const _magic = '#kalorianaplo-alapetelek';
  static const _format = '1';
  static const columns =
      'id name aliases source unit portions energy_kcal fat saturated_fat '
      'monounsaturated_fat polyunsaturated_fat carbohydrates sugars fiber '
      'proteins cholesterol sodium potassium magnesium calcium iron zinc '
      'phosphorus vitamin_a vitamin_c vitamin_d vitamin_b6 vitamin_b12 niacin';
  static final _columns = columns.split(' ');

  static final empty = BasicFoods._(const []);

  /// In the order of the file: the usual form of a food before its others.
  final List<_Row> _rows;
  late final Map<int, _Row> _byId = {for (final row in _rows) row.id: row};

  BasicFoods._(this._rows);

  int get length => _rows.length;

  Iterable<SpFoodDTO> get all => _rows.map((row) => row.toFood());

  /// Reads the gzipped file. Throws a [FormatException] for one this version
  /// of the app does not understand.
  factory BasicFoods.decode(List<int> bytes) {
    final lines = const LineSplitter().convert(utf8.decode(gzip.decode(bytes)));
    final header = lines.isEmpty ? const <String>[] : lines.first.split('\t');
    if (header.length != 3 ||
        header[0] != _magic ||
        header[1] != _format ||
        int.tryParse(header[2]) != lines.length - 2 ||
        lines[1] != _columns.join('\t')) {
      throw const FormatException('Not a food list this app can read');
    }
    final rows = [for (final line in lines.skip(2)) line.split('\t')];
    if (rows.any((row) => row.length != _columns.length)) {
      throw const FormatException('A food with missing columns');
    }
    return BasicFoods._([for (final row in rows) _Row(row)]);
  }

  /// Foods containing every word of [query], best first, and among equals in
  /// the order of the file. A fragment ("kemel" in "csirkemell") counts only
  /// when there is nothing better.
  ///
  /// A food found by another of its names shows that one first: "Krumpli
  /// (burgonya), főtt".
  List<SpFoodDTO> search(String query, {int limit = 40}) {
    final words = searchWords(query);
    if (words.isEmpty) return const [];
    final hits = <(double, int, bool)>[];
    for (var i = 0; i < _rows.length; i++) {
      final hit = searchScore(_rows[i].text, words, restWorth: 0.95);
      if (hit != null) hits.add((hit.score, i, hit.inside));
    }
    if (hits.any((hit) => !hit.$3)) hits.removeWhere((hit) => hit.$3);
    hits.sort((a, b) {
      final byScore = b.$1.compareTo(a.$1);
      return byScore != 0 ? byScore : a.$2.compareTo(b.$2);
    });
    return [
      for (final (_, i, _) in hits.take(limit)) _rows[i].toFood(foundBy: words),
    ];
  }

  /// The ways to count each of [ids], for those that have any.
  Map<int, List<MealPortionEntity>> portionsOf(Iterable<int> ids) => {
    for (final id in ids)
      if (_byId[id]?.portions case final own? when own.isNotEmpty) id: own,
  };

  /// "1 szelet (35 g)" for each of [ids], for those that have a portion.
  Map<int, String> servingsOf(Iterable<int> ids) => {
    for (final id in ids) id: ?_byId[id]?.serving,
  };
}

class _Row {
  final List<String> _fields;
  final int id;
  final String text;

  _Row(this._fields)
    : id = int.parse(_fields[0]),
      text = searchText(_fields[1], _fields[2]);

  String get _name => _fields[1];

  /// `1 szelet=35;1 vékony szelet=25`
  late final List<MealPortionEntity> portions = [
    for (final portion in _fields[5].split(';'))
      if (portion.split('=') case [final label, final grams])
        MealPortionEntity(
          label: label,
          gramWeight: double.parse(grams),
          localized: true,
        ),
  ];

  String? get serving {
    final portion = portions.firstOrNull;
    if (portion == null) return null;
    final amount = portion.gramWeight;
    return '${portion.label} '
        '(${amount % 1 == 0 ? amount.round() : amount} ${_fields[4]})';
  }

  SpFoodDTO toFood({List<String> foundBy = const []}) => SpFoodDTO.fromJson({
    SPConst.foodId: id,
    SPConst.foodName: _nameFor(foundBy),
    SPConst.foodSource: _fields[3],
    // The record has no place for the unit, and the app no use for this one.
    SPConst.foodSourceCode: _fields[4],
    SPConst.servingSize: portions.firstOrNull?.label,
    SPConst.servingGramWeight: portions.firstOrNull?.gramWeight,
    for (var i = 6; i < _fields.length; i++)
      '${BasicFoods._columns[i]}_100': double.tryParse(_fields[i]),
  });

  String _nameFor(List<String> words) {
    if (words.isEmpty || _fields[2].isEmpty) return _name;
    final own = searchText(_name, '');
    final missing = [
      for (final word in words)
        if (!own.contains(word)) word,
    ];
    final aliases = _fields[2].split(', ');
    final asked = words.join(' ');
    final alias =
        aliases.firstWhereOrNull(
          (alias) => searchWords(alias).join(' ') == asked,
        ) ??
        (missing.isEmpty
            ? null
            : aliases.firstWhereOrNull(
                (alias) => missing.every(searchText(alias, '').contains),
              ));
    if (alias == null) return _name;
    final title = _name.split(',').first;
    return '${alias[0].toUpperCase()}${alias.substring(1)} '
        '(${title[0].toLowerCase()}${title.substring(1)})'
        '${_name.substring(title.length)}';
  }
}
