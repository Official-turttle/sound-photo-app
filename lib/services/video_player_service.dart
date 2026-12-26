import 'dart:io';

import 'package:video_player/video_player.dart';

/// Wraps video_player for optional motion / live action playback.
class VideoPlayerService {
  VideoPlayerController? _controller;

  /// Expose the underlying controller for the VideoPlayer widget.
  VideoPlayerController? get controller => _controller;

  /// Whether a video is currently loaded.
  bool get isLoaded => _controller != null && (_controller!.value.isInitialized);

  /// Whether the video is currently playing.
  bool get isPlaying => _controller?.value.isPlaying ?? false;

  /// Current position.
  Duration get position => _controller?.value.position ?? Duration.zero;

  /// Total duration.
  Duration get duration => _controller?.value.duration ?? Duration.zero;

  /// Load a video file from path and wait for initialization.
  Future<void> load(String path) async {
    await dispose();
    final controller = VideoPlayerController.file(File(path));
    _controller = controller;
    await controller.initialize();
    await controller.setLooping(false);
  }

  /// Play video.
  Future<void> play() async {
    final c = _controller;
    if (c == null) return;
    if (!c.value.isInitialized) await c.initialize();
    await c.play();
  }

  /// Pause video.
  Future<void> pause() async {
    await _controller?.pause();
  }

  /// Stop video and reset.
  Future<void> stop() async {
    final c = _controller;
    if (c == null) return;
    await c.pause();
    await c.seekTo(Duration.zero);
  }

  /// Seek to a position.
  Future<void> seek(Duration position) async {
    await _controller?.seekTo(position);
  }

  /// Dispose the controller.
  Future<void> dispose() async {
    final c = _controller;
    _controller = null;
    await c?.dispose();
  }
}
