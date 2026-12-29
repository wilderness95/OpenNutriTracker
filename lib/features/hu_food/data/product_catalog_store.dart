import 'dart:async';
import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:http/http.dart' as http;
import 'package:logging/logging.dart';
import 'package:opennutritracker/features/hu_food/domain/product_catalog.dart';
import 'package:path_provider/path_provider.dart';

/// Provides the [ProductCatalog]: the copy the app was built with, or a newer
/// one downloaded since.
///
/// The `Hungarian products` workflow publishes a fresh list every month as an
/// asset of this repository's `hu-food-data` release.
class ProductCatalogStore {
  static const asset = 'assets/hu_food/products.tsv.gz';
  static final downloadUrl = Uri.parse(
    'https://github.com/wilderness95/OpenNutriTracker/releases/download/'
    'hu-food-data/products.tsv.gz',
  );

  /// A list this old has a successor by now.
  static const _maximumAge = Duration(days: 35);
  static const _retryAfter = Duration(days: 7);
  static const _timeout = Duration(seconds: 60);

  final _log = Logger('ProductCatalogStore');
  final http.Client Function() _client;
  final AssetBundle Function() _bundle;
  final Future<Directory> Function() _directory;
  final DateTime Function() _now;

  Future<ProductCatalog>? _catalog;
  Future<bool>? _update;

  ProductCatalogStore({
    http.Client Function()? client,
    AssetBundle Function()? bundle,
    Future<Directory> Function()? directory,
    DateTime Function()? now,
  }) : _client = client ?? http.Client.new,
       _bundle = bundle ?? (() => rootBundle),
       _directory = directory ?? getApplicationSupportDirectory,
       _now = now ?? DateTime.now;

  /// Never throws: without a readable list the search goes on online.
  Future<ProductCatalog> load() => _catalog ??= _load();

  Future<ProductCatalog> _load() async {
    final bundled = await _read(() async {
      final data = await _bundle().load(asset);
      return data.buffer.asUint8List(data.offsetInBytes, data.lengthInBytes);
    });
    final downloaded = await _read(() async {
      final file = await _file();
      return await file.exists() ? await file.readAsBytes() : null;
    });
    // An app update can bring a newer list than the last download.
    return downloaded.date.isAfter(bundled.date) ? downloaded : bundled;
  }

  Future<ProductCatalog> _read(Future<Uint8List?> Function() bytes) async {
    try {
      final found = await bytes();
      if (found != null) return await compute(ProductCatalog.decode, found);
    } catch (error, stackTrace) {
      _log.warning('Could not read a product list', error, stackTrace);
    }
    return ProductCatalog.empty;
  }

  Future<File> _file([String extension = 'gz']) async =>
      File('${(await _directory()).path}/hu_products.$extension');

  /// Looks for a newer list when the present one is over a month old, at most
  /// once a week. Never throws.
  Future<void> updateIfDue() async {
    try {
      final now = _now();
      if (now.difference((await load()).date) < _maximumAge) return;
      final marker = await _file('checked');
      if (await marker.exists() &&
          now.difference(await marker.lastModified()).abs() < _retryAfter) {
        return;
      }
      var answered = true;
      try {
        await update();
      } on http.ClientException {
        answered = false; // Offline: the next search tries again.
        rethrow;
      } on TimeoutException {
        answered = false;
        rethrow;
      } finally {
        if (answered) {
          await marker.create(recursive: true);
          await marker.setLastModified(now);
        }
      }
    } catch (error, stackTrace) {
      _log.info('No newer product list', error, stackTrace);
    }
  }

  /// Downloads the published list and returns whether it is newer. Throws
  /// when it cannot be had.
  Future<bool> update() =>
      _update ??= _download().whenComplete(() => _update = null);

  Future<bool> _download() async {
    final client = _client();
    final Uint8List bytes;
    try {
      final response = await client.get(downloadUrl).timeout(_timeout);
      if (response.statusCode != 200) {
        throw HttpException('${response.statusCode}', uri: downloadUrl);
      }
      bytes = response.bodyBytes;
    } finally {
      client.close();
    }
    final fresh = await compute(ProductCatalog.decode, bytes);
    if (!fresh.date.isAfter((await load()).date)) return false;
    final part = await _file('part');
    await part.parent.create(recursive: true);
    await part.writeAsBytes(bytes, flush: true);
    await part.rename((await _file()).path);
    _catalog = Future.value(fresh);
    return true;
  }
}
