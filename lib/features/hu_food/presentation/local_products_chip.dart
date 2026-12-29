import 'package:flutter/material.dart';
import 'package:opennutritracker/core/utils/locator.dart';
import 'package:opennutritracker/features/hu_food/data/food_country_store.dart';
import 'package:opennutritracker/features/hu_food/domain/food_country.dart';
import 'package:opennutritracker/features/hu_food/domain/food_country_names.dart';
import 'package:opennutritracker/generated/l10n.dart';

/// Restricts the product search to the chosen country. Not shown when the
/// country is unknown: there would be nothing to restrict to.
class LocalProductsChip extends StatefulWidget {
  /// Called once the choice is in effect, to search again.
  final VoidCallback onChanged;

  const LocalProductsChip({super.key, required this.onChanged});

  @override
  State<LocalProductsChip> createState() => _LocalProductsChipState();
}

class _LocalProductsChipState extends State<LocalProductsChip> {
  @override
  Widget build(BuildContext context) {
    final code = FoodCountry.code;
    if (code == null || FoodCountry.offTag == null) {
      return const SizedBox.shrink();
    }
    final s = S.of(context);
    final hungarian = Localizations.localeOf(context).languageCode == 'hu';
    return Semantics(
      identifier: 'add-meal-only-local-products',
      child: FilterChip(
        label: Text(
          s.foodOnlyLocalLabel(
            code,
            foodCountryName(code, hungarian: hungarian),
          ),
        ),
        // On a phone held sideways the results have only a few lines' height.
        visualDensity: VisualDensity.compact,
        materialTapTargetSize: MaterialTapTargetSize.shrinkWrap,
        selected: FoodCountry.onlyLocal,
        onSelected: _toggle,
      ),
    );
  }

  Future<void> _toggle(bool selected) async {
    final saved = locator<FoodCountryStore>().setOnlyLocal(selected);
    setState(() {});
    widget.onChanged();
    await saved;
  }
}
