import 'package:equatable/equatable.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:logging/logging.dart';
import 'package:opennutritracker/core/utils/hive_db_provider.dart';
import 'package:opennutritracker/features/hu_body/data/body_store.dart';
import 'package:opennutritracker/features/hu_body/domain/body_part.dart';

class BodyState extends Equatable {
  /// Oldest first; only parts that were measured.
  final Map<BodyPart, List<BodyReading>> readings;
  final Map<BodyPart, double> goals;

  const BodyState({this.readings = const {}, this.goals = const {}});

  double? latest(BodyPart part) => readings[part]?.last.cm;

  /// What [part] measured on [day], if anything.
  double? on(BodyPart part, DateTime day) {
    for (final reading in readings[part] ?? const <BodyReading>[]) {
      if (reading.day == day) return reading.cm;
    }
    return null;
  }

  /// All changes since the first measurements added up, or null before there
  /// is one.
  double? get totalChange {
    final changes = [for (final list in readings.values) ?changeOf(list)];
    return changes.isEmpty ? null : changes.reduce((a, b) => a + b);
  }

  @override
  List<Object?> get props => [readings, goals];
}

/// The active profile's body measurements, for every screen that shows them.
/// One instance for the whole app.
class BodyCubit extends Cubit<BodyState> {
  final _log = Logger('BodyCubit');
  final BodyStore _store;
  final HiveDBProvider _db;

  BodyCubit(this._store, this._db) : super(const BodyState()) {
    _db.addListener(load);
    _store.addListener(load);
  }

  @override
  Future<void> close() {
    _db.removeListener(load);
    _store.removeListener(load);
    return super.close();
  }

  Future<void> load() async {
    try {
      final profile = _store.activeProfileId;
      final book = await _store.open();
      // A profile switch loads again by itself.
      if (isClosed || profile != _store.activeProfileId) return;
      emit(BodyState(readings: book.readings, goals: book.goals));
    } catch (error, stackTrace) {
      _log.warning('Could not load the measurements', error, stackTrace);
    }
  }

  /// Stores [values] for [day]. A null value removes that day's reading.
  Future<void> save(DateTime day, Map<BodyPart, double?> values) async {
    final book = await _store.open();
    final date = DateTime(day.year, day.month, day.day);
    for (final MapEntry(:key, :value) in values.entries) {
      if (value == null) {
        await book.delete(key, date);
      } else {
        await book.putReadings(key, [(day: date, cm: value)]);
      }
    }
    await load();
  }

  Future<void> setGoal(BodyPart part, double? cm) async {
    await (await _store.open()).setGoal(part, cm);
    await load();
  }
}
