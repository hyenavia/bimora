import 'dart:convert';

import 'package:path/path.dart' as p;

import '../../core/session_utils.dart';
import '../../data/local/audio_chunk.dart';
import '../../data/models/guidance_session.dart';

const String transcriptionSystemPrompt = '''
Anda adalah asisten transkripsi audio.
Transkripsikan rekaman suara ini secara akurat dan apa adanya dalam Bahasa Indonesia.

Aturan:
1. Pertahankan istilah teknis, nama orang, nama produk, dan kata berbahasa Inggris atau bahasa asing sesuai aslinya.
2. Beri label pembicara di awal giliran bicara jika terdapat lebih dari satu suara yang jelas berbeda (gunakan "Pembicara 1:", "Pembicara 2:", atau nama/peran jika disebut jelas di rekaman). Jika hanya satu pembicara atau ragu, cukup tulis "Pembicara:".
3. Sertakan penanda waktu [MM:SS] di setiap pergantian pembicara atau tiap awal paragraf baru.
4. Jangan mengarang atau menebak kata yang tidak terdengar jelas; tulis [tidak jelas] pada bagian tersebut.
5. Jangan merangkum, tulis isi percakapan atau ucapan secara lengkap.
''';

String buildSummaryPrompt({
  required String transcript,
  required String topik,
  String dosen = '',
  String bab = '',
}) {
  final meta = [
    'Judul: $topik',
    if (dosen.isNotEmpty) 'Pembicara/Pihak: $dosen',
    if (bab.isNotEmpty) 'Kategori: $bab',
  ].join('\n');

  return '''
Anda adalah asisten perangkum catatan audio serbaguna (dapat digunakan untuk rapat, kuliah, diskusi, wawancara, bimbingan, atau catatan pribadi).
Berdasarkan transkrip berikut, buat rangkuman terstruktur dalam Bahasa Indonesia dalam format JSON sesuai skema yang diberikan.

Aturan ketat:
1. HANYA gunakan informasi yang benar-benar ada di transkrip. Jangan menambah saran, asumsi, atau keputusan yang tidak diucapkan.
2. Sesuaikan rangkuman secara alami dengan isi transkrip dan konteks catatan (judul, kategori, pembicara) tanpa memaksakan konteks di luar isi rekaman.
3. Jika suatu poin atau kesepakatan masih ambigu di transkrip, masukkan ke "pertanyaan_terbuka" atau beri keterangan "(perlu konfirmasi)".
4. Untuk setiap item pada poin_bahasan, keputusan, pertanyaan_terbuka, dan revisi, isi "waktu_detik" dengan bilangan bulat (detik dari awal rekaman berdasarkan penanda waktu [MM:SS] di transkrip) yang paling relevan. Isi null jika tidak dapat ditentukan.
5. Masukkan seluruh tugas, rencana aksi, permintaan perbaikan, atau tindak lanjut konkret yang perlu dikerjakan ke dalam array "revisi" sebagai kalimat tindakan singkat dan jelas.
6. Hindari tanda em dash dalam teks; gunakan koma, titik, atau tanda kurung.

Konteks catatan:
$meta

Transkrip:
$transcript
''';
}

String detectAudioMimeType(String filePath) {
  final ext = p.extension(filePath).toLowerCase();
  return switch (ext) {
    '.m4a' || '.mp4' => 'audio/mp4',
    '.aac' => 'audio/aac',
    '.mp3' => 'audio/mpeg',
    '.wav' => 'audio/wav',
    '.ogg' || '.opus' => 'audio/ogg',
    '.flac' => 'audio/flac',
    '.webm' => 'audio/webm',
    '.3gp' || '.3gpp' => 'audio/3gpp',
    _ => 'audio/mp4',
  };
}

// Merges completed chunks in order, shifting each chunk's [MM:SS] by its cumulative start offset.
String mergeChunkTranscripts(List<LocalAudioChunk> chunks) {
  final completed = chunks
      .where(
        (c) =>
            c.transcriptionStatus == ChunkTranscriptionStatus.selesai &&
            (c.transcriptText ?? '').trim().isNotEmpty,
      )
      .toList()
    ..sort((a, b) => a.urutan.compareTo(b.urutan));

  final parts = <String>[];
  for (final chunk in completed) {
    final shifted = applyTranscriptTimestampOffset(
      chunk.transcriptText!.trim(),
      chunk.offsetMulaiDetik,
    );
    if (shifted.isNotEmpty) {
      parts.add(shifted);
    }
  }
  return parts.join('\n\n');
}

class TranscriptSegment {
  const TranscriptSegment({
    required this.index,
    required this.rawLine,
    this.timestampSeconds,
    this.timestampLabel,
  });

  final int index;
  final String rawLine;
  final int? timestampSeconds;
  final String? timestampLabel;

  bool get hasUnclear => rawLine.toLowerCase().contains('[tidak jelas]');
}

List<TranscriptSegment> parseTranscriptSegments(String transcript) {
  if (transcript.trim().isEmpty) return const [];
  final lines = transcript
      .split('\n')
      .map((l) => l.trim())
      .where((l) => l.isNotEmpty)
      .toList();
  final tsRegex = RegExp(r'\[(\d{1,3}):(\d{2})\]');

  return [
    for (var i = 0; i < lines.length; i++)
      () {
        final match = tsRegex.firstMatch(lines[i]);
        int? sec;
        String? label;
        if (match != null) {
          final m = int.tryParse(match.group(1)!) ?? 0;
          final s = int.tryParse(match.group(2)!) ?? 0;
          sec = m * 60 + s;
          label = formatMMSS(sec);
        }
        return TranscriptSegment(
          index: i,
          rawLine: lines[i],
          timestampSeconds: sec,
          timestampLabel: label,
        );
      }(),
  ];
}

int countUnclearMarkers(String transcript) {
  return RegExp(r'\[tidak jelas\]', caseSensitive: false)
      .allMatches(transcript)
      .length;
}

class GeneratedSummaryResult {
  const GeneratedSummaryResult({
    required this.summary,
    required this.revisions,
  });

  final SessionSummary summary;
  final List<RevisionItem> revisions;
}

GeneratedSummaryResult parseSummaryResponseJson(String rawResponse) {
  var cleaned = rawResponse.trim();
  if (cleaned.startsWith('```')) {
    cleaned = cleaned
        .replaceFirst(RegExp(r'^```(?:json)?\s*'), '')
        .replaceFirst(RegExp(r'\s*```$'), '')
        .trim();
  }

  final decoded = jsonDecode(cleaned);
  if (decoded is! Map) {
    throw const FormatException('Respons AI tidak berbentuk objek JSON.');
  }
  final map = Map<String, dynamic>.from(decoded);

  List<TimedPoint> parsePoints(dynamic raw) {
    if (raw is! List) return const [];
    return raw
        .map((e) {
          if (e is Map) {
            return TimedPoint.fromMap(Map<String, dynamic>.from(e));
          }
          if (e is String && e.trim().isNotEmpty) {
            return TimedPoint(teks: e.trim());
          }
          return null;
        })
        .whereType<TimedPoint>()
        .where((p) => p.teks.isNotEmpty)
        .toList();
  }

  final nowMs = DateTime.now().millisecondsSinceEpoch;
  final rawRevisi = map['revisi'];
  final revisions = <RevisionItem>[];
  if (rawRevisi is List) {
    for (var i = 0; i < rawRevisi.length; i++) {
      final item = rawRevisi[i];
      if (item is Map) {
        final m = Map<String, dynamic>.from(item);
        final teks = (m['teks'] as String? ?? '').trim();
        if (teks.isEmpty) continue;
        final rawTime = m['waktu_detik'];
        revisions.add(
          RevisionItem(
            id: 'ai_rev_${nowMs}_$i',
            teks: teks,
            selesai: false,
            waktuDetik: rawTime is num ? rawTime.toInt() : null,
          ),
        );
      } else if (item is String && item.trim().isNotEmpty) {
        revisions.add(
          RevisionItem(
            id: 'ai_rev_${nowMs}_$i',
            teks: item.trim(),
            selesai: false,
          ),
        );
      }
    }
  }

  return GeneratedSummaryResult(
    summary: SessionSummary(
      singkat: (map['singkat'] as String? ?? '').trim(),
      poinBahasan: parsePoints(map['poin_bahasan']),
      keputusan: parsePoints(map['keputusan']),
      pertanyaanTerbuka: parsePoints(map['pertanyaan_terbuka']),
    ),
    revisions: revisions,
  );
}
