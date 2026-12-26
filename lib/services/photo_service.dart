import 'dart:io';

import 'package:image_picker/image_picker.dart';

/// Result of picking or taking a photo.
class PhotoResult {
  const PhotoResult({required this.path, required this.source});
  final String path;
  final PhotoSource source;
}

enum PhotoSource { camera, gallery }

/// Wraps image_picker and translates plugin results into app-friendly results.
class PhotoService {
  PhotoService(this._picker);

  final ImagePicker _picker;

  ImagePicker get picker => _picker;

  /// Pick an image from the gallery.
  ///
  /// Uses the original file (no recompression/resizing) so Motion Photo
  /// metadata/embedded video is preserved for detection/extraction.
  Future<PhotoResult?> pickFromGallery() async {
    final picked = await _picker.pickImage(
      source: ImageSource.gallery,
      // Important: do not set imageQuality/maxWidth here; recompression strips
      // Android Motion Photo embedded video data.
    );
    if (picked == null) return null;
    return PhotoResult(path: picked.path, source: PhotoSource.gallery);
  }

  /// Take a photo with the camera.
  Future<PhotoResult?> takePhoto() async {
    final picked = await _picker.pickImage(
      source: ImageSource.camera,
      imageQuality: 85,
      maxWidth: 1920,
      preferredCameraDevice: CameraDevice.front,
    );
    if (picked == null) return null;
    return PhotoResult(path: picked.path, source: PhotoSource.camera);
  }

  /// Pick a video from the gallery (optional motion / live action).
  Future<PhotoResult?> pickVideo() async {
    final picked = await _picker.pickVideo(
      source: ImageSource.gallery,
      maxDuration: const Duration(seconds: 15),
    );
    if (picked == null) return null;
    return PhotoResult(path: picked.path, source: PhotoSource.gallery);
  }

  /// Delete a temporary file if it exists.
  Future<void> cleanupTempFile(String? path) async {
    if (path == null) return;
    final file = File(path);
    if (await file.exists()) {
      await file.delete();
    }
  }
}
