import 'dart:io';

import 'package:path_provider/path_provider.dart';

/// Result of inspecting/extracting motion content from a Motion Photo.
class MotionPhotoExtraction {
  const MotionPhotoExtraction({
    required this.isMotionPhoto,
    this.videoPath,
  });

  final bool isMotionPhoto;
  final String? videoPath;
}

/// Best-effort Motion Photo detector/extractor.
///
/// Supports common Android Motion Photos where an MP4 is embedded/appended in
/// the JPEG container and metadata includes Motion Photo / GCamera markers.
/// This is heuristic and may not work for every device/vendor format.
class MotionPhotoService {
  const MotionPhotoService();

  static final RegExp _xmpLengthRegex = RegExp(
    r'(?:Item:Length|GCamera:MicroVideoOffset|MicroVideoOffset)["\s:=]+(\d+)',
    caseSensitive: false,
  );

  /// Detects and (if possible) extracts embedded motion video.
  /// Uses chunked reads to avoid loading the whole image into memory.
  Future<MotionPhotoExtraction> inspectAndExtract(String photoPath) async {
    RandomAccessFile? raf;
    try {
      final file = File(photoPath);
      if (!await file.exists()) {
        return const MotionPhotoExtraction(isMotionPhoto: false);
      }

      final len = await file.length();
      // Guard against tiny/huge files.
      if (len < 16 || len > 120 * 1024 * 1024) {
        return const MotionPhotoExtraction(isMotionPhoto: false);
      }

      raf = await file.open(mode: FileMode.read);
      final header = await raf.read(2);
      final isJpeg = header.length == 2 && header[0] == 0xFF && header[1] == 0xD8;
      if (!isJpeg) {
        await raf.close();
        raf = null;
        return const MotionPhotoExtraction(isMotionPhoto: false);
      }

      // Read a prefix for XMP markers.
      await raf.setPosition(0);
      final prefixLen = len < 512 * 1024 ? len : 512 * 1024;
      final prefixBytes = await raf.read(prefixLen);
      final headerText = _latin1Prefix(prefixBytes).toLowerCase();
      final hasMotionMarker = headerText.contains('motionphoto') ||
          headerText.contains('gcamera') ||
          headerText.contains('microvideo') ||
          (headerText.contains('image/jpeg') && headerText.contains('video/mp4'));

      // Try metadata-declared offset first.
      int? mp4Offset = _offsetFromXmp(headerText, len, raf);

      // Fallback: scan for 'ftyp' box in chunks.
      mp4Offset ??= await _scanForFtyp(raf, len);

      if (mp4Offset == null) {
        await raf.close();
        raf = null;
        return MotionPhotoExtraction(isMotionPhoto: hasMotionMarker);
      }

      // Validate offset points to ftyp.
      final looksLikeMp4 = await _looksLikeMp4At(raf, mp4Offset, len);
      if (!looksLikeMp4) {
        await raf.close();
        raf = null;
        return MotionPhotoExtraction(isMotionPhoto: hasMotionMarker);
      }

      // Extract embedded MP4 by streaming copy.
      final outPath = await _extractToTempFile(raf, mp4Offset, len, photoPath);
      await raf.close();
      raf = null;

      if (outPath == null) {
        return const MotionPhotoExtraction(isMotionPhoto: true);
      }
      return MotionPhotoExtraction(isMotionPhoto: true, videoPath: outPath);
    } catch (_) {
      try {
        await raf?.close();
      } catch (_) {}
      // Never crash the app because of motion-photo inspection.
      return const MotionPhotoExtraction(isMotionPhoto: false);
    }
  }

  int? _offsetFromXmp(String headerText, int fileLen, RandomAccessFile raf) {
    final match = _xmpLengthRegex.firstMatch(headerText);
    if (match == null) return null;
    final declared = int.tryParse(match.group(1) ?? '');
    if (declared == null || declared <= 0 || declared >= fileLen) return null;

    // Some devices store offset from end, others store an absolute-ish offset.
    final fromEnd = fileLen - declared;
    // We can't synchronously validate here without awaiting; return candidate
    // and let caller validate. Prefer fromEnd when plausible.
    if (fromEnd > 1024 && fromEnd < fileLen - 8) return fromEnd;
    if (declared > 1024 && declared < fileLen - 8) return declared;
    return null;
  }

  Future<int?> _scanForFtyp(RandomAccessFile raf, int len) async {
    const chunkSize = 64 * 1024;
    var pos = 0;
    var carry = <int>[];
    while (pos < len) {
      await raf.setPosition(pos);
      final toRead = (len - pos) < chunkSize ? (len - pos) : chunkSize;
      final chunk = await raf.read(toRead);
      if (chunk.isEmpty) break;

      final buf = carry.isEmpty ? chunk : <int>[...carry, ...chunk];
      final basePos = pos - carry.length;
      for (int i = 0; i < buf.length - 7; i++) {
        if (buf[i + 4] == 0x66 && // f
            buf[i + 5] == 0x74 && // t
            buf[i + 6] == 0x79 && // y
            buf[i + 7] == 0x70) {
          final abs = basePos + i;
          if (abs > 1024 && abs < len - 8) {
            final size = _readUint32BE(buf, i);
            if (size == 0 || size == 1 || (size >= 16 && size < len)) {
              // Confirm by checking actual bytes at abs.
              if (await _looksLikeMp4At(raf, abs, len)) {
                return abs;
              }
            }
          }
        }
      }

      carry = buf.length > 8 ? buf.sublist(buf.length - 8) : buf;
      pos += chunk.length;
    }
    return null;
  }

  Future<bool> _looksLikeMp4At(RandomAccessFile raf, int offset, int len) async {
    if (offset < 0 || offset + 8 > len) return false;
    await raf.setPosition(offset);
    final b = await raf.read(8);
    if (b.length < 8) return false;
    if (!(b[4] == 0x66 && b[5] == 0x74 && b[6] == 0x79 && b[7] == 0x70)) {
      return false;
    }
    final size = ((b[0] & 0xFF) << 24) |
        ((b[1] & 0xFF) << 16) |
        ((b[2] & 0xFF) << 8) |
        (b[3] & 0xFF);
    return size == 0 || size == 1 || (size >= 16 && offset + size <= len + 8);
  }

  Future<String?> _extractToTempFile(
    RandomAccessFile raf,
    int mp4Offset,
    int len,
    String photoPath,
  ) async {
    final outLen = len - mp4Offset;
    if (outLen < 1024) return null;

    final tmpDir = await getTemporaryDirectory();
    final outDir = Directory('${tmpDir.path}/motion_photo_extract');
    await outDir.create(recursive: true);

    final baseName = photoPath.split(Platform.pathSeparator).last;
    final outName = '${baseName.replaceAll('.', '_')}_motion.mp4';
    final outFile = File('${outDir.path}/$outName');
    final sink = outFile.openWrite();

    try {
      await raf.setPosition(mp4Offset);
      const chunkSize = 256 * 1024;
      var remaining = outLen;
      while (remaining > 0) {
        final toRead = remaining < chunkSize ? remaining : chunkSize;
        final chunk = await raf.read(toRead);
        if (chunk.isEmpty) break;
        sink.add(chunk);
        remaining -= chunk.length;
      }
      await sink.flush();
      await sink.close();
      return outFile.path;
    } catch (_) {
      try {
        await sink.close();
      } catch (_) {}
      try {
        if (await outFile.exists()) await outFile.delete();
      } catch (_) {}
      return null;
    }
  }

  int _readUint32BE(List<int> bytes, int offset) {
    if (offset + 4 > bytes.length) return 0;
    return ((bytes[offset] & 0xFF) << 24) |
        ((bytes[offset + 1] & 0xFF) << 16) |
        ((bytes[offset + 2] & 0xFF) << 8) |
        (bytes[offset + 3] & 0xFF);
  }

  String _latin1Prefix(List<int> bytes) {
    final sb = StringBuffer();
    for (int i = 0; i < bytes.length; i++) {
      final b = bytes[i];
      // Keep printable ASCII and common whitespace; replace others.
      if (b == 9 || b == 10 || b == 13 || (b >= 32 && b <= 126)) {
        sb.writeCharCode(b);
      } else {
        sb.write(' ');
      }
    }
    return sb.toString();
  }
}
