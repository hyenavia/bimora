import 'dart:io';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart';

import '../../data/local/audio_chunk.dart';
import '../../data/local/audio_chunk_db.dart';
import '../../data/models/guidance_session.dart';
import '../../data/repositories/session_repository.dart';
import 'drive_backup_service.dart';

class BackupState {
  const BackupState({
    this.connectedEmail,
    this.connecting = false,
    this.backingUpAll = false,
    this.activeChunkId,
    this.completedCount = 0,
    this.totalCount = 0,
    this.errorMessage,
    this.needsReconnect = false,
  });

  final String? connectedEmail;
  final bool connecting;
  final bool backingUpAll;
  final int? activeChunkId;
  final int completedCount;
  final int totalCount;
  final String? errorMessage;
  final bool needsReconnect;

  bool get isConnected => connectedEmail != null && connectedEmail!.isNotEmpty;
  bool get isBusy => connecting || backingUpAll || activeChunkId != null;

  BackupState copyWith({
    String? connectedEmail,
    bool clearEmail = false,
    bool? connecting,
    bool? backingUpAll,
    int? activeChunkId,
    bool clearActiveChunk = false,
    int? completedCount,
    int? totalCount,
    String? errorMessage,
    bool clearError = false,
    bool? needsReconnect,
  }) {
    return BackupState(
      connectedEmail:
          clearEmail ? null : (connectedEmail ?? this.connectedEmail),
      connecting: connecting ?? this.connecting,
      backingUpAll: backingUpAll ?? this.backingUpAll,
      activeChunkId:
          clearActiveChunk ? null : (activeChunkId ?? this.activeChunkId),
      completedCount: completedCount ?? this.completedCount,
      totalCount: totalCount ?? this.totalCount,
      errorMessage: clearError ? null : (errorMessage ?? this.errorMessage),
      needsReconnect: needsReconnect ?? this.needsReconnect,
    );
  }
}

class BackupController extends Notifier<BackupState> {
  bool _restoredOnce = false;

  @override
  BackupState build() {
    if (!_restoredOnce) {
      _restoredOnce = true;
      Future.microtask(_restoreSilent);
    }
    return const BackupState();
  }

  Future<void> _restoreSilent() async {
    final email = await ref.read(driveBackupServiceProvider).tryRestoreSession();
    if (email != null && email.isNotEmpty) {
      state = state.copyWith(connectedEmail: email, needsReconnect: false);
    }
  }

  Future<bool> connectDrive() async {
    state = state.copyWith(connecting: true, clearError: true);
    try {
      final email = await ref.read(driveBackupServiceProvider).connect();
      state = state.copyWith(
        connectedEmail: email,
        connecting: false,
        needsReconnect: false,
      );
      return true;
    } on DriveBackupFailure catch (e) {
      state = state.copyWith(
        connecting: false,
        errorMessage: e.message,
        needsReconnect: e.needsReconnect,
      );
      return false;
    }
  }

  Future<void> disconnectDrive() async {
    state = state.copyWith(connecting: true, clearError: true);
    await ref.read(driveBackupServiceProvider).disconnect();
    state = const BackupState();
  }

  Future<bool> backupSingleChunk({
    required String uid,
    required GuidanceSession session,
    required LocalAudioChunk chunk,
  }) async {
    final chunkId = chunk.id;
    if (chunkId == null) return false;

    final chunkRepo = ref.read(audioChunkRepositoryProvider);
    final drive = ref.read(driveBackupServiceProvider);
    final sessionRepo = ref.read(sessionRepositoryProvider);

    state = state.copyWith(
      activeChunkId: chunkId,
      clearError: true,
      needsReconnect: false,
    );
    await chunkRepo.updateBackupStatus(
      chunkId: chunkId,
      status: ChunkBackupStatus.mengunggah,
    );

    try {
      final result = await drive.uploadChunkResumable(
        session: session,
        chunk: chunk,
      );
      await chunkRepo.updateBackupStatus(
        chunkId: chunkId,
        status: ChunkBackupStatus.tercadang,
        driveFileId: result.fileId,
      );

      final updatedChunks = await chunkRepo.getChunksForSession(session.id);
      await sessionRepo.updateSession(
        uid,
        session.copyWith(
          audio: updatedChunks.map((c) => c.toAudioRef()).toList(),
        ),
      );

      state = state.copyWith(
        connectedEmail: drive.connectedEmail ?? state.connectedEmail,
        clearActiveChunk: true,
        needsReconnect: false,
      );
      return true;
    } on DriveBackupFailure catch (e) {
      await chunkRepo.updateBackupStatus(
        chunkId: chunkId,
        status: ChunkBackupStatus.gagal,
      );
      state = state.copyWith(
        clearActiveChunk: true,
        errorMessage: e.message,
        needsReconnect: e.needsReconnect,
      );
      return false;
    } catch (e) {
      await chunkRepo.updateBackupStatus(
        chunkId: chunkId,
        status: ChunkBackupStatus.gagal,
      );
      state = state.copyWith(
        clearActiveChunk: true,
        errorMessage: 'Gagal mencadangkan potongan: $e',
      );
      return false;
    }
  }

  Future<({int succeeded, int failed})> backupAllPending({
    required String uid,
    required List<GuidanceSession> sessions,
  }) async {
    final chunkRepo = ref.read(audioChunkRepositoryProvider);
    final unbacked = await chunkRepo.getAllUnbackedChunks();
    if (unbacked.isEmpty) return (succeeded: 0, failed: 0);

    final sessionById = {for (final s in sessions) s.id: s};
    final validChunks =
        unbacked.where((c) => sessionById.containsKey(c.sessionId)).toList();
    if (validChunks.isEmpty) return (succeeded: 0, failed: 0);

    state = state.copyWith(
      backingUpAll: true,
      completedCount: 0,
      totalCount: validChunks.length,
      clearError: true,
      needsReconnect: false,
    );

    var succeeded = 0;
    var failed = 0;
    for (final chunk in validChunks) {
      final session = sessionById[chunk.sessionId]!;
      final ok = await backupSingleChunk(
        uid: uid,
        session: session,
        chunk: chunk,
      );
      if (ok) {
        succeeded++;
      } else {
        failed++;
        if (state.needsReconnect) break;
      }
      state = state.copyWith(completedCount: succeeded + failed);
    }

    state = state.copyWith(backingUpAll: false, clearActiveChunk: true);
    return (succeeded: succeeded, failed: failed);
  }

  // Only removes local audio file after Drive backup verification succeeded.
  Future<int> deleteLocalFileIfBackedUp(LocalAudioChunk chunk) async {
    if (!chunk.isBackedUp) {
      throw const DriveBackupFailure(
        'Salinan lokal hanya boleh dihapus setelah audio tercadang di Google Drive.',
      );
    }
    final file = File(chunk.pathFile);
    if (!await file.exists()) return 0;
    final size = await file.length();
    await file.delete();
    return size;
  }

  Future<({int filesDeleted, int bytesFreed})> cleanupAllBackedUpLocalFiles(
    List<GuidanceSession> sessions,
  ) async {
    final chunkRepo = ref.read(audioChunkRepositoryProvider);
    var filesDeleted = 0;
    var bytesFreed = 0;

    for (final session in sessions) {
      final chunks = await chunkRepo.getChunksForSession(session.id);
      for (final chunk in chunks) {
        if (!chunk.isBackedUp) continue;
        final file = File(chunk.pathFile);
        if (await file.exists()) {
          final size = await file.length();
          await file.delete();
          filesDeleted++;
          bytesFreed += size;
        }
      }
    }
    return (filesDeleted: filesDeleted, bytesFreed: bytesFreed);
  }

  // Ensures a backed-up chunk is present locally for playback (restores from Drive if cleaned up).
  Future<LocalAudioChunk> ensurePlayableLocalChunk(LocalAudioChunk chunk) async {
    final localFile = File(chunk.pathFile);
    if (await localFile.exists()) return chunk;
    if (!chunk.isBackedUp) {
      throw const DriveBackupFailure(
        'Berkas audio lokal sudah tidak ada dan belum dicadangkan ke Google Drive.',
      );
    }

    final targetPath = chunk.pathFile.isNotEmpty
        ? chunk.pathFile
        : p.join(
            (await getTemporaryDirectory()).path,
            'bimora_drive_${chunk.sessionId}_part${chunk.urutan}.m4a',
          );

    await ref.read(driveBackupServiceProvider).downloadFile(
          driveFileId: chunk.driveFileId!,
          targetPath: targetPath,
        );
    return chunk.copyWith(pathFile: targetPath);
  }
}

final backupControllerProvider =
    NotifierProvider<BackupController, BackupState>(BackupController.new);
