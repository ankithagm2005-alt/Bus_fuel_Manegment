import 'dart:js_interop';
import 'dart:typed_data';

@JS('gmuQr.startCamera')
external JSPromise _jsStartCamera(
  JSString elementId,
  JSString? cameraId,
  JSFunction onSuccess,
  JSFunction onError,
);

@JS('gmuQr.stopCamera')
external JSPromise _jsStopCamera();

@JS('gmuQr.scanFileBytes')
external JSPromise<JSString> _jsScanFileBytes(JSUint8Array bytes, JSString filename);

@JS('gmuQr.getCameras')
external JSPromise<JSString> _jsGetCameras();

class QrScannerBridge {
  static Future<String> getCamerasJson() async {
    final res = await _jsGetCameras().toDart;
    return res.toDart;
  }

  static Future<void> startCamera({
    required String elementId,
    String? cameraId,
    required void Function(String decoded) onSuccess,
    required void Function(String error) onError,
  }) async {
    await _jsStartCamera(
      elementId.toJS,
      cameraId?.toJS,
      ((JSString val) => onSuccess(val.toDart)).toJS,
      ((JSString err) => onError(err.toDart)).toJS,
    ).toDart;
  }

  static Future<void> stopCamera() async {
    await _jsStopCamera().toDart;
  }

  static Future<String> scanImageBytes(Uint8List bytes, String filename) async {
    final decoded = await _jsScanFileBytes(bytes.toJS, filename.toJS).toDart;
    return decoded.toDart;
  }
}
