import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:image_picker/image_picker.dart';

import '../../services/photo_service.dart';
import 'bloc/capture_bloc.dart';

class CaptureScreen extends StatefulWidget {
  const CaptureScreen({super.key});

  @override
  State<CaptureScreen> createState() => _CaptureScreenState();
}

class _CaptureScreenState extends State<CaptureScreen> {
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
            const SnackBar(content: Text('Memory saved! QR code generated.')),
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
                    'Photo + voice (optional video)',
                    style: TextStyle(color: Colors.grey),
                  ),
                  const SizedBox(height: 32),

                  // Photo preview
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

                  // Photo + Video selection
                  Row(
                    children: [
                      Expanded(
                        child: OutlinedButton.icon(
                          onPressed: state.status == CaptureStatus.saving ||
                                  state.status == CaptureStatus.recording
                              ? null
                              : () => context.read<CaptureBloc>().add(
                                    const PickPhotoPressed(
                                      source: PhotoSource.camera,
                                    ),
                                  ),
                          icon: const Icon(Icons.camera),
                          label: const Text('Photo'),
                        ),
                      ),
                      const SizedBox(width: 12),
                      Expanded(
                        child: OutlinedButton.icon(
                          onPressed: state.status == CaptureStatus.saving ||
                                  state.status == CaptureStatus.recording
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
                      const SizedBox(width: 12),
                      Expanded(
                        child: OutlinedButton.icon(
                          onPressed: state.status == CaptureStatus.saving ||
                                  state.status == CaptureStatus.recording
                              ? null
                              : () => context.read<CaptureBloc>().add(
                                    const PickVideoPressed(),
                                  ),
                          icon: const Icon(Icons.videocam),
                          label: const Text('Video'),
                          style: OutlinedButton.styleFrom(
                            foregroundColor: Colors.purple,
                          ),
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 8),
                  if (state.hasVideo)
                    Padding(
                      padding: const EdgeInsets.only(top: 8),
                      child: Row(
                        children: [
                          const Icon(Icons.videocam, size: 20, color: Colors.purple),
                          const SizedBox(width: 8),
                          Expanded(
                            child: Text(
                              'Video selected',
                              style: const TextStyle(color: Colors.purple),
                            ),
                          ),
                        ],
                      ),
                    ),
                  const SizedBox(height: 24),

                  // Recording controls
                  if (state.status == CaptureStatus.recording) ...[
                    GestureDetector(
                      onTap: () =>
                          context.read<CaptureBloc>().add(const RecordingStopped()),
                      child: Container(
                        width: 72,
                        height: 72,
                        decoration: const BoxDecoration(
                          color: Colors.red,
                          shape: BoxShape.circle,
                        ),
                        child: const Icon(Icons.stop, color: Colors.white, size: 32),
                      ),
                    ),
                    const SizedBox(height: 12),
                    Text(
                      'Recording... (auto-stops at 3s)',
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
                      'Select a photo and record audio or video to enable saving.',
                      style: TextStyle(color: Colors.grey, fontSize: 13),
                    ),
                  const SizedBox(height: 32),

                  // QR code display after save
                  if (state.status == CaptureStatus.saved &&
                      state.qrPath != null &&
                      File(state.qrPath!).existsSync()) ...[
                    const Divider(),
                    const SizedBox(height: 16),
                    const Text(
                      'Your QR Code',
                      style: TextStyle(fontSize: 20, fontWeight: FontWeight.bold),
                    ),
                    const SizedBox(height: 16),
                    Container(
                      width: 220,
                      height: 220,
                      decoration: BoxDecoration(
                        color: Colors.white,
                        borderRadius: BorderRadius.circular(16),
                        border: Border.all(color: Colors.grey.shade300),
                      ),
                      child: ClipRRect(
                        borderRadius: BorderRadius.circular(14),
                        child: Image.file(File(state.qrPath!)),
                      ),
                    ),
                    const SizedBox(height: 16),
                    Text(
                      'Scan this QR to play the memory',
                      style: TextStyle(color: Colors.grey.shade600, fontSize: 14),
                    ),
                    const SizedBox(height: 8),
                    SelectableText(
                      state.qrPayload ?? '',
                      style: const TextStyle(fontFamily: 'monospace', fontSize: 11),
                      textAlign: TextAlign.center,
                    ),
                    const SizedBox(height: 16),
                    Row(
                      children: [
                        Expanded(
                          child: OutlinedButton.icon(
                            onPressed: () =>
                                context.read<CaptureBloc>().add(const CaptureReset()),
                            icon: const Icon(Icons.add),
                            label: const Text('Create Another'),
                          ),
                        ),
                      ],
                    ),
                  ],
                ],
              ),
            );
          },
        ),
      ),
    );
  }
}
