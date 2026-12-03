import 'dart:io';

import 'package:file_picker/file_picker.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:just_audio/just_audio.dart';
import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart';

import '../../data/local/audio_chunk.dart';
import '../../data/local/audio_chunk_db.dart';
import '../../data/models/guidance_session.dart';
import '../../data/repositories/session_repository.dart';

class AudioImportFailure implements Exception {
  const AudioImportFailure(this.message);
  final String message;

  @override
  String toString() => message;
}

class AudioImportService {
  AudioImportService(this._chunkRepo, this._sessionRepo);

  static const _maxDirectImportBytes = 12 * 1024 * 1024;
  static const _splitChunkSeconds = 600;
  static const _splitterChannel = MethodChannel('id.bimora/audio_splitter');

  final AudioChunkRepository _chunkRepo;
  final SessionRepository _sessionRepo;

  Future<int> pickAndImportForSession({
    required String uid,
    required GuidanceSession session,
  }) async {
    final picked = await FilePicker.pickFile(
      dialogTitle: 'Pilih berkas rekaman audio',
      type: FileType.audio,
    );
    if (picked == null) return 0;

    final sourcePath = picked.path;
    if (sourcePath == null || sourcePath.isEmpty) {
      throw const AudioImportFailure('Jalur berkas audio tidak dapat dibaca.');
    }

    final sourceFile = File(sourcePath);
    if (!await sourceFile.exists()) {
      throw const AudioImportFailure('Berkas audio tidak ditemukan di perangkat.');
    }

    final existing = await _chunkRepo.getChunksForSession(session.id);
    var nextUrutan =
        existing.isEmpty ? 1 : existing.map((c) => c.urutan).reduce((a, b) => a > b ? a : b) + 1;
    var nextOffset = existing.fold<int>(0, (sum, c) => sum + c.durasiDetik);

    final docsDir = await getApplicationDocumentsDirectory();
    final sessionDir = Directory(p.join(docsDir.path, 'bimora_audio', session.id));
    if (!await sessionDir.exists()) {
      await sessionDir.create(recursive: true);
    }

    final sizeBytes = await sourceFile.length();
    final stamp = DateTime.now().millisecondsSinceEpoch;
    final insertedChunks = <LocalAudioChunk>[];

    if (sizeBytes <= _maxDirectImportBytes) {
      final ext = p.extension(sourcePath).isNotEmpty ? p.extension(sourcePath) : '.m4a';
      final destPath = p.join(sessionDir.path, 'import_${stamp}_part$nextUrutan$ext');
      await sourceFile.copy(destPath);
      final durationSec = await _probeDurationSeconds(destPath);
      final chunk = await _chunkRepo.insertChunk(
        LocalAudioChunk(
          sessionId: session.id,
          urutan: nextUrutan,
          pathFile: destPath,
          ukuranBytes: sizeBytes,
          durasiDetik: durationSec,
          offsetMulaiDetik: nextOffset,
          updatedAt: DateTime.now(),
        ),
      );
      insertedChunks.add(chunk);
    } else {
      final splitResults = await _splitLargeAudio(
        inputPath: sourcePath,
        outputDir: sessionDir.path,
        prefix: 'import_$stamp',
      );
      if (splitResults.isEmpty) {
        throw const AudioImportFailure(
          'Gagal memotong audio berukuran besar. Coba gunakan format M4A/MP4 atau file di bawah 12 MB.',
        );
      }
      for (final part in splitResults) {
        final chunk = await _chunkRepo.insertChunk(
          LocalAudioChunk(
            sessionId: session.id,
            urutan: nextUrutan,
            pathFile: part.path,
            ukuranBytes: part.sizeBytes,
            durasiDetik: part.durationSec,
            offsetMulaiDetik: nextOffset,
            updatedAt: DateTime.now(),
          ),
        );
        insertedChunks.add(chunk);
        nextUrutan++;
        nextOffset += part.durationSec;
      }
    }

    final allChunks = await _chunkRepo.getChunksForSession(session.id);
    await _sessionRepo.updateSession(
      uid,
      session.copyWith(
        audio: allChunks.map((c) => c.toAudioRef()).toList(),
      ),
    );
    return insertedChunks.length;
  }

  Future<int> _probeDurationSeconds(String filePath) async {
    final player = AudioPlayer();
    try {
      final duration = await player.setFilePath(filePath);
      return (duration?.inSeconds ?? 1).clamp(1, 86400);
    } catch (_) {
      return 1;
    } finally {
      await player.dispose();
    }
  }

  Future<List<({String path, int durationSec, int sizeBytes})>> _splitLargeAudio({
    required String inputPath,
    required String outputDir,
    required String prefix,
  }) async {
    try {
      final raw = await _splitterChannel.invokeListMethod<dynamic>(
        'splitAudio',
        {
          'inputPath': inputPath,
          'outputDir': outputDir,
          'chunkSeconds': _splitChunkSeconds,
          'prefix': prefix,
        },
      );
      if (raw == null) return const [];
      return raw.whereType<Map>().map((m) {
        return (
          path: m['path'] as String? ?? '',
          durationSec: (m['durationSec'] as num?)?.toInt() ?? 1,
          sizeBytes: (m['sizeBytes'] as num?)?.toInt() ?? 0,
        );
      }).where((e) => e.path.isNotEmpty).toList();
    } on PlatformException catch (e) {
      throw AudioImportFailure(
        e.message ??
            'Format audio > 12 MB tidak didukung untuk pemotongan otomatis. Gunakan M4A/AAC atau potong terlebih dahulu.',
      );
    }
  }
}

final audioImportServiceProvider = Provider<AudioImportService>(
  (ref) => AudioImportService(
    ref.watch(audioChunkRepositoryProvider),
    ref.watch(sessionRepositoryProvider),
  ),
);
