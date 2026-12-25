import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:video_player/video_player.dart';

import '../../data/memory.dart';
import '../../services/audio_player_service.dart';
import '../../services/qr_scanner_service.dart';
import '../../services/video_player_service.dart';
import '../playback/bloc/playback_bloc.dart';
import 'bloc/scan_bloc.dart';

class ScanScreen extends StatefulWidget {
  const ScanScreen({super.key});

  @override
  State<ScanScreen> createState() => _ScanScreenState();
}

class _ScanScreenState extends State<ScanScreen> {
  final QrScannerService _scanner = QrScannerService();
  bool _isScanning = false;

  @override
  Widget build(BuildContext context) {
    return BlocListener<ScanBloc, ScanState>(
      listener: (context, state) {
        if (state.status == ScanStatus.notFound) {
          ScaffoldMessenger.of(context).showSnackBar(
            const SnackBar(content: Text('No memory found for this QR code.')),
          );
        } else if (state.status == ScanStatus.failure) {
          ScaffoldMessenger.of(context).showSnackBar(
            SnackBar(content: Text(state.failureMessage ?? 'Scan error')),
          );
        } else if (state.status == ScanStatus.found && state.memory != null) {
          Navigator.push(
            context,
            MaterialPageRoute(
              builder: (_) => PlaybackScreen(memory: state.memory!),
            ),
          );
        }
      },
      child: Scaffold(
        appBar: AppBar(
          title: const Text('Scan QR Code'),
          leading: IconButton(
            icon: const Icon(Icons.close),
            onPressed: () => Navigator.pop(context),
          ),
        ),
        body: Column(
          children: [
            Expanded(
              flex: 3,
              child: Container(
                color: Colors.black,
                child: Center(
                  child: Column(
                    mainAxisAlignment: MainAxisAlignment.center,
                    children: [
                      const Icon(
                        Icons.qr_code_scanner,
                        size: 80,
                        color: Colors.white30,
                      ),
                      const SizedBox(height: 24),
                      Text(
                        _isScanning ? 'Scanning...' : 'Tap "Camera" or "Library" to scan',
                        style: const TextStyle(color: Colors.white70),
                      ),
                    ],
                  ),
                ),
              ),
            ),
            Expanded(
              flex: 1,
              child: Container(
                color: Colors.black,
                child: const Center(
                  child: Text(
                    'Point camera at a QR code, or pick from library',
                    style: TextStyle(color: Colors.white70),
                  ),
                ),
              ),
            ),
          ],
        ),
        floatingActionButton: Column(
          mainAxisAlignment: MainAxisAlignment.end,
          children: [
            FloatingActionButton.extended(
              onPressed: _isScanning ? null : _scanFromCamera,
              icon: _isScanning
                  ? const SizedBox(
                      width: 20,
                      height: 20,
                      child: CircularProgressIndicator(strokeWidth: 2),
                    )
                  : const Icon(Icons.camera_alt),
              label: const Text('Camera'),
              heroTag: 'scan_camera',
              backgroundColor: Theme.of(context).colorScheme.primary,
            ),
            const SizedBox(height: 12),
            FloatingActionButton.extended(
              onPressed: _isScanning ? null : _scanFromLibrary,
              icon: const Icon(Icons.photo_library),
              label: const Text('Library'),
              heroTag: 'scan_library',
              backgroundColor: Colors.grey.shade700,
            ),
          ],
        ),
      ),
    );
  }

  Future<void> _scanFromCamera() async {
    setState(() => _isScanning = true);
    try {
      final code = await _scanner.scanFromCamera();
      if (mounted) setState(() => _isScanning = false);
      if (code != null && code.isNotEmpty && mounted) {
        context.read<ScanBloc>().add(QrScanned(code));
      }
    } catch (e) {
      if (mounted) {
        setState(() => _isScanning = false);
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('Camera scan failed: $e')),
        );
      }
    }
  }

  Future<void> _scanFromLibrary() async {
    setState(() => _isScanning = true);
    try {
      final code = await _scanner.scanFromLibrary();
      if (mounted) setState(() => _isScanning = false);
      if (code != null && code.isNotEmpty && mounted) {
        context.read<ScanBloc>().add(QrScanned(code));
      } else if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('No QR code found in the selected image.')),
        );
      }
    } catch (e) {
      if (mounted) {
        setState(() => _isScanning = false);
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('Library scan failed: $e')),
        );
      }
    }
  }
}

class QrPreviewScreen extends StatelessWidget {
  final String qrPath;
  final String qrPayload;
  const QrPreviewScreen({super.key, required this.qrPath, required this.qrPayload});

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('Your QR Code')),
      body: Column(
        children: [
          Expanded(
            child: Center(child: Image.file(File(qrPath))),
          ),
          Padding(
            padding: const EdgeInsets.all(20),
            child: Column(
              children: [
                const Text('Scan this QR to play the memory', style: TextStyle(fontSize: 16)),
                const SizedBox(height: 8),
                Container(
                  padding: const EdgeInsets.all(12),
                  decoration: BoxDecoration(
                    color: Colors.grey.shade100,
                    borderRadius: BorderRadius.circular(8),
                  ),
                  child: SelectableText(
                    qrPayload,
                    style: const TextStyle(fontFamily: 'monospace', fontSize: 12),
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class PlaybackScreen extends StatelessWidget {
  final Memory memory;
  const PlaybackScreen({super.key, required this.memory});

  @override
  Widget build(BuildContext context) {
    return BlocProvider(
      create: (context) => PlaybackBloc(
        audioPlayer: AudioPlayerService(),
        videoPlayer: VideoPlayerService(),
      )..add(PlaybackLoadMemory(memory)),
      child: PlaybackScreenView(memory: memory),
    );
  }
}

class PlaybackScreenView extends StatefulWidget {
  final Memory memory;
  const PlaybackScreenView({super.key, required this.memory});

  @override
  State<PlaybackScreenView> createState() => _PlaybackScreenViewState();
}

class _PlaybackScreenViewState extends State<PlaybackScreenView> {
  @override
  void dispose() {
    context.read<PlaybackBloc>().add(PlaybackDisposed());
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: Text('Memory ${widget.memory.id.substring(0, 8)}'),
      ),
      body: BlocBuilder<PlaybackBloc, PlaybackState>(
        builder: (context, state) {
          final memory = state.memory;
          if (memory == null) return const Center(child: Text('Loading memory...'));

          return Column(
            children: [
              Expanded(
                child: Center(
                  child: Column(
                    mainAxisAlignment: MainAxisAlignment.center,
                    children: [
                      if (state.isMemoryVideo && memory.videoFileName != null)
                        SizedBox(
                          height: 300,
                          width: double.infinity,
                          child: VideoPlayer(
                            context.read<PlaybackBloc>().videoPlayer.controller!,
                          ),
                        )
                      else
                        _photoPreview(memory),
                      const SizedBox(height: 16),
                      Text(
                        'Created: ${_formatDate(memory.createdAt)}',
                        style: TextStyle(color: Colors.grey.shade600),
                      ),
                    ],
                  ),
                ),
              ),
              const Divider(height: 1),
              Padding(
                padding: const EdgeInsets.all(20),
                child: Column(
                  children: [
                    Row(
                      mainAxisAlignment: MainAxisAlignment.center,
                      children: [
                        IconButton(
                          icon: const Icon(Icons.replay_30),
                          onPressed: state.status == PlaybackStatus.playing
                              ? () => context.read<PlaybackBloc>().videoPlayer.seek(
                                    state.position - const Duration(seconds: 3),
                                  )
                              : null,
                          iconSize: 24,
                        ),
                        IconButton(
                          icon: Icon(
                            state.status == PlaybackStatus.playing
                                ? Icons.pause
                                : Icons.play_arrow,
                          ),
                          onPressed: state.status == PlaybackStatus.playing
                              ? () => context.read<PlaybackBloc>().add(PlaybackPausePressed())
                              : () => context.read<PlaybackBloc>().add(PlaybackPlayPressed()),
                          iconSize: 40,
                          color: Theme.of(context).colorScheme.primary,
                        ),
                        IconButton(
                          icon: const Icon(Icons.forward_30),
                          onPressed: state.status == PlaybackStatus.playing
                              ? () => context.read<PlaybackBloc>().videoPlayer.seek(
                                    state.position + const Duration(seconds: 3),
                                  )
                              : null,
                          iconSize: 24,
                        ),
                      ],
                    ),
                    const SizedBox(height: 24),
                    Slider(
                      value: state.position.inMilliseconds.toDouble().clamp(
                            0,
                            state.duration.inMilliseconds.toDouble(),
                          ),
                      onChanged: (value) {
                        context.read<PlaybackBloc>().videoPlayer.seek(
                              Duration(milliseconds: value.round()),
                            );
                      },
                      min: 0,
                      max: state.duration.inMilliseconds.toDouble(),
                    ),
                    Row(
                      mainAxisAlignment: MainAxisAlignment.spaceBetween,
                      children: [
                        Text(_formatDuration(state.position)),
                        Text(_formatDuration(state.duration)),
                      ],
                    ),
                  ],
                ),
              ),
            ],
          );
        },
      ),
    );
  }

  Widget _photoPreview(Memory memory) {
    final basePath = _basePathSync();
    final photoPath = '$basePath/memories/${memory.id}/${memory.photoFileName}';
    return ClipRRect(
      borderRadius: BorderRadius.circular(16),
      child: Image.file(
        File(photoPath),
        height: 300,
        width: double.infinity,
        fit: BoxFit.cover,
        errorBuilder: (_, __, ___) => Container(
          height: 300,
          width: double.infinity,
          color: Colors.grey.shade200,
          child: const Column(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [Icon(Icons.broken_image, size: 48, color: Colors.grey)],
          ),
        ),
      ),
    );
  }

  String _basePathSync() {
    return '/data/user/0/com.soundphoto.app/app_flutter';
  }

  String _formatDate(DateTime date) {
    return '${date.year}-${date.month.toString().padLeft(2, '0')}-${date.day.toString().padLeft(2, '0')}';
  }

  String _formatDuration(Duration d) {
    final minutes = d.inMinutes;
    final seconds = d.inSeconds.remainder(60);
    return '${minutes.toString().padLeft(2, '0')}:${seconds.toString().padLeft(2, '0')}';
  }
}
