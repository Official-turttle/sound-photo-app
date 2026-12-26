import 'dart:io';
import 'dart:ui' as ui;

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

    // Render with explicit white quiet zone for better scanner compatibility.
    const double size = 1024;
    const double padding = 64;
    final painter = QrPainter(
      data: payload,
      version: QrVersions.auto,
      gapless: true,
      errorCorrectionLevel: QrErrorCorrectLevel.M,
      eyeStyle: const QrEyeStyle(
        eyeShape: QrEyeShape.square,
        color: Color(0xFF000000),
      ),
      dataModuleStyle: const QrDataModuleStyle(
        dataModuleShape: QrDataModuleShape.square,
        color: Color(0xFF000000),
      ),
    );

    final recorder = ui.PictureRecorder();
    final canvas = Canvas(recorder);
    final bgPaint = Paint()..color = const Color(0xFFFFFFFF);
    canvas.drawRect(const Rect.fromLTWH(0, 0, size, size), bgPaint);
    canvas.save();
    canvas.translate(padding, padding);
    painter.paint(canvas, Size(size - (padding * 2), size - (padding * 2)));
    canvas.restore();
    final picture = recorder.endRecording();
    final image = await picture.toImage(size.toInt(), size.toInt());
    final byteData = await image.toByteData(format: ui.ImageByteFormat.png);
    if (byteData == null) {
      throw StateError('Failed to encode QR code image');
    }

    await file.writeAsBytes(byteData.buffer.asUint8List(), flush: true);
    return file.path;
  }
}
