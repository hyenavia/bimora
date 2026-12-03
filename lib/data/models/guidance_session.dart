import 'package:cloud_firestore/cloud_firestore.dart';

enum SessionStatus {
  draf('draf', 'Draf'),
  ditranskripsi('ditranskripsi', 'Ditranskripsi'),
  dikoreksi('dikoreksi', 'Dikoreksi'),
  selesai('selesai', 'Selesai');

  const SessionStatus(this.value, this.label);

  final String value;
  final String label;

  static SessionStatus fromValue(String? raw) {
    return SessionStatus.values.firstWhere(
      (s) => s.value == raw,
      orElse: () => SessionStatus.draf,
    );
  }
}

class TimedPoint {
  const TimedPoint({required this.teks, this.waktuDetik});

  final String teks;
  final int? waktuDetik;

  factory TimedPoint.fromMap(Map<String, dynamic> map) {
    final rawTime = map['waktu_detik'];
    return TimedPoint(
      teks: (map['teks'] as String? ?? '').trim(),
      waktuDetik: rawTime is num ? rawTime.toInt() : null,
    );
  }

  Map<String, dynamic> toMap() => {
        'teks': teks,
        'waktu_detik': waktuDetik,
      };
}

class RevisionItem {
  const RevisionItem({
    required this.id,
    required this.teks,
    this.selesai = false,
    this.waktuDetik,
  });

  final String id;
  final String teks;
  final bool selesai;
  final int? waktuDetik;

  factory RevisionItem.fromMap(Map<String, dynamic> map, {int fallbackIndex = 0}) {
    final rawTime = map['waktu_detik'];
    return RevisionItem(
      id: (map['id'] as String?)?.isNotEmpty == true
          ? map['id'] as String
          : 'rev_$fallbackIndex',
      teks: (map['teks'] as String? ?? '').trim(),
      selesai: map['selesai'] as bool? ?? false,
      waktuDetik: rawTime is num ? rawTime.toInt() : null,
    );
  }

  Map<String, dynamic> toMap() => {
        'id': id,
        'teks': teks,
        'selesai': selesai,
        'waktu_detik': waktuDetik,
      };

  RevisionItem copyWith({
    String? id,
    String? teks,
    bool? selesai,
    int? waktuDetik,
  }) {
    return RevisionItem(
      id: id ?? this.id,
      teks: teks ?? this.teks,
      selesai: selesai ?? this.selesai,
      waktuDetik: waktuDetik ?? this.waktuDetik,
    );
  }
}

class AudioRef {
  const AudioRef({
    required this.urutan,
    required this.durasiDetik,
    required this.offsetMulaiDetik,
    this.driveFileId,
  });

  final int urutan;
  final int durasiDetik;
  final int offsetMulaiDetik;
  final String? driveFileId;

  bool get isBackedUp => driveFileId != null && driveFileId!.isNotEmpty;

  factory AudioRef.fromMap(Map<String, dynamic> map) {
    return AudioRef(
      urutan: (map['urutan'] as num?)?.toInt() ?? 1,
      durasiDetik: (map['durasi_detik'] as num?)?.toInt() ?? 0,
      offsetMulaiDetik: (map['offset_mulai_detik'] as num?)?.toInt() ?? 0,
      driveFileId: map['drive_file_id'] as String?,
    );
  }

  Map<String, dynamic> toMap() => {
        'urutan': urutan,
        'durasi_detik': durasiDetik,
        'offset_mulai_detik': offsetMulaiDetik,
        'drive_file_id': driveFileId,
      };
}

class SessionSummary {
  const SessionSummary({
    this.singkat = '',
    this.poinBahasan = const [],
    this.keputusan = const [],
    this.pertanyaanTerbuka = const [],
  });

  final String singkat;
  final List<TimedPoint> poinBahasan;
  final List<TimedPoint> keputusan;
  final List<TimedPoint> pertanyaanTerbuka;

  bool get isEmpty =>
      singkat.trim().isEmpty &&
      poinBahasan.isEmpty &&
      keputusan.isEmpty &&
      pertanyaanTerbuka.isEmpty;

  factory SessionSummary.fromMap(Map<String, dynamic>? map) {
    if (map == null) return const SessionSummary();
    return SessionSummary(
      singkat: map['singkat'] as String? ?? '',
      poinBahasan: _parsePoints(map['poin_bahasan']),
      keputusan: _parsePoints(map['keputusan']),
      pertanyaanTerbuka: _parsePoints(map['pertanyaan_terbuka']),
    );
  }

  static List<TimedPoint> _parsePoints(dynamic raw) {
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

  Map<String, dynamic> toMap() => {
        'singkat': singkat,
        'poin_bahasan': poinBahasan.map((p) => p.toMap()).toList(),
        'keputusan': keputusan.map((p) => p.toMap()).toList(),
        'pertanyaan_terbuka': pertanyaanTerbuka.map((p) => p.toMap()).toList(),
      };
}

class GuidanceSession {
  const GuidanceSession({
    required this.id,
    required this.tanggal,
    required this.dosen,
    required this.bab,
    required this.topik,
    required this.status,
    required this.transkrip,
    required this.ringkasan,
    required this.revisi,
    required this.audio,
    required this.dibuat,
    required this.diubah,
  });

  final String id;
  final DateTime tanggal;
  final String dosen;
  final String bab;
  final String topik;
  final SessionStatus status;
  final String transkrip;
  final SessionSummary ringkasan;
  final List<RevisionItem> revisi;
  final List<AudioRef> audio;
  final DateTime dibuat;
  final DateTime diubah;

  int get pendingRevisionCount => revisi.where((r) => !r.selesai).length;
  int get completedRevisionCount => revisi.where((r) => r.selesai).length;
  bool get hasUnbackedAudio => audio.any((a) => !a.isBackedUp);

  factory GuidanceSession.fromFirestore(
    DocumentSnapshot<Map<String, dynamic>> doc,
  ) {
    final data = doc.data() ?? const <String, dynamic>{};
    return GuidanceSession.fromMap(doc.id, data);
  }

  factory GuidanceSession.fromMap(String id, Map<String, dynamic> data) {
    final rawRevisi = data['revisi'];
    final parsedRevisi = <RevisionItem>[];
    if (rawRevisi is List) {
      for (var i = 0; i < rawRevisi.length; i++) {
        final item = rawRevisi[i];
        if (item is Map) {
          final rev = RevisionItem.fromMap(
            Map<String, dynamic>.from(item),
            fallbackIndex: i,
          );
          if (rev.teks.isNotEmpty) parsedRevisi.add(rev);
        }
      }
    }

    final rawAudio = data['audio'];
    final parsedAudio = <AudioRef>[];
    if (rawAudio is List) {
      for (final item in rawAudio) {
        if (item is Map) {
          parsedAudio.add(AudioRef.fromMap(Map<String, dynamic>.from(item)));
        }
      }
    }

    final rawSummary = data['ringkasan'];
    return GuidanceSession(
      id: id,
      tanggal: _parseDate(data['tanggal']),
      dosen: (data['dosen'] as String? ?? '').trim(),
      bab: (data['bab'] as String? ?? '').trim(),
      topik: (data['topik'] as String? ?? '').trim(),
      status: SessionStatus.fromValue(data['status'] as String?),
      transkrip: data['transkrip'] as String? ?? '',
      ringkasan: rawSummary is Map
          ? SessionSummary.fromMap(Map<String, dynamic>.from(rawSummary))
          : const SessionSummary(),
      revisi: parsedRevisi,
      audio: parsedAudio,
      dibuat: _parseDate(data['dibuat']),
      diubah: _parseDate(data['diubah']),
    );
  }

  static DateTime _parseDate(dynamic raw) {
    if (raw is Timestamp) return raw.toDate();
    if (raw is DateTime) return raw;
    if (raw is String) return DateTime.tryParse(raw) ?? DateTime.now();
    return DateTime.now();
  }

  Map<String, dynamic> toFirestore() => {
        'tanggal': Timestamp.fromDate(tanggal),
        'dosen': dosen,
        'bab': bab,
        'topik': topik,
        'status': status.value,
        'transkrip': transkrip,
        'ringkasan': ringkasan.toMap(),
        'revisi': revisi.map((r) => r.toMap()).toList(),
        'audio': audio.map((a) => a.toMap()).toList(),
        'dibuat': Timestamp.fromDate(dibuat),
        'diubah': Timestamp.fromDate(diubah),
      };

  // Omits immutable `dibuat` so Firestore rules never fail on timestamp drift during updates.
  Map<String, dynamic> toFirestoreUpdate() => toFirestore()..remove('dibuat');

  GuidanceSession copyWith({
    String? id,
    DateTime? tanggal,
    String? dosen,
    String? bab,
    String? topik,
    SessionStatus? status,
    String? transkrip,
    SessionSummary? ringkasan,
    List<RevisionItem>? revisi,
    List<AudioRef>? audio,
    DateTime? dibuat,
    DateTime? diubah,
  }) {
    return GuidanceSession(
      id: id ?? this.id,
      tanggal: tanggal ?? this.tanggal,
      dosen: dosen ?? this.dosen,
      bab: bab ?? this.bab,
      topik: topik ?? this.topik,
      status: status ?? this.status,
      transkrip: transkrip ?? this.transkrip,
      ringkasan: ringkasan ?? this.ringkasan,
      revisi: revisi ?? this.revisi,
      audio: audio ?? this.audio,
      dibuat: dibuat ?? this.dibuat,
      diubah: diubah ?? this.diubah,
    );
  }
}

class PendingRevisionEntry {
  const PendingRevisionEntry({
    required this.session,
    required this.item,
  });

  final GuidanceSession session;
  final RevisionItem item;
}
