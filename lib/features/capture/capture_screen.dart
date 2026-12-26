import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:gal/gal.dart';

import '../../services/photo_service.dart';
import 'bloc/capture_bloc.dart';
import 'in_app_photo_capture_screen.dart';
import 'in_app_video_capture_screen.dart';

class CaptureScreen extends StatefulWidget {
  const CaptureScreen({super.key});

  @override
  State<CaptureScreen> createState() => _CaptureScreenState();
}

class _CaptureScreenState extends State<CaptureScreen> {
  Future<void> _saveToGallery(BuildContext context, CaptureState state) async {
    final shareCardPath = state.shareCardPath ?? state.qrPath;
    if (shareCardPath == null) return;
    try {
      await Gal.putImage(shareCardPath, album: 'SoundPhoto');
      // Save the original captured video too when available (best effort).
      final galleryVideoPath = state.videoPath;
      if (galleryVideoPath != null && File(galleryVideoPath).existsSync()) {
        await Gal.putVideo(galleryVideoPath, album: 'SoundPhoto');
      }
      if (!context.mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Saved to phone gallery (photo card + video).')),
      );
    } catch (e) {
      if (!context.mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('Could not save to gallery: $e')),
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return BlocListener<CaptureBloc, CaptureState>(
      listener: (context, state) {
        if (state.status == CaptureStatus.failure) {
          ScaffoldMessenger.of(context).showSnackBar(
            SnackBar(content: Text(state.failureMessage ?? 'Error')),
          );
        }
        if (state.status == CaptureStatus.saved) {
          ScaffoldMessenger.of(context).showSnackBar(
            const SnackBar(content: Text('Memory saved. Share card with QR is ready.')),
          );
        }
      },
      child: Scaffold(
        body: BlocBuilder<CaptureBloc, CaptureState>(
          builder: (context, state) {
            final isBusy = state.status == CaptureStatus.saving ||
                state.status == CaptureStatus.recording ||
                state.status == CaptureStatus.selectingPhoto;

            return SingleChildScrollView(
              padding: const EdgeInsets.fromLTRB(20, 24, 20, 32),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Text(
                    'Create a live memory',
                    style: Theme.of(context).textTheme.headlineMedium?.copyWith(
                          fontWeight: FontWeight.w700,
                        ),
                  ),
                  const SizedBox(height: 6),
                  Text(
                    'Capture a photo with sound or motion. We’ll embed a scannable QR into the share card.',
                    style: Theme.of(context).textTheme.bodyMedium?.copyWith(
                          color: scheme.onSurfaceVariant,
                        ),
                  ),
                  const SizedBox(height: 20),

                  // Preview card
                  Card(
                    clipBehavior: Clip.antiAlias,
                    elevation: 0,
                    color: scheme.surfaceContainerLow,
                    shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(28)),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        AspectRatio(
                          aspectRatio: 4 / 5,
                          child: Stack(
                            fit: StackFit.expand,
                            children: [
                              if (state.hasPhoto)
                                Image.file(File(state.photoPath!), fit: BoxFit.cover)
                              else
                                Container(
                                  color: scheme.surfaceContainerHighest,
                                  child: Column(
                                    mainAxisAlignment: MainAxisAlignment.center,
                                    children: [
                                      Icon(Icons.add_a_photo_outlined, size: 56, color: scheme.onSurfaceVariant),
                                      const SizedBox(height: 12),
                                      Text('No photo yet', style: TextStyle(color: scheme.onSurfaceVariant)),
                                      const SizedBox(height: 4),
                                      Text('Use Live for instant capture', style: TextStyle(color: scheme.onSurfaceVariant, fontSize: 12)),
                                    ],
                                  ),
                                ),
                              Positioned(
                                left: 12,
                                top: 12,
                                child: Wrap(
                                  spacing: 8,
                                  children: [
                                    if (state.hasVideo)
                                      _BadgeChip(icon: Icons.motion_photos_on, label: 'LIVE', color: scheme.primaryContainer, textColor: scheme.onPrimaryContainer),
                                    if (state.hasAudio && !state.hasVideo)
                                      _BadgeChip(icon: Icons.graphic_eq, label: 'AUDIO', color: scheme.secondaryContainer, textColor: scheme.onSecondaryContainer),
                                  ],
                                ),
                              ),
                              if (state.hasVideo)
                                Positioned(
                                  right: 12,
                                  bottom: 12,
                                  child: Container(
                                    padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
                                    decoration: BoxDecoration(
                                      color: Colors.black54,
                                      borderRadius: BorderRadius.circular(999),
                                    ),
                                    child: const Row(
                                      mainAxisSize: MainAxisSize.min,
                                      children: [
                                        Icon(Icons.qr_code_2, color: Colors.white, size: 16),
                                        SizedBox(width: 6),
                                        Text('QR will be embedded', style: TextStyle(color: Colors.white, fontSize: 12)),
                                      ],
                                    ),
                                  ),
                                ),
                            ],
                          ),
                        ),
                        Padding(
                          padding: const EdgeInsets.fromLTRB(16, 14, 16, 16),
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                state.hasPhoto ? 'Memory draft' : 'Start with a capture',
                                style: Theme.of(context).textTheme.titleMedium?.copyWith(fontWeight: FontWeight.w600),
                              ),
                              const SizedBox(height: 4),
                              Text(
                                _statusLine(state),
                                style: Theme.of(context).textTheme.bodySmall?.copyWith(color: scheme.onSurfaceVariant),
                              ),
                            ],
                          ),
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(height: 16),

                  // Capture actions (M3)
                  Row(
                    children: [
                      Expanded(
                        child: FilledButton.tonalIcon(
                          onPressed: isBusy
                              ? null
                              : () async {
                                  final path = await Navigator.of(context).push<String>(
                                    MaterialPageRoute(builder: (_) => const InAppPhotoCaptureScreen()),
                                  );
                                  if (path != null && path.isNotEmpty && context.mounted) {
                                    context.read<CaptureBloc>().add(PhotoPicked(path: path));
                                  }
                                },
                          icon: const Icon(Icons.camera_alt_outlined),
                          label: const Text('Photo'),
                        ),
                      ),
                      const SizedBox(width: 10),
                      Expanded(
                        child: FilledButton.tonalIcon(
                          onPressed: isBusy
                              ? null
                              : () => context.read<CaptureBloc>().add(const PickPhotoPressed(source: PhotoSource.gallery)),
                          icon: const Icon(Icons.photo_library_outlined),
                          label: const Text('Gallery'),
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 10),
                  FilledButton.icon(
                    onPressed: isBusy
                        ? null
                        : () async {
                            final result = await Navigator.of(context).push<LiveCaptureResult>(
                              MaterialPageRoute(builder: (_) => const InAppVideoCaptureScreen(maxSeconds: 3)),
                            );
                            if (result != null && context.mounted) {
                              if (result.photoPath.isNotEmpty) {
                                context.read<CaptureBloc>().add(PhotoPicked(path: result.photoPath));
                              }
                              context.read<CaptureBloc>().add(VideoPicked(path: result.videoPath));
                            }
                          },
                    icon: const Icon(Icons.motion_photos_on),
                    label: const Text('Live capture (pre-roll video + sound)'),
                    style: FilledButton.styleFrom(minimumSize: const Size.fromHeight(52)),
                  ),
                  const SizedBox(height: 8),
                  Text(
                    'Live uses the rear camera and starts recording instantly in the background so the moment before shutter is included.',
                    style: Theme.of(context).textTheme.bodySmall?.copyWith(color: scheme.onSurfaceVariant),
                    textAlign: TextAlign.center,
                  ),

                  const SizedBox(height: 16),
                  Card(
                    elevation: 0,
                    color: scheme.surfaceContainerLow,
                    shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
                    child: Padding(
                      padding: const EdgeInsets.all(14),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text('Optional audio (photo only)', style: Theme.of(context).textTheme.titleSmall),
                          const SizedBox(height: 8),
                          Row(
                            children: [
                              Expanded(
                                child: OutlinedButton.icon(
                                  onPressed: (isBusy || state.hasVideo)
                                      ? null
                                      : () => context.read<CaptureBloc>().add(const RecordingStarted()),
                                  icon: const Icon(Icons.mic_none),
                                  label: Text(state.status == CaptureStatus.recording ? 'Recording...' : 'Record 3s sound'),
                                ),
                              ),
                              if (state.hasAudio) ...[
                                const SizedBox(width: 10),
                                Icon(Icons.check_circle, color: scheme.primary, size: 20),
                                const SizedBox(width: 4),
                                Text('${state.audioDurationMs} ms', style: TextStyle(color: scheme.primary)),
                              ],
                            ],
                          ),
                          if (state.hasVideo)
                            Padding(
                              padding: const EdgeInsets.only(top: 6),
                              child: Text(
                                'Live video already includes sound.',
                                style: Theme.of(context).textTheme.bodySmall?.copyWith(color: scheme.onSurfaceVariant),
                              ),
                            ),
                        ],
                      ),
                    ),
                  ),

                  const SizedBox(height: 20),
                  FilledButton.icon(
                    onPressed: state.canSave && state.status != CaptureStatus.saving
                        ? () => context.read<CaptureBloc>().add(const SavePressed())
                        : null,
                    icon: state.status == CaptureStatus.saving
                        ? const SizedBox(width: 18, height: 18, child: CircularProgressIndicator(strokeWidth: 2))
                        : const Icon(Icons.save_outlined),
                    label: Text(state.status == CaptureStatus.saving ? 'Saving...' : 'Save memory'),
                    style: FilledButton.styleFrom(minimumSize: const Size.fromHeight(52)),
                  ),
                  if (!state.canSave) ...[
                    const SizedBox(height: 10),
                    Text(
                      !state.hasPhoto
                          ? 'Pick a photo or use Live capture to begin.'
                          : 'Add Live video or record audio to save this memory.',
                      style: Theme.of(context).textTheme.bodySmall?.copyWith(color: scheme.onSurfaceVariant),
                      textAlign: TextAlign.center,
                    ),
                  ],

                  if (state.status == CaptureStatus.saved && state.shareCardPath != null) ...[
                    const SizedBox(height: 24),
                    Text('Memory card', style: Theme.of(context).textTheme.titleLarge?.copyWith(fontWeight: FontWeight.w700)),
                    const SizedBox(height: 8),
                    Text(
                      'QR is embedded in this share card. Save it to your phone gallery and scan it later from Scan > Library.',
                      style: Theme.of(context).textTheme.bodySmall?.copyWith(color: scheme.onSurfaceVariant),
                    ),
                    const SizedBox(height: 12),
                    Card(
                      clipBehavior: Clip.antiAlias,
                      elevation: 0,
                      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(24)),
                      child: Stack(
                        children: [
                          Image.file(File(state.shareCardPath!), fit: BoxFit.cover),
                          Positioned(
                            left: 12,
                            top: 12,
                            child: _BadgeChip(
                              icon: state.hasVideo ? Icons.motion_photos_on : Icons.graphic_eq,
                              label: state.hasVideo ? 'LIVE MEMORY' : 'SOUND MEMORY',
                              color: Colors.black54,
                              textColor: Colors.white,
                            ),
                          ),
                        ],
                      ),
                    ),
                    const SizedBox(height: 12),
                    Row(
                      children: [
                        Expanded(
                          child: FilledButton.tonalIcon(
                            onPressed: () => _saveToGallery(context, state),
                            icon: const Icon(Icons.download_outlined),
                            label: const Text('Save to Phone Gallery'),
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 8),
                    Row(
                      children: [
                        Expanded(
                          child: OutlinedButton.icon(
                            onPressed: () async {
                              final qrPath = state.qrPath;
                              if (qrPath == null) return;
                              try {
                                await Gal.putImage(qrPath, album: 'SoundPhoto');
                                if (!context.mounted) return;
                                ScaffoldMessenger.of(context).showSnackBar(
                                  const SnackBar(content: Text('QR image saved to gallery.')),
                                );
                              } catch (e) {
                                if (!context.mounted) return;
                                ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text('Could not save QR: $e')));
                              }
                            },
                            icon: const Icon(Icons.qr_code_2),
                            label: const Text('Save QR only'),
                          ),
                        ),
                        const SizedBox(width: 10),
                        Expanded(
                          child: OutlinedButton.icon(
                            onPressed: () => context.read<CaptureBloc>().add(const CaptureReset()),
                            icon: const Icon(Icons.add),
                            label: const Text('Create another'),
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 8),
                    SelectableText(
                      state.qrPayload ?? '',
                      style: Theme.of(context).textTheme.bodySmall?.copyWith(fontFamily: 'monospace', color: scheme.onSurfaceVariant),
                      textAlign: TextAlign.center,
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

  String _statusLine(CaptureState state) {
    final parts = <String>[];
    if (state.hasPhoto) parts.add('Photo ready');
    if (state.hasVideo) parts.add('Live video+sound ready');
    if (state.hasAudio && !state.hasVideo) parts.add('Audio ${state.audioDurationMs} ms');
    if (state.motionPhotoDetected && !state.hasVideo) parts.add('Motion photo detected');
    if (parts.isEmpty) return 'Take a Live capture for the best result.';
    return parts.join(' • ');
  }
}

class _BadgeChip extends StatelessWidget {
  const _BadgeChip({required this.icon, required this.label, required this.color, required this.textColor});
  final IconData icon;
  final String label;
  final Color color;
  final Color textColor;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
      decoration: BoxDecoration(color: color, borderRadius: BorderRadius.circular(999)),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(icon, size: 14, color: textColor),
          const SizedBox(width: 6),
          Text(label, style: TextStyle(color: textColor, fontSize: 12, fontWeight: FontWeight.w700)),
        ],
      ),
    );
  }
}
