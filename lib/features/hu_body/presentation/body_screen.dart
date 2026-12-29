import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:opennutritracker/core/presentation/widgets/app_card.dart';
import 'package:opennutritracker/core/presentation/widgets/empty_hint.dart';
import 'package:opennutritracker/core/styles/app_palette.dart';
import 'package:opennutritracker/core/styles/dimens.dart';
import 'package:opennutritracker/core/utils/locator.dart';
import 'package:opennutritracker/features/hu_body/domain/body_part.dart';
import 'package:opennutritracker/features/hu_body/presentation/body_chart.dart';
import 'package:opennutritracker/features/hu_body/presentation/body_cubit.dart';
import 'package:opennutritracker/features/hu_body/presentation/body_entry_screen.dart';
import 'package:opennutritracker/features/hu_body/presentation/body_labels.dart';
import 'package:opennutritracker/features/hu_body/presentation/body_part_screen.dart';
import 'package:opennutritracker/generated/l10n.dart';

/// Every measured part with its latest value and its change since the first.
class BodyScreen extends StatefulWidget {
  const BodyScreen({super.key});

  @override
  State<BodyScreen> createState() => _BodyScreenState();
}

class _BodyScreenState extends State<BodyScreen> {
  final _cubit = locator<BodyCubit>();

  @override
  void initState() {
    super.initState();
    _cubit.load();
  }

  @override
  Widget build(BuildContext context) {
    final s = S.of(context);
    return Scaffold(
      appBar: AppBar(title: Text(s.bodyTitle)),
      floatingActionButton: Semantics(
        identifier: 'body-add',
        child: FloatingActionButton.extended(
          icon: const Icon(Icons.add_rounded),
          label: Text(s.bodyAddAction),
          onPressed: () => Navigator.of(context).push(
            MaterialPageRoute<void>(builder: (_) => const BodyEntryScreen()),
          ),
        ),
      ),
      body: BlocBuilder<BodyCubit, BodyState>(
        bloc: _cubit,
        builder: (context, state) {
          if (state.readings.isEmpty) {
            return Center(
              child: SingleChildScrollView(
                child: EmptyHint(
                  icon: Icons.straighten_rounded,
                  title: s.bodyEmptyTitle,
                  subtitle: s.bodyEmptyHint,
                ),
              ),
            );
          }
          return ListView(
            padding: const EdgeInsets.fromLTRB(
              Dimens.spacing16,
              Dimens.spacing8,
              Dimens.spacing16,
              96,
            ),
            children: [
              if (state.totalChange case final change?) ...[
                _TotalChange(change),
                const SizedBox(height: Dimens.spacing12),
              ],
              for (final MapEntry(:key, :value) in state.readings.entries)
                Padding(
                  padding: const EdgeInsets.only(bottom: Dimens.spacing12),
                  child: _PartCard(
                    part: key,
                    readings: value,
                    goal: state.goals[key],
                  ),
                ),
            ],
          );
        },
      ),
    );
  }
}

class _TotalChange extends StatelessWidget {
  final double change;

  const _TotalChange(this.change);

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    return AppCard(
      // Opaque: the card's own shadow would show through a tint.
      color: Color.alphaBlend(
        scheme.primary.withValues(alpha: 0.12),
        scheme.surface,
      ),
      bordered: false,
      padding: const EdgeInsets.all(Dimens.spacing16),
      child: Row(
        children: [
          Expanded(
            child: Text(
              S.of(context).bodyTotalChange,
              style: theme.textTheme.bodyMedium,
            ),
          ),
          const SizedBox(width: Dimens.spacing12),
          Text(
            formatCmChange(context, change),
            style: theme.textTheme.headlineSmall?.copyWith(
              color: scheme.primary,
            ),
          ),
        ],
      ),
    );
  }
}

class _PartCard extends StatelessWidget {
  final BodyPart part;
  final List<BodyReading> readings;
  final double? goal;

  const _PartCard({
    required this.part,
    required this.readings,
    required this.goal,
  });

  @override
  Widget build(BuildContext context) {
    final s = S.of(context);
    final text = Theme.of(context).textTheme;
    final dark = Theme.of(context).brightness == Brightness.dark;
    final palette = dark ? AppPalette.dark : AppPalette.light;
    final change = changeOf(readings);
    final details = [
      formatBodyDay(context, readings.last.day),
      if (goal case final goal?) s.homeGoalValue(formatCm(context, goal)),
    ].join(' · ');
    return Semantics(
      identifier: 'body-part-${part.name}',
      child: AppCard(
        padding: const EdgeInsets.all(Dimens.spacing16),
        onTap: () => Navigator.of(context).push(
          MaterialPageRoute<void>(builder: (_) => BodyPartScreen(part: part)),
        ),
        child: Row(
          children: [
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(part.label(context), style: text.titleMedium),
                  Text(
                    details,
                    style: text.bodySmall?.copyWith(color: palette.textMuted),
                  ),
                ],
              ),
            ),
            if (readings.length > 1)
              Padding(
                padding: const EdgeInsets.symmetric(
                  horizontal: Dimens.spacing12,
                ),
                child: SizedBox(
                  width: 64,
                  height: 34,
                  child: BodyChart(readings: readings, small: true),
                ),
              ),
            Column(
              crossAxisAlignment: CrossAxisAlignment.end,
              children: [
                Text(
                  formatCm(context, readings.last.cm),
                  style: text.titleMedium,
                ),
                if (change != null)
                  Text(
                    formatCmChange(context, change),
                    style: text.bodySmall?.copyWith(color: palette.textMuted),
                  ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}
