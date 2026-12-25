import 'dart:io';

import 'package:flutter/material.dart';
import 'package:path_provider/path_provider.dart';
import 'package:qr_flutter/qr_flutter.dart';

/// Generates a QR code PNG image from a payload string.
class QrGeneratorService {
  QrGeneratorService();

  /// Generate a QR code image file for [payload] and return its path.
  ///
  /// If [outputDir] is provided, the QR is saved there (e.g. inside a memory
  /// folder). Otherwise it goes to the app's qr_cache directory.
  Future<String> generate({
    required String payload,
    required String fileName,
    String? outputDir,
  }) async {
    final dir = outputDir != null
        ? Directory(outputDir)
        : Directory('${(await getApplicationDocumentsDirectory()).path}/memories/qr_cache');

    await dir.create(recursive: true);

    final file = File('${dir.path}/$fileName');

    final qrImage = await QrPainter(
      data: payload,
      version: QrVersions.auto,
      gapless: false,
      eyeStyle: const QrEyeStyle(
        color: Color(0xFF000000),
      ),
      dataModuleStyle: const QrDataModuleStyle(
        color: Color(0xFF000000),
      ),
    ).toImageData(2048);

    if (qrImage == null) {
      throw StateException('Failed to generate QR code image');
    }

    await file.writeAsBytes(qrImage.buffer.asUint8List());
    return file.path;
  }
}

class StateException implements Exception {
  final String message;
  StateException(this.message);
  @override
  String toString() => 'StateException: $message';
}
