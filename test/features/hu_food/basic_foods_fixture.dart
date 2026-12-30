import 'dart:convert';
import 'dart:io';

import 'package:opennutritracker/features/hu_food/domain/basic_foods.dart';

String basicFood(
  int id,
  String name, {
  String aliases = '',
  String source = 'hu_basic',
  String unit = 'g',
  String portions = '',
}) => [
  '$id',
  name,
  aliases,
  source,
  unit,
  portions,
  ...'76 0.1 0 0 0.1 15 0.8 1.3 2 0 2 400 20 6 0.4 0.3 50 1 17 0 0.3 0 1.2'
      .split(' '),
].join('\t');

/// A food list as `tool/hu_food/build_basics.py` writes it.
List<int> basicFoodsBytes(List<String> foods) => gzip.encode(
  utf8.encode(
    '${['#kalorianaplo-alapetelek\t1\t${foods.length}', BasicFoods.columns.replaceAll(' ', '\t'), ...foods].join('\n')}\n',
  ),
);
