import 'dart:io';
import 'dart:math' as math;
import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:flutter/material.dart';

class ShareCardService {
  const ShareCardService();

  /// Creates a shareable image (photo + QR badge overlay) and returns its path.
  Future<String> generate({
    required String photoPath,
    required String qrPath,
    required String outputPath,
    String badgeLabel = 'Scan to play',
    bool showLiveBadge = false,
  }) async {
    final photoBytes = await File(photoPath).readAsBytes();
    final qrBytes = await File(qrPath).readAsBytes();
    final photo = await _decode(Uint8List.fromList(photoBytes));
    final qr = await _decode(Uint8List.fromList(qrBytes));

    const maxWidth = 1080.0;
    final scale = maxWidth / photo.width;
    final w = maxWidth;
    final h = photo.height * scale;

    final recorder = ui.PictureRecorder();
    final canvas = Canvas(recorder);

    // Background/photo
    final photoRect = Rect.fromLTWH(0, 0, w, h);
    paintImage(
      canvas: canvas,
      rect: photoRect,
      image: photo,
      fit: BoxFit.cover,
    );

    // Subtle bottom gradient for readability
    final gradientPaint = Paint()
      ..shader = ui.Gradient.linear(
        Offset(0, h * 0.65),
        Offset(0, h),
        [Colors.transparent, Colors.black.withValues(alpha: 0.35)],
      );
    canvas.drawRect(photoRect, gradientPaint);

    // QR badge (bottom-right)
    final qrSize = math.max(160.0, w * 0.22);
    final pad = w * 0.04;
    final badgePad = 14.0;
    final labelHeight = 26.0;
    final badgeW = qrSize + badgePad * 2;
    final badgeH = qrSize + badgePad * 2 + labelHeight;
    final badgeRect = RRect.fromRectAndRadius(
      Rect.fromLTWH(w - badgeW - pad, h - badgeH - pad, badgeW, badgeH),
      const Radius.circular(20),
    );
    final badgePaint = Paint()..color = Colors.white.withValues(alpha: 0.96);
    canvas.drawRRect(badgeRect, badgePaint);
    // Border
    final borderPaint = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = 2
      ..color = Colors.black.withValues(alpha: 0.08);
    canvas.drawRRect(badgeRect, borderPaint);

    final qrRect = Rect.fromLTWH(
      badgeRect.left + badgePad,
      badgeRect.top + badgePad,
      qrSize,
      qrSize,
    );
    paintImage(canvas: canvas, rect: qrRect, image: qr, fit: BoxFit.contain);

    _drawText(
      canvas,
      badgeLabel,
      Offset(badgeRect.left + badgeW / 2, qrRect.bottom + 6),
      size: 16,
      color: const Color(0xFF333333),
      center: true,
      weight: FontWeight.w600,
    );

    // LIVE / memory badge (top-left)
    if (showLiveBadge) {
      final liveRect = RRect.fromRectAndRadius(
        Rect.fromLTWH(pad, pad, 120, 44),
        const Radius.circular(22),
      );
      canvas.drawRRect(liveRect, Paint()..color = Colors.black.withValues(alpha: 0.55));
      // red dot
      canvas.drawCircle(
        Offset(liveRect.left + 22, liveRect.top + 22),
        6,
        Paint()..color = const Color(0xFFFF5252),
      );
      _drawText(
        canvas,
        'LIVE',
        Offset(liveRect.left + 42, liveRect.top + 11),
        size: 18,
        color: Colors.white,
        weight: FontWeight.bold,
      );
    }

    final picture = recorder.endRecording();
    final out = await picture.toImage(w.round(), h.round());
    final data = await out.toByteData(format: ui.ImageByteFormat.png);
    if (data == null) {
      throw StateError('Failed to encode share card');
    }
    final file = File(outputPath);
    await file.writeAsBytes(data.buffer.asUint8List(), flush: true);
    return file.path;
  }

  Future<ui.Image> _decode(Uint8List bytes) async {
    final codec = await ui.instantiateImageCodec(bytes);
    final frame = await codec.getNextFrame();
    return frame.image;
  }

  void _drawText(
    Canvas canvas,
    String text,
    Offset offset, {
    required double size,
    required Color color,
    bool center = false,
    FontWeight weight = FontWeight.normal,
  }) {
    final tp = TextPainter(
      text: TextSpan(
        text: text,
        style: TextStyle(color: color, fontSize: size, fontWeight: weight),
      ),
      textDirection: TextDirection.ltr,
    )..layout();
    final pos = center ? Offset(offset.dx - tp.width / 2, offset.dy) : offset;
    tp.paint(canvas, pos);
  }
}
