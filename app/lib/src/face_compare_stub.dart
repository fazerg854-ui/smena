import 'dart:typed_data';

import 'face_compare.dart';

Future<FaceCompareResult> compareFacesImpl(
  Uint8List etalon,
  Uint8List shot,
) async {
  return const FaceCompareResult(
    ok: false,
    error: 'Сравнение лиц доступно только в веб-версии',
  );
}
