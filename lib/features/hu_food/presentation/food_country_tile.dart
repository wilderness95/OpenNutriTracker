import 'package:flutter/material.dart';
import 'package:opennutritracker/core/utils/locator.dart';
import 'package:opennutritracker/core/utils/off_country.dart';
import 'package:opennutritracker/features/hu_food/data/food_country_store.dart';
import 'package:opennutritracker/features/hu_food/domain/food_country.dart';
import 'package:opennutritracker/features/hu_food/domain/food_country_names.dart';
import 'package:opennutritracker/generated/l10n.dart';

/// Settings → Food databases: the country whose products come first.
class FoodCountryTile extends StatefulWidget {
  const FoodCountryTile({super.key});

  @override
  State<FoodCountryTile> createState() => _FoodCountryTileState();
}

class _FoodCountryTileState extends State<FoodCountryTile> {
  /// Stands for "automatic" in the dialog, where null means dismissed.
  static const _automatic = '';

  @override
  Widget build(BuildContext context) {
    final s = S.of(context);
    final code = FoodCountry.code;
    final name = code == null ? s.notAvailableLabel : _name(code);
    return Semantics(
      identifier: 'food-sources-country',
      child: ListTile(
        leading: const Icon(Icons.public_rounded),
        title: Text(s.foodCountryLabel),
        subtitle: Text(
          FoodCountry.selected == null ? s.foodCountryAutomatic(name) : name,
        ),
        onTap: _pick,
      ),
    );
  }

  String _name(String code) => foodCountryName(
    code,
    hungarian: Localizations.localeOf(context).languageCode == 'hu',
  );

  Future<void> _pick() async {
    final s = S.of(context);
    final codes = OffCountry.countryCodes.toList()
      ..sort((a, b) {
        if (a == 'HU' || b == 'HU') return a == b ? 0 : (a == 'HU' ? -1 : 1);
        return _name(a).compareTo(_name(b));
      });
    final automatic = FoodCountry.automaticCode;
    final picked = await showDialog<String>(
      context: context,
      builder: (dialogContext) => SimpleDialog(
        title: Text(s.foodCountryLabel),
        children: [
          for (final code in [_automatic, ...codes])
            SimpleDialogOption(
              onPressed: () => Navigator.of(dialogContext).pop(code),
              child: Row(
                children: [
                  Icon(
                    (FoodCountry.selected ?? _automatic) == code
                        ? Icons.radio_button_checked_rounded
                        : Icons.radio_button_off_rounded,
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Text(
                      code == _automatic
                          ? s.foodCountryAutomatic(
                              automatic == null
                                  ? s.notAvailableLabel
                                  : _name(automatic),
                            )
                          : _name(code),
                    ),
                  ),
                ],
              ),
            ),
        ],
      ),
    );
    if (picked == null) return;
    final saved = locator<FoodCountryStore>().setCountry(
      picked == _automatic ? null : picked,
    );
    if (mounted) setState(() {});
    await saved;
  }
}
