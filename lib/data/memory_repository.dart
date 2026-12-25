import 'dart:convert';
import 'dart:io';

import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart';
import 'package:uuid/uuid.dart';

import '../data/memory.dart';

/// Abstract repository for persisting and retrieving memories.
abstract class MemoryRepository {
  /// Save a new memory, copying media files into a per-memory folder.
  Future<Memory> save({
    required String photoPath,
    required String audioPath,
    required int audioDurationMs,
    String? videoPath,
    String? qrPayload,
    String? qrPath,
  });

  /// Load all memories, newest first. Skips corrupt entries instead of crashing.
  Future<List<Memory>> loadAll();

  /// Load a single memory by ID.
  Future<Memory?> loadById(String id);

  /// Delete a memory and all its files (photo, audio, video, QR, metadata).
  /// Safe if individual files are already missing.
  Future<void> delete(String id);

  /// Returns the base application documents directory path.
  Future<String> get basePath;
}

/// Local filesystem implementation of [MemoryRepository].
///
/// Uses an atomic save procedure: copies files into a `.tmp` folder, validates,
/// then renames to the final memory folder. Stale `.tmp` folders are cleaned on
/// load and startup.
class LocalMemoryRepository implements MemoryRepository {
  LocalMemoryRepository();

  Directory _memoriesDir(String basePath) =>
      Directory(p.join(basePath, 'memories'));

  @override
  Future<String> get basePath async {
    final dir = await getApplicationDocumentsDirectory();
    return dir.path;
  }

  @override
  Future<Memory> save({
    required String photoPath,
    required String audioPath,
    required int audioDurationMs,
    String? videoPath,
    String? qrPayload,
    String? qrPath,
  }) async {
    final base = await basePath;
    final id = const Uuid().v4();
    final tmpDir = Directory(p.join(base, 'memories', '$id.tmp'));
    final finalDir = Directory(p.join(base, 'memories', id));

    await tmpDir.create(recursive: true);

    final photoFileName = p.basename(photoPath);
    String? audioFileName;
    String? videoFileName;
    String? qrFileName;

    // Copy photo (always required)
    await File(photoPath).copy(p.join(tmpDir.path, photoFileName));

    // Copy audio only if a path was provided and file exists
    if (audioPath.isNotEmpty && await File(audioPath).exists()) {
      audioFileName = p.basename(audioPath);
      await File(audioPath).copy(p.join(tmpDir.path, audioFileName!));
    }

    // Copy video if present
    if (videoPath != null && await File(videoPath).exists()) {
      videoFileName = p.basename(videoPath);
      await File(videoPath).copy(p.join(tmpDir.path, videoFileName!));
    }

    // Copy QR image if present
    if (qrPath != null && await File(qrPath).exists()) {
      qrFileName = p.basename(qrPath);
      await File(qrPath).copy(p.join(tmpDir.path, qrFileName!));
    }

    final now = DateTime.now();
    final memory = Memory(
      id: id,
      createdAt: now,
      photoFileName: photoFileName,
      audioFileName: audioFileName ?? 'audio.m4a', // placeholder when no audio
      videoFileName: videoFileName,
      audioDurationMs: audioDurationMs,
      schemaVersion: 1,
      qrPayload: qrPayload,
      qrFileName: qrFileName,
    );

    // Write metadata
    final metaFile = File(p.join(tmpDir.path, 'meta.json'));
    await metaFile.writeAsString(jsonEncode(memory.toJson()));

    // Validate: photo must exist and metadata must decode
    if (!await File(p.join(tmpDir.path, photoFileName)).exists()) {
      await tmpDir.delete(recursive: true);
      throw StateException('Photo file missing after save');
    }
    // Re-decode to confirm valid JSON
    Memory.fromJson(jsonDecode(metaFile.readAsStringSync()) as Map<String, dynamic>);

    // Rename tmp -> final
    if (await finalDir.exists()) {
      await finalDir.delete(recursive: true);
    }
    await tmpDir.rename(finalDir.path);

    return memory;
  }

  @override
  Future<List<Memory>> loadAll() async {
    final base = await basePath;
    final memoriesDir = _memoriesDir(base);

    if (!await memoriesDir.exists()) {
      await memoriesDir.create(recursive: true);
      return [];
    }

    // Clean stale .tmp folders
    await _cleanTmpFolders(memoriesDir);

    final memories = <Memory>[];
    final entities = memoriesDir.listSync();

    for (final entity in entities) {
      if (entity is! Directory) continue;
      final basename = p.basename(entity.path);
      if (basename.endsWith('.tmp')) continue;

      final metaFile = File(p.join(entity.path, 'meta.json'));
      if (!await metaFile.exists()) continue;

      try {
        final json = jsonDecode(await metaFile.readAsString()) as Map<String, dynamic>;
        final memory = Memory.fromJson(json);
        memories.add(memory);
      } catch (_) {
        // Skip corrupt entries rather than crashing the gallery.
        continue;
      }
    }

    memories.sort((a, b) => b.createdAt.compareTo(a.createdAt));
    return memories;
  }

  @override
  Future<Memory?> loadById(String id) async {
    final base = await basePath;
    final dir = Directory(p.join(base, 'memories', id));
    if (!await dir.exists()) return null;

    final metaFile = File(p.join(dir.path, 'meta.json'));
    if (!await metaFile.exists()) return null;

    try {
      final json = jsonDecode(await metaFile.readAsString()) as Map<String, dynamic>;
      return Memory.fromJson(json);
    } catch (_) {
      return null;
    }
  }

  @override
  Future<void> delete(String id) async {
    final base = await basePath;
    final dir = Directory(p.join(base, 'memories', id));
    if (await dir.exists()) {
      await dir.delete(recursive: true);
    }
  }

  Future<void> _cleanTmpFolders(Directory memoriesDir) async {
    final entities = memoriesDir.listSync();
    for (final entity in entities) {
      if (entity is Directory && p.basename(entity.path).endsWith('.tmp')) {
        try {
          await entity.delete(recursive: true);
        } catch (_) {
          // Best effort cleanup.
        }
      }
    }
  }
}

/// Simple state exception for repository errors.
class StateException implements Exception {
  final String message;
  StateException(this.message);
  @override
  String toString() => 'StateException: $message';
}
