import 'dart:async';
import 'dart:convert';
import 'dart:js_interop';
import 'dart:typed_data';

import 'face_compare.dart';

@JS('faceCompare')
external JSPromise<JSObject> _faceCompare(
  JSString etalon,
  JSString shot,
);

String _dataUrl(Uint8List bytes) =>
    'data:image/jpeg;base64,${base64Encode(bytes)}';

Future<FaceCompareResult> compareFacesImpl(
  Uint8List etalon,
  Uint8List shot,
) async {
  try {
    final obj = await _faceCompare(
      _dataUrl(etalon).toJS,
      _dataUrl(shot).toJS,
    ).toDart;
    final map = obj.dartify() as Map?;
    final ok = map?['ok'] == true;
    final match = map?['match'] == true;
    final dist = (map?['distance'] as num?)?.toDouble();
    final pct = (map?['percent'] as num?)?.toDouble();
    final err = map?['error'] as String?;
    return FaceCompareResult(
      ok: ok,
      match: match,
      distance: dist,
      percent: pct,
      error: err,
    );
  } catch (e) {
    return FaceCompareResult(ok: false, error: '$e');
  }
}
