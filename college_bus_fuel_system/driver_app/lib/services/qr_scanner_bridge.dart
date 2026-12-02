import 'dart:typed_data';
import 'package:image/image.dart' as img;
import 'package:zxing2/qrcode.dart';

/// Pure Dart QR image decoder using zxing2 + image (no JavaScript files).
class QrScannerBridge {
  static String _decodeWithBinarizers(img.Image image) {
    final abgr = image
        .convert(numChannels: 4)
        .getBytes(order: img.ChannelOrder.abgr)
        .buffer
        .asInt32List();
    final source = RGBLuminanceSource(image.width, image.height, abgr);

    try {
      final hybrid = BinaryBitmap(HybridBinarizer(source));
      return QRCodeReader().decode(hybrid).text;
    } catch (_) {
      final global = BinaryBitmap(GlobalHistogramBinarizer(source));
      return QRCodeReader().decode(global).text;
    }
  }

  static String decodeQrBytes(Uint8List bytes) {
    final decoded = img.decodeImage(bytes);
    if (decoded == null) {
      throw Exception('Unable to decode image file. Please select a valid PNG or JPEG QR photo.');
    }

    try {
      return _decodeWithBinarizers(decoded);
    } catch (_) {
      final maxDim = decoded.width > decoded.height ? decoded.width : decoded.height;
      if (maxDim > 900) {
        final resized = img.copyResize(
          decoded,
          width: decoded.width >= decoded.height ? 900 : null,
          height: decoded.height > decoded.width ? 900 : null,
        );
        return _decodeWithBinarizers(resized);
      } else if (maxDim < 400) {
        final upscaled = img.copyResize(decoded, width: decoded.width * 2, height: decoded.height * 2);
        return _decodeWithBinarizers(upscaled);
      }
      rethrow;
    }
  }
}
