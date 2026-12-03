import 'package:bimora/data/local/audio_chunk.dart';
import 'package:bimora/features/transcription/ai_prompts.dart';
import 'package:bimora/features/transcription/gemini_ai_service.dart';
import 'package:firebase_ai/firebase_ai.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test('detectAudioMimeType maps common mobile audio extensions', () {
    expect(detectAudioMimeType('/data/rec_1.m4a'), 'audio/mp4');
    expect(detectAudioMimeType('/data/rec_1.mp3'), 'audio/mpeg');
    expect(detectAudioMimeType('/data/rec_1.wav'), 'audio/wav');
    expect(detectAudioMimeType('/data/rec_1.aac'), 'audio/aac');
    expect(detectAudioMimeType('/data/rec_1.ogg'), 'audio/ogg');
  });

  test('mergeChunkTranscripts orders chunks and shifts timestamps by cumulative offset', () {
    final now = DateTime(2026, 12, 3);
    final chunks = [
      LocalAudioChunk(
        id: 2,
        sessionId: 's1',
        urutan: 2,
        pathFile: '/tmp/p2.m4a',
        ukuranBytes: 3000,
        durasiDetik: 420,
        offsetMulaiDetik: 600,
        transcriptText: '[01:15] Dosen: Batasi dataset 2023-2025.',
        transcriptionStatus: ChunkTranscriptionStatus.selesai,
        updatedAt: now,
      ),
      LocalAudioChunk(
        id: 1,
        sessionId: 's1',
        urutan: 1,
        pathFile: '/tmp/p1.m4a',
        ukuranBytes: 3000,
        durasiDetik: 600,
        offsetMulaiDetik: 0,
        transcriptText: '[00:30] Mahasiswa: Ini progres Bab 3.',
        transcriptionStatus: ChunkTranscriptionStatus.selesai,
        updatedAt: now,
      ),
      LocalAudioChunk(
        id: 3,
        sessionId: 's1',
        urutan: 3,
        pathFile: '/tmp/p3.m4a',
        ukuranBytes: 3000,
        durasiDetik: 100,
        offsetMulaiDetik: 1020,
        transcriptionStatus: ChunkTranscriptionStatus.gagal,
        updatedAt: now,
      ),
    ];

    final merged = mergeChunkTranscripts(chunks);
    expect(
      merged,
      '[00:30] Mahasiswa: Ini progres Bab 3.\n\n[11:15] Dosen: Batasi dataset 2023-2025.',
    );
  });

  test('parseTranscriptSegments extracts timestamps and counts unclear markers', () {
    const text = '''
[00:12] Dosen: Tambahkan [tidak jelas] di Bab 3.
[02:40] Mahasiswa: Baik Bu, akan saya revisi.
[05:00] Dosen: Pastikan [TIDAK JELAS] juga dicek.
''';
    final segments = parseTranscriptSegments(text);
    expect(segments.length, 3);
    expect(segments[0].timestampSeconds, 12);
    expect(segments[0].hasUnclear, isTrue);
    expect(segments[1].timestampSeconds, 160);
    expect(segments[1].hasUnclear, isFalse);
    expect(countUnclearMarkers(text), 2);
  });

  test('parseSummaryResponseJson handles structured JSON and markdown code fences', () {
    const raw = '''
```json
{
  "singkat": "Dosen meminta revisi metrik evaluasi Bab 3.",
  "poin_bahasan": [
    { "teks": "Diskusi macro F1-score", "waktu_detik": 240 }
  ],
  "keputusan": [
    { "teks": "Dataset dibatasi 2023-2025", "waktu_detik": 780 }
  ],
  "pertanyaan_terbuka": [
    { "teks": "Apakah perlu validasi pakar?", "waktu_detik": null }
  ],
  "revisi": [
    { "teks": "Tambahkan confusion matrix di Subbab 3.4", "waktu_detik": 520 }
  ]
}
```
''';

    final result = parseSummaryResponseJson(raw);
    expect(result.summary.singkat, 'Dosen meminta revisi metrik evaluasi Bab 3.');
    expect(result.summary.poinBahasan.single.waktuDetik, 240);
    expect(result.summary.keputusan.single.teks, 'Dataset dibatasi 2023-2025');
    expect(result.summary.pertanyaanTerbuka.single.waktuDetik, isNull);
    expect(result.revisions.single.teks, 'Tambahkan confusion matrix di Subbab 3.4');
    expect(result.revisions.single.waktuDetik, 520);
    expect(result.revisions.single.selesai, isFalse);
  });

  test('selectThinkingLevelForModel picks minimal only for flash-lite transcription', () {
    expect(
      selectThinkingLevelForModel('gemini-3.5-flash-lite', isTranscription: true),
      ThinkingLevel.minimal,
    );
    expect(
      selectThinkingLevelForModel('gemini-3.8-flash', isTranscription: true),
      ThinkingLevel.low,
    );
    expect(
      selectThinkingLevelForModel('gemini-4-hydrogen', isTranscription: true),
      ThinkingLevel.low,
    );
    expect(
      selectThinkingLevelForModel('gemini-3.5-flash-lite', isTranscription: false),
      ThinkingLevel.low,
    );
  });

  test('isTransientAiError detects 503 overload and deadline errors', () {
    expect(isTransientAiError(Exception('Server Error [503]: UNAVAILABLE')), isTrue);
    expect(isTransientAiError(Exception('Gemini Developer API is overloaded')), isTrue);
    expect(isTransientAiError(Exception('Invalid API key')), isFalse);
  });
}
