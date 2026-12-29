import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:opennutritracker/core/presentation/widgets/app_card.dart';
import 'package:opennutritracker/core/presentation/widgets/empty_hint.dart';
import 'package:opennutritracker/core/styles/app_palette.dart';
import 'package:opennutritracker/core/styles/dimens.dart';
import 'package:opennutritracker/core/utils/locator.dart';
import 'package:opennutritracker/features/hu_body/data/body_store.dart';
import 'package:opennutritracker/features/hu_body/domain/body_part.dart';
import 'package:opennutritracker/features/hu_body/presentation/body_chart.dart';
import 'package:opennutritracker/features/hu_body/presentation/body_cubit.dart';
import 'package:opennutritracker/features/hu_body/presentation/body_entry_screen.dart';
import 'package:opennutritracker/features/hu_body/presentation/body_labels.dart';
import 'package:opennutritracker/features/hu_flow/presentation/swipe_to_delete.dart';
import 'package:opennutritracker/generated/l10n.dart';

/// One measurement over time: the chart, the change, the goal, and every
/// reading to correct or delete.
class BodyPartScreen extends StatelessWidget {
  final BodyPart part;

  const BodyPartScreen({super.key, required this.part});

  void _edit(BuildContext context, [DateTime? day]) => Navigator.of(context)
      .push(
        MaterialPageRoute<void>(
          builder: (_) => BodyEntryScreen(day: day, focus: part),
        ),
      );

  Future<void> _delete(BuildContext context, BodyReading reading) async {
    final cubit = locator<BodyCubit>();
    final messenger = ScaffoldMessenger.of(context);
    final s = S.of(context);
    await cubit.save(reading.day, {part: null});
    showUndoSnackBar(
      messenger,
      s,
      () => cubit.save(reading.day, {part: reading.cm}),
    );
  }

  Future<void> _setGoal(BuildContext context, double? goal) async {
    final result = await showDialog<_Goal>(
      context: context,
      builder: (_) => _GoalDialog(part: part, goal: goal),
    );
    if (result != null) await locator<BodyCubit>().setGoal(part, result.cm);
  }

  @override
  Widget build(BuildContext context) {
    final s = S.of(context);
    final text = Theme.of(context).textTheme;
    return Scaffold(
      appBar: AppBar(title: Text(part.label(context))),
      floatingActionButton: Semantics(
        identifier: 'body-part-add',
        child: FloatingActionButton(
          tooltip: s.bodyAddAction,
          onPressed: () => _edit(context),
          child: const Icon(Icons.add_rounded),
        ),
      ),
      body: BlocBuilder<BodyCubit, BodyState>(
        bloc: locator<BodyCubit>(),
        builder: (context, state) {
          final readings = state.readings[part] ?? const <BodyReading>[];
          final goal = state.goals[part];
          if (readings.isEmpty) {
            return Center(
              child: EmptyHint(
                icon: Icons.straighten_rounded,
                title: s.bodyEmptyTitle,
              ),
            );
          }
          final change = changeOf(readings);
          return ListView(
            padding: const EdgeInsets.only(bottom: 96),
            children: [
              Padding(
                padding: const EdgeInsets.all(Dimens.spacing16),
                child: AppCard(
                  padding: const EdgeInsets.all(Dimens.spacing16),
                  child: Column(
                    children: [
                      SizedBox(
                        height: 180,
                        child: BodyChart(readings: readings, goal: goal),
                      ),
                      const SizedBox(height: Dimens.spacing16),
                      Row(
                        children: [
                          _Figure(
                            s.bodyFirstValue,
                            formatCm(context, readings.first.cm),
                          ),
                          _Figure(
                            s.bodyCurrentValue,
                            formatCm(context, readings.last.cm),
                          ),
                          _Figure(
                            s.bodyChangeValue,
                            change == null
                                ? '–'
                                : formatCmChange(context, change),
                          ),
                          _Figure(
                            s.bodyGoalLabel,
                            goal == null
                                ? s.bodyGoalNotSet
                                : formatCm(context, goal),
                            identifier: 'body-part-goal',
                            onTap: () => _setGoal(context, goal),
                          ),
                        ],
                      ),
                    ],
                  ),
                ),
              ),
              Padding(
                padding: const EdgeInsets.fromLTRB(
                  Dimens.spacing20,
                  Dimens.spacing4,
                  Dimens.spacing20,
                  Dimens.spacing8,
                ),
                child: Text(s.bodyHistoryLabel, style: text.titleMedium),
              ),
              for (final (index, reading) in readings.reversed.indexed)
                SwipeToDelete(
                  key: ValueKey(reading.day),
                  onSwiped: () => _delete(context, reading),
                  child: _ReadingRow(
                    reading: reading,
                    before: index == readings.length - 1
                        ? null
                        : readings[readings.length - 2 - index],
                    onTap: () => _edit(context, reading.day),
                  ),
                ),
            ],
          );
        },
      ),
    );
  }
}

class _Figure extends StatelessWidget {
  final String label;
  final String value;
  final String? identifier;
  final VoidCallback? onTap;

  const _Figure(this.label, this.value, {this.identifier, this.onTap});

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final column = Padding(
      padding: const EdgeInsets.symmetric(vertical: Dimens.spacing4),
      child: Column(
        children: [
          Text(label, style: theme.textTheme.bodySmall),
          const SizedBox(height: 2),
          FittedBox(
            fit: BoxFit.scaleDown,
            child: Text(
              value,
              style: theme.textTheme.titleMedium?.copyWith(
                color: onTap == null ? null : theme.colorScheme.primary,
              ),
            ),
          ),
        ],
      ),
    );
    return Expanded(
      child: onTap == null
          ? column
          : Semantics(
              identifier: identifier,
              button: true,
              child: InkWell(
                borderRadius: Dimens.borderRadiusS,
                onTap: onTap,
                child: column,
              ),
            ),
    );
  }
}

class _ReadingRow extends StatelessWidget {
  final BodyReading reading;
  final BodyReading? before;
  final VoidCallback onTap;

  const _ReadingRow({
    required this.reading,
    required this.before,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    final text = Theme.of(context).textTheme;
    final dark = Theme.of(context).brightness == Brightness.dark;
    final palette = dark ? AppPalette.dark : AppPalette.light;
    return Padding(
      padding: const EdgeInsets.symmetric(
        horizontal: Dimens.spacing16,
        vertical: Dimens.spacing4,
      ),
      child: AppCard(
        borderRadius: Dimens.radiusM,
        padding: const EdgeInsets.all(Dimens.spacing16),
        onTap: onTap,
        child: Row(
          children: [
            Expanded(
              child: Text(
                formatBodyDay(context, reading.day),
                style: text.bodyLarge,
              ),
            ),
            if (before case final before?)
              Text(
                formatCmChange(context, reading.cm - before.cm),
                style: text.bodyMedium?.copyWith(color: palette.textMuted),
              ),
            const SizedBox(width: Dimens.spacing16),
            Text(formatCm(context, reading.cm), style: text.titleMedium),
          ],
        ),
      ),
    );
  }
}

/// What the goal dialog decided; a dialog that was dismissed returns none.
class _Goal {
  final double? cm;

  const _Goal(this.cm);
}

class _GoalDialog extends StatefulWidget {
  final BodyPart part;
  final double? goal;

  const _GoalDialog({required this.part, required this.goal});

  @override
  State<_GoalDialog> createState() => _GoalDialogState();
}

class _GoalDialogState extends State<_GoalDialog> {
  final _controller = TextEditingController();
  bool _filled = false;
  bool _invalid = false;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (_filled) return;
    _filled = true;
    final goal = widget.goal;
    if (goal != null) _controller.text = formatCmNumber(context, goal);
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  void _save() {
    final cm = parseCm(_controller.text);
    if (cm == null || !BodyBook.isPlausible(cm)) {
      setState(() => _invalid = true);
      return;
    }
    Navigator.of(context).pop(_Goal(cm));
  }

  @override
  Widget build(BuildContext context) {
    final s = S.of(context);
    return AlertDialog(
      title: Text('${widget.part.label(context)} – ${s.bodyGoalLabel}'),
      content: Semantics(
        identifier: 'body-goal-field',
        child: TextField(
          controller: _controller,
          autofocus: true,
          keyboardType: const TextInputType.numberWithOptions(decimal: true),
          onSubmitted: (_) => _save(),
          decoration: InputDecoration(
            suffixText: s.cmLabel,
            errorText: _invalid ? s.bodyInvalidValue : null,
          ),
        ),
      ),
      actions: [
        if (widget.goal != null)
          TextButton(
            onPressed: () => Navigator.of(context).pop(const _Goal(null)),
            child: Text(s.bodyGoalClear),
          ),
        TextButton(onPressed: _save, child: Text(s.buttonSaveLabel)),
      ],
    );
  }
}
