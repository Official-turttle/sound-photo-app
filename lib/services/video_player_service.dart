import 'dart:io';

import 'package:video_player/video_player.dart';

/// Wraps video_player for optional motion / live action playback.
class VideoPlayerService {
  VideoPlayerController? _controller;
  String? _currentPath;

  /// Expose the underlying controller for the VideoPlayer widget.
  VideoPlayerController? get controller => _controller;

  /// Whether a video is currently loaded.
  bool get isLoaded => _controller != null;

  /// Whether the video is currently playing.
  bool get isPlaying => _controller?.value.isPlaying ?? false;

  /// Current position.
  Duration get position => _controller?.value.position ?? Duration.zero;

  /// Total duration.
  Duration get duration => _controller?.value.duration ?? Duration.zero;

  /// Load a video file from path.
  Future<void> load(String path) async {
    await dispose();
    _currentPath = path;
    _controller = VideoPlayerController.file(File(path))
      ..initialize().then((_) {});
  }

  /// Play video.
  Future<void> play() async {
    await _controller?.play();
  }

  /// Pause video.
  Future<void> pause() async {
    await _controller?.pause();
  }

  /// Stop video and reset.
  Future<void> stop() async {
    await _controller?.pause();
    await _controller?.seekTo(Duration.zero);
  }

  /// Seek to a position.
  Future<void> seek(Duration position) async {
    await _controller?.seekTo(position);
  }

  /// Dispose the controller.
  Future<void> dispose() async {
    await _controller?.dispose();
    _controller = null;
    _currentPath = null;
  }
}
