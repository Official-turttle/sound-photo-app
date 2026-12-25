# Sound Photo App: Flutter + BLoC Build and Test Plan

## Goal

Build a Flutter application that lets a user:

1. Take or pick a photo.
2. Record a short sound (default 3 seconds).
3. Optionally record a short video ("live action").
4. Save the photo + sound (+ optional video) as one memory.
5. Generate a QR code for each saved memory.
6. Scan a QR code to reveal and play the associated memory (photo + voice/video).
7. Browse, replay, and delete saved memories.

The first version uses local app storage only. Cloud sharing comes later.

> A preview displays the still image while its associated audio/video plays.

## Architecture

- **Flutter + BLoC** for state management.
- **Services** isolate platform plugins from BLoCs.
- **Repository** owns persistence and atomic file operations.
- **Widgets** handle presentation and user input.

### Packages

```yaml
flutter_bloc:
equatable:
uuid:
path_provider:
path:
image_picker:
record:
just_audio:
video_player:
qr_flutter:
mobile_scanner:
```

### Project Structure

```text
lib/
  main.dart
  data/
    memory.dart
    memory_repository.dart
  services/
    photo_service.dart
    audio_recorder_service.dart
    audio_player_service.dart
    video_player_service.dart
    qr_generator_service.dart
    qr_scanner_service.dart
  features/
    capture/
      bloc/
        capture_bloc.dart
      capture_screen.dart
    scan/
      bloc/
        scan_bloc.dart
      scan_screen.dart
    gallery/
      bloc/
        gallery_bloc.dart
      gallery_screen.dart
    playback/
      bloc/
        playback_bloc.dart
```

## Storage Strategy

### Local (v1)

- Application documents directory — offline and private to the app.
- Each memory has its own folder:

```text
memories/<id>/
  photo.jpg
  audio.m4a
  video.mp4        (optional, motion / live action)
  qr.png           (generated QR code)
  meta.json
```

- Store file names rather than absolute paths (iOS documents path can change).

Example metadata:

```json
{
  "schemaVersion": 1,
  "id": "9f35b123-0000-0000-0000-000000000000",
  "createdAt": "2026-12-25T12:00:00.000Z",
  "photoFileName": "photo.jpg",
  "audioFileName": "audio.m4a",
  "videoFileName": "video.mp4",
  "audioDurationMs": 3000,
  "qrPayload": "soundphoto://memory/9f35b123-...",
  "qrFileName": "qr_9f35b123.png"
}
```

### Atomic save procedure

1. Generate a UUID.
2. Create `memories/<id>.tmp/`.
3. Copy photo, audio, optional video into the temporary folder.
4. Write `meta.json`.
5. Validate all required files exist and metadata decodes.
6. Rename temporary folder to `memories/<id>/`.
7. Remove stale `.tmp` folders during startup / next repository load.

## Application Flow

### Create mode

1. User picks/takes a photo → displayed immediately.
2. User records audio (max 3 seconds). Optionally records a short video.
3. User taps Save → atomic save → QR code generated from memory ID.
4. QR shown on screen (user can screenshot/print).

### Scan mode

1. User opens camera scanner.
2. Points camera at a printed or digital QR code.
3. App decodes the QR → extracts memory ID.
4. Looks up memory locally → opens playback screen.
5. Photo shown while audio/video plays.

### Playback mode

- Still image displayed (or video frame if motion/live action).
- Play/pause, skip ±30s, seek slider.
- Stop playback before opening another memory or deleting.

### Gallery mode

- Grid/list of saved memories, newest first.
- Tap to replay.
- Swipe to delete (with confirmation via dismissible).

### Delete

After user confirmation:
1. Stop active playback.
2. `repository.delete(id)` removes the complete memory folder.
3. Update gallery state.

Deletion remains safe if one expected file is already missing.

## BLoCs

### CaptureBloc

Events: `PickPhotoPressed`, `PhotoPicked`, `RecordingStarted`, `RecordingStopped`, `SavePressed`, `CaptureReset`.

Status values: `initial, selectingPhoto, recording, ready, saving, saved, failure`.

### GalleryBloc

Events: `GalleryLoaded`, `GalleryRefreshed`, `MemoryDeleted`.

Status values: `initial, loading, loaded, failure`.

### ScanBloc

Events: `QrScanned`, `ScanMemoryRequested`, `GenerateQrRequested`.

Status values: `initial, scanning, found, notFound, generating, failure`.

### PlaybackBloc

Events: `PlaybackLoadMemory`, `PlaybackPlayPressed`, `PlaybackPausePressed`, `PlaybackStopPressed`, `PlaybackDisposed`.

Status values: `idle, playing, paused, stopped, failure`.

## Permissions and Platform Behavior

Request permissions when the relevant feature is first used.

### iOS (`Info.plist`)

- `NSCameraUsageDescription`
- `NSMicrophoneUsageDescription`
- `NSPhotoLibraryUsageDescription`
- `NSPhotoLibraryAddUsageDescription`

### Android (`AndroidManifest.xml`)

- `CAMERA`
- `RECORD_AUDIO`
- `READ_MEDIA_IMAGES`
- `READ_MEDIA_VIDEO`
- `READ_EXTERNAL_STORAGE`
- `WRITE_EXTERNAL_STORAGE` (maxSdkVersion 28)

On denial: explain which feature needs the permission, leave other features usable, allow retry, and offer Open Settings if permanently denied.

## Testing Checklist

- [ ] Saved memory remains available after app restart.
- [ ] Photo, audio, and metadata copied into correct folder.
- [ ] Failed save leaves no half-written folder.
- [ ] Stale `.tmp` folders cleaned.
- [ ] Corrupt metadata does not crash gallery load.
- [ ] Deleting removes photo, audio, video, QR, and metadata.
- [ ] QR generated and scannable to replay memory.
- [ ] Playback stops when navigating away or deleting.
- [ ] Camera/microphone permission denial shows clear guidance.
- [ ] Works on real Android phone.
- [ ] Works on real iPhone.

## Definition of Done (v1)

A user can take/pick a photo, record up to 3 seconds of audio, optionally capture video, save atomically, generate a QR, restart the app, find the memory in the gallery, scan the QR to replay the photo+voice, and delete it without orphaned files.
