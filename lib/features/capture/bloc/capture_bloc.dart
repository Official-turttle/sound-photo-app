import 'dart:async';

import 'package:bloc/bloc.dart';
import 'package:equatable/equatable.dart';

import '../../../data/memory_repository.dart';
import '../../../services/audio_recorder_service.dart';
import '../../../services/photo_service.dart';

// ---------- Events ----------

abstract class CaptureEvent extends Equatable {
  const CaptureEvent();
  @override
  List<Object?> get props => [];
}

class PickPhotoPressed extends CaptureEvent {
  final PhotoSource source;
  const PickPhotoPressed({required this.source});
  @override
  List<Object?> get props => [source];
}

class PhotoPicked extends CaptureEvent {
  final String path;
  const PhotoPicked({required this.path});
  @override
  List<Object?> get props => [path];
}

class RecordingStarted extends CaptureEvent {
  const RecordingStarted();
}

class RecordingStopped extends CaptureEvent {
  final String path;
  final int durationMs;
  const RecordingStopped({required this.path, required this.durationMs});
  @override
  List<Object?> get props => [path, durationMs];
}

class PlaybackPressed extends CaptureEvent {
  const PlaybackPressed();
}

class SavePressed extends CaptureEvent {
  const SavePressed();
}

class CaptureReset extends CaptureEvent {
  const CaptureReset();
}

class CaptureFailure extends CaptureEvent {
  final String message;
  const CaptureFailure(this.message);
  @override
  List<Object?> get props => [message];
}

// ---------- State ----------

class CaptureState extends Equatable {
  const CaptureState({
    this.photoPath,
    this.audioPath,
    this.audioDurationMs = 0,
    this.status = CaptureStatus.initial,
    this.failureMessage,
  });

  final String? photoPath;
  final String? audioPath;
  final int audioDurationMs;
  final CaptureStatus status;
  final String? failureMessage;

  bool get hasPhoto => photoPath != null && photoPath!.isNotEmpty;
  bool get hasAudio => audioPath != null && audioPath!.isNotEmpty;
  bool get canSave => hasPhoto && hasAudio;

  CaptureState copyWith({
    String? photoPath,
    bool clearPhoto = false,
    String? audioPath,
    bool clearAudio = false,
    int? audioDurationMs,
    CaptureStatus? status,
    String? failureMessage,
    bool clearFailure = false,
  }) {
    return CaptureState(
      photoPath: clearPhoto ? null : (photoPath ?? this.photoPath),
      audioPath: clearAudio ? null : (audioPath ?? this.audioPath),
      audioDurationMs: audioDurationMs ?? this.audioDurationMs,
      status: status ?? this.status,
      failureMessage: clearFailure ? null : (failureMessage ?? this.failureMessage),
    );
  }

  @override
  List<Object?> get props => [
        photoPath,
        audioPath,
        audioDurationMs,
        status,
        failureMessage,
      ];
}

enum CaptureStatus {
  initial,
  selectingPhoto,
  recording,
  ready,
  saving,
  saved,
  failure,
}

// ---------- Bloc ----------

class CaptureBloc extends Bloc<CaptureEvent, CaptureState> {
  CaptureBloc({
    required this.photoService,
    required this.audioRecorderService,
    required this.repository,
  }) : super(const CaptureState()) {
    on<PickPhotoPressed>(_onPickPhotoPressed);
    on<PhotoPicked>(_onPhotoPicked);
    on<RecordingStarted>(_onRecordingStarted);
    on<RecordingStopped>(_onRecordingStopped);
    on<PlaybackPressed>(_onPlaybackPressed);
    on<SavePressed>(_onSavePressed);
    on<CaptureReset>(_onCaptureReset);
  }

  final PhotoService photoService;
  final AudioRecorderService audioRecorderService;
  final MemoryRepository repository;

  Future<void> _onPickPhotoPressed(
    PickPhotoPressed event,
    Emitter<CaptureState> emit,
  ) async {
    emit(state.copyWith(status: CaptureStatus.selectingPhoto, clearFailure: true));
    PhotoResult? result;
    if (event.source == PhotoSource.camera) {
      result = await photoService.takePhoto();
    } else {
      result = await photoService.pickFromGallery();
    }
    if (result == null) return;
    add(PhotoPicked(path: result.path));
  }

  Future<void> _onPhotoPicked(
    PhotoPicked event,
    Emitter<CaptureState> emit,
  ) async {
    emit(state.copyWith(
      photoPath: event.path,
      status: CaptureStatus.ready,
      clearFailure: true,
    ));
  }

  Future<void> _onRecordingStarted(
    RecordingStarted event,
    Emitter<CaptureState> emit,
  ) async {
    final hasMic = await audioRecorderService.hasPermission();
    if (!hasMic) {
      final granted = await audioRecorderService.requestPermission();
      if (!granted) {
        emit(state.copyWith(
          status: CaptureStatus.failure,
          failureMessage: 'Microphone permission is required to record sound.',
        ));
        return;
      }
    }

    try {
      await audioRecorderService.startRecording();
      emit(state.copyWith(status: CaptureStatus.recording, clearFailure: true));
    } catch (e) {
      emit(state.copyWith(
        status: CaptureStatus.failure,
        failureMessage: 'Failed to start recording: $e',
      ));
    }
  }

  Future<void> _onRecordingStopped(
    RecordingStopped event,
    Emitter<CaptureState> emit,
  ) async {
    emit(state.copyWith(
      audioPath: event.path,
      audioDurationMs: event.durationMs,
      status: state.hasPhoto ? CaptureStatus.ready : CaptureStatus.initial,
      clearFailure: true,
    ));
  }

  Future<void> _onPlaybackPressed(
    PlaybackPressed event,
    Emitter<CaptureState> emit,
  ) async {
    // Playback is handled by the playback service via the UI.
  }

  Future<void> _onSavePressed(
    SavePressed event,
    Emitter<CaptureState> emit,
  ) async {
    if (!state.canSave) {
      emit(state.copyWith(
        status: CaptureStatus.failure,
        failureMessage: 'Please select a photo and record audio before saving.',
      ));
      return;
    }

    emit(state.copyWith(status: CaptureStatus.saving, clearFailure: true));

    try {
      // Use a placeholder QR payload; the real memory ID is generated on save.
      // The QR will be regenerated with the correct ID in the UI after save.
      final tempId = DateTime.now().millisecondsSinceEpoch.toString();
      await repository.save(
        photoPath: state.photoPath!,
        audioPath: state.audioPath!,
        audioDurationMs: state.audioDurationMs,
        qrPayload: 'soundphoto://memory/$tempId',
      );

      emit(state.copyWith(status: CaptureStatus.saved));
    } catch (e) {
      emit(state.copyWith(
        status: CaptureStatus.failure,
        failureMessage: 'Save failed: $e',
      ));
    }
  }

  Future<void> _onCaptureReset(
    CaptureReset event,
    Emitter<CaptureState> emit,
  ) async {
    await audioRecorderService.cancelRecording();
    emit(const CaptureState());
  }

  @override
  Future<void> close() {
    return audioRecorderService.dispose().then((_) => super.close());
  }
}
