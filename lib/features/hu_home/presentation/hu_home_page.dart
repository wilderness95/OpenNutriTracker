import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:logging/logging.dart';
import 'package:opennutritracker/core/domain/usecase/import_workouts_usecase.dart';
import 'package:opennutritracker/core/presentation/widgets/disclaimer_dialog.dart';
import 'package:opennutritracker/core/presentation/widgets/low_kcal_warning_card.dart';
import 'package:opennutritracker/core/styles/dimens.dart';
import 'package:opennutritracker/core/utils/calc/calorie_goal_calc.dart';
import 'package:opennutritracker/core/utils/locator.dart';
import 'package:opennutritracker/features/diary/presentation/bloc/calendar_day_bloc.dart';
import 'package:opennutritracker/features/diary/presentation/bloc/diary_bloc.dart';
import 'package:opennutritracker/features/home/presentation/bloc/home_bloc.dart';
import 'package:opennutritracker/features/home/presentation/widgets/fasting_home_chip.dart';
import 'package:opennutritracker/features/hu_flow/presentation/daily_goal_buzz.dart';
import 'package:opennutritracker/features/hu_home/domain/home_extras.dart';
import 'package:opennutritracker/features/hu_home/presentation/widgets/energy_card.dart';
import 'package:opennutritracker/features/hu_home/presentation/widgets/home_tiles.dart';
import 'package:opennutritracker/features/hu_home/presentation/widgets/meals_card.dart';
import 'package:opennutritracker/features/hu_home/presentation/widgets/week_header.dart';
import 'package:opennutritracker/features/hu_steps/presentation/steps_cubit.dart';

/// Home on one screen: the last days, what is left of today, steps, water and
/// weight, and a line for each meal.
///
/// Takes the place of upstream's `HomePage`, over the same `HomeBloc`. What
/// that page does besides showing the day (workout import, the disclaimer, the
/// change of day) is done here the same way.
class HuHomePage extends StatefulWidget {
  final ValueChanged<DateTime> onDayTapped;

  const HuHomePage({super.key, required this.onDayTapped});

  @override
  State<HuHomePage> createState() => _HuHomePageState();
}

class _HuHomePageState extends State<HuHomePage> with WidgetsBindingObserver {
  final _log = Logger('HuHomePage');
  final _homeBloc = locator<HomeBloc>();
  StreamSubscription<DiaryState>? _diaryChanges;
  HomeExtras _extras = const HomeExtras();
  bool _disclaimerOpen = false;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    unawaited(_importHealthWorkouts());
    // The listener only hears of the states after this one.
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) _onState(_homeBloc.state);
    });
    // An earlier day was changed there, which Home itself does not show.
    if (locator.isRegistered<DiaryBloc>()) {
      _diaryChanges = locator<DiaryBloc>().stream
          .where((state) => state is DiaryLoadedState)
          .listen((_) => _loadExtras());
    }
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    unawaited(_diaryChanges?.cancel());
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    super.didChangeAppLifecycleState(state);
    if (state != AppLifecycleState.resumed) return;
    // Today may be another day by now.
    _homeBloc.add(const LoadItemsEvent());
    unawaited(_importHealthWorkouts());
  }

  Future<void> _importHealthWorkouts() async {
    final imported = await locator<ImportWorkoutsUsecase>().importIfDue();
    // After the workouts: steps taken during one earn no calories twice.
    if (locator.isRegistered<StepsCubit>()) {
      unawaited(locator<StepsCubit>().refresh());
    }
    if (imported == 0 || !mounted) return;
    _homeBloc.add(const LoadItemsEvent());
    locator<DiaryBloc>().add(const LoadDiaryYearEvent());
    locator<CalendarDayBloc>().add(const RefreshCalendarDayEvent());
  }

  Future<void> _loadExtras() async {
    if (!locator.isRegistered<GetHomeExtrasUsecase>()) return;
    try {
      final extras = await locator<GetHomeExtrasUsecase>()(_today);
      if (mounted && extras != _extras) setState(() => _extras = extras);
    } catch (error, stackTrace) {
      // Today can be shown without them.
      _log.warning('Could not load the last days', error, stackTrace);
    }
  }

  DateTime get _today => DateUtils.dateOnly(_homeBloc.currentDay);

  Future<void> _showDisclaimer() async {
    if (_disclaimerOpen) return;
    _disclaimerOpen = true;
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (_) => const DisclaimerDialog(),
    );
    _disclaimerOpen = false;
    if (confirmed == null) return;
    _homeBloc.saveConfigData(confirmed);
    _homeBloc.add(const LoadItemsEvent());
  }

  void _onState(HomeState state) {
    if (state is HomeInitial) _homeBloc.add(const LoadItemsEvent());
    if (state is! HomeLoadedState) return;
    unawaited(_loadExtras());
    if (state.showDisclaimerDialog) unawaited(_showDisclaimer());
  }

  @override
  Widget build(BuildContext context) => BlocConsumer<HomeBloc, HomeState>(
    bloc: _homeBloc,
    listener: (_, state) => _onState(state),
    // The page stays while it reloads, so its numbers can move instead of
    // flashing, and the scroll position is kept.
    buildWhen: (previous, next) =>
        previous is! HomeLoadedState || next is! HomeLoadingState,
    builder: (context, state) => state is HomeLoadedState
        ? DailyGoalBuzz(
            counts: [
              (
                now: state.totalKcalDaily - state.totalKcalLeft,
                goal: state.totalKcalDaily,
              ),
              (now: state.waterMlToday, goal: state.waterGoalMl),
            ],
            child: _day(context, state),
          )
        : const Center(child: CircularProgressIndicator()),
  );

  Widget _day(BuildContext context, HomeLoadedState state) {
    final tooLow = CalorieGoalCalc.isBelowRecommendedDailyKcalFloor(
      goalKcal: state.totalKcalDaily,
      gender: state.userGender,
      caloriesProfile: state.userCaloriesProfile,
    );
    Widget inset(Widget child) => Padding(
      padding: const EdgeInsets.fromLTRB(
        Dimens.spacing16,
        0,
        Dimens.spacing16,
        Dimens.spacing12,
      ),
      child: child,
    );
    return ListView(
      // The + reaches into the last row otherwise.
      padding: const EdgeInsets.only(bottom: Dimens.spacing32),
      children: [
        TodayTitle(today: _today, streak: _extras.streak),
        WeekStrip(
          today: _today,
          days: _extras.days,
          todayFigures: (
            eaten: state.totalKcalSupplied,
            goal: state.totalKcalDaily,
          ),
          onDayTapped: widget.onDayTapped,
        ),
        inset(EnergyCard(state: state)),
        inset(HomeTiles(state: state, extras: _extras)),
        const FastingHomeChip(),
        if (tooLow)
          LowKcalWarningCard(
            thresholdKcal: CalorieGoalCalc.recommendedDailyKcalFloor(
              gender: state.userGender,
              caloriesProfile: state.userCaloriesProfile,
            ),
          ),
        inset(MealsCard(state: state)),
      ],
    );
  }
}
