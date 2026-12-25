import 'package:bloc/bloc.dart';
import 'package:equatable/equatable.dart';

import '../../../data/memory.dart';
import '../../../data/memory_repository.dart';

// ---------- Events ----------

abstract class GalleryEvent extends Equatable {
  const GalleryEvent();
  @override
  List<Object?> get props => [];
}

class GalleryLoaded extends GalleryEvent {}

class GalleryRefreshed extends GalleryEvent {}

class MemoryDeleted extends GalleryEvent {
  final String id;
  const MemoryDeleted(this.id);
  @override
  List<Object?> get props => [id];
}

// ---------- State ----------

class GalleryState extends Equatable {
  const GalleryState({
    this.memories = const [],
    this.status = GalleryStatus.initial,
    this.failureMessage,
  });

  final List<Memory> memories;
  final GalleryStatus status;
  final String? failureMessage;

  GalleryState copyWith({
    List<Memory>? memories,
    GalleryStatus? status,
    String? failureMessage,
    bool clearFailure = false,
  }) {
    return GalleryState(
      memories: memories ?? this.memories,
      status: status ?? this.status,
      failureMessage: clearFailure ? null : (failureMessage ?? this.failureMessage),
    );
  }

  @override
  List<Object?> get props => [memories, status, failureMessage];
}

enum GalleryStatus { initial, loading, loaded, failure }

// ---------- Bloc ----------

class GalleryBloc extends Bloc<GalleryEvent, GalleryState> {
  GalleryBloc(this.repository) : super(const GalleryState()) {
    on<GalleryLoaded>(_onLoaded);
    on<GalleryRefreshed>(_onRefreshed);
    on<MemoryDeleted>(_onDeleted);
  }

  final MemoryRepository repository;

  Future<void> _onLoaded(
    GalleryLoaded event,
    Emitter<GalleryState> emit,
  ) async {
    emit(state.copyWith(status: GalleryStatus.loading, clearFailure: true));
    try {
      final memories = await repository.loadAll();
      emit(state.copyWith(
        memories: memories,
        status: GalleryStatus.loaded,
      ));
    } catch (e) {
      emit(state.copyWith(
        status: GalleryStatus.failure,
        failureMessage: 'Failed to load memories: $e',
      ));
    }
  }

  Future<void> _onRefreshed(
    GalleryRefreshed event,
    Emitter<GalleryState> emit,
  ) async {
    try {
      final memories = await repository.loadAll();
      emit(state.copyWith(
        memories: memories,
        status: GalleryStatus.loaded,
      ));
    } catch (e) {
      emit(state.copyWith(
        status: GalleryStatus.failure,
        failureMessage: 'Failed to refresh: $e',
      ));
    }
  }

  Future<void> _onDeleted(
    MemoryDeleted event,
    Emitter<GalleryState> emit,
  ) async {
    try {
      await repository.delete(event.id);
      emit(state.copyWith(
        memories: state.memories.where((m) => m.id != event.id).toList(),
      ));
    } catch (e) {
      emit(state.copyWith(
        status: GalleryStatus.failure,
        failureMessage: 'Delete failed: $e',
      ));
    }
  }
}
