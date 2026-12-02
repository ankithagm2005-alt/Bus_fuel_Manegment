import 'dart:typed_data';
import 'package:image/image.dart' as img;
import 'package:zxing2/qrcode.dart';

/// Pure Dart QR image decoder using zxing2 + image (no JavaScript files).
class QrScannerBridge {
  static String decodeQrBytes(Uint8List bytes) {
    final decoded = img.decodeImage(bytes);
    if (decoded == null) {
      throw Exception('Unable to decode image file.');
    }
    final abgr = decoded
        .convert(numChannels: 4)
        .getBytes(order: img.ChannelOrder.abgr)
        .buffer
        .asInt32List();
    final source = RGBLuminanceSource(decoded.width, decoded.height, abgr);
    final bitmap = BinaryBitmap(GlobalHistogramBinarizer(source));
    final result = QRCodeReader().decode(bitmap);
    return result.text;
  }
}
