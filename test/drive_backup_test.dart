import 'package:bimora/data/local/audio_chunk.dart';
import 'package:bimora/data/models/guidance_session.dart';
import 'package:bimora/features/backup/drive_backup_service.dart';
import 'package:flutter_test/flutter_test.dart';

GuidanceSession _sessionWithTitle(String topik) {
  final date = DateTime(2026, 12, 4);
  return GuidanceSession(
    id: 's1',
    tanggal: date,
    dosen: '',
    bab: 'Rapat',
    topik: topik,
    status: SessionStatus.draf,
    transkrip: '',
    ringkasan: const SessionSummary(),
    revisi: const [],
    audio: const [],
    dibuat: date,
    diubah: date,
  );
}

LocalAudioChunk _chunk({int urutan = 1, String path = '/data/rec_1.m4a'}) {
  return LocalAudioChunk(
    id: 1,
    sessionId: 's1',
    urutan: urutan,
    pathFile: path,
    ukuranBytes: 3000000,
    durasiDetik: 600,
    offsetMulaiDetik: 0,
    updatedAt: DateTime(2026, 12, 4),
  );
}

void main() {
  test('buildDriveFileName sanitizes title and preserves extension', () {
    final name = buildDriveFileName(
      _sessionWithTitle('Rapat Produk: Q4 / Evaluasi!'),
      _chunk(urutan: 2, path: '/app/rec_2.m4a'),
    );
    expect(name, '2026-12-04_Rapat-Produk-Q4-Evaluasi_part2.m4a');
  });

  test('buildDriveFileName handles empty title and long title cleanly', () {
    final fallback = buildDriveFileName(
      _sessionWithTitle('   '),
      _chunk(urutan: 1, path: '/app/audio'),
    );
    expect(fallback, '2026-12-04_catatan_part1.m4a');

    final longName = buildDriveFileName(
      _sessionWithTitle('Diskusi Panjang Tentang Rencana Arsitektur Aplikasi Mobile Dan Web'),
      _chunk(urutan: 3, path: '/app/rec.mp3'),
    );
    expect(longName.endsWith('_part3.mp3'), isTrue);
    expect(longName.length, lessThanOrEqualTo(60));
  });

  test('isDriveAuthExpiredStatus identifies 401 unauthorized responses', () {
    expect(isDriveAuthExpiredStatus(401), isTrue);
    expect(isDriveAuthExpiredStatus(200), isFalse);
    expect(isDriveAuthExpiredStatus(500), isFalse);
  });
}
