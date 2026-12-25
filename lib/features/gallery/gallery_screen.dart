import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:path_provider/path_provider.dart';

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

                      return Dismissible(
                        key: ValueKey(memory.id),
                        background: Container(
                          color: Colors.red,
                          alignment: Alignment.centerRight,
                          padding: const EdgeInsets.only(right: 20),
                          child: const Icon(Icons.delete, color: Colors.white),
                        ),
                        onDismissed: (_) {
                          context.read<GalleryBloc>().add(MemoryDeleted(memory.id));
                          ScaffoldMessenger.of(context).showSnackBar(
                            SnackBar(content: Text('Deleted ${memory.id.substring(0, 8)}')),
                          );
                        },
                        child: ListTile(
                          leading: ClipRRect(
                            borderRadius: BorderRadius.circular(8),
                            child: Image.file(
                              File(photoPath),
                              width: 56,
                              height: 56,
                              fit: BoxFit.cover,
                              errorBuilder: (_, __, ___) =>
                                  const Icon(Icons.broken_image),
                            ),
                          ),
                          title: Text('Memory ${memory.id.substring(0, 8)}'),
                          subtitle: Text(
                            '${_formatDate(memory.createdAt)} • ${memory.audioDurationMs} ms audio${memory.videoFileName != null ? ' • video' : ''}',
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
                                  )..add(PlaybackLoadMemory(memory)),
                                  child: PlaybackScreenView(memory: memory),
                                ),
                              ),
                            );
                          },
                        ),
                      );
                    },
                  ),
                );
              },
            ),
    );
  }

  String _formatDate(DateTime date) {
    return '${date.year}-${date.month.toString().padLeft(2, '0')}-${date.day.toString().padLeft(2, '0')}';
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

          final basePath = _basePathSync();
          final photoPath =
              '$basePath/memories/${memory.id}/${memory.photoFileName}';

          return Column(
            children: [
              Expanded(
                child: Center(
                  child: Column(
                    mainAxisAlignment: MainAxisAlignment.center,
                    children: [
                      ClipRRect(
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
                      ),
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

  String _basePathSync() {
    // Fallback sync path; for production this should be resolved async.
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
