import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';

import '../../services/audio_player_service.dart';
import '../../services/video_player_service.dart';
import '../../services/photo_service.dart';
import 'bloc/capture_bloc.dart';

class CaptureScreen extends StatefulWidget {
  const CaptureScreen({super.key});

  @override
  State<CaptureScreen> createState() => _CaptureScreenState();
}

class _CaptureScreenState extends State<CaptureScreen> {
  late final AudioPlayerService _audioPlayer;
  late final VideoPlayerService _videoPlayer;

  @override
  void initState() {
    super.initState();
    _audioPlayer = AudioPlayerService();
    _videoPlayer = VideoPlayerService();
  }

  @override
  void dispose() {
    _audioPlayer.dispose();
    _videoPlayer.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return BlocListener<CaptureBloc, CaptureState>(
      listener: (context, state) {
        if (state.status == CaptureStatus.failure) {
          ScaffoldMessenger.of(context).showSnackBar(
            SnackBar(content: Text(state.failureMessage ?? 'Error')),
          );
        }
        if (state.status == CaptureStatus.saved) {
          ScaffoldMessenger.of(context).showSnackBar(
            const SnackBar(content: Text('Memory saved!')),
          );
        }
      },
      child: Scaffold(
        body: BlocBuilder<CaptureBloc, CaptureState>(
          builder: (context, state) {
            return SingleChildScrollView(
              padding: const EdgeInsets.all(20),
              child: Column(
                children: [
                  const SizedBox(height: 40),
                  const Text(
                    'Create Memory',
                    style: TextStyle(fontSize: 26, fontWeight: FontWeight.bold),
                  ),
                  const SizedBox(height: 8),
                  const Text(
                    'Photo + voice (and optional video)',
                    style: TextStyle(color: Colors.grey),
                  ),
                  const SizedBox(height: 32),

                  // Photo preview (shows the temp file from image_picker)
                  if (state.hasPhoto)
                    ClipRRect(
                      borderRadius: BorderRadius.circular(16),
                      child: Image.file(
                        File(state.photoPath!),
                        height: 220,
                        width: double.infinity,
                        fit: BoxFit.cover,
                      ),
                    )
                  else
                    Container(
                      height: 220,
                      width: double.infinity,
                      decoration: BoxDecoration(
                        color: Colors.grey.shade200,
                        borderRadius: BorderRadius.circular(16),
                        border: Border.all(color: Colors.grey.shade400),
                      ),
                      child: const Column(
                        mainAxisAlignment: MainAxisAlignment.center,
                        children: [
                          Icon(Icons.add_a_photo, size: 48, color: Colors.grey),
                          SizedBox(height: 8),
                          Text('No photo selected'),
                        ],
                      ),
                    ),
                  const SizedBox(height: 16),

                  Row(
                    children: [
                      Expanded(
                        child: OutlinedButton.icon(
                          onPressed: state.status == CaptureStatus.saving
                              ? null
                              : () => context.read<CaptureBloc>().add(
                                    const PickPhotoPressed(
                                      source: PhotoSource.camera,
                                    ),
                                  ),
                          icon: const Icon(Icons.camera),
                          label: const Text('Camera'),
                        ),
                      ),
                      const SizedBox(width: 12),
                      Expanded(
                        child: OutlinedButton.icon(
                          onPressed: state.status == CaptureStatus.saving
                              ? null
                              : () => context.read<CaptureBloc>().add(
                                    const PickPhotoPressed(
                                      source: PhotoSource.gallery,
                                    ),
                                  ),
                          icon: const Icon(Icons.photo_library),
                          label: const Text('Gallery'),
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 24),

                  // Recording controls
                  if (state.status == CaptureStatus.recording) ...[
                    Container(
                      width: 72,
                      height: 72,
                      decoration: const BoxDecoration(
                        color: Colors.red,
                        shape: BoxShape.circle,
                      ),
                      child: const Icon(Icons.stop, color: Colors.white, size: 32),
                    ),
                    const SizedBox(height: 12),
                    Text(
                      'Recording...',
                      style: Theme.of(context).textTheme.titleMedium?.copyWith(
                            color: Colors.red,
                            fontWeight: FontWeight.bold,
                          ),
                    ),
                    const SizedBox(height: 8),
                    ElevatedButton.icon(
                      onPressed: () {
                        context.read<CaptureBloc>().add(const CaptureReset());
                      },
                      icon: const Icon(Icons.cancel),
                      label: const Text('Cancel recording'),
                    ),
                  ] else ...[
                    Row(
                      children: [
                        Expanded(
                          child: ElevatedButton.icon(
                            onPressed: state.status == CaptureStatus.saving
                                ? null
                                : () => context
                                    .read<CaptureBloc>()
                                    .add(const RecordingStarted()),
                            icon: const Icon(Icons.mic),
                            label: const Text('Record Sound (3s)'),
                          ),
                        ),
                      ],
                    ),
                    if (state.hasAudio)
                      Padding(
                        padding: const EdgeInsets.only(top: 12),
                        child: Row(
                          children: [
                            const Icon(Icons.audiotrack, size: 20, color: Colors.green),
                            const SizedBox(width: 8),
                            Expanded(
                              child: Text(
                                'Audio recorded (${state.audioDurationMs} ms)',
                                style: const TextStyle(color: Colors.green),
                              ),
                            ),
                          ],
                        ),
                      ),
                  ],
                  const SizedBox(height: 24),

                  // Save button
                  SizedBox(
                    width: double.infinity,
                    height: 52,
                    child: ElevatedButton.icon(
                      onPressed: state.canSave && state.status != CaptureStatus.saving
                          ? () => context.read<CaptureBloc>().add(const SavePressed())
                          : null,
                      icon: const Icon(Icons.save),
                      label: const Text('Save Memory'),
                    ),
                  ),
                  const SizedBox(height: 16),
                  if (!state.canSave)
                    const Text(
                      'Select a photo and record audio to enable saving.',
                      style: TextStyle(color: Colors.grey, fontSize: 13),
                    ),
                  const SizedBox(height: 32),
                ],
              ),
            );
          },
        ),
      ),
    );
  }
}
