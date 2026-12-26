import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:path/path.dart' as p;

import 'package:bloc/bloc.dart';
import 'package:equatable/equatable.dart';

import '../../../data/memory.dart';
import '../../../data/memory_repository.dart';
import '../../../services/audio_recorder_service.dart';
import '../../../services/motion_photo_service.dart';
import '../../../services/photo_service.dart';
import '../../../services/qr_generator_service.dart';
import '../../../services/share_card_service.dart';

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
    this.motionPhotoDetected = false,
    this.shareCardPath,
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
  final bool motionPhotoDetected;
  final String? shareCardPath; // generated shareable image (photo + QR overlay)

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
    bool? motionPhotoDetected,
    String? shareCardPath,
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
      motionPhotoDetected: motionPhotoDetected ?? this.motionPhotoDetected,
      shareCardPath: shareCardPath ?? this.shareCardPath,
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
        motionPhotoDetected,
        shareCardPath,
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



String updatedPhotoFileName(Memory memory) => memory.photoFileName;
class CaptureBloc extends Bloc<CaptureEvent, CaptureState> {
  CaptureBloc({
    required this.photoService,
    required this.audioRecorderService,
    required this.repository,
    required this.qrGenerator,
    MotionPhotoService? motionPhotoService,
    ShareCardService? shareCardService,
  })  : motionPhotoService = motionPhotoService ?? const MotionPhotoService(),
        shareCardService = shareCardService ?? const ShareCardService(),
        super(const CaptureState()) {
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
  final MotionPhotoService motionPhotoService;
  final ShareCardService shareCardService;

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
    try {
      PhotoResult? result;
      if (event.source == PhotoSource.camera) {
        result = await photoService.takePhoto();
      } else {
        result = await photoService.pickFromGallery();
      }
      if (result == null) {
        emit(state.copyWith(
          status: state.hasAudio || state.hasVideo ? CaptureStatus.ready : CaptureStatus.initial,
        ));
        return;
      }
      add(PhotoPicked(path: result.path));
    } catch (e) {
      emit(state.copyWith(
        status: state.hasAudio || state.hasVideo ? CaptureStatus.ready : CaptureStatus.initial,
        failureMessage: 'Could not pick photo: $e',
      ));
    }
  }

  Future<void> _onPhotoPicked(
    PhotoPicked event,
    Emitter<CaptureState> emit,
  ) async {
    String? extractedVideoPath;
    var motionDetected = false;
    String? extractionNote;

    // Best-effort motion photo extraction (Android Motion Photos / JPEG+MP4).
    try {
      final result = await motionPhotoService.inspectAndExtract(event.path);
      motionDetected = result.isMotionPhoto;
      extractedVideoPath = result.videoPath;
      if (motionDetected && extractedVideoPath == null) {
        extractionNote =
            'Motion photo detected, but the motion clip could not be extracted. Use the Video button to select the clip manually.';
      }
    } catch (_) {
      extractionNote = 'Could not analyze the selected photo for motion content.';
    }

    final hasVideo = (extractedVideoPath != null && extractedVideoPath.isNotEmpty) || state.hasVideo;
    emit(state.copyWith(
      photoPath: event.path,
      videoPath: extractedVideoPath,
      motionPhotoDetected: motionDetected,
      status: state.hasAudio || hasVideo ? CaptureStatus.ready : CaptureStatus.initial,
      failureMessage: extractionNote,
    ));
  }

  Future<void> _onPickVideoPressed(
    PickVideoPressed event,
    Emitter<CaptureState> emit,
  ) async {
    emit(state.copyWith(status: CaptureStatus.selectingPhoto, clearFailure: true));
    try {
      final picked = await photoService.pickVideo();
      if (picked == null) {
        emit(state.copyWith(
          status: state.hasPhoto && (state.hasAudio || state.hasVideo)
              ? CaptureStatus.ready
              : CaptureStatus.initial,
        ));
        return;
      }
      add(VideoPicked(path: picked.path));
    } catch (e) {
      emit(state.copyWith(
        status: state.hasPhoto && (state.hasAudio || state.hasVideo)
            ? CaptureStatus.ready
            : CaptureStatus.initial,
        failureMessage: 'Could not pick video: $e',
      ));
    }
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

      // Generate a shareable photo card with embedded QR (for printing/sharing/scanning).
      final shareCardFileName = 'share_${memory.id}.png';
      final shareCardPath = p.join(memoryDir.path, shareCardFileName);
      await shareCardService.generate(
        photoPath: p.join(memoryDir.path, memory.photoFileName),
        qrPath: qrPath,
        outputPath: shareCardPath,
        showLiveBadge: state.hasVideo || memory.videoFileName != null,
      );

      // Update the memory record with QR + share card info (rewrite meta.json)
      final metaFile = File('${memoryDir.path}/meta.json');
      final updated = memory.copyWith(
        qrPayload: qrPayload,
        qrFileName: qrFileName,
        shareCardFileName: shareCardFileName,
      );
      await metaFile.writeAsString(jsonEncode(updated.toJson()));

      emit(state.copyWith(
        status: CaptureStatus.saved,
        memory: updated,
        qrPath: qrPath,
        qrPayload: qrPayload,
        shareCardPath: shareCardPath,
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
