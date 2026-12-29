import 'package:flutter/material.dart';
import 'package:intl/intl.dart';
import 'package:logging/logging.dart';
import 'package:opennutritracker/core/utils/locator.dart';
import 'package:opennutritracker/features/hu_food/data/product_catalog_store.dart';
import 'package:opennutritracker/features/hu_food/domain/product_catalog.dart';
import 'package:opennutritracker/generated/l10n.dart';

/// Settings → Food databases: the products kept on the phone. A tap looks for
/// a newer list.
class ProductCatalogTile extends StatefulWidget {
  const ProductCatalogTile({super.key});

  @override
  State<ProductCatalogTile> createState() => _ProductCatalogTileState();
}

class _ProductCatalogTileState extends State<ProductCatalogTile> {
  final _log = Logger('ProductCatalogTile');
  ProductCatalog? _catalog;
  bool _busy = false;

  ProductCatalogStore get _store => locator<ProductCatalogStore>();

  @override
  void initState() {
    super.initState();
    _show();
  }

  Future<void> _show() async {
    final catalog = await _store.load();
    if (mounted) setState(() => _catalog = catalog);
  }

  @override
  Widget build(BuildContext context) {
    final s = S.of(context);
    final locale = Localizations.localeOf(context).toLanguageTag();
    final catalog = _catalog;
    return Semantics(
      identifier: 'food-sources-local-products',
      child: ListTile(
        leading: const Icon(Icons.inventory_2_outlined),
        title: Text(s.localProductsLabel),
        subtitle: catalog == null
            ? null
            : Text(
                s.localProductsSubtitle(
                  NumberFormat.decimalPattern(locale).format(catalog.length),
                  DateFormat.yMMMd(locale).format(catalog.date),
                ),
              ),
        trailing: _busy
            ? const SizedBox.square(
                dimension: 24,
                child: CircularProgressIndicator(strokeWidth: 2),
              )
            : const Icon(Icons.refresh_rounded),
        onTap: _busy ? null : _update,
      ),
    );
  }

  Future<void> _update() async {
    final s = S.of(context);
    final messenger = ScaffoldMessenger.of(context);
    setState(() => _busy = true);
    var message = s.localProductsUpdateFailedLabel;
    try {
      message = await _store.update()
          ? s.localProductsUpdatedLabel
          : s.localProductsUpToDateLabel;
      await _show();
    } catch (error, stackTrace) {
      _log.warning('Could not update the products', error, stackTrace);
    }
    if (mounted) setState(() => _busy = false);
    messenger.showSnackBar(SnackBar(content: Text(message)));
  }
}
