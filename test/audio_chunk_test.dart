import 'package:bimora/data/local/audio_chunk.dart';
import 'package:flutter_test/flutter_test.dart';

LocalAudioChunk _chunk({
  int id = 1,
  required int urutan,
  required int durasi,
  required int offset,
}) {
  return LocalAudioChunk(
    id: id,
    sessionId: 's1',
    urutan: urutan,
    pathFile: '/tmp/part$urutan.m4a',
    ukuranBytes: 3 * 1024 * 1024,
    durasiDetik: durasi,
    offsetMulaiDetik: offset,
    updatedAt: DateTime(2026, 12, 3),
  );
}

void main() {
  test('LocalAudioChunk round-trips through db map and converts to AudioRef', () {
    final original = _chunk(id: 7, urutan: 2, durasi: 600, offset: 600).copyWith(
      transcriptText: 'Contoh transkrip',
      transcriptionStatus: ChunkTranscriptionStatus.selesai,
      backupStatus: ChunkBackupStatus.tercadang,
      driveFileId: 'drv_123',
    );

    final restored = LocalAudioChunk.fromDbMap(original.toDbMap());
    expect(restored.id, 7);
    expect(restored.urutan, 2);
    expect(restored.offsetMulaiDetik, 600);
    expect(restored.transcriptText, 'Contoh transkrip');
    expect(restored.transcriptionStatus, ChunkTranscriptionStatus.selesai);
    expect(restored.isBackedUp, isTrue);

    final ref = restored.toAudioRef();
    expect(ref.urutan, 2);
    expect(ref.durasiDetik, 600);
    expect(ref.offsetMulaiDetik, 600);
    expect(ref.driveFileId, 'drv_123');
  });

  test('resolveChunkAtSessionSecond maps cumulative timestamp to exact chunk and relative second', () {
    final chunks = [
      _chunk(id: 1, urutan: 1, durasi: 600, offset: 0),
      _chunk(id: 2, urutan: 2, durasi: 600, offset: 600),
      _chunk(id: 3, urutan: 3, durasi: 300, offset: 1200),
    ];

    final first = resolveChunkAtSessionSecond(chunks, 145)!;
    expect(first.chunk.urutan, 1);
    expect(first.relativeSeconds, 145);

    final second = resolveChunkAtSessionSecond(chunks, 780)!;
    expect(second.chunk.urutan, 2);
    expect(second.relativeSeconds, 180);

    final third = resolveChunkAtSessionSecond(chunks, 1320)!;
    expect(third.chunk.urutan, 3);
    expect(third.relativeSeconds, 120);

    expect(resolveChunkAtSessionSecond(const [], 100), isNull);
  });

  test('formatBytesReadable prints human-friendly sizes', () {
    expect(formatBytesReadable(512), '512 B');
    expect(formatBytesReadable(204800), '200 KB');
    expect(formatBytesReadable(3145728), '3.0 MB');
  });
}
