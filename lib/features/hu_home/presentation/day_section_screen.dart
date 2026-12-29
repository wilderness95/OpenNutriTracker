import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:opennutritracker/core/domain/entity/intake_entity.dart';
import 'package:opennutritracker/core/domain/entity/intake_type_entity.dart';
import 'package:opennutritracker/core/domain/entity/tracked_day_entity.dart';
import 'package:opennutritracker/core/domain/entity/user_activity_entity.dart';
import 'package:opennutritracker/core/presentation/widgets/activity_vertial_list.dart';
import 'package:opennutritracker/core/presentation/widgets/delete_dialog.dart';
import 'package:opennutritracker/core/presentation/widgets/edit_activity_dialog.dart';
import 'package:opennutritracker/core/presentation/widgets/edit_dialog.dart';
import 'package:opennutritracker/core/styles/dimens.dart';
import 'package:opennutritracker/core/utils/locator.dart';
import 'package:opennutritracker/core/utils/tracked_day_lock.dart';
import 'package:opennutritracker/features/add_meal/presentation/add_meal_type.dart';
import 'package:opennutritracker/features/diary/presentation/bloc/calendar_day_bloc.dart';
import 'package:opennutritracker/features/diary/presentation/bloc/diary_bloc.dart';
import 'package:opennutritracker/features/home/presentation/bloc/home_bloc.dart';
import 'package:opennutritracker/features/home/presentation/widgets/intake_vertical_list.dart';
import 'package:opennutritracker/features/hu_flow/presentation/swipe_to_delete.dart';
import 'package:opennutritracker/features/hu_home/presentation/widgets/meals_card.dart';
import 'package:opennutritracker/features/meal_detail/presentation/bloc/meal_detail_bloc.dart';
import 'package:opennutritracker/generated/l10n.dart';

/// Each change below tells the Diary itself.
void _reloadHome() => locator<HomeBloc>().add(const LoadItemsEvent());

void _say(BuildContext context, String message) {
  if (!context.mounted) return;
  ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(message)));
}

/// Today's [type] in full: upstream's own list, with all it can do.
class MealOfDayScreen extends StatefulWidget {
  final IntakeTypeEntity type;

  const MealOfDayScreen({super.key, required this.type});

  @override
  State<MealOfDayScreen> createState() => _MealOfDayScreenState();
}

class _MealOfDayScreenState extends State<MealOfDayScreen> {
  final _homeBloc = locator<HomeBloc>();
  bool _dragging = false;

  Future<void> _edit(
    BuildContext context,
    IntakeEntity intake,
    bool usesImperialUnits,
  ) async {
    final s = S.of(context);
    final amount = await showDialog<double>(
      context: context,
      builder: (_) => EditDialog(
        intakeEntity: intake,
        usesImperialUnits: usesImperialUnits,
      ),
    );
    if (amount == null) return;
    await _homeBloc.updateIntakeItem(intake.id, {'amount': amount});
    _reloadHome();
    if (context.mounted) _say(context, s.itemUpdatedSnackbar);
  }

  Future<void> _delete(IntakeEntity intake, TrackedDayEntity? _) async {
    await _homeBloc.deleteIntakeItem(intake);
    _reloadHome();
  }

  /// As upstream's list does when something is dropped on another section.
  Future<void> _move(
    BuildContext context,
    IntakeEntity intake,
    IntakeTypeEntity to,
  ) async {
    await withTrackedDayLockOnProfile(() async {
      await locator<MealDetailBloc>().addIntake(
        context,
        intake.unit,
        intake.amount.toString(),
        to,
        intake.meal,
        intake.dateTime,
      );
      await _homeBloc.deleteIntakeItem(intake);
    });
    _reloadHome();
    locator<DiaryBloc>().add(const LoadDiaryYearEvent());
    locator<CalendarDayBloc>().add(const RefreshCalendarDayEvent());
  }

  // The list says so while it is being built.
  void _setDragging(bool dragging) =>
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted) setState(() => _dragging = dragging);
      });

  @override
  Widget build(BuildContext context) {
    final type = AddMealExtension.fromIntakeTypeEntity(widget.type);
    return Scaffold(
      appBar: AppBar(title: Text(S.of(context).homeTodayTitle)),
      body: BlocBuilder<HomeBloc, HomeState>(
        bloc: _homeBloc,
        buildWhen: (_, next) => next is HomeLoadedState,
        builder: (context, state) {
          if (state is! HomeLoadedState) return const SizedBox.shrink();
          final meal = state.meals.singleWhere(
            (meal) => meal.type == widget.type,
          );
          return Stack(
            children: [
              ListView(
                padding: const EdgeInsets.only(bottom: 120),
                children: [
                  IntakeVerticalList(
                    day: DateTime.now(),
                    title: type.getTypeName(context),
                    listIcon: widget.type.getIconData(),
                    addMealType: type,
                    intakeList: meal.intakes,
                    usesImperialUnits: state.usesImperialUnits,
                    showMealMacros: state.showMealMacros,
                    mealKcalTarget: meal.kcalTarget,
                    onDeleteIntakeCallback: _delete,
                    onSwipedAwayCallback: (intake) => deleteWithUndo(
                      context,
                      intake,
                      () => _delete(intake, null),
                    ),
                    onItemDragCallback: _setDragging,
                    onItemTappedCallback: _edit,
                  ),
                ],
              ),
              if (_dragging)
                Align(
                  alignment: Alignment.bottomCenter,
                  child: _MoveTargets(
                    meals: [
                      for (final other in state.shownMeals)
                        if (other.type != widget.type) other.type,
                    ],
                    onMoved: (intake, to) => _move(context, intake, to),
                  ),
                ),
            ],
          );
        },
      ),
    );
  }
}

/// Where a food that is being held can go: one of the other meals.
class _MoveTargets extends StatelessWidget {
  final List<IntakeTypeEntity> meals;
  final void Function(IntakeEntity intake, IntakeTypeEntity to) onMoved;

  const _MoveTargets({required this.meals, required this.onMoved});

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return SafeArea(
      child: Padding(
        padding: const EdgeInsets.all(Dimens.spacing16),
        child: Row(
          spacing: Dimens.spacing8,
          children: [
            for (final type in meals)
              Expanded(
                child: DragTarget<IntakeEntity>(
                  onAcceptWithDetails: (dropped) => onMoved(dropped.data, type),
                  builder: (context, over, _) => AnimatedContainer(
                    duration: AppMotion.durationShort,
                    height: 76,
                    padding: const EdgeInsets.all(Dimens.spacing4),
                    decoration: BoxDecoration(
                      color: over.isEmpty
                          ? theme.colorScheme.primaryContainer
                          : theme.colorScheme.primary,
                      borderRadius: Dimens.borderRadiusM,
                    ),
                    child: IconTheme.merge(
                      data: IconThemeData(color: _ink(theme, over.isEmpty)),
                      child: Column(
                        mainAxisAlignment: MainAxisAlignment.center,
                        children: [
                          Icon(type.getIconData()),
                          FittedBox(
                            child: Text(
                              AddMealExtension.fromIntakeTypeEntity(
                                type,
                              ).getTypeName(context),
                              style: theme.textTheme.labelMedium?.copyWith(
                                color: _ink(theme, over.isEmpty),
                              ),
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                ),
              ),
          ],
        ),
      ),
    );
  }

  static Color _ink(ThemeData theme, bool idle) => idle
      ? theme.colorScheme.onPrimaryContainer
      : theme.colorScheme.onPrimary;
}

/// Today's activities in full.
class ActivitiesOfDayScreen extends StatelessWidget {
  const ActivitiesOfDayScreen({super.key});

  Future<void> _delete(
    BuildContext context,
    UserActivityEntity activity,
  ) async {
    final s = S.of(context);
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (_) => const DeleteDialog(),
    );
    if (confirmed == null) return;
    await locator<HomeBloc>().deleteUserActivityItem(activity);
    _reloadHome();
    if (context.mounted) _say(context, s.itemDeletedSnackbar);
  }

  Future<void> _edit(BuildContext context, UserActivityEntity activity) async {
    final s = S.of(context);
    final duration = await showDialog<double>(
      context: context,
      builder: (_) => EditActivityDialog(activityEntity: activity),
    );
    if (duration == null) return;
    await locator<HomeBloc>().updateUserActivityItem(activity, duration);
    _reloadHome();
    if (context.mounted) _say(context, s.itemUpdatedSnackbar);
  }

  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(title: Text(S.of(context).homeTodayTitle)),
    body: BlocBuilder<HomeBloc, HomeState>(
      bloc: locator<HomeBloc>(),
      buildWhen: (_, next) => next is HomeLoadedState,
      builder: (context, state) => ListView(
        padding: const EdgeInsets.only(bottom: Dimens.spacing24),
        children: [
          if (state is HomeLoadedState)
            ActivityVerticalList(
              day: DateTime.now(),
              title: S.of(context).activityLabel,
              userActivityList: state.userActivityList,
              onItemLongPressedCallback: _delete,
              onItemTappedCallback: _edit,
            ),
        ],
      ),
    ),
  );
}
