import 'package:just_audio/just_audio.dart';

/// Wraps just_audio for playback of a single audio file.
class AudioPlayerService {
  AudioPlayerService();

  final _player = AudioPlayer();

  /// Whether audio is currently playing.
  bool get isPlaying => _player.playing;

  /// Current playback position.
  Duration get position => _player.position;

  /// Total duration of the loaded audio.
  Duration get duration => _player.duration ?? Duration.zero;

  /// Stream of playback state changes.
  Stream<PlayerState> get playerStateStream => _player.playerStateStream;

  /// Stream of playback position.
  Stream<Duration> get positionStream => _player.positionStream;

  /// Stream of duration changes.
  Stream<Duration?> get durationStream => _player.durationStream;

  /// Load an audio file from path.
  Future<Duration?> load(String path) async {
    return _player.setFilePath(path);
  }

  /// Play (or resume) audio.
  Future<void> play() async {
    await _player.play();
  }

  /// Pause audio.
  Future<void> pause() async {
    await _player.pause();
  }

  /// Stop audio and reset position.
  Future<void> stop() async {
    await _player.stop();
    await _player.seek(Duration.zero);
  }

  /// Seek to a position.
  Future<void> seek(Duration position) async {
    await _player.seek(position);
  }

  /// Dispose the player.
  Future<void> dispose() async {
    await _player.dispose();
  }
}
