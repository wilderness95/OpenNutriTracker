import 'package:flutter/widgets.dart';
import 'package:intl/intl.dart';
import 'package:opennutritracker/features/hu_body/domain/body_part.dart';
import 'package:opennutritracker/generated/l10n.dart';

extension BodyPartLabels on BodyPart {
  String label(BuildContext context) {
    final s = S.of(context);
    return switch (this) {
      BodyPart.waist => s.bodyPartWaist,
      BodyPart.belly => s.bodyPartBelly,
      BodyPart.hips => s.bodyPartHips,
      BodyPart.chest => s.bodyPartChest,
      BodyPart.shoulders => s.bodyPartShoulders,
      BodyPart.neck => s.bodyPartNeck,
      BodyPart.armLeft => s.bodyPartArmLeft,
      BodyPart.armRight => s.bodyPartArmRight,
      BodyPart.thighLeft => s.bodyPartThighLeft,
      BodyPart.thighRight => s.bodyPartThighRight,
      BodyPart.calfLeft => s.bodyPartCalfLeft,
      BodyPart.calfRight => s.bodyPartCalfRight,
    };
  }

  /// Where to put the tape, so that two measurements compare.
  String tip(BuildContext context) {
    final s = S.of(context);
    return switch (this) {
      BodyPart.waist => s.bodyTipWaist,
      BodyPart.belly => s.bodyTipBelly,
      BodyPart.hips => s.bodyTipHips,
      BodyPart.chest => s.bodyTipChest,
      BodyPart.shoulders => s.bodyTipShoulders,
      BodyPart.neck => s.bodyTipNeck,
      BodyPart.armLeft || BodyPart.armRight => s.bodyTipArm,
      BodyPart.thighLeft || BodyPart.thighRight => s.bodyTipThigh,
      BodyPart.calfLeft || BodyPart.calfRight => s.bodyTipCalf,
    };
  }
}

String _locale(BuildContext context) =>
    Localizations.localeOf(context).toLanguageTag();

/// "84,5", without a unit.
String formatCmNumber(BuildContext context, double cm) =>
    NumberFormat('0.#', _locale(context)).format(cm);

String formatCm(BuildContext context, double cm) =>
    '${formatCmNumber(context, cm)} ${S.of(context).cmLabel}';

/// "−3,5 cm", "+1 cm" or "0 cm". A change is not coloured or called good or
/// bad: a bigger arm may be exactly what someone trains for.
String formatCmChange(BuildContext context, double change) {
  final size = formatCm(context, change.abs());
  final rounded = (change * 10).round();
  if (rounded == 0) return formatCm(context, 0);
  return rounded < 0 ? '−$size' : '+$size';
}

String formatBodyDay(BuildContext context, DateTime day) =>
    DateFormat.yMMMd(_locale(context)).format(day);

/// Reads "84,5" and "84.5" alike; null when it is no number.
double? parseCm(String text) =>
    double.tryParse(text.trim().replaceAll(',', '.'));
