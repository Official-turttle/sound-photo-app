import 'package:equatable/equatable.dart';

/// A single memory: a photo plus an associated voice recording (and optional
/// video / "live action"). All file names are stored relative to the memory's
/// own folder so they survive the application documents path changing (e.g. on iOS).
class Memory extends Equatable {
  const Memory({
    required this.id,
    required this.createdAt,
    required this.photoFileName,
    this.audioFileName,
    this.videoFileName,
    required this.audioDurationMs,
    required this.schemaVersion,
    this.qrPayload,
    this.qrFileName,
    this.shareCardFileName,
  });

  final String id;
  final DateTime createdAt;
  final String photoFileName;
  final String? audioFileName;
  final String? videoFileName; // optional motion / live action
  final int audioDurationMs; // milliseconds
  final int schemaVersion;
  final String? qrPayload; // what the QR code encodes (e.g. soundphoto://memory/<id>)
  final String? qrFileName; // generated QR image file name
  final String? shareCardFileName; // shareable image with QR embedded

  /// Full path to the memory's folder on disk.
  String folderPath(String baseDocumentsPath) =>
      '$baseDocumentsPath/memories/$id';

  /// Full path to the photo file.
  String photoPath(String baseDocumentsPath) =>
      '${folderPath(baseDocumentsPath)}/$photoFileName';

  /// Full path to the audio file, if present.
  String? audioPath(String baseDocumentsPath) =>
      (audioFileName != null && audioFileName!.isNotEmpty)
          ? '${folderPath(baseDocumentsPath)}/$audioFileName'
          : null;

  /// Full path to the video file, if present.
  String? videoPath(String baseDocumentsPath) =>
      videoFileName != null
          ? '${folderPath(baseDocumentsPath)}/$videoFileName'
          : null;

  /// Full path to the generated QR image, if present.
  String? qrPath(String baseDocumentsPath) =>
      qrFileName != null
          ? '${folderPath(baseDocumentsPath)}/$qrFileName'
          : null;

  /// Full path to the share-card image (photo + QR overlay), if present.
  String? shareCardPath(String baseDocumentsPath) =>
      shareCardFileName != null
          ? '${folderPath(baseDocumentsPath)}/$shareCardFileName'
          : null;

  Memory copyWith({
    String? id,
    DateTime? createdAt,
    String? photoFileName,
    String? audioFileName,
    String? videoFileName,
    int? audioDurationMs,
    int? schemaVersion,
    String? qrPayload,
    String? qrFileName,
    String? shareCardFileName,
  }) {
    return Memory(
      id: id ?? this.id,
      createdAt: createdAt ?? this.createdAt,
      photoFileName: photoFileName ?? this.photoFileName,
      audioFileName: audioFileName ?? this.audioFileName,
      videoFileName: videoFileName ?? this.videoFileName,
      audioDurationMs: audioDurationMs ?? this.audioDurationMs,
      schemaVersion: schemaVersion ?? this.schemaVersion,
      qrPayload: qrPayload ?? this.qrPayload,
      qrFileName: qrFileName ?? this.qrFileName,
      shareCardFileName: shareCardFileName ?? this.shareCardFileName,
    );
  }

  Map<String, dynamic> toJson() => {
        'id': id,
        'createdAt': createdAt.toIso8601String(),
        'photoFileName': photoFileName,
        if (audioFileName != null && audioFileName!.isNotEmpty)
          'audioFileName': audioFileName,
        if (videoFileName != null) 'videoFileName': videoFileName,
        'audioDurationMs': audioDurationMs,
        'schemaVersion': schemaVersion,
        if (qrPayload != null) 'qrPayload': qrPayload,
        if (qrFileName != null) 'qrFileName': qrFileName,
        if (shareCardFileName != null) 'shareCardFileName': shareCardFileName,
      };

  factory Memory.fromJson(Map<String, dynamic> json) {
    final rawAudio = json['audioFileName'] as String?;
    return Memory(
      id: json['id'] as String,
      createdAt: DateTime.parse(json['createdAt'] as String),
      photoFileName: json['photoFileName'] as String,
      audioFileName: (rawAudio == null || rawAudio.isEmpty) ? null : rawAudio,
      videoFileName: json['videoFileName'] as String?,
      audioDurationMs: json['audioDurationMs'] as int? ?? 0,
      schemaVersion: json['schemaVersion'] as int? ?? 1,
      qrPayload: json['qrPayload'] as String?,
      qrFileName: json['qrFileName'] as String?,
      shareCardFileName: json['shareCardFileName'] as String?,
    );
  }

  @override
  List<Object?> get props => [
        id,
        createdAt,
        photoFileName,
        audioFileName,
        videoFileName,
        audioDurationMs,
        schemaVersion,
        qrPayload,
        qrFileName,
        shareCardFileName,
      ];
}
