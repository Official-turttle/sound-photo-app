import 'dart:async';
import 'dart:io';

import 'package:camera/camera.dart';
import 'package:flutter/material.dart';
import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart';

class LiveCaptureResult {
  final String photoPath;
  final String videoPath;
  const LiveCaptureResult({required this.photoPath, required this.videoPath});
}

/// Live capture with pre-roll:
/// - camera preview shows ASAP
/// - video+audio recording starts automatically in background
/// - shutter captures instantly (photo now, then stops/saves pre-rolled video)
class InAppVideoCaptureScreen extends StatefulWidget {
  const InAppVideoCaptureScreen({super.key, this.maxSeconds = 3});

  final int maxSeconds;

  @override
  State<InAppVideoCaptureScreen> createState() =>
      _InAppVideoCaptureScreenState();
}

class _InAppVideoCaptureScreenState extends State<InAppVideoCaptureScreen> {
  CameraController? _controller;
  bool _initializing = true;
  bool _recording = false;
  bool _saving = false;
  bool _startingRecording = false;
  String? _error;
  int _countdown = 3;
  Timer? _tick;
  DateTime? _recordingStartedAt;

  @override
  void initState() {
    super.initState();
    _countdown = widget.maxSeconds;
    _init();
  }

  @override
  void dispose() {
    _tick?.cancel();
    final c = _controller;
    _controller = null;
    if (c != null) {
      if (c.value.isRecordingVideo) {
        c.stopVideoRecording().catchError((_) => XFile(''));
      }
      c.dispose();
    }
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
        if (!mounted) return;
        setState(() {
          _error = 'No camera found on this device.';
          _initializing = false;
        });
        return;
      }

      final controller = CameraController(
        selected,
        ResolutionPreset.medium,
        enableAudio: true,
        imageFormatGroup: ImageFormatGroup.jpeg,
      );
      await controller.initialize();
      if (!mounted) {
        await controller.dispose();
        return;
      }
      setState(() {
        _controller = controller;
        _initializing = false; // show preview immediately
      });

      // Start recording in background so user doesn't wait.
      unawaited(_startRecording(auto: true));
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _error = 'Camera init failed: $e';
        _initializing = false;
      });
    }
  }

  Future<void> _startRecording({bool auto = false}) async {
    final c = _controller;
    if (c == null ||
        !c.value.isInitialized ||
        _recording ||
        _saving ||
        _startingRecording) {
      return;
    }
    _startingRecording = true;
    try {
      try {
        await c.prepareForVideoRecording();
      } catch (_) {
        // Some platforms throw if already prepared; ignore.
      }
      await c.startVideoRecording();
      _recordingStartedAt = DateTime.now();
      if (!mounted) return;
      setState(() {
        _recording = true;
        _countdown = widget.maxSeconds;
      });
      _tick?.cancel();
      _tick = Timer.periodic(const Duration(seconds: 1), (t) {
        if (!mounted) return;
        final started = _recordingStartedAt ?? DateTime.now();
        final elapsed = DateTime.now().difference(started).inSeconds;
        final mod = elapsed % widget.maxSeconds;
        final next = widget.maxSeconds - mod;
        setState(() => _countdown = next == 0 ? widget.maxSeconds : next);
      });
    } catch (e) {
      if (!mounted) return;
      if (!auto) {
        ScaffoldMessenger.of(
          context,
        ).showSnackBar(SnackBar(content: Text('Failed to record: $e')));
      } else {
        // Don't block UI; user can still try shutter (we'll attempt again).
        debugPrint('Live pre-roll start failed: $e');
      }
    } finally {
      _startingRecording = false;
    }
  }

  Future<void> _capture() async {
    final c = _controller;
    if (c == null || _saving) return;

    setState(() => _saving = true);
    try {
      // Ensure recording is running (pre-roll). If not started yet, start now.
      if (!c.value.isRecordingVideo) {
        await _startRecording();
      }
      // If still not recording, wait briefly once for background start.
      if (!c.value.isRecordingVideo && _startingRecording) {
        await Future<void>.delayed(const Duration(milliseconds: 400));
      }

      // Capture still photo immediately for instant feel.
      final photo = await c.takePicture();

      XFile? videoFile;
      if (c.value.isRecordingVideo) {
        videoFile = await c.stopVideoRecording();
      } else {
        // Last-resort: no video buffer available; fail clearly.
        if (!mounted) return;
        setState(() => _saving = false);
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text(
              'Live video buffer not ready yet. Try again in a moment.',
            ),
          ),
        );
        return;
      }

      _tick?.cancel();
      if (mounted) {
        setState(() => _recording = false);
      }

      final dir = await getTemporaryDirectory();
      final ts = DateTime.now().millisecondsSinceEpoch;
      final videoPath = p.join(dir.path, 'live_$ts.mp4');
      final savedVideo = await File(videoFile.path).copy(videoPath);
      final photoPath = p.join(dir.path, 'live_${ts}_thumb.jpg');
      await File(photo.path).copy(photoPath);

      if (!mounted) return;
      Navigator.of(context).pop(
        LiveCaptureResult(photoPath: photoPath, videoPath: savedVideo.path),
      );
    } catch (e) {
      if (!mounted) return;
      setState(() => _saving = false);
      ScaffoldMessenger.of(
        context,
      ).showSnackBar(SnackBar(content: Text('Failed to capture: $e')));
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: Colors.black,
      appBar: AppBar(
        title: const Text('Record Live Memory'),
        backgroundColor: Colors.black,
        foregroundColor: Colors.white,
      ),
      body: _buildBody(),
      floatingActionButtonLocation: FloatingActionButtonLocation.centerFloat,
      floatingActionButton: (!_initializing && _error == null)
          ? FloatingActionButton.large(
              backgroundColor: Colors.red,
              onPressed: _saving ? null : _capture,
              child: _saving
                  ? const CircularProgressIndicator(color: Colors.white)
                  : const Icon(Icons.camera),
            )
          : null,
    );
  }

  Widget _buildBody() {
    if (_initializing) {
      return const Center(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            CircularProgressIndicator(),
            SizedBox(height: 12),
            Text('Opening camera...', style: TextStyle(color: Colors.white)),
          ],
        ),
      );
    }
    if (_error != null) {
      return Center(
        child: Padding(
          padding: const EdgeInsets.all(24),
          child: Text(_error!, style: const TextStyle(color: Colors.white)),
        ),
      );
    }
    final c = _controller;
    if (c == null || !c.value.isInitialized) {
      return const Center(
        child: Text(
          'Camera unavailable',
          style: TextStyle(color: Colors.white),
        ),
      );
    }
    final statusText = _recording
        ? 'LIVE  $_countdown'
        : (_startingRecording ? 'STARTING…' : 'READY');
    final rawAspectRatio = c.value.aspectRatio;
    final previewAspectRatio =
        MediaQuery.orientationOf(context) == Orientation.portrait
        ? 1 / rawAspectRatio
        : rawAspectRatio;
    return Stack(
      fit: StackFit.expand,
      children: [
        Center(
          child: AspectRatio(
            aspectRatio: previewAspectRatio,
            child: CameraPreview(c),
          ),
        ),
        Positioned(
          top: 24,
          left: 0,
          right: 0,
          child: Center(
            child: Container(
              padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 10),
              decoration: BoxDecoration(
                color: Colors.black54,
                borderRadius: BorderRadius.circular(24),
              ),
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Container(
                    width: 10,
                    height: 10,
                    decoration: BoxDecoration(
                      color: _recording ? Colors.red : Colors.orange,
                      shape: BoxShape.circle,
                    ),
                  ),
                  const SizedBox(width: 10),
                  Text(
                    statusText,
                    style: const TextStyle(
                      color: Colors.white,
                      fontSize: 24,
                      fontWeight: FontWeight.bold,
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
        Positioned(
          bottom: 110,
          left: 16,
          right: 16,
          child: Text(
            _recording
                ? 'Live buffer recording (video + sound). Tap shutter anytime.'
                : 'Starting live buffer... you can tap shutter in a moment.',
            textAlign: TextAlign.center,
            style: const TextStyle(color: Colors.white),
          ),
        ),
      ],
    );
  }
}
