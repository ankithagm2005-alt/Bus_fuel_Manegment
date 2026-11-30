import 'dart:io';
import 'dart:math';
import 'dart:typed_data';
import 'package:mime/mime.dart';
import 'package:shelf/shelf.dart';
import '../config.dart';

class UploadUtils {
  /// Extracts uploaded file bytes and filename from multipart request
  static Future<Map<String, dynamic>?> parseMultipartUpload(Request request, String fieldName) async {
    final contentType = request.headers['content-type'] ?? request.headers['Content-Type'];
    if (contentType == null || !contentType.contains('multipart/form-data')) {
      return null;
    }

    final boundary = RegExp(r'boundary=([^;]+)').firstMatch(contentType)?.group(1);
    if (boundary == null) return null;

    final transformer = MimeMultipartTransformer(boundary);
    final parts = await transformer.bind(request.read()).toList();

    for (final part in parts) {
      final contentDisposition = part.headers['content-disposition'];
      if (contentDisposition != null && contentDisposition.contains('name="$fieldName"')) {
        // Extract original filename if present
        final filenameMatch = RegExp(r'filename="([^"]+)"').firstMatch(contentDisposition);
        final origFilename = filenameMatch?.group(1) ?? 'receipt.jpg';
        
        // Read file bytes
        final bytesBuilder = BytesBuilder();
        await for (final chunk in part) {
          bytesBuilder.add(chunk);
        }
        final bytes = bytesBuilder.toBytes();

        return {
          'filename': origFilename,
          'bytes': bytes,
        };
      }
    }
    return null;
  }

  /// Generates a safe random receipt filename and saves it to upload directory
  static Future<String> saveReceiptBytes(Uint8List bytes, String originalFilename) async {
    String ext = 'jpg';
    final dotIdx = originalFilename.lastIndexOf('.');
    if (dotIdx != -1) {
      ext = originalFilename.substring(dotIdx + 1).toLowerCase();
    }
    if (!['jpg', 'jpeg', 'png', 'webp', 'pdf'].contains(ext)) {
      ext = 'jpg';
    }

    final rng = Random();
    final hexCode = List.generate(12, (_) => rng.nextInt(16).toRadixString(16)).join();
    final uniqueName = 'receipt_$hexCode.$ext';

    final savePath = '${AppConfig.uploadFolder}/$uniqueName';
    final file = File(savePath);
    await file.writeAsBytes(bytes);
    return uniqueName;
  }
}
