import 'package:bimora/core/session_utils.dart';
import 'package:bimora/data/models/guidance_session.dart';
import 'package:flutter_test/flutter_test.dart';

GuidanceSession _sampleSession({
  String id = 's1',
  String topik = 'Revisi Bab 3 Metodologi',
  String dosen = 'Pembimbing 1',
  String bab = 'Bab 3',
  String transkrip = 'Membahas confusion matrix untuk evaluasi.',
  List<RevisionItem> revisi = const [
    RevisionItem(id: 'r1', teks: 'Tambah diagram alur', selesai: true, waktuDetik: 120),
    RevisionItem(id: 'r2', teks: 'Tambah confusion matrix', selesai: false, waktuDetik: 520),
  ],
}) {
  final now = DateTime(2026, 12, 3);
  return GuidanceSession(
    id: id,
    tanggal: now,
    dosen: dosen,
    bab: bab,
    topik: topik,
    status: SessionStatus.selesai,
    transkrip: transkrip,
    ringkasan: const SessionSummary(
      singkat: 'Alur disetujui dengan revisi metrik.',
      poinBahasan: [TimedPoint(teks: 'Evaluasi F1-score', waktuDetik: 300)],
      keputusan: [TimedPoint(teks: 'Dataset dibatasi 2023-2025', waktuDetik: 780)],
      pertanyaanTerbuka: [TimedPoint(teks: 'Validasi pakar perlu?')],
    ),
    revisi: revisi,
    audio: const [],
    dibuat: now,
    diubah: now,
  );
}

void main() {
  test('formatDateId formats Indonesian dates cleanly', () {
    expect(formatDateId(DateTime(2026, 12, 3)), '3 Des 2026');
    expect(formatDateId(DateTime(2026, 5, 19)), '19 Mei 2026');
  });

  test('applyTranscriptTimestampOffset shifts chunk markers by cumulative offset', () {
    const raw = '[00:15] Dosen: Halo.\n[09:45] Mahasiswa: Baik Bu.';
    final shifted = applyTranscriptTimestampOffset(raw, 600);
    expect(shifted, '[10:15] Dosen: Halo.\n[19:45] Mahasiswa: Baik Bu.');
  });

  test('formatSessionAsMarkdown includes metadata, summary, and checkboxes', () {
    final md = formatSessionAsMarkdown(_sampleSession());
    expect(md, contains('# Revisi Bab 3 Metodologi'));
    expect(md, contains('- Pembicara: Pembimbing 1'));
    expect(md, contains('- Kategori: Bab 3'));
    expect(md, contains('## Tindak Lanjut'));
    expect(md, contains('- [05:00] Evaluasi F1-score'));
    expect(md, contains('- [x] [02:00] Tambah diagram alur'));
    expect(md, contains('- [ ] [08:40] Tambah confusion matrix'));
  });

  test('filterSessions supports full-text search plus dosen and bab filters', () {
    final sessions = [
      _sampleSession(id: 's1', dosen: 'Pembimbing 1', bab: 'Bab 3'),
      _sampleSession(
        id: 's2',
        topik: 'Tinjauan Pustaka',
        dosen: 'Pembimbing 2',
        bab: 'Bab 2',
        transkrip: 'Bahasan jurnal IEEE.',
        revisi: const [],
      ),
    ];

    expect(filterSessions(sessions, query: 'confusion').map((s) => s.id), ['s1']);
    expect(filterSessions(sessions, dosenFilter: 'Pembimbing 2').map((s) => s.id), ['s2']);
    expect(filterSessions(sessions, babFilter: 'Bab 3').map((s) => s.id), ['s1']);
  });

  test('collectAllRevisions filters pending items across sessions', () {
    final sessions = [
      _sampleSession(id: 's1'),
      _sampleSession(
        id: 's2',
        revisi: const [RevisionItem(id: 'r3', teks: 'Rapikan sitasi', selesai: false)],
      ),
    ];

    expect(collectAllRevisions(sessions).length, 3);
    expect(collectAllRevisions(sessions, pendingOnly: true).length, 2);
  });

  test('GuidanceSession round-trips via toFirestore and fromMap', () {
    final original = _sampleSession();
    final map = original.toFirestore();
    final restored = GuidanceSession.fromMap(original.id, map);

    expect(restored.topik, original.topik);
    expect(restored.dosen, original.dosen);
    expect(restored.bab, original.bab);
    expect(restored.status, SessionStatus.selesai);
    expect(restored.ringkasan.poinBahasan.first.waktuDetik, 300);
    expect(restored.revisi.length, 2);

    final updateMap = original.toFirestoreUpdate();
    expect(updateMap.containsKey('dibuat'), isFalse);
    expect(updateMap.containsKey('diubah'), isTrue);
  });
}
