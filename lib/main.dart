import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';

import 'data/memory_repository.dart';
import 'services/audio_recorder_service.dart';
import 'services/photo_service.dart';
import 'services/qr_generator_service.dart';
import 'services/audio_player_service.dart';
import 'services/video_player_service.dart';
import 'package:image_picker/image_picker.dart';
import 'features/capture/bloc/capture_bloc.dart';
import 'features/gallery/bloc/gallery_bloc.dart';
import 'features/scan/bloc/scan_bloc.dart';
import 'features/playback/bloc/playback_bloc.dart';
import 'features/capture/capture_screen.dart';
import 'features/gallery/gallery_screen.dart';
import 'features/scan/scan_screen.dart';

void main() {
  runApp(const SoundPhotoApp());
}

class SoundPhotoApp extends StatelessWidget {
  const SoundPhotoApp({super.key});

  @override
  Widget build(BuildContext context) {
    return MultiBlocProvider(
      providers: [
        BlocProvider(
          create: (context) => CaptureBloc(
            photoService: PhotoService(ImagePicker()),
            audioRecorderService: AudioRecorderService(),
            repository: LocalMemoryRepository(),
            qrGenerator: QrGeneratorService(),
          ),
        ),
        BlocProvider(
          create: (context) => GalleryBloc(LocalMemoryRepository()),
        ),
        BlocProvider(
          create: (context) => ScanBloc(
            repository: LocalMemoryRepository(),
            qrGenerator: QrGeneratorService(),
          ),
        ),
        BlocProvider(
          create: (context) => PlaybackBloc(
            audioPlayer: AudioPlayerService(),
            videoPlayer: VideoPlayerService(),
          ),
        ),
      ],
      child: MaterialApp(
        title: 'Sound Photo',
        theme: ThemeData(
          useMaterial3: true,
          colorSchemeSeed: const Color(0xFF6D4C41),
        ),
        home: const HomeScreen(),
      ),
    );
  }
}

class HomeScreen extends StatelessWidget {
  const HomeScreen({super.key});

  @override
  Widget build(BuildContext context) {
    return DefaultTabController(
      length: 3,
      child: Scaffold(
        appBar: AppBar(
          title: const Text('Sound Photo'),
          bottom: const TabBar(
            tabs: [
              Tab(icon: Icon(Icons.camera_alt), text: 'Create'),
              Tab(icon: Icon(Icons.qr_code_scanner), text: 'Scan'),
              Tab(icon: Icon(Icons.photo_library), text: 'Gallery'),
            ],
          ),
        ),
        body: const TabBarView(
          children: [
            CaptureScreen(),
            ScanScreen(),
            GalleryScreen(),
          ],
        ),
      ),
    );
  }
}
