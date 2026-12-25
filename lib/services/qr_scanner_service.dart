import 'dart:io';

import 'package:google_ml_kit/google_ml_kit.dart';
import 'package:image_picker/image_picker.dart';

/// Scans QR codes using google_ml_kit barcode scanner.
///
/// Captures an image from the camera, then detects barcodes/QR codes in it.
class QrScannerService {
  QrScannerService([this._picker]);

  final ImagePicker? _picker;

  ImagePicker get picker => _picker ?? ImagePicker();

  /// Scan once using the camera: capture a photo, then detect QR codes.
  ///
  /// Returns the raw QR content, or null if cancelled/no code found.
  Future<String?> scan() async {
    try {
      final picked = await picker.pickImage(
        source: ImageSource.camera,
        imageQuality: 85,
      );
      if (picked == null) return null;

      final inputImage = InputImage.fromFile(File(picked.path));
      final barcodeScanner = GoogleMlKit.vision.barcodeScanner();
      final barcodes = await barcodeScanner.processImage(inputImage);
      await barcodeScanner.close();

      if (barcodes.isNotEmpty) {
        return barcodes.first.rawValue;
      }
      return null;
    } on Exception catch (_) {
      return null;
    }
  }
}
