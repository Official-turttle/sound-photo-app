import 'dart:io';

import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart';
import 'package:record/record.dart';

/// Result of a recording session.
class AudioRecordingResult {
  const AudioRecordingResult({required this.path, required this.durationMs});
  final String path;
  final int durationMs;
}

/// Wraps the `record` plugin. Handles permissions, recording, and cleanup.
class AudioRecorderService {
  AudioRecorderService();

  final _recorder = Record();
  bool _isRecording = false;
  String? _currentPath;

  /// Whether the recorder is currently recording.
  bool get isRecording => _isRecording;

  /// Request microphone permission. Returns true if granted.
  Future<bool> requestPermission() async {
    return await _recorder.hasPermission();
  }

  /// Check if microphone permission is already granted.
  Future<bool> hasPermission() async {
    return await _recorder.hasPermission();
  }

  /// Start recording to a temporary file. Returns the temp path.
  Future<String> startRecording({Duration maxDuration = const Duration(seconds: 3)}) async {
    if (_isRecording) {
      await stopRecording();
    }

    final dir = await getTemporaryDirectory();
    final tempPath = p.join(dir.path, 'recording_${DateTime.now().millisecondsSinceEpoch}.m4a');

    await _recorder.start(
      path: tempPath,
      encoder: AudioEncoder.aacLc,
      bitRate: 128000,
      samplingRate: 44100,
      numChannels: 1,
    );

    _isRecording = true;
    _currentPath = tempPath;
    return tempPath;
  }

  /// Stop recording and return the result.
  Future<AudioRecordingResult> stopRecording() async {
    if (!_isRecording) {
      throw StateException('Not currently recording');
    }

    final savedPath = await _recorder.stop();
    _isRecording = false;

    final path = savedPath ?? _currentPath!;
    _currentPath = null;

    final durationMs = await _audioDurationMs(path);

    return AudioRecordingResult(path: path, durationMs: durationMs);
  }

  /// Cancel the current recording and delete the temp file.
  Future<void> cancelRecording() async {
    if (_isRecording) {
      await _recorder.stop();
      _isRecording = false;
    }
    final path = _currentPath;
    _currentPath = null;
    if (path != null) {
      final file = File(path);
      if (await file.exists()) {
        await file.delete();
      }
    }
  }

  /// Dispose resources.
  Future<void> dispose() async {
    await cancelRecording();
    await _recorder.dispose();
  }

  Future<int> _audioDurationMs(String path) async {
    try {
      final file = File(path);
      if (!await file.exists()) return 0;
      final bytes = await file.length();
      return (bytes / 10000).round().clamp(0, 3600000);
    } catch (_) {
      return 0;
    }
  }
}

class StateException implements Exception {
  final String message;
  StateException(this.message);
  @override
  String toString() => 'StateException: $message';
}
