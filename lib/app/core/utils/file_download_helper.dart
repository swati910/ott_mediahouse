import 'dart:typed_data';

import 'file_download_helper_stub.dart'
    if (dart.library.html) 'file_download_helper_web.dart'
    if (dart.library.io) 'file_download_helper_io.dart' as impl;

/// Saves [bytes] as [fileName]: a browser download on web, a temporary
/// file opened with the default app elsewhere.
Future<void> saveFile(Uint8List bytes, String fileName, String mimeType) =>
    impl.saveFile(bytes, fileName, mimeType);
