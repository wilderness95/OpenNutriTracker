import 'package:flutter/widgets.dart';
import 'package:opennutritracker/features/hu_body/presentation/body_labels.dart';
import 'package:opennutritracker/features/hu_export/domain/spreadsheet_builder.dart';
import 'package:opennutritracker/features/settings/domain/usecase/export_data_usecase.dart';
import 'package:opennutritracker/generated/l10n.dart';

/// What the export dialog offers. The spreadsheet is not one of upstream's
/// [ExportFormat]s, because each of those can also be imported.
enum ExportKind {
  backup(ExportFormat.json),
  excel(null),
  csv(ExportFormat.csv);

  /// Null for the one that cannot be imported.
  final ExportFormat? format;

  const ExportKind(this.format);

  String label(S s) => switch (this) {
    ExportKind.backup => s.exportFormatBackup,
    ExportKind.excel => s.exportFormatExcel,
    ExportKind.csv => 'CSV',
  };

  String description(S s) => switch (this) {
    ExportKind.backup => s.exportBackupDescription,
    ExportKind.excel => s.exportExcelDescription,
    ExportKind.csv => s.exportImportDescription,
  };
}

/// The names as [context] shows them. Taken from the navigator, which is
/// still there if the dialog is closed while the file is being made.
SpreadsheetNames spreadsheetNamesOf(BuildContext context) {
  final root = Navigator.of(context, rootNavigator: true).context;
  return SpreadsheetNames(
    s: S.of(context),
    activity: (activity) => activity.physicalActivityEntity.getName(root),
    bodyPart: (part) => part.label(root),
  );
}
