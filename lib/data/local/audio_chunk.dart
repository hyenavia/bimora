import '../models/guidance_session.dart';

enum ChunkTranscriptionStatus {
  belum('belum'),
  proses('proses'),
  selesai('selesai'),
  gagal('gagal');

  const ChunkTranscriptionStatus(this.value);
  final String value;

  static ChunkTranscriptionStatus fromValue(String? raw) {
    return ChunkTranscriptionStatus.values.firstWhere(
      (e) => e.value == raw,
      orElse: () => ChunkTranscriptionStatus.belum,
    );
  }
}

enum ChunkBackupStatus {
  tersimpanLokal('tersimpan_lokal'),
  mengunggah('mengunggah'),
  tercadang('tercadang'),
  gagal('gagal');

  const ChunkBackupStatus(this.value);
  final String value;

  static ChunkBackupStatus fromValue(String? raw) {
    return ChunkBackupStatus.values.firstWhere(
      (e) => e.value == raw,
      orElse: () => ChunkBackupStatus.tersimpanLokal,
    );
  }
}

class LocalAudioChunk {
  const LocalAudioChunk({
    this.id,
    required this.sessionId,
    required this.urutan,
    required this.pathFile,
    required this.ukuranBytes,
    required this.durasiDetik,
    required this.offsetMulaiDetik,
    this.transcriptText,
    this.transcriptionStatus = ChunkTranscriptionStatus.belum,
    this.backupStatus = ChunkBackupStatus.tersimpanLokal,
    this.driveFileId,
    required this.updatedAt,
  });

  final int? id;
  final String sessionId;
  final int urutan;
  final String pathFile;
  final int ukuranBytes;
  final int durasiDetik;
  final int offsetMulaiDetik;
  final String? transcriptText;
  final ChunkTranscriptionStatus transcriptionStatus;
  final ChunkBackupStatus backupStatus;
  final String? driveFileId;
  final DateTime updatedAt;

  bool get isBackedUp =>
      backupStatus == ChunkBackupStatus.tercadang &&
      driveFileId != null &&
      driveFileId!.isNotEmpty;

  AudioRef toAudioRef() => AudioRef(
        urutan: urutan,
        durasiDetik: durasiDetik,
        offsetMulaiDetik: offsetMulaiDetik,
        driveFileId: driveFileId,
      );

  Map<String, Object?> toDbMap() => {
        if (id != null) 'id': id,
        'session_id': sessionId,
        'urutan': urutan,
        'path_file': pathFile,
        'ukuran_bytes': ukuranBytes,
        'durasi_detik': durasiDetik,
        'offset_mulai_detik': offsetMulaiDetik,
        'transcript_text': transcriptText,
        'transcription_status': transcriptionStatus.value,
        'backup_status': backupStatus.value,
        'drive_file_id': driveFileId,
        'updated_at': updatedAt.millisecondsSinceEpoch,
      };

  factory LocalAudioChunk.fromDbMap(Map<String, Object?> map) {
    return LocalAudioChunk(
      id: (map['id'] as num?)?.toInt(),
      sessionId: map['session_id'] as String? ?? '',
      urutan: (map['urutan'] as num?)?.toInt() ?? 1,
      pathFile: map['path_file'] as String? ?? '',
      ukuranBytes: (map['ukuran_bytes'] as num?)?.toInt() ?? 0,
      durasiDetik: (map['durasi_detik'] as num?)?.toInt() ?? 0,
      offsetMulaiDetik: (map['offset_mulai_detik'] as num?)?.toInt() ?? 0,
      transcriptText: map['transcript_text'] as String?,
      transcriptionStatus: ChunkTranscriptionStatus.fromValue(
        map['transcription_status'] as String?,
      ),
      backupStatus: ChunkBackupStatus.fromValue(
        map['backup_status'] as String?,
      ),
      driveFileId: map['drive_file_id'] as String?,
      updatedAt: DateTime.fromMillisecondsSinceEpoch(
        (map['updated_at'] as num?)?.toInt() ?? 0,
      ),
    );
  }

  LocalAudioChunk copyWith({
    int? id,
    String? sessionId,
    int? urutan,
    String? pathFile,
    int? ukuranBytes,
    int? durasiDetik,
    int? offsetMulaiDetik,
    String? transcriptText,
    ChunkTranscriptionStatus? transcriptionStatus,
    ChunkBackupStatus? backupStatus,
    String? driveFileId,
    DateTime? updatedAt,
  }) {
    return LocalAudioChunk(
      id: id ?? this.id,
      sessionId: sessionId ?? this.sessionId,
      urutan: urutan ?? this.urutan,
      pathFile: pathFile ?? this.pathFile,
      ukuranBytes: ukuranBytes ?? this.ukuranBytes,
      durasiDetik: durasiDetik ?? this.durasiDetik,
      offsetMulaiDetik: offsetMulaiDetik ?? this.offsetMulaiDetik,
      transcriptText: transcriptText ?? this.transcriptText,
      transcriptionStatus: transcriptionStatus ?? this.transcriptionStatus,
      backupStatus: backupStatus ?? this.backupStatus,
      driveFileId: driveFileId ?? this.driveFileId,
      updatedAt: updatedAt ?? this.updatedAt,
    );
  }
}

// Finds the audio chunk containing a cumulative session timestamp and its local seek offset.
({LocalAudioChunk chunk, int relativeSeconds})? resolveChunkAtSessionSecond(
  List<LocalAudioChunk> chunks,
  int targetSeconds,
) {
  if (chunks.isEmpty) return null;
  final sorted = List<LocalAudioChunk>.from(chunks)
    ..sort((a, b) => a.urutan.compareTo(b.urutan));

  final clampedTarget = targetSeconds < 0 ? 0 : targetSeconds;
  LocalAudioChunk selected = sorted.first;
  for (final chunk in sorted) {
    if (clampedTarget >= chunk.offsetMulaiDetik) {
      selected = chunk;
    } else {
      break;
    }
  }
  final rel = (clampedTarget - selected.offsetMulaiDetik)
      .clamp(0, selected.durasiDetik > 0 ? selected.durasiDetik : clampedTarget);
  return (chunk: selected, relativeSeconds: rel);
}

String formatBytesReadable(int bytes) {
  if (bytes < 1024) return '$bytes B';
  if (bytes < 1024 * 1024) return '${(bytes / 1024).toStringAsFixed(0)} KB';
  return '${(bytes / (1024 * 1024)).toStringAsFixed(1)} MB';
}
