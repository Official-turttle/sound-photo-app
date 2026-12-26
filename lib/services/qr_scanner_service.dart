import 'dart:io';

import 'package:google_ml_kit/google_ml_kit.dart';
import 'package:image_picker/image_picker.dart';

/// Scans QR codes using google_ml_kit barcode scanner.
///
/// Supports scanning from the camera (live) and from an image picked
/// from the device library.
class QrScannerService {
  QrScannerService([this._picker]);

  final ImagePicker? _picker;

  ImagePicker get picker => _picker ?? ImagePicker();

  /// Scan once using the camera: capture a photo, then detect QR codes.
  ///
  /// Returns the raw QR content, or null if cancelled/no code found.
  Future<String?> scanFromCamera() async {
    try {
      final picked = await picker.pickImage(
        source: ImageSource.camera,
        imageQuality: 85,
        preferredCameraDevice: CameraDevice.front,
      );
      return await detectQrFromFileAsync(picked?.path);
    } on Exception catch (_) {
      return null;
    }
  }

  /// Scan a QR code from an image picked from the device library.
  ///
  /// Returns the raw QR content, or null if cancelled/no code found.
  Future<String?> scanFromLibrary() async {
    try {
      final picked = await picker.pickImage(
        source: ImageSource.gallery,
        imageQuality: 85,
      );
      return await detectQrFromFileAsync(picked?.path);
    } on Exception catch (_) {
      return null;
    }
  }

  /// Async version: detect QR codes from an image file path.
  Future<String?> detectQrFromFileAsync(String? path) async {
    if (path == null) return null;

    final inputImage = InputImage.fromFile(File(path));
    final barcodeScanner = GoogleMlKit.vision.barcodeScanner();
    final barcodes = await barcodeScanner.processImage(inputImage);
    await barcodeScanner.close();

    if (barcodes.isNotEmpty) {
      return barcodes.first.rawValue;
    }
    return null;
  }
}
