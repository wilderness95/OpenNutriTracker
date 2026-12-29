import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:intl/intl.dart';
import 'package:logging/logging.dart';
import 'package:opennutritracker/core/utils/locator.dart';
import 'package:opennutritracker/features/hu_steps/data/steps_health_source.dart';
import 'package:opennutritracker/features/hu_steps/data/steps_store.dart';
import 'package:opennutritracker/features/hu_steps/presentation/steps_cubit.dart';
import 'package:opennutritracker/features/hu_steps/presentation/steps_widgets.dart';
import 'package:opennutritracker/generated/l10n.dart';

/// Settings → Health Connect: the step counter's switches.
class StepsSettingsSection extends StatefulWidget {
  /// Whether Health Connect is on this device, as the screen found out.
  final bool isAvailable;

  const StepsSettingsSection({super.key, required this.isAvailable});

  @override
  State<StepsSettingsSection> createState() => _StepsSettingsSectionState();
}

class _StepsSettingsSectionState extends State<StepsSettingsSection> {
  final _log = Logger('StepsSettingsSection');
  bool _busy = false;

  StepsCubit get _cubit => locator<StepsCubit>();

  @override
  void initState() {
    super.initState();
    if (locator.isRegistered<StepsCubit>()) _cubit.refresh();
  }

  @override
  Widget build(BuildContext context) => StepsBuilder(
    builder: (context, state) {
      final s = S.of(context);
      final canEdit = state.enabled && !_busy;
      final lastSyncAt = state.lastSyncAt;
      return Column(
        children: [
          const Divider(),
          Semantics(
            identifier: 'health-sync-steps',
            child: SwitchListTile(
              secondary: const Icon(Icons.directions_walk_rounded),
              title: Text(s.stepsSyncLabel),
              subtitle: Text(s.stepsSyncSubtitle),
              value: state.enabled,
              onChanged: widget.isAvailable && !_busy ? _setEnabled : null,
            ),
          ),
          if (state.enabled) ...[
            Semantics(
              identifier: 'health-sync-steps-now',
              child: ListTile(
                leading: const Icon(Icons.refresh_rounded),
                title: Text(
                  s.stepsTodayLabel(formatSteps(context, state.stepsToday)),
                ),
                subtitle: Text(
                  lastSyncAt == null
                      ? s.stepsNeverSyncedLabel
                      : s.stepsLastSyncLabel(_format(context, lastSyncAt)),
                ),
                enabled: canEdit,
                onTap: _syncNow,
              ),
            ),
            Semantics(
              identifier: 'health-sync-steps-source',
              child: ListTile(
                leading: const Icon(Icons.watch_rounded),
                title: Text(s.stepsSourceLabel),
                subtitle: Text(_sourceName(s, state.source)),
                enabled: canEdit,
                onTap: () => _run(() async => _pickSource(await _sources())),
              ),
            ),
            Semantics(
              identifier: 'health-sync-steps-goal',
              child: ListTile(
                leading: const Icon(Icons.flag_rounded),
                title: Text(s.stepsGoalLabel),
                subtitle: Text(formatSteps(context, state.goal)),
                enabled: canEdit,
                onTap: () => _editGoal(state.goal),
              ),
            ),
            Semantics(
              identifier: 'health-sync-steps-credit',
              child: SwitchListTile(
                secondary: const Icon(Icons.local_fire_department_rounded),
                title: Text(s.stepsCreditLabel),
                subtitle: Text(s.stepsCreditSubtitle),
                value: state.creditEnabled,
                onChanged: canEdit
                    ? (value) => _run(() => _cubit.setCreditEnabled(value))
                    : null,
              ),
            ),
          ],
          Semantics(
            identifier: 'health-sync-open-health-connect',
            child: ListTile(
              leading: const Icon(Icons.open_in_new_rounded),
              title: Text(s.stepsOpenHealthConnectLabel),
              enabled: widget.isAvailable,
              onTap: () => _run(_cubit.openHealthConnect),
            ),
          ),
          const Divider(),
        ],
      );
    },
  );

  String _format(BuildContext context, DateTime at) => DateFormat.yMMMd(
    Localizations.localeOf(context).toLanguageTag(),
  ).add_Hm().format(at);

  Future<void> _setEnabled(bool enabled) async {
    if (!enabled) return _run(_cubit.disable);
    // Said in the app before Android asks: what is read, what for, and that
    // it stays on the phone.
    final s = S.of(context);
    final accepted = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        scrollable: true,
        title: Text(s.stepsSyncLabel),
        content: Text(s.stepsDisclosureBody),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(dialogContext).pop(false),
            child: Text(s.dialogCancelLabel),
          ),
          TextButton(
            onPressed: () => Navigator.of(dialogContext).pop(true),
            child: Text(s.healthSyncDisclosureContinueAction),
          ),
        ],
      ),
    );
    if (accepted != true) return;
    await _run(() async {
      if (!await _cubit.enable()) {
        _showMessage(s.stepsPermissionDeniedLabel);
        return;
      }
      // With a watch app around, ask now: the phone starts counting too as
      // soon as the permission is given.
      final sources = await _sources();
      if (sources.any((source) => !StepSource.isPhone(source.packageName))) {
        await _pickSource(sources);
      }
    });
  }

  Future<List<StepSource>> _sources() => _cubit.readSources();

  String _sourceName(S s, StepSource? source) {
    if (source == null) return s.stepsSourceAutomaticLabel;
    if (StepSource.isPhone(source.packageName)) return s.stepsSourcePhoneLabel;
    return source.label ?? source.packageName;
  }

  Future<void> _pickSource(List<StepSource> sources) async {
    if (!mounted) return;
    final chosen = _cubit.state.source?.packageName;
    // A record, so that "automatic" differs from a dismissed dialog.
    final picked = await showDialog<({String? packageName})>(
      context: context,
      builder: (_) => _StepSourceDialog(
        options: [
          (packageName: null, title: _sourceName(S.of(context), null)),
          for (final source in sources)
            (
              packageName: source.packageName,
              title:
                  '${_sourceName(S.of(context), source)}\n'
                  '${S.of(context).stepsTodayLabel(formatSteps(context, source.stepsToday))}',
            ),
        ],
        chosen: chosen,
      ),
    );
    if (picked != null) await _cubit.setSource(picked.packageName);
  }

  Future<void> _syncNow() => _run(_cubit.syncNow);

  Future<void> _run(Future<void> Function() action) async {
    if (_busy) return;
    setState(() => _busy = true);
    final failed = S.of(context).stepsSyncFailedLabel;
    try {
      await action();
    } catch (error, stackTrace) {
      _log.warning('Step sync action failed', error, stackTrace);
      _showMessage(failed);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  void _showMessage(String message) {
    if (!mounted) return;
    ScaffoldMessenger.of(
      context,
    ).showSnackBar(SnackBar(content: Text(message)));
  }

  Future<void> _editGoal(int current) async {
    final goal = await showDialog<int>(
      context: context,
      builder: (_) => _StepsGoalDialog(goal: current),
    );
    if (goal != null) await _run(() => _cubit.setGoal(goal));
  }
}

class _StepSourceDialog extends StatelessWidget {
  final List<({String? packageName, String title})> options;
  final String? chosen;

  const _StepSourceDialog({required this.options, required this.chosen});

  @override
  Widget build(BuildContext context) {
    final s = S.of(context);
    return SimpleDialog(
      title: Text(s.stepsSourceLabel),
      children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(24, 0, 24, 8),
          child: Text(s.stepsSourceBody),
        ),
        for (final option in options)
          Semantics(
            identifier:
                'steps-source-'
                '${option.packageName?.replaceAll('.', '-') ?? 'automatic'}',
            child: SimpleDialogOption(
              onPressed: () =>
                  Navigator.of(context).pop((packageName: option.packageName)),
              child: Row(
                children: [
                  Icon(
                    option.packageName == chosen
                        ? Icons.radio_button_checked_rounded
                        : Icons.radio_button_off_rounded,
                  ),
                  const SizedBox(width: 12),
                  Expanded(child: Text(option.title)),
                ],
              ),
            ),
          ),
      ],
    );
  }
}

class _StepsGoalDialog extends StatefulWidget {
  final int goal;

  const _StepsGoalDialog({required this.goal});

  @override
  State<_StepsGoalDialog> createState() => _StepsGoalDialogState();
}

class _StepsGoalDialogState extends State<_StepsGoalDialog> {
  late final _controller = TextEditingController(text: '${widget.goal}');

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  int? get _entered {
    final steps = int.tryParse(_controller.text);
    return steps != null &&
            steps >= StepsBook.minGoal &&
            steps <= StepsBook.maxGoal
        ? steps
        : null;
  }

  @override
  Widget build(BuildContext context) {
    final s = S.of(context);
    return AlertDialog(
      title: Text(s.stepsGoalLabel),
      content: Semantics(
        identifier: 'steps-goal-field',
        child: TextField(
          controller: _controller,
          autofocus: true,
          keyboardType: TextInputType.number,
          inputFormatters: [FilteringTextInputFormatter.digitsOnly],
          decoration: InputDecoration(
            helperText:
                '${formatSteps(context, StepsBook.minGoal)} – '
                '${formatSteps(context, StepsBook.maxGoal)}',
          ),
          onChanged: (_) => setState(() {}),
        ),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.of(context).pop(),
          child: Text(s.dialogCancelLabel),
        ),
        TextButton(
          onPressed: _entered == null
              ? null
              : () => Navigator.of(context).pop(_entered),
          child: Text(s.dialogOKLabel),
        ),
      ],
    );
  }
}
