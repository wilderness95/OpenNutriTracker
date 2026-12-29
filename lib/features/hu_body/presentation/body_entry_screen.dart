import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:opennutritracker/core/presentation/widgets/app_card.dart';
import 'package:opennutritracker/core/styles/app_palette.dart';
import 'package:opennutritracker/core/styles/dimens.dart';
import 'package:opennutritracker/core/utils/locator.dart';
import 'package:opennutritracker/features/hu_body/data/body_store.dart';
import 'package:opennutritracker/features/hu_body/domain/body_part.dart';
import 'package:opennutritracker/features/hu_body/presentation/body_cubit.dart';
import 'package:opennutritracker/features/hu_body/presentation/body_labels.dart';
import 'package:opennutritracker/features/hu_flow/presentation/haptics.dart';
import 'package:opennutritracker/generated/l10n.dart';

/// Takes one day's measurements: any of them, none required.
class BodyEntryScreen extends StatefulWidget {
  /// The day to start with; today when null.
  final DateTime? day;

  /// The one to begin typing.
  final BodyPart? focus;

  const BodyEntryScreen({super.key, this.day, this.focus});

  @override
  State<BodyEntryScreen> createState() => _BodyEntryScreenState();
}

class _BodyEntryScreenState extends State<BodyEntryScreen> {
  final _cubit = locator<BodyCubit>();
  final _fields = {
    for (final part in BodyPart.values) part: TextEditingController(),
  };
  final _invalid = <BodyPart>{};
  late DateTime _day;
  bool _filled = false;
  bool _saving = false;

  @override
  void initState() {
    super.initState();
    _day = DateUtils.dateOnly(widget.day ?? DateTime.now());
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (_filled) return;
    _filled = true;
    _fill();
  }

  @override
  void dispose() {
    for (final field in _fields.values) {
      field.dispose();
    }
    super.dispose();
  }

  /// Puts in what that day already has, to correct or complete it.
  void _fill() {
    for (final MapEntry(:key, :value) in _fields.entries) {
      final cm = _cubit.state.on(key, _day);
      value.text = cm == null ? '' : formatCmNumber(context, cm);
    }
    _invalid.clear();
  }

  Future<void> _pickDay() async {
    final today = DateUtils.dateOnly(DateTime.now());
    final picked = await showDatePicker(
      context: context,
      initialDate: _day,
      firstDate: DateTime(2000),
      lastDate: today,
    );
    if (picked == null || !mounted || picked == _day) return;
    final before = _day;
    setState(() {
      // Typed but not saved yet: it goes along to the other day.
      final typed = {
        for (final MapEntry(:key, :value) in _fields.entries)
          if (parseCm(value.text) case final cm?
              when cm != _cubit.state.on(key, before))
            key: value.text,
      };
      _day = picked;
      _fill();
      for (final MapEntry(:key, :value) in typed.entries) {
        _fields[key]!.text = value;
      }
    });
  }

  Future<void> _save() async {
    if (_saving) return;
    final values = <BodyPart, double?>{};
    _invalid.clear();
    for (final MapEntry(:key, :value) in _fields.entries) {
      final stored = _cubit.state.on(key, _day);
      if (value.text.trim().isEmpty) {
        // Emptied on purpose; one that never had a value is just not measured.
        if (stored != null) values[key] = null;
        continue;
      }
      final cm = parseCm(value.text);
      if (cm == null || !BodyBook.isPlausible(cm)) {
        _invalid.add(key);
      } else {
        values[key] = cm;
      }
    }
    setState(() {});
    if (_invalid.isNotEmpty) return;
    final s = S.of(context);
    final messenger = ScaffoldMessenger.of(context);
    if (values.isEmpty) {
      messenger
        ..hideCurrentSnackBar()
        ..showSnackBar(SnackBar(content: Text(s.bodyNothingEntered)));
      return;
    }
    _saving = true;
    try {
      await _cubit.save(_day, values);
    } finally {
      _saving = false;
    }
    Haptics.done();
    if (!mounted) return;
    Navigator.of(context).pop();
    messenger
      ..hideCurrentSnackBar()
      ..showSnackBar(SnackBar(content: Text(s.bodySavedSnackbar)));
  }

  @override
  Widget build(BuildContext context) {
    final s = S.of(context);
    final text = Theme.of(context).textTheme;
    return Scaffold(
      appBar: AppBar(title: Text(s.bodyAddAction)),
      body: ListView(
        padding: const EdgeInsets.fromLTRB(
          Dimens.spacing16,
          Dimens.spacing8,
          Dimens.spacing16,
          Dimens.spacing24,
        ),
        children: [
          Text(s.bodyMeasureHint, style: text.bodyMedium),
          const SizedBox(height: Dimens.spacing16),
          AppCard(
            child: Semantics(
              identifier: 'body-entry-date',
              child: ListTile(
                leading: const Icon(Icons.event_rounded),
                title: Text(s.bodyDateLabel),
                trailing: Text(
                  formatBodyDay(context, _day),
                  style: text.titleSmall,
                ),
                onTap: _pickDay,
              ),
            ),
          ),
          const SizedBox(height: Dimens.spacing12),
          AppCard(
            padding: const EdgeInsets.symmetric(
              horizontal: Dimens.spacing16,
              vertical: Dimens.spacing4,
            ),
            child: Column(
              children: [
                for (final part in BodyPart.values)
                  _PartField(
                    part: part,
                    controller: _fields[part]!,
                    last: _cubit.state.latest(part),
                    invalid: _invalid.contains(part),
                    autofocus: part == widget.focus,
                    isLast: part == BodyPart.values.last,
                  ),
              ],
            ),
          ),
        ],
      ),
      bottomNavigationBar: SafeArea(
        // Above the keyboard, which is open nearly all the time here.
        child: Padding(
          padding: EdgeInsets.fromLTRB(
            Dimens.spacing16,
            Dimens.spacing8,
            Dimens.spacing16,
            Dimens.spacing12 + MediaQuery.viewInsetsOf(context).bottom,
          ),
          child: Semantics(
            identifier: 'body-entry-save',
            child: FilledButton(
              onPressed: _save,
              child: Text(s.buttonSaveLabel),
            ),
          ),
        ),
      ),
    );
  }
}

class _PartField extends StatelessWidget {
  final BodyPart part;
  final TextEditingController controller;
  final double? last;
  final bool invalid;
  final bool autofocus;
  final bool isLast;

  const _PartField({
    required this.part,
    required this.controller,
    required this.last,
    required this.invalid,
    required this.autofocus,
    required this.isLast,
  });

  @override
  Widget build(BuildContext context) {
    final s = S.of(context);
    final theme = Theme.of(context);
    final dark = theme.brightness == Brightness.dark;
    final palette = dark ? AppPalette.dark : AppPalette.light;
    final hint = invalid
        ? s.bodyInvalidValue
        : last == null
        ? part.tip(context)
        : '${part.tip(context)} · '
              '${s.bodyLastValue(formatCmNumber(context, last!))}';
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: Dimens.spacing8),
      child: Row(
        children: [
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(part.label(context), style: theme.textTheme.titleMedium),
                Text(
                  hint,
                  style: theme.textTheme.bodySmall?.copyWith(
                    color: invalid
                        ? theme.colorScheme.error
                        : palette.textMuted,
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(width: Dimens.spacing12),
          SizedBox(
            width: 92,
            child: Semantics(
              identifier: 'body-field-${part.name}',
              label: part.label(context),
              child: TextField(
                controller: controller,
                autofocus: autofocus,
                keyboardType: const TextInputType.numberWithOptions(
                  decimal: true,
                ),
                inputFormatters: [
                  FilteringTextInputFormatter.allow(
                    RegExp(r'^\d{0,3}([.,]\d?)?'),
                  ),
                ],
                textInputAction: isLast
                    ? TextInputAction.done
                    : TextInputAction.next,
                textAlign: TextAlign.end,
                style: theme.textTheme.titleMedium,
                decoration: const InputDecoration(isDense: true),
              ),
            ),
          ),
          const SizedBox(width: Dimens.spacing8),
          Text(s.cmLabel, style: theme.textTheme.bodyMedium),
        ],
      ),
    );
  }
}
