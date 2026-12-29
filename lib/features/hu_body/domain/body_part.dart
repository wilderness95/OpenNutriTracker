/// What can be measured around the body, in the order it is listed.
///
/// The names are storage keys and part of the export: renaming one loses what
/// was stored under it.
enum BodyPart {
  waist,
  belly,
  hips,
  chest,
  shoulders,
  neck,
  armLeft,
  armRight,
  thighLeft,
  thighRight,
  calfLeft,
  calfRight;

  static BodyPart? byName(String name) {
    for (final part in values) {
      if (part.name == name) return part;
    }
    return null;
  }
}

/// One circumference on one day.
typedef BodyReading = ({DateTime day, double cm});

/// The change from the first to the latest of [readings], or null when there
/// is nothing to compare yet.
double? changeOf(List<BodyReading> readings) =>
    readings.length < 2 ? null : readings.last.cm - readings.first.cm;
