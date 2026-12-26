import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:path_provider/path_provider.dart';
import 'package:video_player/video_player.dart';

import '../../data/memory.dart';
import '../../services/audio_player_service.dart';
import '../../services/video_player_service.dart';
import '../playback/bloc/playback_bloc.dart';
import 'bloc/gallery_bloc.dart';

class GalleryScreen extends StatefulWidget {
  const GalleryScreen({super.key});

  @override
  State<GalleryScreen> createState() => _GalleryScreenState();
}

class _GalleryScreenState extends State<GalleryScreen> {
  String? _basePath;

  @override
  void initState() {
    super.initState();
    _initPath();
    context.read<GalleryBloc>().add(GalleryLoaded());
  }

  Future<void> _initPath() async {
    final dir = await getApplicationDocumentsDirectory();
    if (mounted) {
      setState(() => _basePath = dir.path);
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: const Text('Gallery'),
        actions: [
          IconButton(
            icon: const Icon(Icons.refresh),
            onPressed: () => context.read<GalleryBloc>().add(GalleryRefreshed()),
          ),
        ],
      ),
      body: _basePath == null
          ? const Center(child: CircularProgressIndicator())
          : BlocBuilder<GalleryBloc, GalleryState>(
              builder: (context, state) {
                if (state.status == GalleryStatus.loading) {
                  return const Center(child: CircularProgressIndicator());
                }
                if (state.status == GalleryStatus.failure) {
                  return Center(
                    child: Column(
                      mainAxisAlignment: MainAxisAlignment.center,
                      children: [
                        Text(state.failureMessage ?? 'Failed to load gallery'),
                        const SizedBox(height: 16),
                        ElevatedButton(
                          onPressed: () =>
                              context.read<GalleryBloc>().add(GalleryRefreshed()),
                          child: const Text('Retry'),
                        ),
                      ],
                    ),
                  );
                }
                if (state.memories.isEmpty) {
                  return const Center(
                    child: Column(
                      mainAxisAlignment: MainAxisAlignment.center,
                      children: [
                        Icon(Icons.photo_library_outlined, size: 64, color: Colors.grey),
                        SizedBox(height: 16),
                        Text('No memories yet', style: TextStyle(fontSize: 18)),
                        Text('Create one from the Create tab.',
                            style: TextStyle(color: Colors.grey)),
                      ],
                    ),
                  );
                }

                return RefreshIndicator(
                  onRefresh: () async {
                    context.read<GalleryBloc>().add(GalleryRefreshed());
                  },
                  child: ListView.builder(
                    itemCount: state.memories.length,
                    itemBuilder: (context, index) {
                      final memory = state.memories[index];
                      final photoPath =
                          '$_basePath/memories/${memory.id}/${memory.photoFileName}';

                      return GalleryMemoryTile(
                        memory: memory,
                        photoPath: photoPath,
                        basePath: _basePath!,
                      );
                    },
                  ),
                );
              },
            ),
    );
  }
}

/// A single gallery item with press-and-hold to animate (play video).
class GalleryMemoryTile extends StatefulWidget {
  final Memory memory;
  final String photoPath;
  final String basePath;

  const GalleryMemoryTile({
    super.key,
    required this.memory,
    required this.photoPath,
    required this.basePath,
  });

  @override
  State<GalleryMemoryTile> createState() => _GalleryMemoryTileState();
}

class _GalleryMemoryTileState extends State<GalleryMemoryTile> {
  bool _isAnimating = false;
  late final VideoPlayerService _videoPlayer;
  late final AudioPlayerService _audioPlayer;

  bool get hasMotion => widget.memory.videoFileName != null &&
      widget.memory.videoFileName!.isNotEmpty;

  @override
  void initState() {
    super.initState();
    _videoPlayer = VideoPlayerService();
    _audioPlayer = AudioPlayerService();
  }

  @override
  void dispose() {
    _videoPlayer.dispose();
    _audioPlayer.dispose();
    super.dispose();
  }

  void _onLongPressStart(LongPressStartDetails details) {
    if (!hasMotion) return;
    setState(() => _isAnimating = true);
    _playMotion();
  }

  void _onLongPressEnd(LongPressEndDetails details) {
    setState(() => _isAnimating = false);
    _stopMotion();
  }

  void _onLongPressCancel() {
    setState(() => _isAnimating = false);
    _stopMotion();
  }

  Future<void> _playMotion() async {
    final videoPath = widget.memory.videoPath(widget.basePath);
    if (videoPath == null) return;
    try {
      await _videoPlayer.load(videoPath);
      final audioPath = widget.memory.audioPath(widget.basePath);
      if (audioPath != null && File(audioPath).existsSync()) {
        try {
          await _audioPlayer.load(audioPath);
        } catch (_) {}
      }
      await _videoPlayer.play();
      if (audioPath != null && File(audioPath).existsSync()) {
        try {
          await _audioPlayer.play();
        } catch (_) {}
      }
    } catch (_) {
      // ignore playback errors in tile preview
    }
  }

  Future<void> _stopMotion() async {
    await _videoPlayer.stop();
    await _audioPlayer.stop();
  }

  @override
  Widget build(BuildContext context) {
    return Dismissible(
      key: ValueKey(widget.memory.id),
      background: Container(
        color: Colors.red,
        alignment: Alignment.centerRight,
        padding: const EdgeInsets.only(right: 20),
        child: const Icon(Icons.delete, color: Colors.white),
      ),
      onDismissed: (_) {
        context.read<GalleryBloc>().add(MemoryDeleted(widget.memory.id));
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('Deleted ${widget.memory.id.substring(0, 8)}')),
        );
      },
      child: GestureDetector(
        onLongPressStart: _onLongPressStart,
        onLongPressEnd: _onLongPressEnd,
        onLongPressCancel: _onLongPressCancel,
        child: ListTile(
          leading: Stack(
            children: [
              ClipRRect(
                borderRadius: BorderRadius.circular(8),
                child: Image.file(
                  File(widget.photoPath),
                  width: 56,
                  height: 56,
                  fit: BoxFit.cover,
                  errorBuilder: (_, __, ___) => const Icon(Icons.broken_image),
                ),
              ),
              if (hasMotion)
                Positioned(
                  bottom: 2,
                  right: 2,
                  child: Container(
                    padding: const EdgeInsets.all(4),
                    decoration: BoxDecoration(
                      color: Colors.black.withOpacity(0.6),
                      borderRadius: BorderRadius.circular(4),
                    ),
                    child: const Icon(
                      Icons.play_circle_fill,
                      color: Colors.amber,
                      size: 16,
                    ),
                  ),
                ),
              if (_isAnimating)
                Container(
                  width: 56,
                  height: 56,
                  decoration: BoxDecoration(
                    color: Colors.black.withOpacity(0.4),
                    borderRadius: BorderRadius.circular(8),
                  ),
                  child: const Center(
                    child: Icon(Icons.play_arrow, color: Colors.white, size: 24),
                  ),
                ),
            ],
          ),
          title: Text('Memory ${widget.memory.id.substring(0, 8)}'),
          subtitle: Text(
            '${_formatDate(widget.memory.createdAt)} • ${widget.memory.audioDurationMs} ms audio${hasMotion ? ' • 📹 live' : ''}',
          ),
          trailing: const Icon(Icons.chevron_right),
          onTap: () {
            Navigator.push(
              context,
              MaterialPageRoute(
                builder: (_) => BlocProvider(
                  create: (_) => PlaybackBloc(
                    audioPlayer: AudioPlayerService(),
                    videoPlayer: VideoPlayerService(),
                  )..add(PlaybackLoadMemory(widget.memory)),
                  child: PlaybackScreenView(memory: widget.memory, basePath: widget.basePath),
                ),
              ),
            );
          },
        ),
      ),
    );
  }

  String _formatDate(DateTime date) {
    return '${date.year}-${date.month.toString().padLeft(2, '0')}-${date.day.toString().padLeft(2, '0')}';
  }
}

class PlaybackScreenView extends StatefulWidget {
  final Memory memory;
  final String basePath;
  const PlaybackScreenView({super.key, required this.memory, required this.basePath});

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
          if (memory == null) return const Center(child: CircularProgressIndicator());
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
    final photoPath = '${widget.basePath}/memories/${memory.id}/${memory.photoFileName}';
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
