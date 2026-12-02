import 'dart:typed_data';

/// Mobile placeholder for web-only Html5Qrcode camera bridge.
class QrScannerBridge {
  static Future<void> startCamera({
    required String elementId,
    required void Function(String decoded) onSuccess,
    required void Function(String error) onError,
  }) async {
    onError('Use the Driver Ticket QR Token field on Android.');
  }

  static Future<void> stopCamera() async {}

  static Future<String> scanImageBytes(Uint8List bytes, String filename) async {
    throw Exception('Photo QR decode is available in the Web portal; enter the QR token directly on Android.');
  }
}
