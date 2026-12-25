import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:bloc/bloc.dart';
import 'package:equatable/equatable.dart';

import '../../../data/memory.dart';
import '../../../data/memory_repository.dart';
import '../../../services/audio_recorder_service.dart';
import '../../../services/photo_service.dart';
import '../../../services/qr_generator_service.dart';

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

class PickVideoPressed extends CaptureEvent {
  const PickVideoPressed();
}

class VideoPicked extends CaptureEvent {
  final String path;
  const VideoPicked({required this.path});
  @override
  List<Object?> get props => [path];
}

class RecordingStarted extends CaptureEvent {
  final Duration maxDuration;
  const RecordingStarted({this.maxDuration = const Duration(seconds: 3)});
  @override
  List<Object?> get props => [maxDuration];
}

class RecordingStopped extends CaptureEvent {
  const RecordingStopped();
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
    this.videoPath,
    this.audioDurationMs = 0,
    this.status = CaptureStatus.initial,
    this.failureMessage,
    this.memory,
    this.qrPath,
    this.qrPayload,
  });

  final String? photoPath;
  final String? audioPath; // temp audio path (image_picker / recorder)
  final String? videoPath; // temp video path (image_picker)
  final int audioDurationMs;
  final CaptureStatus status;
  final String? failureMessage;
  final Memory? memory; // saved memory
  final String? qrPath; // generated QR image path
  final String? qrPayload; // QR payload string

  bool get hasPhoto => photoPath != null && photoPath!.isNotEmpty;
  bool get hasAudio => audioPath != null && audioPath!.isNotEmpty;
  bool get hasVideo => videoPath != null && videoPath!.isNotEmpty;
  /// Save requires a photo AND at least one of audio or video.
  bool get canSave => hasPhoto && (hasAudio || hasVideo);

  CaptureState copyWith({
    String? photoPath,
    bool clearPhoto = false,
    String? audioPath,
    bool clearAudio = false,
    String? videoPath,
    bool clearVideo = false,
    int? audioDurationMs,
    CaptureStatus? status,
    String? failureMessage,
    bool clearFailure = false,
    Memory? memory,
    String? qrPath,
    String? qrPayload,
  }) {
    return CaptureState(
      photoPath: clearPhoto ? null : (photoPath ?? this.photoPath),
      audioPath: clearAudio ? null : (audioPath ?? this.audioPath),
      videoPath: clearVideo ? null : (videoPath ?? this.videoPath),
      audioDurationMs: audioDurationMs ?? this.audioDurationMs,
      status: status ?? this.status,
      failureMessage: clearFailure ? null : (failureMessage ?? this.failureMessage),
      memory: memory ?? this.memory,
      qrPath: qrPath ?? this.qrPath,
      qrPayload: qrPayload ?? this.qrPayload,
    );
  }

  @override
  List<Object?> get props => [
        photoPath,
        audioPath,
        videoPath,
        audioDurationMs,
        status,
        failureMessage,
        memory,
        qrPath,
        qrPayload,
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
    required this.qrGenerator,
  }) : super(const CaptureState()) {
    on<PickPhotoPressed>(_onPickPhotoPressed);
    on<PhotoPicked>(_onPhotoPicked);
    on<PickVideoPressed>(_onPickVideoPressed);
    on<VideoPicked>(_onVideoPicked);
    on<RecordingStarted>(_onRecordingStarted);
    on<RecordingStopped>(_onRecordingStopped);
    on<PlaybackPressed>(_onPlaybackPressed);
    on<SavePressed>(_onSavePressed);
    on<CaptureReset>(_onCaptureReset);
  }

  final PhotoService photoService;
  final AudioRecorderService audioRecorderService;
  final MemoryRepository repository;
  final QrGeneratorService qrGenerator;

  Timer? _recordingTimer;

  @override
  Future<void> close() {
    _recordingTimer?.cancel();
    return audioRecorderService.dispose().then((_) => super.close());
  }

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
      status: state.hasAudio || state.hasVideo ? CaptureStatus.ready : CaptureStatus.initial,
      clearFailure: true,
    ));
  }

  Future<void> _onPickVideoPressed(
    PickVideoPressed event,
    Emitter<CaptureState> emit,
  ) async {
    emit(state.copyWith(status: CaptureStatus.selectingPhoto, clearFailure: true));
    final picked = await photoService.pickVideo();
    if (picked == null) return;
    add(VideoPicked(path: picked.path));
  }

  Future<void> _onVideoPicked(
    VideoPicked event,
    Emitter<CaptureState> emit,
  ) async {
    emit(state.copyWith(
      videoPath: event.path,
      status: state.hasPhoto ? CaptureStatus.ready : CaptureStatus.initial,
      clearFailure: true,
    ));
  }

  Future<void> _onRecordingStarted(
    RecordingStarted event,
    Emitter<CaptureState> emit,
  ) async {
    _recordingTimer?.cancel();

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
      await audioRecorderService.startRecording(maxDuration: event.maxDuration);
      _recordingTimer = Timer(event.maxDuration, () {
        add(RecordingStopped());
      });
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
    _recordingTimer?.cancel();
    _recordingTimer = null;

    try {
      final result = await audioRecorderService.stopRecording();
      emit(state.copyWith(
        audioPath: result.path,
        audioDurationMs: result.durationMs,
        status: state.hasPhoto ? CaptureStatus.ready : CaptureStatus.initial,
        clearFailure: true,
      ));
    } catch (e) {
      emit(state.copyWith(
        status: CaptureStatus.failure,
        failureMessage: 'Failed to stop recording: $e',
      ));
    }
  }

  Future<void> _onPlaybackPressed(
    PlaybackPressed event,
    Emitter<CaptureState> emit,
  ) async {
    // Playback handled via UI playback service.
  }

  Future<void> _onSavePressed(
    SavePressed event,
    Emitter<CaptureState> emit,
  ) async {
    if (!state.canSave) {
      emit(state.copyWith(
        status: CaptureStatus.failure,
        failureMessage: 'Please select a photo and record audio or video before saving.',
      ));
      return;
    }

    emit(state.copyWith(status: CaptureStatus.saving, clearFailure: true));

    try {
      // Build save parameters — audioPath may be empty if no audio recorded.
      final saveAudioPath = state.audioPath ?? '';

      final memory = await repository.save(
        photoPath: state.photoPath!,
        audioPath: saveAudioPath,
        audioDurationMs: state.audioDurationMs,
        videoPath: state.videoPath,
        qrPayload: 'pending', // placeholder; real ID generated on save
      );

      // Generate QR with the real memory ID
      final qrPayload = 'soundphoto://memory/${memory.id}';
      final qrFileName = 'qr_${memory.id}.png';

      // Save QR into the memory folder (not a separate cache)
      final memoryDir = Directory(memory.folderPath(await repository.basePath));
      await memoryDir.create(recursive: true);
      final qrPath = await qrGenerator.generate(
        payload: qrPayload,
        fileName: qrFileName,
        outputDir: memoryDir.path,
      );

      // Update the memory record with QR info (rewrite meta.json)
      final metaFile = File('${memoryDir.path}/meta.json');
      final updated = memory.copyWith(
        qrPayload: qrPayload,
        qrFileName: qrFileName,
      );
      await metaFile.writeAsString(jsonEncode(updated.toJson()));

      emit(state.copyWith(
        status: CaptureStatus.saved,
        memory: updated,
        qrPath: qrPath,
        qrPayload: qrPayload,
      ));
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
    _recordingTimer?.cancel();
    _recordingTimer = null;
    await audioRecorderService.cancelRecording();
    emit(const CaptureState());
  }
}
