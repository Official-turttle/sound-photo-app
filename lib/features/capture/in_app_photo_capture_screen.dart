import 'dart:io';

import 'package:camera/camera.dart';
import 'package:flutter/material.dart';
import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart';

class InAppPhotoCaptureScreen extends StatefulWidget {
  const InAppPhotoCaptureScreen({super.key});

  @override
  State<InAppPhotoCaptureScreen> createState() =>
      _InAppPhotoCaptureScreenState();
}

class _InAppPhotoCaptureScreenState extends State<InAppPhotoCaptureScreen> {
  CameraController? _controller;
  bool _initializing = true;
  bool _taking = false;
  String? _error;

  @override
  void initState() {
    super.initState();
    _init();
  }

  @override
  void dispose() {
    _controller?.dispose();
    super.dispose();
  }

  Future<void> _init() async {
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
        ResolutionPreset.medium,
        enableAudio: false,
      );
      await controller.initialize();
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

  Future<void> _takePhoto() async {
    final controller = _controller;
    if (controller == null || !controller.value.isInitialized || _taking) {
      return;
    }
    setState(() => _taking = true);
    try {
      final shot = await controller.takePicture();
      final dir = await getTemporaryDirectory();
      final outPath = p.join(
        dir.path,
        'capture_${DateTime.now().millisecondsSinceEpoch}.jpg',
      );
      // Ensure a stable file path in temp dir.
      final saved = await File(shot.path).copy(outPath);
      if (!mounted) return;
      Navigator.of(context).pop(saved.path);
    } catch (e) {
      if (!mounted) return;
      setState(() => _taking = false);
      ScaffoldMessenger.of(
        context,
      ).showSnackBar(SnackBar(content: Text('Failed to take photo: $e')));
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: Colors.black,
      appBar: AppBar(
        title: const Text('Take Photo (Rear Camera)'),
        backgroundColor: Colors.black,
        foregroundColor: Colors.white,
      ),
      body: _buildBody(),
      floatingActionButtonLocation: FloatingActionButtonLocation.centerFloat,
      floatingActionButton: (!_initializing && _error == null)
          ? FloatingActionButton.large(
              onPressed: _taking ? null : _takePhoto,
              child: _taking
                  ? const CircularProgressIndicator()
                  : const Icon(Icons.camera_alt),
            )
          : null,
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
          child: Text(_error!, style: const TextStyle(color: Colors.white)),
        ),
      );
    }
    final controller = _controller;
    if (controller == null || !controller.value.isInitialized) {
      return const Center(
        child: Text(
          'Camera unavailable',
          style: TextStyle(color: Colors.white),
        ),
      );
    }
    final rawAspectRatio = controller.value.aspectRatio;
    final previewAspectRatio =
        MediaQuery.orientationOf(context) == Orientation.portrait
        ? 1 / rawAspectRatio
        : rawAspectRatio;
    return Center(
      child: AspectRatio(
        aspectRatio: previewAspectRatio,
        child: CameraPreview(controller),
      ),
    );
  }
}
