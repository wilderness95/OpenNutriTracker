import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:opennutritracker/core/presentation/widgets/app_card.dart';
import 'package:opennutritracker/core/styles/app_palette.dart';
import 'package:opennutritracker/core/styles/dimens.dart';
import 'package:opennutritracker/core/utils/locator.dart';
import 'package:opennutritracker/core/utils/navigation_options.dart';
import 'package:opennutritracker/features/hu_body/domain/body_part.dart';
import 'package:opennutritracker/features/hu_body/presentation/body_cubit.dart';
import 'package:opennutritracker/features/hu_body/presentation/body_labels.dart';
import 'package:opennutritracker/generated/l10n.dart';

/// Trends: the latest measurements and their change since the first ones.
/// Without any it is the way in, so that it can be found at all.
class BodyTrendCard extends StatelessWidget {
  const BodyTrendCard({super.key});

  @override
  Widget build(BuildContext context) {
    // Not there in upstream's own Trends tests.
    if (!locator.isRegistered<BodyCubit>()) return const SizedBox.shrink();
    final s = S.of(context);
    final text = Theme.of(context).textTheme;
    final dark = Theme.of(context).brightness == Brightness.dark;
    final palette = dark ? AppPalette.dark : AppPalette.light;
    return BlocBuilder<BodyCubit, BodyState>(
      bloc: locator<BodyCubit>(),
      builder: (context, state) => Padding(
        padding: const EdgeInsets.only(top: Dimens.spacing12),
        child: Semantics(
          identifier: 'trends-body-card',
          child: AppCard(
            onTap: () =>
                Navigator.of(context).pushNamed(NavigationOptions.bodyRoute),
            padding: const EdgeInsets.all(Dimens.spacing16),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    Expanded(child: Text(s.bodyTitle, style: text.titleMedium)),
                    Icon(Icons.chevron_right_rounded, color: palette.textMuted),
                  ],
                ),
                if (state.readings.isEmpty)
                  Text(
                    s.bodySubtitle,
                    style: text.bodyMedium?.copyWith(color: palette.textMuted),
                  ),
                for (final MapEntry(:key, :value) in state.readings.entries)
                  Padding(
                    padding: const EdgeInsets.only(top: Dimens.spacing8),
                    child: Row(
                      children: [
                        Expanded(
                          child: Text(
                            key.label(context),
                            style: text.bodyMedium,
                          ),
                        ),
                        if (changeOf(value) case final change?)
                          Text(
                            formatCmChange(context, change),
                            style: text.bodyMedium?.copyWith(
                              color: palette.textMuted,
                            ),
                          ),
                        const SizedBox(width: Dimens.spacing16),
                        Text(
                          formatCm(context, value.last.cm),
                          style: text.titleSmall,
                        ),
                      ],
                    ),
                  ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
