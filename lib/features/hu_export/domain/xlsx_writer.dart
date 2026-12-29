import 'dart:convert';
import 'dart:typed_data';

import 'package:archive/archive.dart';

/// How a column shows its values.
enum XlsxFormat {
  text(0),
  whole(2),
  oneDecimal(3),
  date(4),
  time(5),
  dateTime(6);

  /// The index into the `cellXfs` of [_styles]; 1 is the heading's.
  final int style;

  const XlsxFormat(this.style);
}

class XlsxColumn {
  final String title;
  final XlsxFormat format;

  /// In characters, as Excel counts it.
  final double width;

  const XlsxColumn(
    this.title, {
    this.format = XlsxFormat.text,
    this.width = 12,
  });
}

class XlsxSheet {
  final String name;
  final List<XlsxColumn> columns;

  /// Each cell a String, a num, a DateTime or null.
  final List<List<Object?>> rows;

  const XlsxSheet({
    required this.name,
    required this.columns,
    required this.rows,
  });
}

/// Writes a workbook with a heading row on every sheet that stays in view and
/// can be filtered. Only what the export needs: no formulas, so a food named
/// "=1+1" is just that text.
Uint8List writeXlsx(List<XlsxSheet> sheets) {
  final names = _sheetNames(sheets);
  final archive = Archive();
  void add(String name, String xml) {
    final bytes = utf8.encode(
      '<?xml version="1.0" encoding="UTF-8" standalone="yes"?>\n$xml',
    );
    archive.addFile(ArchiveFile(name, bytes.length, bytes));
  }

  const main = 'http://schemas.openxmlformats.org/spreadsheetml/2006/main';
  const package = 'http://schemas.openxmlformats.org/package/2006';
  const office =
      'http://schemas.openxmlformats.org/officeDocument/2006/relationships';
  const spreadsheet =
      'application/vnd.openxmlformats-officedocument.spreadsheetml';

  add('[Content_Types].xml', [
    '<Types xmlns="$package/content-types">',
    '<Default Extension="rels" '
        'ContentType="application/vnd.openxmlformats-package.relationships+xml"/>',
    '<Default Extension="xml" ContentType="application/xml"/>',
    '<Override PartName="/xl/workbook.xml" '
        'ContentType="$spreadsheet.sheet.main+xml"/>',
    '<Override PartName="/xl/styles.xml" '
        'ContentType="$spreadsheet.styles+xml"/>',
    for (var i = 1; i <= sheets.length; i++)
      '<Override PartName="/xl/worksheets/sheet$i.xml" '
          'ContentType="$spreadsheet.worksheet+xml"/>',
    '</Types>',
  ].join());
  add('_rels/.rels', [
    '<Relationships xmlns="$package/relationships">',
    '<Relationship Id="rId1" Type="$office/officeDocument" '
        'Target="xl/workbook.xml"/>',
    '</Relationships>',
  ].join());
  add('xl/workbook.xml', [
    '<workbook xmlns="$main" xmlns:r="$office"><sheets>',
    for (final (i, name) in names.indexed)
      '<sheet name="${_escape(name)}" sheetId="${i + 1}" r:id="rId${i + 1}"/>',
    '</sheets></workbook>',
  ].join());
  add('xl/_rels/workbook.xml.rels', [
    '<Relationships xmlns="$package/relationships">',
    for (var i = 1; i <= sheets.length; i++)
      '<Relationship Id="rId$i" Type="$office/worksheet" '
          'Target="worksheets/sheet$i.xml"/>',
    '<Relationship Id="rId${sheets.length + 1}" Type="$office/styles" '
        'Target="styles.xml"/>',
    '</Relationships>',
  ].join());
  add('xl/styles.xml', _styles(main));
  for (final (i, sheet) in sheets.indexed) {
    add('xl/worksheets/sheet${i + 1}.xml', _sheet(sheet, main));
  }
  return Uint8List.fromList(ZipEncoder().encode(archive));
}

String _styles(String main) =>
    '<styleSheet xmlns="$main">'
    '<numFmts count="4">'
    '<numFmt numFmtId="164" formatCode="0.0"/>'
    '<numFmt numFmtId="165" formatCode="yyyy\\-mm\\-dd"/>'
    '<numFmt numFmtId="166" formatCode="hh:mm"/>'
    '<numFmt numFmtId="167" formatCode="yyyy\\-mm\\-dd\\ hh:mm"/>'
    '</numFmts>'
    '<fonts count="2"><font><sz val="11"/><name val="Calibri"/></font>'
    '<font><b/><sz val="11"/><color rgb="FFFFFFFF"/><name val="Calibri"/>'
    '</font></fonts>'
    '<fills count="3"><fill><patternFill patternType="none"/></fill>'
    '<fill><patternFill patternType="gray125"/></fill>'
    '<fill><patternFill patternType="solid"><fgColor rgb="FF0E7A4D"/>'
    '</patternFill></fill></fills>'
    '<borders count="1"><border><left/><right/><top/><bottom/><diagonal/>'
    '</border></borders>'
    '<cellStyleXfs count="1"><xf numFmtId="0" fontId="0" fillId="0" '
    'borderId="0"/></cellStyleXfs>'
    '<cellXfs count="7">'
    '<xf numFmtId="0" fontId="0" fillId="0" borderId="0" xfId="0"/>'
    '<xf numFmtId="0" fontId="1" fillId="2" borderId="0" xfId="0" '
    'applyFont="1" applyFill="1" applyAlignment="1">'
    '<alignment vertical="center" wrapText="1"/></xf>'
    '${[1, 164, 165, 166, 167].map((id) => '<xf numFmtId="$id" fontId="0" '
        'fillId="0" borderId="0" xfId="0" applyNumberFormat="1"/>').join()}'
    '</cellXfs><cellStyles count="1"><cellStyle name="Normal" xfId="0" '
    'builtinId="0"/></cellStyles></styleSheet>';

String _sheet(XlsxSheet sheet, String main) {
  final xml = StringBuffer('<worksheet xmlns="$main">')
    ..write('<sheetViews><sheetView workbookViewId="0">')
    ..write('<pane ySplit="1" topLeftCell="A2" activePane="bottomLeft" ')
    ..write('state="frozen"/></sheetView></sheetViews><cols>');
  for (final (i, column) in sheet.columns.indexed) {
    xml.write(
      '<col min="${i + 1}" max="${i + 1}" width="${column.width}" '
      'customWidth="1"/>',
    );
  }
  xml.write('</cols><sheetData><row r="1">');
  for (final (i, column) in sheet.columns.indexed) {
    xml.write(_text('${_letters(i)}1', column.title, 1));
  }
  xml.write('</row>');
  for (final (index, row) in sheet.rows.indexed) {
    final number = index + 2;
    xml.write('<row r="$number">');
    for (final (i, value) in row.indexed) {
      final cell = '${_letters(i)}$number';
      final style = sheet.columns[i].format.style;
      switch (value) {
        case null:
          break;
        case final num number when !number.isFinite:
          break;
        case final num number:
          xml.write('<c r="$cell" s="$style"><v>$number</v></c>');
        case final DateTime moment:
          xml.write('<c r="$cell" s="$style"><v>${_serial(moment)}</v></c>');
        default:
          xml.write(_text(cell, '$value', 0));
      }
    }
    xml.write('</row>');
  }
  final last = '${_letters(sheet.columns.length - 1)}${sheet.rows.length + 1}';
  xml.write('</sheetData><autoFilter ref="A1:$last"/></worksheet>');
  return xml.toString();
}

String _text(String cell, String value, int style) =>
    '<c r="$cell" s="$style" t="inlineStr"><is>'
    '<t xml:space="preserve">${_escape(value)}</t></is></c>';

/// Days since the end of 1899, on the clock the user read: the hours a
/// daylight-saving change adds or takes away must not shift a date.
double _serial(DateTime moment) =>
    DateTime.utc(
      moment.year,
      moment.month,
      moment.day,
      moment.hour,
      moment.minute,
      moment.second,
    ).difference(DateTime.utc(1899, 12, 30)).inSeconds /
    Duration.secondsPerDay;

/// 0 is A, 26 is AA.
String _letters(int index) {
  var letters = '';
  for (var rest = index + 1; rest > 0; rest = (rest - 1) ~/ 26) {
    letters = String.fromCharCode(65 + (rest - 1) % 26) + letters;
  }
  return letters;
}

/// Excel refuses to open a file whose cell is longer than this.
const _longestText = 32767;

/// Characters XML 1.0 has no way to write.
final _unwritable = RegExp(
  r'[\u0000-\u0008\u000B\u000C\u000E-\u001F\uFFFE\uFFFF]',
);

String _escape(String value) {
  var text = value.replaceAll(_unwritable, '');
  if (text.length > _longestText) text = text.substring(0, _longestText);
  return const HtmlEscape(HtmlEscapeMode.attribute).convert(text);
}

/// Excel's own rules for a sheet's name: 31 characters, none of these, and
/// no two alike.
List<String> _sheetNames(List<XlsxSheet> sheets) {
  final used = <String>{};
  return [
    for (final sheet in sheets)
      () {
        var name = sheet.name.replaceAll(RegExp(r"[\[\]:*?/\\']"), ' ').trim();
        if (name.length > 28) name = name.substring(0, 28).trim();
        final base = name;
        for (var n = 2; !used.add(name.toLowerCase()); n++) {
          name = '$base $n';
        }
        return name;
      }(),
  ];
}
