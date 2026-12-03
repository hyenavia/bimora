import 'dart:async';
import 'dart:io';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart';
import 'package:record/record.dart';

import '../../data/local/audio_chunk.dart';
import '../../data/local/audio_chunk_db.dart';
import '../../data/models/guidance_session.dart';
import '../../data/repositories/session_repository.dart';
import 'foreground_service.dart';

enum RecordingPhase { idle, recording, paused, rotating, saving }

class RecordingState {
  const RecordingState({
    this.phase = RecordingPhase.idle,
    this.sessionId,
    this.totalSeconds = 0,
    this.chunkSeconds = 0,
    this.chunkIndex = 1,
    this.savedChunkCount = 0,
    this.amplitude = 0.0,
    this.errorMessage,
  });

  final RecordingPhase phase;
  final String? sessionId;
  final int totalSeconds;
  final int chunkSeconds;
  final int chunkIndex;
  final int savedChunkCount;
  final double amplitude;
  final String? errorMessage;

  bool get isActive =>
      phase == RecordingPhase.recording ||
      phase == RecordingPhase.paused ||
      phase == RecordingPhase.rotating;

  RecordingState copyWith({
    RecordingPhase? phase,
    String? sessionId,
    int? totalSeconds,
    int? chunkSeconds,
    int? chunkIndex,
    int? savedChunkCount,
    double? amplitude,
    String? errorMessage,
    bool clearError = false,
  }) {
    return RecordingState(
      phase: phase ?? this.phase,
      sessionId: sessionId ?? this.sessionId,
      totalSeconds: totalSeconds ?? this.totalSeconds,
      chunkSeconds: chunkSeconds ?? this.chunkSeconds,
      chunkIndex: chunkIndex ?? this.chunkIndex,
      savedChunkCount: savedChunkCount ?? this.savedChunkCount,
      amplitude: amplitude ?? this.amplitude,
      errorMessage: clearError ? null : (errorMessage ?? this.errorMessage),
    );
  }
}

class RecordingController extends Notifier<RecordingState> {
  static const int defaultChunkDurationSeconds = 600;

  AudioRecorder? _recorder;
  Timer? _tickTimer;
  Timer? _ampTimer;
  String? _currentFilePath;
  int _nextUrutan = 1;
  int _cumulativeOffsetSeconds = 0;
  bool _rotatingGuard = false;

  @override
  RecordingState build() {
    ref.onDispose(() {
      _tickTimer?.cancel();
      _ampTimer?.cancel();
      _recorder?.dispose();
    });
    return const RecordingState();
  }

  Future<bool> startRecording({required String sessionId}) async {
    if (state.isActive) return false;

    final recorder = _recorder ??= AudioRecorder();
    final hasPermission = await recorder.hasPermission();
    if (!hasPermission) {
      state = state.copyWith(
        errorMessage: 'Izin mikrofon ditolak. Aktifkan izin mikrofon di pengaturan HP.',
      );
      return false;
    }

    final existingChunks =
        await ref.read(audioChunkRepositoryProvider).getChunksForSession(sessionId);
    _nextUrutan = existingChunks.isEmpty
        ? 1
        : existingChunks.map((c) => c.urutan).reduce((a, b) => a > b ? a : b) + 1;
    _cumulativeOffsetSeconds =
        existingChunks.fold<int>(0, (sum, c) => sum + c.durasiDetik);

    try {
      await RecordingForegroundService.start(chunkIndex: _nextUrutan);
      await _openNewChunkFile(sessionId);
    } catch (e) {
      await RecordingForegroundService.stop();
      state = state.copyWith(
        phase: RecordingPhase.idle,
        errorMessage: 'Gagal memulai perekaman: $e',
      );
      return false;
    }

    state = RecordingState(
      phase: RecordingPhase.recording,
      sessionId: sessionId,
      totalSeconds: 0,
      chunkSeconds: 0,
      chunkIndex: _nextUrutan,
      savedChunkCount: existingChunks.length,
      amplitude: 0.0,
    );

    _startTimers(sessionId);
    return true;
  }

  Future<void> _openNewChunkFile(String sessionId) async {
    final docsDir = await getApplicationDocumentsDirectory();
    final sessionDir = Directory(p.join(docsDir.path, 'bimora_audio', sessionId));
    if (!await sessionDir.exists()) {
      await sessionDir.create(recursive: true);
    }

    final stamp = DateTime.now().millisecondsSinceEpoch;
    final path = p.join(sessionDir.path, 'rec_${stamp}_part$_nextUrutan.m4a');
    _currentFilePath = path;

    await _recorder!.start(
      const RecordConfig(
        encoder: AudioEncoder.aacLc,
        bitRate: 40000,
        sampleRate: 16000,
        numChannels: 1,
      ),
      path: path,
    );
  }

  void _startTimers(String sessionId) {
    _tickTimer?.cancel();
    _tickTimer = Timer.periodic(const Duration(seconds: 1), (_) async {
      if (state.phase != RecordingPhase.recording) return;
      final nextTotal = state.totalSeconds + 1;
      final nextChunkSec = state.chunkSeconds + 1;

      state = state.copyWith(
        totalSeconds: nextTotal,
        chunkSeconds: nextChunkSec,
      );

      if (nextChunkSec >= defaultChunkDurationSeconds && !_rotatingGuard) {
        await _rotateChunk(sessionId);
      }
    });

    _ampTimer?.cancel();
    _ampTimer = Timer.periodic(const Duration(milliseconds: 220), (_) async {
      if (state.phase != RecordingPhase.recording || _recorder == null) return;
      try {
        final amp = await _recorder!.getAmplitude();
        // Map dBFS (-55..0) into a normalized 0..1 level for the live meter.
        final normalized = ((amp.current + 55.0) / 55.0).clamp(0.05, 1.0);
        if (state.phase == RecordingPhase.recording) {
          state = state.copyWith(amplitude: normalized);
        }
      } catch (_) {}
    });
  }

  Future<void> _rotateChunk(String sessionId) async {
    _rotatingGuard = true;
    final prevDuration = state.chunkSeconds;
    state = state.copyWith(phase: RecordingPhase.rotating);
    try {
      await _finalizeActiveChunk(sessionId, prevDuration);
      _nextUrutan += 1;
      await _openNewChunkFile(sessionId);
      await RecordingForegroundService.update(
        chunkIndex: _nextUrutan,
        paused: false,
      );
      state = state.copyWith(
        phase: RecordingPhase.recording,
        chunkSeconds: 0,
        chunkIndex: _nextUrutan,
        savedChunkCount: state.savedChunkCount + 1,
      );
    } catch (e) {
      state = state.copyWith(
        phase: RecordingPhase.paused,
        errorMessage: 'Gagal berpindah potongan audio: $e',
      );
    } finally {
      _rotatingGuard = false;
    }
  }

  Future<void> _finalizeActiveChunk(String sessionId, int durationSeconds) async {
    final stoppedPath = await _recorder?.stop() ?? _currentFilePath;
    _currentFilePath = null;
    if (stoppedPath == null || stoppedPath.isEmpty) return;

    final file = File(stoppedPath);
    if (!await file.exists()) return;
    final sizeBytes = await file.length();
    if (sizeBytes <= 0) return;

    final dur = durationSeconds > 0 ? durationSeconds : 1;
    await ref.read(audioChunkRepositoryProvider).insertChunk(
          LocalAudioChunk(
            sessionId: sessionId,
            urutan: _nextUrutan,
            pathFile: stoppedPath,
            ukuranBytes: sizeBytes,
            durasiDetik: dur,
            offsetMulaiDetik: _cumulativeOffsetSeconds,
            updatedAt: DateTime.now(),
          ),
        );
    _cumulativeOffsetSeconds += dur;
  }

  Future<void> togglePause() async {
    if (_recorder == null) return;
    if (state.phase == RecordingPhase.recording) {
      await _recorder!.pause();
      await RecordingForegroundService.update(
        chunkIndex: state.chunkIndex,
        paused: true,
      );
      state = state.copyWith(phase: RecordingPhase.paused, amplitude: 0.0);
    } else if (state.phase == RecordingPhase.paused) {
      await _recorder!.resume();
      await RecordingForegroundService.update(
        chunkIndex: state.chunkIndex,
        paused: false,
      );
      state = state.copyWith(phase: RecordingPhase.recording);
    }
  }

  Future<bool> stopAndSave({
    required String uid,
    required GuidanceSession session,
  }) async {
    if (!state.isActive) return false;
    _tickTimer?.cancel();
    _ampTimer?.cancel();

    final lastChunkDuration = state.chunkSeconds;
    state = state.copyWith(phase: RecordingPhase.saving, clearError: true);

    try {
      await _finalizeActiveChunk(session.id, lastChunkDuration);
      final allChunks = await ref
          .read(audioChunkRepositoryProvider)
          .getChunksForSession(session.id);

      await ref.read(sessionRepositoryProvider).updateSession(
            uid,
            session.copyWith(
              audio: allChunks.map((c) => c.toAudioRef()).toList(),
            ),
          );
      await RecordingForegroundService.stop();
      state = const RecordingState();
      return true;
    } catch (e) {
      await RecordingForegroundService.stop();
      state = state.copyWith(
        phase: RecordingPhase.idle,
        errorMessage: 'Rekaman tersimpan lokal, namun gagal sinkron ke Firestore: $e',
      );
      return false;
    }
  }

  Future<void> cancelRecording() async {
    _tickTimer?.cancel();
    _ampTimer?.cancel();
    try {
      await _recorder?.cancel();
    } catch (_) {}
    _currentFilePath = null;
    await RecordingForegroundService.stop();
    state = const RecordingState();
  }
}

final recordingControllerProvider =
    NotifierProvider<RecordingController, RecordingState>(
  RecordingController.new,
);
