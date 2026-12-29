import 'dart:io' show Platform;

import 'package:meta/meta.dart';
import 'package:opennutritracker/core/utils/app_locale.dart';
import 'package:opennutritracker/core/utils/locale_units.dart';
import 'package:opennutritracker/core/utils/off_country.dart';

/// The country whose products the Open Food Facts search favours, and whether
/// it shows only those.
///
/// Read off the widget tree by the search data source and repository, the way
/// [AppLocale] is. `FoodCountryStore` is the one writer: it loads the saved
/// choice at start-up and records every change.
class FoodCountry {
  FoodCountry._();

  static String? _selected;
  static bool _onlyLocal = false;

  /// The ISO code picked in Settings, or null for "automatic".
  static String? get selected => _selected;

  static bool get onlyLocal => _onlyLocal;

  static void apply({required String? selected, required bool onlyLocal}) {
    _selected = selected;
    _onlyLocal = onlyLocal;
  }

  /// The device locale (`en_GB`). Swapped in tests.
  @visibleForTesting
  static String Function() deviceLocale = () => Platform.localeName;

  /// The country in effect, or null when none can be told.
  static String? get code => _selected ?? automaticCode;

  /// The device's country, except that an app read in Hungarian on a device
  /// set to another language means Hungary: an `en_US` phone in Budapest is
  /// far more common than a shopper who needs American products ranked up.
  static String? get automaticCode {
    final device = deviceLocale();
    final country = countryCodeFromLocale(device);
    final known = country != null && OffCountry.tagForCountry(country) != null
        ? country
        : null;
    if (_isHungarian(AppLocale.localeName) && !_isHungarian(device)) {
      return 'HU';
    }
    return known;
  }

  /// The Open Food Facts tag of [code], used to rank its products higher.
  static String? get offTag {
    final country = code;
    return country == null ? null : OffCountry.tagForCountry(country);
  }

  /// The tag a search is restricted to, or null when it is not. Only this
  /// one leaves the device, as part of the query.
  static String? get searchFilterTag => _onlyLocal ? offTag : null;

  static bool _isHungarian(String localeName) =>
      localeName == 'hu' ||
      localeName.startsWith('hu_') ||
      localeName.startsWith('hu-');

  @visibleForTesting
  static void reset() {
    _selected = null;
    _onlyLocal = false;
    deviceLocale = () => Platform.localeName;
  }
}
