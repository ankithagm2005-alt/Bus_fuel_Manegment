import 'dart:js_interop';
import 'dart:typed_data';
import 'package:web/web.dart' as web;

String resolveBrowserServerUrl() {
  final loc = web.window.location;
  final port = loc.port;
  if (port == '3000' || port == '5000' || port.isEmpty) {
    return '';
  }
  return '${loc.protocol}//${loc.hostname}:5000';
}

void triggerPdfDownload(Uint8List bytes, String downloadFilename) {
  final blob = web.Blob(
    [bytes.toJS].toJS,
    web.BlobPropertyBag(type: 'application/pdf'),
  );
  final url = web.URL.createObjectURL(blob);
  final anchor = web.document.createElement('a') as web.HTMLAnchorElement;
  anchor.href = url;
  anchor.download = downloadFilename;
  web.document.body?.append(anchor);
  anchor.click();
  anchor.remove();
  web.URL.revokeObjectURL(url);
}
