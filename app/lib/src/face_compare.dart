import 'dart:typed_data';

import 'package:flutter/foundation.dart' show kIsWeb;

import 'face_compare_stub.dart'
    if (dart.library.js_interop) 'face_compare_web.dart';

// Бесплатное сравнение лиц на устройстве (MediaPipe через web).
// На не-web платформах возвращает null — проверка недоступна.

class FaceCompareResult {
  const FaceCompareResult({
    required this.ok,
    this.match = false,
    this.distance,
    this.percent,
    this.error,
  });

  final bool ok;
  final bool match;
  final double? distance;
  final double? percent;
  final String? error;

  bool get isSamePerson => ok && match;
}

/// Сравнение двух лиц. Возвращает null, если платформа не поддерживает.
Future<FaceCompareResult?> compareFaces(
  Uint8List etalon,
  Uint8List shot,
) async {
  if (!kIsWeb) return null;
  return compareFacesImpl(etalon, shot);
}
