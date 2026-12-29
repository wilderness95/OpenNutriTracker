import 'package:equatable/equatable.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:logging/logging.dart';
import 'package:opennutritracker/core/domain/usecase/get_config_usecase.dart';
import 'package:opennutritracker/core/utils/app_locale.dart';
import 'package:opennutritracker/core/utils/calc/day_boundary_calc.dart';
import 'package:opennutritracker/core/utils/hive_db_provider.dart';
import 'package:opennutritracker/features/hu_steps/data/steps_health_source.dart';
import 'package:opennutritracker/features/hu_steps/data/steps_store.dart';
import 'package:opennutritracker/features/hu_steps/domain/sync_steps_usecase.dart';

class StepsState extends Equatable {
  final bool enabled;
  final int goal;
  final bool creditEnabled;
  final DateTime? lastSyncAt;

  /// The one app whose steps count; its package name alone when Android does
  /// not tell its name. Null for Health Connect's merged total.
  final StepSource? source;

  /// The day Home calls today, under the configured start of the day.
  final DateTime? today;
  final Map<DateTime, int> days;

  const StepsState({
    this.enabled = false,
    this.goal = StepsBook.defaultGoal,
    this.creditEnabled = false,
    this.lastSyncAt,
    this.source,
    this.today,
    this.days = const {},
  });

  int? stepsOn(DateTime day) => days[DateTime(day.year, day.month, day.day)];

  int get stepsToday => today == null ? 0 : stepsOn(today!) ?? 0;

  @override
  List<Object?> get props => [
    enabled,
    goal,
    creditEnabled,
    lastSyncAt,
    source?.packageName,
    source?.label,
    today,
    days,
  ];
}

/// Step counts and settings of the active profile, for every screen that shows
/// them. One instance for the whole app.
class StepsCubit extends Cubit<StepsState> {
  final _log = Logger('StepsCubit');
  final StepsHealthSource _source;
  final StepsStore _store;
  final SyncStepsUsecase _sync;
  final GetConfigUsecase _getConfig;
  final HiveDBProvider _db;

  /// Reloads the screens that show the calorie budget.
  final void Function() _onBudgetChanged;

  StepsCubit(
    this._source,
    this._store,
    this._sync,
    this._getConfig,
    this._db,
    this._onBudgetChanged,
  ) : super(const StepsState()) {
    _db.addListener(load);
    _store.addListener(load);
  }

  @override
  Future<void> close() {
    _db.removeListener(load);
    _store.removeListener(load);
    return super.close();
  }

  /// The diary entry's name. Fixed when it is written, like any custom
  /// activity's.
  String get _creditLabel =>
      AppLocale.localeName.startsWith('hu') ? 'Extra lépések' : 'Extra steps';

  Future<void> load() async {
    try {
      final book = await _store.open();
      final config = await _getConfig.getConfig();
      final source = book.source;
      final label = source == null ? null : await _source.appLabel(source);
      if (isClosed) return;
      emit(
        StepsState(
          enabled: book.enabled,
          goal: book.goal,
          creditEnabled: book.creditSince != null,
          lastSyncAt: book.lastSyncAt,
          source: source == null ? null : StepSource(source, label: label),
          today: DayBoundaryCalc.currentLogicalDayMinutes(
            config.dayStartOffsetTotalMinutes,
          ),
          days: book.days,
        ),
      );
    } catch (error, stackTrace) {
      _log.warning('Could not load the step records', error, stackTrace);
    }
  }

  /// App start and resume: what is stored first, then what is new.
  Future<void> refresh() async {
    await load();
    _afterSync(await _sync.syncIfDue(creditLabel: _creditLabel));
    await load();
  }

  Future<bool> isAvailable() => _source.isAvailable();

  Future<bool> openHealthConnect() => _source.openHealthConnect();

  /// Asks for the permission and reads the last 30 days. Returns false when
  /// the permission was refused, and leaves sync off.
  Future<bool> enable() async {
    final book = await _store.open();
    if (!await _source.requestPermission()) return false;
    await book.setEnabled(true);
    try {
      _afterSync(await _sync.syncNow(creditLabel: _creditLabel));
    } finally {
      await load();
    }
    return true;
  }

  /// Stops reading. Recorded days stay in the diary.
  Future<void> disable() async {
    if (state.creditEnabled) await setCreditEnabled(false);
    await (await _store.open()).setEnabled(false);
    await load();
  }

  /// A sync the user asked for; throws when it fails.
  Future<void> syncNow() async {
    try {
      _afterSync(await _sync.syncNow(creditLabel: _creditLabel));
    } finally {
      await load();
    }
  }

  /// Who records steps on this phone, the chosen one included even if it has
  /// been silent lately.
  Future<List<StepSource>> readSources() async {
    final now = DateTime.now();
    final sources = await _source.readSources(
      DateTime(now.year, now.month, now.day),
    );
    final chosen = state.source;
    return [
      ...sources,
      if (chosen != null &&
          !sources.any((s) => s.packageName == chosen.packageName))
        chosen,
    ];
  }

  Future<void> setSource(String? packageName) async {
    try {
      _afterSync(await _sync.setSource(packageName, creditLabel: _creditLabel));
    } finally {
      await load();
    }
  }

  Future<void> setGoal(int steps) async {
    await (await _store.open()).setGoal(steps);
    await load();
  }

  Future<void> setCreditEnabled(bool enabled) async {
    try {
      _afterSync(
        await _sync.setCreditEnabled(enabled, creditLabel: _creditLabel),
      );
    } finally {
      await load();
    }
  }

  void _afterSync(bool budgetChanged) {
    if (budgetChanged) _onBudgetChanged();
  }
}
