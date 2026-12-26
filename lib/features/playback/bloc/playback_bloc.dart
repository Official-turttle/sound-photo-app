import 'dart:async';
import 'dart:io';

import 'package:bloc/bloc.dart';
import 'package:equatable/equatable.dart';
import 'package:flutter/foundation.dart';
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

class PlaybackPositionChanged extends PlaybackEvent {
  final Duration position;
  final Duration duration;
  const PlaybackPositionChanged({required this.position, required this.duration});
  @override
  List<Object?> get props => [position, duration];
}

class PlaybackCompleted extends PlaybackEvent {}

class PlaybackDisposed extends PlaybackEvent {}

// ---------- State ----------

class PlaybackState extends Equatable {
  const PlaybackState({
    this.memory,
    this.status = PlaybackStatus.idle,
    this.position = Duration.zero,
    this.duration = Duration.zero,
    this.isVideo = false,
    this.hasAudio = false,
    this.errorMessage,
  });

  final Memory? memory;
  final PlaybackStatus status;
  final Duration position;
  final Duration duration;
  final bool isVideo;
  final bool hasAudio;
  final String? errorMessage;

  /// Convenience getter: true when the loaded memory has a video file.
  bool get isMemoryVideo => isVideo;

  PlaybackState copyWith({
    Memory? memory,
    PlaybackStatus? status,
    Duration? position,
    Duration? duration,
    bool? isVideo,
    bool? hasAudio,
    String? errorMessage,
    bool clearError = false,
  }) {
    return PlaybackState(
      memory: memory ?? this.memory,
      status: status ?? this.status,
      position: position ?? this.position,
      duration: duration ?? this.duration,
      isVideo: isVideo ?? this.isVideo,
      hasAudio: hasAudio ?? this.hasAudio,
      errorMessage: clearError ? null : (errorMessage ?? this.errorMessage),
    );
  }

  @override
  List<Object?> get props =>
      [memory, status, position, duration, isVideo, hasAudio, errorMessage];
}

enum PlaybackStatus { idle, loading, playing, paused, stopped, failure }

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
    on<PlaybackPositionChanged>(_onPositionChanged);
    on<PlaybackCompleted>(_onCompleted);
    on<PlaybackDisposed>(_onDisposed);
  }

  final AudioPlayerService audioPlayer;
  final VideoPlayerService videoPlayer;

  StreamSubscription<PlayerState>? _audioStateSub;
  StreamSubscription<Duration>? _audioPositionSub;
  StreamSubscription<Duration?>? _audioDurationSub;
  VoidCallback? _videoListener;
  bool _completionHandled = false;

  @override
  Future<void> close() async {
    await _cancelSubscriptions();
    await stopAll();
    return super.close();
  }

  Future<void> _onLoadMemory(
    PlaybackLoadMemory event,
    Emitter<PlaybackState> emit,
  ) async {
    await _cancelSubscriptions();
    await stopAll();
    _completionHandled = false;

    final memory = event.memory;
    final hasVideo =
        memory.videoFileName != null && memory.videoFileName!.isNotEmpty;

    emit(PlaybackState(
      memory: memory,
      status: PlaybackStatus.loading,
      isVideo: hasVideo,
    ));

    final basePath = await _basePath();
    final audioPath = memory.audioPath(basePath);
    final hasAudioFile = audioPath != null && await File(audioPath).exists();

    try {
      if (hasVideo) {
        final videoPath = memory.videoPath(basePath);
        if (videoPath == null || !await File(videoPath).exists()) {
          throw Exception('Video file is missing for this memory.');
        }
        await videoPlayer.load(videoPath);
        _attachVideoListener();

        if (hasAudioFile) {
          try {
            await audioPlayer.load(audioPath);
            _attachAudioListeners();
          } catch (_) {
            // Video can still play without audio.
          }
        }

        emit(state.copyWith(
          status: PlaybackStatus.idle,
          hasAudio: hasAudioFile,
          duration: videoPlayer.duration,
          position: Duration.zero,
          clearError: true,
        ));
      } else {
        if (audioPath == null || !await File(audioPath).exists()) {
          throw Exception('Audio file is missing for this memory.');
        }
        await audioPlayer.load(audioPath);
        _attachAudioListeners();
        emit(state.copyWith(
          status: PlaybackStatus.idle,
          hasAudio: true,
          duration: audioPlayer.duration,
          position: Duration.zero,
          clearError: true,
        ));
      }
    } catch (e) {
      emit(state.copyWith(
        status: PlaybackStatus.failure,
        hasAudio: hasAudioFile,
        errorMessage: e.toString(),
      ));
    }
  }

  void _attachAudioListeners() {
    _audioPositionSub = audioPlayer.positionStream.listen((pos) {
      if (state.isVideo) return; // video drives UI for live memories
      add(PlaybackPositionChanged(position: pos, duration: audioPlayer.duration));
    });
    _audioDurationSub = audioPlayer.durationStream.listen((dur) {
      if (state.isVideo) return;
      if (dur != null) {
        add(PlaybackPositionChanged(position: audioPlayer.position, duration: dur));
      }
    });
    _audioStateSub = audioPlayer.playerStateStream.listen((playerState) {
      if (state.isVideo) return;
      if (playerState.processingState == ProcessingState.completed) {
        add(PlaybackCompleted());
      }
    });
  }

  void _attachVideoListener() {
    final controller = videoPlayer.controller;
    if (controller == null) return;
    _videoListener = () {
      final value = controller.value;
      add(PlaybackPositionChanged(position: value.position, duration: value.duration));
      if (value.isInitialized &&
          value.duration > Duration.zero &&
          value.position >= value.duration &&
          !value.isPlaying) {
        add(PlaybackCompleted());
      }
    };
    controller.addListener(_videoListener!);
  }

  Future<void> _onPlay(
    PlaybackPlayPressed event,
    Emitter<PlaybackState> emit,
  ) async {
    if (state.memory == null || state.status == PlaybackStatus.failure) return;
    _completionHandled = false;
    try {
      if (state.isVideo) {
        await videoPlayer.play();
        if (state.hasAudio) {
          // Keep audio in sync best-effort for memories that have both.
          try {
            await audioPlayer.seek(videoPlayer.position);
            await audioPlayer.play();
          } catch (_) {}
        }
      } else {
        await audioPlayer.play();
      }
      emit(state.copyWith(status: PlaybackStatus.playing, clearError: true));
    } catch (e) {
      emit(state.copyWith(status: PlaybackStatus.failure, errorMessage: '$e'));
    }
  }

  Future<void> _onPause(
    PlaybackPausePressed event,
    Emitter<PlaybackState> emit,
  ) async {
    try {
      if (state.isVideo) {
        await videoPlayer.pause();
        if (state.hasAudio) await audioPlayer.pause();
      } else {
        await audioPlayer.pause();
      }
      emit(state.copyWith(status: PlaybackStatus.paused));
    } catch (e) {
      emit(state.copyWith(status: PlaybackStatus.failure, errorMessage: '$e'));
    }
  }

  Future<void> _onStop(
    PlaybackStopPressed event,
    Emitter<PlaybackState> emit,
  ) async {
    await stopAll();
    emit(state.copyWith(
      status: PlaybackStatus.stopped,
      position: Duration.zero,
    ));
  }

  Future<void> _onPositionChanged(
    PlaybackPositionChanged event,
    Emitter<PlaybackState> emit,
  ) async {
    if (state.memory == null) return;
    emit(state.copyWith(
      position: event.position,
      duration: event.duration,
    ));
  }

  Future<void> _onCompleted(
    PlaybackCompleted event,
    Emitter<PlaybackState> emit,
  ) async {
    if (_completionHandled) return;
    _completionHandled = true;
    await stopAll();
    emit(state.copyWith(
      status: PlaybackStatus.stopped,
      position: Duration.zero,
    ));
  }

  Future<void> _onDisposed(
    PlaybackDisposed event,
    Emitter<PlaybackState> emit,
  ) async {
    await _cancelSubscriptions();
    await stopAll();
  }

  Future<void> stopAll() async {
    try {
      await audioPlayer.stop();
    } catch (_) {}
    try {
      await videoPlayer.stop();
    } catch (_) {}
  }

  Future<void> _cancelSubscriptions() async {
    await _audioStateSub?.cancel();
    _audioStateSub = null;
    await _audioPositionSub?.cancel();
    _audioPositionSub = null;
    await _audioDurationSub?.cancel();
    _audioDurationSub = null;
    final controller = videoPlayer.controller;
    if (controller != null && _videoListener != null) {
      controller.removeListener(_videoListener!);
    }
    _videoListener = null;
  }

  Future<String> _basePath() async {
    final dir = await getApplicationDocumentsDirectory();
    return dir.path;
  }
}

