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

class ScanReset extends ScanEvent {
  const ScanReset();
}

// ---------- State ----------

class ScanState extends Equatable {
  const ScanState({
    this.status = ScanStatus.initial,
    this.memory,
    this.qrPath,
    this.qrPayload,
    this.failureMessage,
    this.scannedPayload,
  });

  final ScanStatus status;
  final Memory? memory;
  final String? qrPath;
  final String? qrPayload;
  final String? failureMessage;
  final String? scannedPayload;

  ScanState copyWith({
    ScanStatus? status,
    Memory? memory,
    bool clearMemory = false,
    String? qrPath,
    String? qrPayload,
    String? failureMessage,
    bool clearFailure = false,
    String? scannedPayload,
    bool clearScannedPayload = false,
  }) {
    return ScanState(
      status: status ?? this.status,
      memory: clearMemory ? null : (memory ?? this.memory),
      qrPath: qrPath ?? this.qrPath,
      qrPayload: qrPayload ?? this.qrPayload,
      failureMessage: clearFailure ? null : (failureMessage ?? this.failureMessage),
      scannedPayload:
          clearScannedPayload ? null : (scannedPayload ?? this.scannedPayload),
    );
  }

  @override
  List<Object?> get props =>
      [status, memory, qrPath, qrPayload, failureMessage, scannedPayload];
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
    on<ScanReset>(_onReset);
  }

  final MemoryRepository repository;
  final QrGeneratorService qrGenerator;

  Future<void> _onQrScanned(
    QrScanned event,
    Emitter<ScanState> emit,
  ) async {
    emit(state.copyWith(
      status: ScanStatus.scanning,
      scannedPayload: event.payload,
      clearFailure: true,
      clearMemory: true,
    ));
    final id = _extractId(event.payload);
    add(ScanMemoryRequested(id));
  }

  Future<void> _onReset(
    ScanReset event,
    Emitter<ScanState> emit,
  ) async {
    emit(const ScanState());
  }

  Future<void> _onScanMemoryRequested(
    ScanMemoryRequested event,
    Emitter<ScanState> emit,
  ) async {
    try {
      final memory = await repository.loadById(event.memoryId);
      if (memory == null) {
        emit(state.copyWith(status: ScanStatus.notFound, clearMemory: true));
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
