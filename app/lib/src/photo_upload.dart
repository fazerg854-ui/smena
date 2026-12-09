import 'dart:typed_data';

import 'package:storage_client/storage_client.dart';

/// Uploads bytes as a JPEG to the given bucket (по умолчанию `photos`).
Future<String> uploadPhoto(
  dynamic storage,
  String path,
  Uint8List bytes, {
  String bucket = 'photos',
}) {
  return storage.from(bucket).uploadBinary(
        path,
        bytes,
        fileOptions: const FileOptions(contentType: 'image/jpeg'),
      );
}
