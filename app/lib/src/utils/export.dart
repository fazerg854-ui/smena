import 'dart:typed_data';

import 'package:excel/excel.dart';
import 'package:download/download.dart';

/// Собирает .xlsx из списка строк и предлагает скачать файл.
///
/// Web: файл скачивается браузером. Android/iOS: открывается системное меню
/// «Сохранить / Отправить» (через `download`).
Future<void> exportTable({
  required String fileName,
  required List<String> headers,
  required List<List<Object?>> rows,
}) async {
  final excel = Excel.createExcel();
  final sheet = excel['Лист1'];
  sheet.appendRow(headers.map((h) => TextCellValue(h)).toList());
  for (final row in rows) {
    sheet.appendRow(row.map(_toCell).toList());
  }
  final bytes = excel.encode();
  if (bytes == null) return;
  final safe = fileName.endsWith('.xlsx') ? fileName : '$fileName.xlsx';
  final data = Uint8List.fromList(bytes);
  await download(Stream<int>.fromIterable(data), safe);
}

CellValue _toCell(Object? v) {
  if (v == null) return TextCellValue('');
  if (v is num) return DoubleCellValue(v.toDouble());
  if (v is bool) return TextCellValue(v ? 'да' : 'нет');
  return TextCellValue(v.toString());
}
