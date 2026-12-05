import 'dart:typed_data';

String resolveBrowserServerUrl() => 'http://127.0.0.1:5000';

void triggerPdfDownload(Uint8List bytes, String downloadFilename) {
  // No-op in non-browser VM tests.
}
