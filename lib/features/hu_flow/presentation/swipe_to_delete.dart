import 'package:flutter/material.dart';
import 'package:opennutritracker/core/domain/entity/intake_entity.dart';
import 'package:opennutritracker/core/styles/dimens.dart';
import 'package:opennutritracker/core/utils/locator.dart';
import 'package:opennutritracker/features/diary/presentation/bloc/calendar_day_bloc.dart';
import 'package:opennutritracker/features/diary/presentation/bloc/diary_bloc.dart';
import 'package:opennutritracker/features/home/presentation/bloc/home_bloc.dart';
import 'package:opennutritracker/features/hu_flow/domain/undo_delete_usecase.dart';
import 'package:opennutritracker/features/hu_flow/presentation/haptics.dart';
import 'package:opennutritracker/generated/l10n.dart';

/// A logged food that goes when it is swiped to the left.
///
/// The one who builds it takes it out of the list in [onSwiped].
class SwipeToDelete extends StatelessWidget {
  final VoidCallback onSwiped;
  final Widget child;

  const SwipeToDelete({
    required super.key,
    required this.onSwiped,
    required this.child,
  });

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return Dismissible(
      key: ValueKey(('swipe', key)),
      direction: DismissDirection.endToStart,
      resizeDuration: const Duration(milliseconds: 150),
      onUpdate: (details) {
        if (details.reached && !details.previousReached) Haptics.tick();
      },
      onDismissed: (_) => onSwiped(),
      // The size and shape of the card that slides off it.
      background: Container(
        margin: const EdgeInsets.symmetric(
          horizontal: Dimens.spacing16,
          vertical: Dimens.spacing4,
        ),
        padding: const EdgeInsets.only(right: Dimens.spacing24),
        alignment: Alignment.centerRight,
        decoration: BoxDecoration(
          color: scheme.error,
          borderRadius: Dimens.borderRadiusM,
        ),
        child: Icon(Icons.delete_rounded, color: scheme.onError),
      ),
      child: child,
    );
  }
}

/// Runs [delete] for [intake] and offers to take it back for a few seconds.
Future<void> deleteWithUndo(
  BuildContext context,
  IntakeEntity intake,
  Future<void> Function() delete,
) async {
  final messenger = ScaffoldMessenger.of(context);
  final s = S.of(context);
  final undo = locator<UndoDeleteUsecase>().remember(intake);
  await delete();
  showUndoSnackBar(messenger, s, () async {
    await undo();
    locator<HomeBloc>().add(const LoadItemsEvent());
    locator<DiaryBloc>().add(const LoadDiaryYearEvent());
    locator<CalendarDayBloc>().add(const RefreshCalendarDayEvent());
  });
}

/// Says that something was deleted, and offers [undo] for five seconds.
void showUndoSnackBar(
  ScaffoldMessengerState messenger,
  S s,
  Future<void> Function() undo,
) {
  // At once, not behind the one before: that one's undo is over.
  messenger
    ..hideCurrentSnackBar()
    ..showSnackBar(
      SnackBar(
        content: Text(s.itemDeletedSnackbar),
        duration: const Duration(seconds: 5),
        // A bar with a button would otherwise stay until it is tapped.
        persist: false,
        // "Visszavonás" is long enough to get a line of its own otherwise.
        actionOverflowThreshold: 0.6,
        action: SnackBarAction(label: s.undoLabel, onPressed: undo),
      ),
    );
}
