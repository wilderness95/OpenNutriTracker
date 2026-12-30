import 'package:flutter/material.dart';
import 'package:intl/intl.dart';
import 'package:opennutritracker/core/utils/locator.dart';
import 'package:opennutritracker/core/utils/safe_url_launcher.dart';
import 'package:opennutritracker/features/add_meal/data/data_sources/sp_food_data_source.dart';
import 'package:opennutritracker/features/hu_food/data/basic_foods_data_source.dart';
import 'package:opennutritracker/features/hu_food/domain/basic_food_sources.dart';
import 'package:opennutritracker/features/hu_food/domain/basic_foods.dart';
import 'package:opennutritracker/generated/l10n.dart';
import 'package:url_launcher/url_launcher.dart';

/// Settings → Food databases: the basic foods and dishes kept on the phone,
/// with the credit their licence asks for. A tap opens the source's website.
class BasicFoodsTile extends StatefulWidget {
  const BasicFoodsTile({super.key});

  @override
  State<BasicFoodsTile> createState() => _BasicFoodsTileState();
}

class _BasicFoodsTileState extends State<BasicFoodsTile> {
  final Future<BasicFoods> _foods =
      (locator<SpFoodDataSource>() as BasicFoodsDataSource).load();

  @override
  Widget build(BuildContext context) {
    final s = S.of(context);
    final locale = Localizations.localeOf(context).toLanguageTag();
    return Semantics(
      identifier: 'food-sources-basic-foods',
      child: ListTile(
        leading: const Icon(Icons.restaurant_rounded),
        title: Text(s.basicFoodsLabel),
        subtitle: FutureBuilder(
          future: _foods,
          builder: (context, snapshot) => Text(
            s.basicFoodsSubtitle(
              NumberFormat.decimalPattern(
                locale,
              ).format(snapshot.data?.length ?? 0),
            ),
          ),
        ),
        trailing: const Icon(Icons.open_in_new_rounded),
        onTap: _openWebsite,
      ),
    );
  }

  Future<void> _openWebsite() async {
    final messenger = ScaffoldMessenger.of(context);
    final errorText = S.of(context).errorOpeningBrowser;
    final url = BasicFoodSources.websites[BasicFoodSources.food]!;
    if (await tryLaunchExternalUrl(url, mode: LaunchMode.inAppBrowserView)) {
      return;
    }
    messenger.showSnackBar(SnackBar(content: Text(errorText)));
  }
}
