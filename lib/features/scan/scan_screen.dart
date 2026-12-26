import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:path_provider/path_provider.dart';
import 'package:video_player/video_player.dart';

import '../../data/memory.dart';
import '../../services/audio_player_service.dart';
import '../../services/qr_scanner_service.dart';
import '../../services/video_player_service.dart';
import '../playback/bloc/playback_bloc.dart';
import 'bloc/scan_bloc.dart';
import 'in_app_qr_scanner_screen.dart';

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
            SnackBar(content: Text('No memory found for this QR code. (${state.scannedPayload ?? "empty"})')),
          );
          context.read<ScanBloc>().add(const ScanReset());
        } else if (state.status == ScanStatus.failure) {
          ScaffoldMessenger.of(context).showSnackBar(
            SnackBar(content: Text(state.failureMessage ?? 'Scan error')),
          );
          context.read<ScanBloc>().add(const ScanReset());
        } else if (state.status == ScanStatus.found && state.memory != null) {
          final memory = state.memory!;
          context.read<ScanBloc>().add(const ScanReset());
          Navigator.push(
            context,
            MaterialPageRoute(
              builder: (_) => PlaybackScreen(memory: memory),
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
      final code = await Navigator.of(context).push<String>(
        MaterialPageRoute(builder: (_) => const InAppQrScannerScreen()),
      );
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
  String? _basePath;

  @override
  void initState() {
    super.initState();
    _loadBasePath();
  }

  Future<void> _loadBasePath() async {
    final dir = await getApplicationDocumentsDirectory();
    if (mounted) setState(() => _basePath = dir.path);
  }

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
          if (memory == null) {
            return const Center(child: CircularProgressIndicator());
          }
          if (state.status == PlaybackStatus.loading) {
            return const Center(child: CircularProgressIndicator());
          }
          if (state.status == PlaybackStatus.failure) {
            return Center(
              child: Padding(
                padding: const EdgeInsets.all(24),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    const Icon(Icons.error_outline, size: 48, color: Colors.red),
                    const SizedBox(height: 12),
                    Text(state.errorMessage ?? 'Unable to play this memory',
                        textAlign: TextAlign.center),
                    const SizedBox(height: 16),
                    ElevatedButton(
                      onPressed: () => context
                          .read<PlaybackBloc>()
                          .add(PlaybackLoadMemory(widget.memory)),
                      child: const Text('Retry'),
                    ),
                  ],
                ),
              ),
            );
          }

          final bloc = context.read<PlaybackBloc>();
          final maxMs = state.duration.inMilliseconds;
          final valueMs = maxMs > 0
              ? state.position.inMilliseconds.clamp(0, maxMs).toDouble()
              : 0.0;

          return Column(
            children: [
              Expanded(
                child: Center(
                  child: SingleChildScrollView(
                    padding: const EdgeInsets.all(16),
                    child: Column(
                      mainAxisAlignment: MainAxisAlignment.center,
                      children: [
                        if (state.isMemoryVideo)
                          _videoPreview(bloc)
                        else
                          _photoPreview(memory),
                        const SizedBox(height: 16),
                        Text(
                          'Created: ${_formatDate(memory.createdAt)}',
                          style: TextStyle(color: Colors.grey.shade600),
                        ),
                        if (state.isMemoryVideo && !state.hasAudio)
                          Padding(
                            padding: const EdgeInsets.only(top: 8),
                            child: Text(
                              'Live photo (video only, no audio)',
                              style: TextStyle(color: Colors.grey.shade700),
                            ),
                          ),
                      ],
                    ),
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
                          icon: const Icon(Icons.replay_10),
                          onPressed: () => _seekBy(context, state, const Duration(seconds: -10)),
                          iconSize: 28,
                        ),
                        IconButton(
                          icon: Icon(
                            state.status == PlaybackStatus.playing
                                ? Icons.pause_circle_filled
                                : Icons.play_circle_fill,
                          ),
                          onPressed: state.status == PlaybackStatus.playing
                              ? () => context.read<PlaybackBloc>().add(PlaybackPausePressed())
                              : () => context.read<PlaybackBloc>().add(PlaybackPlayPressed()),
                          iconSize: 56,
                          color: Theme.of(context).colorScheme.primary,
                        ),
                        IconButton(
                          icon: const Icon(Icons.forward_10),
                          onPressed: () => _seekBy(context, state, const Duration(seconds: 10)),
                          iconSize: 28,
                        ),
                      ],
                    ),
                    const SizedBox(height: 12),
                    Slider(
                      value: valueMs,
                      min: 0,
                      max: (maxMs > 0 ? maxMs : 1).toDouble(),
                      onChanged: maxMs > 0
                          ? (value) => _seekTo(
                                context,
                                state,
                                Duration(milliseconds: value.round()),
                              )
                          : null,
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

  Widget _videoPreview(PlaybackBloc bloc) {
    final controller = bloc.videoPlayer.controller;
    if (controller == null || !controller.value.isInitialized) {
      return Container(
        height: 300,
        width: double.infinity,
        alignment: Alignment.center,
        decoration: BoxDecoration(
          color: Colors.black12,
          borderRadius: BorderRadius.circular(16),
        ),
        child: const CircularProgressIndicator(),
      );
    }
    return ClipRRect(
      borderRadius: BorderRadius.circular(16),
      child: AspectRatio(
        aspectRatio:
            controller.value.aspectRatio == 0 ? 16 / 9 : controller.value.aspectRatio,
        child: VideoPlayer(controller),
      ),
    );
  }

  Future<void> _seekTo(
    BuildContext context,
    PlaybackState state,
    Duration position,
  ) async {
    final bloc = context.read<PlaybackBloc>();
    if (state.isVideo) {
      await bloc.videoPlayer.seek(position);
      if (state.hasAudio) {
        try {
          await bloc.audioPlayer.seek(position);
        } catch (_) {}
      }
    } else {
      await bloc.audioPlayer.seek(position);
    }
  }

  Future<void> _seekBy(
    BuildContext context,
    PlaybackState state,
    Duration delta,
  ) async {
    final target = state.position + delta;
    final clamped = target < Duration.zero
        ? Duration.zero
        : (target > state.duration ? state.duration : target);
    await _seekTo(context, state, clamped);
  }

  Widget _photoPreview(Memory memory) {
    final basePath = _basePath;
    if (basePath == null) {
      return Container(
        height: 300,
        width: double.infinity,
        alignment: Alignment.center,
        child: const CircularProgressIndicator(),
      );
    }
    final photoPath = memory.photoPath(basePath);
    final file = File(photoPath);
    return ClipRRect(
      borderRadius: BorderRadius.circular(16),
      child: file.existsSync()
          ? Image.file(
              file,
              height: 300,
              width: double.infinity,
              fit: BoxFit.cover,
              errorBuilder: (_, __, ___) => _brokenImage(),
            )
          : _brokenImage(),
    );
  }

  Widget _brokenImage() {
    return Container(
      height: 300,
      width: double.infinity,
      color: Colors.grey.shade200,
      child: const Column(
        mainAxisAlignment: MainAxisAlignment.center,
        children: [Icon(Icons.broken_image, size: 48, color: Colors.grey)],
      ),
    );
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
