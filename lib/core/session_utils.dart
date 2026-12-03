import '../data/models/guidance_session.dart';

const _monthsId = [
  'Jan',
  'Feb',
  'Mar',
  'Apr',
  'Mei',
  'Jun',
  'Jul',
  'Agu',
  'Sep',
  'Okt',
  'Nov',
  'Des',
];

String formatDateId(DateTime date) {
  final month = _monthsId[date.month - 1];
  return '${date.day} $month ${date.year}';
}

String formatMMSS(int? seconds) {
  if (seconds == null || seconds < 0) return '--:--';
  final m = (seconds ~/ 60).toString().padLeft(2, '0');
  final s = (seconds % 60).toString().padLeft(2, '0');
  return '$m:$s';
}

// Shifts [MM:SS] markers inside a transcribed audio chunk by its cumulative start offset.
String applyTranscriptTimestampOffset(String transcript, int offsetSeconds) {
  if (offsetSeconds <= 0 || transcript.isEmpty) return transcript;
  final regex = RegExp(r'\[(\d{1,3}):(\d{2})\]');
  return transcript.replaceAllMapped(regex, (match) {
    final minutes = int.tryParse(match.group(1)!) ?? 0;
    final seconds = int.tryParse(match.group(2)!) ?? 0;
    final total = minutes * 60 + seconds + offsetSeconds;
    return '[${formatMMSS(total)}]';
  });
}

String formatSessionAsMarkdown(GuidanceSession session) {
  final lines = <String>[
    '# ${session.topik}',
    '- Tanggal: ${formatDateId(session.tanggal)}',
    if (session.dosen.isNotEmpty) '- Pembicara: ${session.dosen}',
    if (session.bab.isNotEmpty) '- Kategori: ${session.bab}',
    '- Status: ${session.status.label}',
  ];

  if (session.ringkasan.singkat.trim().isNotEmpty) {
    lines
      ..add('')
      ..add('## Ringkasan')
      ..add(session.ringkasan.singkat.trim());
  }

  void appendPoints(String heading, List<TimedPoint> points) {
    if (points.isEmpty) return;
    lines
      ..add('')
      ..add('## $heading');
    for (final p in points) {
      final prefix = p.waktuDetik != null ? '[${formatMMSS(p.waktuDetik)}] ' : '';
      lines.add('- $prefix${p.teks}');
    }
  }

  appendPoints('Poin Bahasan', session.ringkasan.poinBahasan);
  appendPoints('Keputusan', session.ringkasan.keputusan);
  appendPoints('Pertanyaan Terbuka', session.ringkasan.pertanyaanTerbuka);

  if (session.revisi.isNotEmpty) {
    lines
      ..add('')
      ..add('## Tindak Lanjut');
    for (final r in session.revisi) {
      final box = r.selesai ? 'x' : ' ';
      final prefix = r.waktuDetik != null ? '[${formatMMSS(r.waktuDetik)}] ' : '';
      lines.add('- [$box] $prefix${r.teks}');
    }
  }

  if (session.transkrip.trim().isNotEmpty) {
    lines
      ..add('')
      ..add('## Transkrip')
      ..add(session.transkrip.trim());
  }

  return lines.join('\n');
}

List<GuidanceSession> filterSessions(
  List<GuidanceSession> sessions, {
  String query = '',
  String dosenFilter = 'Semua',
  String babFilter = 'Semua',
}) {
  final q = query.trim().toLowerCase();
  return sessions.where((s) {
    if (dosenFilter != 'Semua' && s.dosen != dosenFilter) return false;
    if (babFilter != 'Semua' && s.bab != babFilter) return false;
    if (q.isEmpty) return true;

    final searchable = [
      s.topik,
      s.dosen,
      s.bab,
      s.ringkasan.singkat,
      ...s.ringkasan.poinBahasan.map((p) => p.teks),
      ...s.ringkasan.keputusan.map((p) => p.teks),
      ...s.ringkasan.pertanyaanTerbuka.map((p) => p.teks),
      ...s.revisi.map((r) => r.teks),
      s.transkrip,
    ].join(' ').toLowerCase();

    return searchable.contains(q);
  }).toList();
}

List<PendingRevisionEntry> collectAllRevisions(
  List<GuidanceSession> sessions, {
  bool pendingOnly = false,
}) {
  final result = <PendingRevisionEntry>[];
  for (final session in sessions) {
    for (final item in session.revisi) {
      if (pendingOnly && item.selesai) continue;
      result.add(PendingRevisionEntry(session: session, item: item));
    }
  }
  return result;
}

List<String> extractDistinctDosen(List<GuidanceSession> sessions) {
  final values = sessions
      .map((s) => s.dosen.trim())
      .where((v) => v.isNotEmpty)
      .toSet()
      .toList()
    ..sort();
  return values;
}

List<String> extractDistinctBab(List<GuidanceSession> sessions) {
  final values = sessions
      .map((s) => s.bab.trim())
      .where((v) => v.isNotEmpty)
      .toSet()
      .toList()
    ..sort();
  return values;
}
