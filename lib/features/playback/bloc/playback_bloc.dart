import 'dart:async';

import 'package:bloc/bloc.dart';
import 'package:equatable/equatable.dart';
import 'package:just_audio/just_audio.dart';
import 'package:path_provider/path_provider.dart';

import '../../../data/memory.dart';
import '../../../services/audio_player_service.dart';
import '../../../services/video_player_service.dart';

// ---------- Events ----------

abstract class PlaybackEvent extends Equatable {
  const PlaybackEvent();
  @override
  List<Object?> get props => [];
}

class PlaybackLoadMemory extends PlaybackEvent {
  final Memory memory;
  const PlaybackLoadMemory(this.memory);
  @override
  List<Object?> get props => [memory];
}

class PlaybackPlayPressed extends PlaybackEvent {}

class PlaybackPausePressed extends PlaybackEvent {}

class PlaybackStopPressed extends PlaybackEvent {}

class PlaybackDisposed extends PlaybackEvent {}

// ---------- State ----------

class PlaybackState extends Equatable {
  const PlaybackState({
    this.memory,
    this.status = PlaybackStatus.idle,
    this.position = Duration.zero,
    this.duration = Duration.zero,
    this.isVideo = false,
  });

  final Memory? memory;
  final PlaybackStatus status;
  final Duration position;
  final Duration duration;
  final bool isVideo;

  /// Convenience getter: true when the loaded memory has a video file.
  bool get isMemoryVideo => isVideo;

  PlaybackState copyWith({
    Memory? memory,
    PlaybackStatus? status,
    Duration? position,
    Duration? duration,
    bool? isVideo,
  }) {
    return PlaybackState(
      memory: memory ?? this.memory,
      status: status ?? this.status,
      position: position ?? this.position,
      duration: duration ?? this.duration,
      isVideo: isVideo ?? this.isVideo,
    );
  }

  @override
  List<Object?> get props => [memory, status, position, duration, isVideo];
}

enum PlaybackStatus { idle, playing, paused, stopped, failure }

// ---------- Bloc ----------

class PlaybackBloc extends Bloc<PlaybackEvent, PlaybackState> {
  PlaybackBloc({
    required this.audioPlayer,
    required this.videoPlayer,
  }) : super(const PlaybackState()) {
    on<PlaybackLoadMemory>(_onLoadMemory);
    on<PlaybackPlayPressed>(_onPlay);
    on<PlaybackPausePressed>(_onPause);
    on<PlaybackStopPressed>(_onStop);
    on<PlaybackDisposed>(_onDisposed);
  }

  final AudioPlayerService audioPlayer;
  final VideoPlayerService videoPlayer;

  StreamSubscription<PlayerState>? _audioSubscription;

  @override
  Future<void> close() {
    _audioSubscription?.cancel();
    return super.close();
  }

  Future<void> _onLoadMemory(
    PlaybackLoadMemory event,
    Emitter<PlaybackState> emit,
  ) async {
    await stopAll();
    final memory = event.memory;
    final hasVideo = memory.videoFileName != null && memory.videoFileName!.isNotEmpty;

    emit(PlaybackState(
      memory: memory,
      status: PlaybackStatus.idle,
      isVideo: hasVideo,
    ));

    final basePath = await _basePath();
    final audioPath = memory.audioPath(basePath);
    final videoPath = memory.videoPath(basePath);

    // Load audio
    try {
      await audioPlayer.load(audioPath);
    } catch (_) {
      // Audio may not exist; continue silently.
    }

    // Load video if present
    if (hasVideo && videoPath != null) {
      try {
        await videoPlayer.load(videoPath);
      } catch (_) {
        // ignore
      }
    }

    _audioSubscription = audioPlayer.playerStateStream.listen((state) {
      if (state.playing) {
        add(PlaybackPlayPressed());
      } else if (state.processingState == ProcessingState.completed ||
          state.processingState == ProcessingState.idle) {
        add(PlaybackStopPressed());
      }
    });
  }

  Future<void> _onPlay(
    PlaybackPlayPressed event,
    Emitter<PlaybackState> emit,
  ) async {
    if (state.memory == null) return;

    if (state.isVideo) {
      await videoPlayer.play();
    } else {
      await audioPlayer.play();
    }

    emit(state.copyWith(status: PlaybackStatus.playing));
  }

  Future<void> _onPause(
    PlaybackPausePressed event,
    Emitter<PlaybackState> emit,
  ) async {
    if (state.isVideo) {
      await videoPlayer.pause();
    } else {
      await audioPlayer.pause();
    }
    emit(state.copyWith(status: PlaybackStatus.paused));
  }

  Future<void> _onStop(
    PlaybackStopPressed event,
    Emitter<PlaybackState> emit,
  ) async {
    await stopAll();
    emit(const PlaybackState(status: PlaybackStatus.stopped));
  }

  Future<void> _onDisposed(
    PlaybackDisposed event,
    Emitter<PlaybackState> emit,
  ) async {
    await stopAll();
  }

  Future<void> stopAll() async {
    await audioPlayer.stop();
    await videoPlayer.stop();
  }

  Future<String> _basePath() async {
    final dir = await getApplicationDocumentsDirectory();
    return dir.path;
  }
}
