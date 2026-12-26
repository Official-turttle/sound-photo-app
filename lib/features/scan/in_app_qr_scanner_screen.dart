import 'dart:async';

import 'package:camera/camera.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:google_ml_kit/google_ml_kit.dart';

class InAppQrScannerScreen extends StatefulWidget {
  const InAppQrScannerScreen({super.key});

  @override
  State<InAppQrScannerScreen> createState() => _InAppQrScannerScreenState();
}

class _InAppQrScannerScreenState extends State<InAppQrScannerScreen> {
  CameraController? _controller;
  final BarcodeScanner _barcodeScanner = GoogleMlKit.vision.barcodeScanner();
  bool _initializing = true;
  bool _processing = false;
  String? _error;
  DateTime _lastScanAttempt = DateTime.fromMillisecondsSinceEpoch(0);

  @override
  void initState() {
    super.initState();
    _initCamera();
  }

  @override
  void dispose() {
    final c = _controller;
    _controller = null;
    if (c != null) {
      if (c.value.isStreamingImages) {
        c.stopImageStream().catchError((_) {});
      }
      c.dispose();
    }
    _barcodeScanner.close();
    super.dispose();
  }

  Future<void> _initCamera() async {
    try {
      final cameras = await availableCameras();
      CameraDescription? selected;
      for (final cam in cameras) {
        if (cam.lensDirection == CameraLensDirection.back) {
          selected = cam;
          break;
        }
      }
      selected ??= cameras.isNotEmpty ? cameras.first : null;
      if (selected == null) {
        setState(() {
          _error = 'No camera found on this device.';
          _initializing = false;
        });
        return;
      }

      final controller = CameraController(
        selected,
        ResolutionPreset.high,
        enableAudio: false,
        imageFormatGroup: ImageFormatGroup.yuv420,
      );
      await controller.initialize();
      await controller.startImageStream(_onCameraImage);

      if (!mounted) {
        await controller.dispose();
        return;
      }
      setState(() {
        _controller = controller;
        _initializing = false;
      });
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _error = 'Camera init failed: $e';
        _initializing = false;
      });
    }
  }

  Future<void> _onCameraImage(CameraImage image) async {
    if (_processing || !mounted) return;
    final now = DateTime.now();
    if (now.difference(_lastScanAttempt).inMilliseconds < 500) return;
    _lastScanAttempt = now;
    _processing = true;

    try {
      final inputImage = _inputImageFromCameraImage(
        image,
        _controller!.description,
      );
      if (inputImage == null) return;
      final barcodes = await _barcodeScanner.processImage(inputImage);
      if (barcodes.isNotEmpty && mounted) {
        final raw = barcodes.first.rawValue;
        if (raw != null && raw.isNotEmpty) {
          await _controller?.stopImageStream();
          if (mounted) Navigator.of(context).pop(raw);
        }
      }
    } catch (_) {
      // Ignore frame decode/scan errors and keep scanning.
    } finally {
      _processing = false;
    }
  }

  InputImage? _inputImageFromCameraImage(
    CameraImage image,
    CameraDescription camera,
  ) {
    final format = InputImageFormatValue.fromRawValue(image.format.raw);
    if (format == null) return null;

    final bytesBuilder = WriteBuffer();
    for (final plane in image.planes) {
      bytesBuilder.putUint8List(plane.bytes);
    }
    final bytes = bytesBuilder.done().buffer.asUint8List();

    final rotation =
        InputImageRotationValue.fromRawValue(camera.sensorOrientation) ??
        InputImageRotation.rotation0deg;

    return InputImage.fromBytes(
      bytes: bytes,
      inputImageData: InputImageData(
        size: Size(image.width.toDouble(), image.height.toDouble()),
        imageRotation: rotation,
        inputImageFormat: format,
        planeData: image.planes
            .map(
              (plane) => InputImagePlaneMetadata(
                bytesPerRow: plane.bytesPerRow,
                height: plane.height,
                width: plane.width,
              ),
            )
            .toList(),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('Scan QR (Camera)')),
      body: _buildBody(),
    );
  }

  Widget _buildBody() {
    if (_initializing) {
      return const Center(child: CircularProgressIndicator());
    }
    if (_error != null) {
      return Center(
        child: Padding(
          padding: const EdgeInsets.all(24),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Text(_error!, textAlign: TextAlign.center),
              const SizedBox(height: 12),
              ElevatedButton(
                onPressed: () {
                  setState(() {
                    _error = null;
                    _initializing = true;
                  });
                  _initCamera();
                },
                child: const Text('Retry'),
              ),
            ],
          ),
        ),
      );
    }
    final controller = _controller;
    if (controller == null || !controller.value.isInitialized) {
      return const Center(child: Text('Camera unavailable'));
    }
    final rawAspectRatio = controller.value.aspectRatio;
    final previewAspectRatio =
        MediaQuery.orientationOf(context) == Orientation.portrait
        ? 1 / rawAspectRatio
        : rawAspectRatio;

    return Stack(
      fit: StackFit.expand,
      children: [
        Positioned.fill(
          child: Center(
            child: AspectRatio(
              aspectRatio: previewAspectRatio,
              child: CameraPreview(controller),
            ),
          ),
        ),
        Center(
          child: Container(
            width: 240,
            height: 240,
            decoration: BoxDecoration(
              border: Border.all(color: Colors.white, width: 2),
              borderRadius: BorderRadius.circular(12),
            ),
          ),
        ),
        const Positioned(
          left: 16,
          right: 16,
          bottom: 24,
          child: Text(
            'Point the QR code at the rear camera',
            textAlign: TextAlign.center,
            style: TextStyle(color: Colors.white, fontSize: 16),
          ),
        ),
      ],
    );
  }
}
