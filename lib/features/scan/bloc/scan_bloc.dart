import 'package:bloc/bloc.dart';
import 'package:equatable/equatable.dart';

import '../../../data/memory.dart';
import '../../../data/memory_repository.dart';
import '../../../services/qr_generator_service.dart';

// ---------- Events ----------

abstract class ScanEvent extends Equatable {
  const ScanEvent();
  @override
  List<Object?> get props => [];
}

class QrScanned extends ScanEvent {
  final String payload;
  const QrScanned(this.payload);
  @override
  List<Object?> get props => [payload];
}

class ScanMemoryRequested extends ScanEvent {
  final String memoryId;
  const ScanMemoryRequested(this.memoryId);
  @override
  List<Object?> get props => [memoryId];
}

class GenerateQrRequested extends ScanEvent {
  final Memory memory;
  final String qrPayload;
  const GenerateQrRequested({required this.memory, required this.qrPayload});
  @override
  List<Object?> get props => [memory, qrPayload];
}

class QrGenerated extends ScanEvent {
  final String qrPath;
  final String qrPayload;
  const QrGenerated({required this.qrPath, required this.qrPayload});
  @override
  List<Object?> get props => [qrPath, qrPayload];
}

// ---------- State ----------

class ScanState extends Equatable {
  const ScanState({
    this.status = ScanStatus.initial,
    this.memory,
    this.qrPath,
    this.qrPayload,
    this.failureMessage,
  });

  final ScanStatus status;
  final Memory? memory;
  final String? qrPath;
  final String? qrPayload;
  final String? failureMessage;

  ScanState copyWith({
    ScanStatus? status,
    Memory? memory,
    String? qrPath,
    String? qrPayload,
    String? failureMessage,
    bool clearFailure = false,
  }) {
    return ScanState(
      status: status ?? this.status,
      memory: memory ?? this.memory,
      qrPath: qrPath ?? this.qrPath,
      qrPayload: qrPayload ?? this.qrPayload,
      failureMessage: clearFailure ? null : (failureMessage ?? this.failureMessage),
    );
  }

  @override
  List<Object?> get props => [status, memory, qrPath, qrPayload, failureMessage];
}

enum ScanStatus { initial, scanning, found, notFound, generating, failure }

// ---------- Bloc ----------

class ScanBloc extends Bloc<ScanEvent, ScanState> {
  ScanBloc({
    required this.repository,
    required this.qrGenerator,
  }) : super(const ScanState()) {
    on<QrScanned>(_onQrScanned);
    on<ScanMemoryRequested>(_onScanMemoryRequested);
    on<GenerateQrRequested>(_onGenerateQrRequested);
  }

  final MemoryRepository repository;
  final QrGeneratorService qrGenerator;

  Future<void> _onQrScanned(
    QrScanned event,
    Emitter<ScanState> emit,
  ) async {
    emit(state.copyWith(status: ScanStatus.found));
    final id = _extractId(event.payload);
    add(ScanMemoryRequested(id));
  }

  Future<void> _onScanMemoryRequested(
    ScanMemoryRequested event,
    Emitter<ScanState> emit,
  ) async {
    try {
      final memory = await repository.loadById(event.memoryId);
      if (memory == null) {
        emit(state.copyWith(status: ScanStatus.notFound));
        return;
      }
      emit(state.copyWith(
        status: ScanStatus.found,
        memory: memory,
      ));
    } catch (e) {
      emit(state.copyWith(
        status: ScanStatus.failure,
        failureMessage: 'Failed to load memory: $e',
      ));
    }
  }

  Future<void> _onGenerateQrRequested(
    GenerateQrRequested event,
    Emitter<ScanState> emit,
  ) async {
    emit(state.copyWith(status: ScanStatus.generating));
    try {
      final fileName = 'qr_${event.memory.id}.png';
      final path = await qrGenerator.generate(
        payload: event.qrPayload,
        fileName: fileName,
      );
      emit(state.copyWith(
        status: ScanStatus.found,
        qrPath: path,
        qrPayload: event.qrPayload,
      ));
    } catch (e) {
      emit(state.copyWith(
        status: ScanStatus.failure,
        failureMessage: 'Failed to generate QR: $e',
      ));
    }
  }

  String _extractId(String payload) {
    final uri = Uri.tryParse(payload);
    if (uri != null && uri.pathSegments.isNotEmpty) {
      return uri.pathSegments.last;
    }
    return payload;
  }
}
