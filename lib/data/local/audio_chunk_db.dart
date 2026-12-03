import 'dart:async';
import 'dart:io';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:path/path.dart' as p;
import 'package:sqflite/sqflite.dart';

import 'audio_chunk.dart';

abstract class AudioChunkRepository {
  Future<LocalAudioChunk> insertChunk(LocalAudioChunk chunk);
  Future<List<LocalAudioChunk>> getChunksForSession(String sessionId);
  Stream<List<LocalAudioChunk>> watchChunksForSession(String sessionId);
  Future<List<LocalAudioChunk>> getAllUnbackedChunks();
  Future<void> updateTranscription({
    required int chunkId,
    required ChunkTranscriptionStatus status,
    String? transcriptText,
  });
  Future<void> updateBackupStatus({
    required int chunkId,
    required ChunkBackupStatus status,
    String? driveFileId,
  });
  Future<void> deleteChunk(int chunkId, {bool deleteLocalFile = false});
  Future<void> deleteChunksForSession(
    String sessionId, {
    bool deleteLocalFiles = true,
  });
  Future<void> deleteAllChunks({bool deleteLocalFiles = true});
}

class SqfliteAudioChunkRepository implements AudioChunkRepository {
  static const _dbName = 'bimora_local.db';
  static const _table = 'audio_chunks';

  Database? _db;
  final _changes = StreamController<String?>.broadcast();

  Future<Database> _open() async {
    if (_db != null) return _db!;
    final dir = await getDatabasesPath();
    final dbPath = p.join(dir, _dbName);
    _db = await openDatabase(
      dbPath,
      version: 1,
      onCreate: (db, version) async {
        await db.execute('''
          CREATE TABLE $_table (
            id INTEGER PRIMARY KEY AUTOINCREMENT,
            session_id TEXT NOT NULL,
            urutan INTEGER NOT NULL,
            path_file TEXT NOT NULL,
            ukuran_bytes INTEGER NOT NULL,
            durasi_detik INTEGER NOT NULL,
            offset_mulai_detik INTEGER NOT NULL,
            transcript_text TEXT,
            transcription_status TEXT NOT NULL,
            backup_status TEXT NOT NULL,
            drive_file_id TEXT,
            updated_at INTEGER NOT NULL
          )
        ''');
        await db.execute(
          'CREATE INDEX idx_audio_chunks_session ON $_table (session_id, urutan)',
        );
      },
    );
    return _db!;
  }

  void _notify(String? sessionId) {
    if (!_changes.isClosed) _changes.add(sessionId);
  }

  @override
  Future<LocalAudioChunk> insertChunk(LocalAudioChunk chunk) async {
    final db = await _open();
    final id = await db.insert(_table, chunk.toDbMap());
    final inserted = chunk.copyWith(id: id);
    _notify(chunk.sessionId);
    return inserted;
  }

  @override
  Future<List<LocalAudioChunk>> getChunksForSession(String sessionId) async {
    final db = await _open();
    final rows = await db.query(
      _table,
      where: 'session_id = ?',
      whereArgs: [sessionId],
      orderBy: 'urutan ASC',
    );
    return rows.map(LocalAudioChunk.fromDbMap).toList();
  }

  @override
  Stream<List<LocalAudioChunk>> watchChunksForSession(String sessionId) async* {
    yield await getChunksForSession(sessionId);
    await for (final changedSession in _changes.stream) {
      if (changedSession == null || changedSession == sessionId) {
        yield await getChunksForSession(sessionId);
      }
    }
  }

  @override
  Future<List<LocalAudioChunk>> getAllUnbackedChunks() async {
    final db = await _open();
    final rows = await db.query(
      _table,
      where: 'backup_status != ?',
      whereArgs: [ChunkBackupStatus.tercadang.value],
      orderBy: 'updated_at DESC',
    );
    return rows.map(LocalAudioChunk.fromDbMap).toList();
  }

  @override
  Future<void> updateTranscription({
    required int chunkId,
    required ChunkTranscriptionStatus status,
    String? transcriptText,
  }) async {
    final db = await _open();
    await db.update(
      _table,
      {
        'transcription_status': status.value,
        'transcript_text': transcriptText,
        'updated_at': DateTime.now().millisecondsSinceEpoch,
      },
      where: 'id = ?',
      whereArgs: [chunkId],
    );
    _notify(null);
  }

  @override
  Future<void> updateBackupStatus({
    required int chunkId,
    required ChunkBackupStatus status,
    String? driveFileId,
  }) async {
    final db = await _open();
    await db.update(
      _table,
      {
        'backup_status': status.value,
        'drive_file_id': ?driveFileId,
        'updated_at': DateTime.now().millisecondsSinceEpoch,
      },
      where: 'id = ?',
      whereArgs: [chunkId],
    );
    _notify(null);
  }

  @override
  Future<void> deleteChunk(int chunkId, {bool deleteLocalFile = false}) async {
    final db = await _open();
    if (deleteLocalFile) {
      final rows = await db.query(_table, where: 'id = ?', whereArgs: [chunkId]);
      for (final row in rows) {
        final pathFile = row['path_file'] as String?;
        if (pathFile != null && pathFile.isNotEmpty) {
          final f = File(pathFile);
          if (await f.exists()) {
            await f.delete();
          }
        }
      }
    }
    await db.delete(_table, where: 'id = ?', whereArgs: [chunkId]);
    _notify(null);
  }

  @override
  Future<void> deleteChunksForSession(
    String sessionId, {
    bool deleteLocalFiles = true,
  }) async {
    final db = await _open();
    if (deleteLocalFiles) {
      final chunks = await getChunksForSession(sessionId);
      for (final chunk in chunks) {
        final f = File(chunk.pathFile);
        if (await f.exists()) {
          await f.delete();
        }
      }
    }
    await db.delete(_table, where: 'session_id = ?', whereArgs: [sessionId]);
    _notify(sessionId);
  }

  @override
  Future<void> deleteAllChunks({bool deleteLocalFiles = true}) async {
    final db = await _open();
    if (deleteLocalFiles) {
      final rows = await db.query(_table);
      for (final row in rows) {
        final pathFile = row['path_file'] as String?;
        if (pathFile != null && pathFile.isNotEmpty) {
          final f = File(pathFile);
          if (await f.exists()) {
            await f.delete();
          }
        }
      }
    }
    await db.delete(_table);
    _notify(null);
  }
}

final audioChunkRepositoryProvider = Provider<AudioChunkRepository>(
  (ref) => SqfliteAudioChunkRepository(),
);

final sessionAudioChunksProvider =
    StreamProvider.family<List<LocalAudioChunk>, String>((ref, sessionId) {
  return ref.watch(audioChunkRepositoryProvider).watchChunksForSession(sessionId);
});
