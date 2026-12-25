# Sound Photo App

Scan a QR code to reveal a photo + voice memory. Offline first, built with Flutter + BLoC.

## What it does

1. **Create** — Take or pick a photo, record up to 3 seconds of sound, optionally capture a short video, and save them together as a memory.
2. **QR code** — Each saved memory gets a QR code you can screenshot or print.
3. **Scan** — Scan a QR code with your camera to instantly play back the associated photo + voice (or video).
4. **Gallery** — Browse all saved memories newest first, tap to replay, swipe to delete.

## Features

| Feature | Description |
|---------|-------------|
| 📸 Photo | Take or pick from gallery |
| 🎙️ Audio | Record sound (default 3-second limit) |
| 🎬 Video | Optional short video clip ("live action") |
| 📱 QR code | Generate and scan QR codes per memory |
| 🔍 Scan | Camera QR scanner with instant playback |
| 🖼️ Gallery | Browse, replay, delete saved memories |
| 💾 Offline | Everything stored locally on your device |
| 🔒 Atomic saves | No half-written memories if interrupted |

## Screenshots

*(Add screenshots here)*

```
Create → Save → QR code
Scan QR → Playback (photo + voice)
Gallery → Browse all memories
```

## Installation

### From release APK

Download the latest debug APK from the [Releases page](https://github.com/Official-turttle/sound-photo-app/releases):

```
https://github.com/Official-turttle/sound-photo-app/releases/download/v1.0.0/app-debug.apk
```

1. Download the APK to your Android device.
2. Enable "Install from unknown sources" in your device settings.
3. Open the APK and install.
4. Grant camera and microphone permissions when prompted.

### From source

```bash
# Clone the repo
git clone https://github.com/Official-turttle/sound-photo-app.git
cd sound-photo-app

# Get dependencies
flutter pub get

# Run on connected device
flutter run

# Build release APK
flutter build apk --release
```

## Requirements

- Flutter 3.12+
- Android: API 21+ (Android 5.0), camera + microphone permissions
- iOS: camera + microphone + photo library permissions (configured in `Info.plist`)

## Project Structure

```
lib/
  main.dart                    # App entry + tab navigation
  data/
    memory.dart                # Memory data model
    memory_repository.dart     # Local storage (atomic save/load/delete)
  services/
    photo_service.dart         # image_picker wrapper
    audio_recorder_service.dart # record wrapper
    audio_player_service.dart  # just_audio wrapper
    video_player_service.dart  # video_player wrapper
    qr_generator_service.dart  # qr_flutter wrapper
    qr_scanner_service.dart    # google_ml_kit barcode scanner
  features/
    capture/                   # Photo + audio capture screen
    scan/                      # QR scan screen
    gallery/                   # Memory gallery screen
    playback/                  # Photo + audio/video playback screen
```

## Architecture

- **Flutter + BLoC** for state management
- **Repository pattern** — `MemoryRepository` owns persistence
- **Services** isolate platform plugins from business logic
- **Atomic save** — files written to `.tmp` folder, then renamed to final location
- **Offline first** — all data stored in app documents directory

## Permissions

### Android (`AndroidManifest.xml`)
- `CAMERA`
- `RECORD_AUDIO`
- `READ_MEDIA_IMAGES`
- `READ_MEDIA_VIDEO`

### iOS (`Info.plist`)
- `NSCameraUsageDescription`
- `NSMicrophoneUsageDescription`
- `NSPhotoLibraryUsageDescription`
- `NSPhotoLibraryAddUsageDescription`

## Signing a release APK

1. Generate a keystore:
   ```bash
   keytool -genkey -v -keystore release-keystore.jks -keyalg RSA -keysize 2048 -validity 10000 -alias upload
   ```
2. Create `android/app/key.properties`:
   ```
   storeFile=release-keystore.jks
   storePassword=YOUR_STORE_PASSWORD
   keyAlias=upload
   keyPassword=YOUR_KEY_PASSWORD
   ```
3. Build:
   ```bash
   flutter build apk --release
   ```

> `key.properties` is gitignored — never commit your signing credentials.

## Future plans

- Cloud sharing (Supabase)
- Cross-device sync
- MP4 export
- Print support

## License

MIT
