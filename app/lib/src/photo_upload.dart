import 'dart:typed_data';

import 'package:storage_client/storage_client.dart';

/// Uploads bytes to the public `photos` bucket with a JPEG content type.
/// Returned by `upload()` above.
Future<String> uploadPhoto(
  dynamic storage,
  String path,
  Uint8List bytes,
) {
  return storage.from('photos').uploadBinary(
        path,
        bytes,
        fileOptions: const FileOptions(contentType: 'image/jpeg'),
      );
}
