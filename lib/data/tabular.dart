import 'dart:convert';
import 'dart:typed_data';
import 'package:excel/excel.dart';
import '../core/arabic.dart';

/// Octets 0x80-0xFF de Windows-1256 (Excel arabe enregistre souvent le CSV ainsi).
const _cp1256 = '€پ‚ƒ„…†‡ˆ‰ٹ‹Œچژڈگ‘’“”•–—ک™ڑ›œ\u200c\u200dں\u00a0،¢£¤¥¦§¨©ھ«¬\u00ad®¯°±²³´µ¶·¸¹؛»¼½¾؟ہءآأؤإئابةتثجحخدذرزسشصض×طظعغـفقكàلâمنهوçèéêëىيîïًٌٍَôُِ÷ّùْûü\u200e\u200fے';

String decodeText(Uint8List b) {
  if (b.length >= 2 && ((b[0] == 0xFF && b[1] == 0xFE) || (b[0] == 0xFE && b[1] == 0xFF))) {
    final little = b[0] == 0xFF;
    return String.fromCharCodes([
      for (var i = 2; i + 1 < b.length; i += 2) little ? b[i] | b[i + 1] << 8 : b[i] << 8 | b[i + 1]
    ]);
  }
  try {
    final s = utf8.decode(b);
    return s.startsWith('\uFEFF') ? s.substring(1) : s;
  } on FormatException {
    return String.fromCharCodes([for (final c in b) c < 0x80 ? c : _cp1256.codeUnitAt(c - 0x80)]);
  }
}

/// CSV : séparateur détecté (; , tabulation), guillemets et retours à la ligne protégés.
List<List<String>> parseCsv(String s) {
  final first = s.split('\n').first;
  var sep = ',';
  for (final c in [';', '\t']) {
    if (c.allMatches(first).length > sep.allMatches(first).length) sep = c;
  }
  final rows = <List<String>>[];
  var row = <String>[], cell = StringBuffer(), quoted = false;
  void endCell() {
    row.add(cell.toString().trim());
    cell = StringBuffer();
  }

  void endRow() {
    endCell();
    if (row.any((c) => c.isNotEmpty)) rows.add(row);
    row = [];
  }

  for (var i = 0; i < s.length; i++) {
    final c = s[i];
    if (quoted) {
      if (c == '"') {
        if (i + 1 < s.length && s[i + 1] == '"') {
          cell.write('"');
          i++;
        } else {
          quoted = false;
        }
      } else {
        cell.write(c);
      }
    } else if (c == '"') {
      quoted = true;
    } else if (c == sep) {
      endCell();
    } else if (c == '\n') {
      endRow();
    } else if (c != '\r') {
      cell.write(c);
    }
  }
  endRow();
  return rows;
}

List<List<String>> readTable(String fileName, Uint8List bytes) {
  if (fileName.toLowerCase().endsWith('.xlsx') || (bytes.length > 1 && bytes[0] == 0x50 && bytes[1] == 0x4B)) {
    final x = Excel.decodeBytes(bytes);
    for (final sheet in x.tables.values) {
      final rows = [
        for (final r in sheet.rows) [for (final c in r) (c?.value?.toString() ?? '').trim()]
      ].where((r) => r.any((c) => c.isNotEmpty)).toList();
      if (rows.isNotEmpty) return rows;
    }
    return [];
  }
  return parseCsv(decodeText(bytes));
}

const _nameHeads = ['الاسم واللقب', 'اسم التلميذ', 'الاسم الكامل', 'التلميذ', 'nom et prenom', 'nom complet', 'eleve', 'name', 'nom', 'الاسم'];
const _firstHeads = ['الاسم', 'prenom', 'prénom', 'first name'];
const _lastHeads = ['اللقب', 'nom', 'last name'];

/// Extrait les noms d'élèves : colonne reconnue par son titre, sinon première colonne de texte.
List<String> extractNames(List<List<String>> rows) {
  if (rows.isEmpty) return [];
  final head = rows.first.map(normalizeAr).toList();
  int find(List<String> keys) => head.indexWhere((h) => keys.map(normalizeAr).contains(h));
  String at(List<String> r, int i) => i < r.length ? r[i] : '';
  final fi = find(_firstHeads), li = find(_lastHeads);
  if (fi >= 0 && li >= 0 && fi != li) {
    return [for (final r in rows.skip(1)) '${at(r, fi)} ${at(r, li)}'.trim()].where((e) => e.isNotEmpty).toList();
  }
  var col = -1;
  for (final k in _nameHeads) {
    col = find([k]);
    if (col >= 0) break;
  }
  final skip = col >= 0 ? 1 : 0;
  if (col < 0) {
    final letter = RegExp(r'\p{L}{2,}', unicode: true);
    final width = rows.map((r) => r.length).reduce((a, b) => a > b ? a : b);
    for (var i = 0; i < width; i++) {
      if (rows.where((r) => letter.hasMatch(at(r, i))).length * 2 > rows.length) {
        col = i;
        break;
      }
    }
    if (col < 0) return [];
  }
  return [for (final r in rows.skip(skip)) at(r, col)].where((e) => e.isNotEmpty).toList();
}

/// CSV UTF-8 avec BOM : s'ouvre correctement dans Excel. Neutralise les formules.
Uint8List toCsv(List<List<Object?>> rows) {
  String cell(Object? v) {
    var s = v?.toString() ?? '';
    if (v is String && RegExp(r'^[=+\-@\t\r]').hasMatch(s)) s = "'$s";
    return s.contains(RegExp('[;"\n]')) ? '"${s.replaceAll('"', '""')}"' : s;
  }

  return Uint8List.fromList([0xEF, 0xBB, 0xBF, ...utf8.encode(rows.map((r) => r.map(cell).join(';')).join('\r\n'))]);
}

/// Classeur Excel de droite à gauche : nom de feuille -> lignes (la première est l'en-tête).
Uint8List toXlsx(Map<String, List<List<Object?>>> sheets) {
  final x = Excel.createExcel();
  final initial = x.getDefaultSheet()!;
  sheets.forEach((name, rows) {
    final s = x[name];
    s.isRTL = true;
    for (var r = 0; r < rows.length; r++) {
      for (var c = 0; c < rows[r].length; c++) {
        final v = rows[r][c];
        final cell = s.cell(CellIndex.indexByColumnRow(columnIndex: c, rowIndex: r));
        cell.value = switch (v) {
          null => null,
          int n => IntCellValue(n),
          double n => DoubleCellValue(double.parse(n.toStringAsFixed(2))),
          _ => TextCellValue(v.toString()),
        };
        if (r == 0) {
          cell.cellStyle = CellStyle(
              bold: true,
              backgroundColorHex: ExcelColor.fromHexString('FF0F8A5F'),
              fontColorHex: ExcelColor.white);
        }
      }
    }
    for (var c = 0; c < (rows.isEmpty ? 0 : rows.first.length); c++) {
      s.setColumnWidth(c, c == 0 ? 28 : 18);
    }
  });
  if (!sheets.containsKey(initial)) x.delete(initial);
  return Uint8List.fromList(x.encode()!);
}
