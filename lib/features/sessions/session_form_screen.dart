import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../app/theme.dart';
import '../../core/session_utils.dart';
import '../../core/strings.dart';
import '../../data/models/guidance_session.dart';
import '../../data/repositories/auth_repository.dart';
import '../../data/repositories/session_repository.dart';
import '../../shared/widgets/bimora_components.dart';

class SessionFormScreen extends ConsumerStatefulWidget {
  const SessionFormScreen({super.key, this.existing});

  final GuidanceSession? existing;

  @override
  ConsumerState<SessionFormScreen> createState() => _SessionFormScreenState();
}

class _SessionFormScreenState extends ConsumerState<SessionFormScreen> {
  static const _quickCategoryOptions = [
    'Rapat',
    'Kuliah',
    'Diskusi',
    'Wawancara',
    'Seminar',
    'Pribadi',
  ];

  final _formKey = GlobalKey<FormState>();
  late DateTime _tanggal;
  late SessionStatus _status;
  late final TextEditingController _topikCtrl;
  late final TextEditingController _dosenCtrl;
  late final TextEditingController _babCtrl;
  late final TextEditingController _singkatCtrl;
  late final TextEditingController _poinCtrl;
  late final TextEditingController _keputusanCtrl;
  late final TextEditingController _pertanyaanCtrl;
  late final TextEditingController _revisiCtrl;
  late final TextEditingController _transkripCtrl;
  bool _saving = false;

  bool get _isEdit => widget.existing != null;

  @override
  void initState() {
    super.initState();
    final e = widget.existing;
    _tanggal = e?.tanggal ?? DateTime.now();
    _status = e?.status ?? SessionStatus.draf;
    _topikCtrl = TextEditingController(text: e?.topik ?? '');
    _dosenCtrl = TextEditingController(text: e?.dosen ?? '');
    _babCtrl = TextEditingController(text: e?.bab ?? '');
    _singkatCtrl = TextEditingController(text: e?.ringkasan.singkat ?? '');
    _poinCtrl = TextEditingController(
      text: e?.ringkasan.poinBahasan.map((p) => p.teks).join('\n') ?? '',
    );
    _keputusanCtrl = TextEditingController(
      text: e?.ringkasan.keputusan.map((p) => p.teks).join('\n') ?? '',
    );
    _pertanyaanCtrl = TextEditingController(
      text: e?.ringkasan.pertanyaanTerbuka.map((p) => p.teks).join('\n') ?? '',
    );
    _revisiCtrl = TextEditingController(
      text: e?.revisi.map((r) => r.teks).join('\n') ?? '',
    );
    _transkripCtrl = TextEditingController(text: e?.transkrip ?? '');
  }

  @override
  void dispose() {
    _topikCtrl.dispose();
    _dosenCtrl.dispose();
    _babCtrl.dispose();
    _singkatCtrl.dispose();
    _poinCtrl.dispose();
    _keputusanCtrl.dispose();
    _pertanyaanCtrl.dispose();
    _revisiCtrl.dispose();
    _transkripCtrl.dispose();
    super.dispose();
  }

  List<TimedPoint> _linesToPoints(String raw) {
    return raw
        .split('\n')
        .map((line) => line.trim())
        .where((line) => line.isNotEmpty)
        .map((line) => TimedPoint(teks: line))
        .toList();
  }

  List<RevisionItem> _linesToRevisions(String raw) {
    final existingByText = <String, RevisionItem>{};
    if (widget.existing != null) {
      for (final item in widget.existing!.revisi) {
        existingByText[item.teks.trim()] = item;
      }
    }
    final lines = raw
        .split('\n')
        .map((line) => line.trim())
        .where((line) => line.isNotEmpty)
        .toList();
    final nowMs = DateTime.now().millisecondsSinceEpoch;
    return [
      for (var i = 0; i < lines.length; i++)
        if (existingByText.containsKey(lines[i]))
          existingByText[lines[i]]!
        else
          RevisionItem(id: 'rev_${nowMs}_$i', teks: lines[i]),
    ];
  }

  Future<void> _pickDate() async {
    final picked = await showDatePicker(
      context: context,
      initialDate: _tanggal,
      firstDate: DateTime(2020),
      lastDate: DateTime(2035),
    );
    if (picked != null) {
      setState(() => _tanggal = picked);
    }
  }

  Future<void> _save() async {
    if (!_formKey.currentState!.validate()) return;
    final user = ref.read(authStateProvider).asData?.value;
    if (user == null) return;

    setState(() => _saving = true);
    final now = DateTime.now();
    final session = GuidanceSession(
      id: widget.existing?.id ?? '',
      tanggal: _tanggal,
      dosen: _dosenCtrl.text.trim(),
      bab: _babCtrl.text.trim(),
      topik: _topikCtrl.text.trim(),
      status: _status,
      transkrip: _transkripCtrl.text.trim(),
      ringkasan: SessionSummary(
        singkat: _singkatCtrl.text.trim(),
        poinBahasan: _linesToPoints(_poinCtrl.text),
        keputusan: _linesToPoints(_keputusanCtrl.text),
        pertanyaanTerbuka: _linesToPoints(_pertanyaanCtrl.text),
      ),
      revisi: _linesToRevisions(_revisiCtrl.text),
      audio: widget.existing?.audio ?? const [],
      dibuat: widget.existing?.dibuat ?? now,
      diubah: now,
    );

    final repo = ref.read(sessionRepositoryProvider);
    try {
      if (_isEdit) {
        await repo.updateSession(user.uid, session);
      } else {
        await repo.createSession(user.uid, session);
      }
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(
              _isEdit
                  ? 'Perubahan catatan disimpan.'
                  : 'Catatan berhasil dibuat.',
            ),
          ),
        );
        Navigator.of(context).pop(true);
      }
    } catch (_) {
      if (mounted) {
        setState(() => _saving = false);
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('Gagal menyimpan catatan. Coba lagi.')),
        );
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final existingSessions =
        ref.watch(sessionsStreamProvider).asData?.value ?? const [];
    final knownDosen = extractDistinctDosen(existingSessions);

    return Scaffold(
      appBar: AppBar(
        title: Text(
          _isEdit
              ? BimoraStrings.editSessionTitle
              : BimoraStrings.createSessionTitle,
        ),
        bottom: const PreferredSize(
          preferredSize: Size.fromHeight(2),
          child: Divider(height: 2, thickness: 2, color: BimoraColors.ink),
        ),
      ),
      body: Form(
        key: _formKey,
        child: ListView(
          padding: const EdgeInsets.all(16),
          children: [
            BimoraCard(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Text('Info Catatan',
                      style: Theme.of(context).textTheme.titleMedium),
                  const SizedBox(height: 12),
                  TextFormField(
                    key: const Key('session_topik_field'),
                    controller: _topikCtrl,
                    maxLength: 200,
                    decoration: const InputDecoration(
                      labelText: 'Judul / Topik Catatan *',
                      hintText: 'Contoh: Rapat Mingguan atau Kuliah Algoritma',
                    ),
                    validator: (v) {
                      if ((v ?? '').trim().isEmpty) {
                        return 'Judul catatan wajib diisi.';
                      }
                      return null;
                    },
                  ),
                  const SizedBox(height: 10),
                  InkWell(
                    onTap: _pickDate,
                    borderRadius: BorderRadius.circular(8),
                    child: InputDecorator(
                      decoration: const InputDecoration(
                        labelText: 'Tanggal',
                        suffixIcon: Icon(
                          Icons.calendar_today_outlined,
                          color: BimoraColors.ink,
                        ),
                      ),
                      child: Text(
                        formatDateId(_tanggal),
                        style: Theme.of(context).textTheme.bodyMedium?.copyWith(
                              fontWeight: FontWeight.w700,
                            ),
                      ),
                    ),
                  ),
                  const SizedBox(height: 12),
                  TextFormField(
                    key: const Key('session_dosen_field'),
                    controller: _dosenCtrl,
                    maxLength: 150,
                    decoration: const InputDecoration(
                      labelText: 'Pembicara / Pihak (opsional)',
                      hintText: 'Contoh: Tim Produk, Narasumber, atau kosongkan',
                    ),
                  ),
                  if (knownDosen.isNotEmpty) ...[
                    const SizedBox(height: 6),
                    Wrap(
                      spacing: 6,
                      runSpacing: 6,
                      children: knownDosen
                          .map(
                            (d) => BimoraFilterChip(
                              label: d,
                              selected: _dosenCtrl.text.trim() == d,
                              onSelected: () =>
                                  setState(() => _dosenCtrl.text = d),
                            ),
                          )
                          .toList(),
                    ),
                  ],
                  const SizedBox(height: 12),
                  TextFormField(
                    key: const Key('session_bab_field'),
                    controller: _babCtrl,
                    maxLength: 80,
                    decoration: const InputDecoration(
                      labelText: 'Kategori / Label (opsional)',
                      hintText: 'Contoh: Rapat, Kuliah, Diskusi',
                    ),
                  ),
                  const SizedBox(height: 6),
                  Wrap(
                    spacing: 6,
                    runSpacing: 6,
                    children: _quickCategoryOptions
                        .map(
                          (b) => BimoraFilterChip(
                            label: b,
                            selected: _babCtrl.text.trim() == b,
                            onSelected: () => setState(() => _babCtrl.text = b),
                          ),
                        )
                        .toList(),
                  ),
                  const SizedBox(height: 14),
                  DropdownButtonFormField<SessionStatus>(
                    initialValue: _status,
                    decoration: const InputDecoration(labelText: 'Status Catatan'),
                    items: SessionStatus.values
                        .map(
                          (s) => DropdownMenuItem(
                            value: s,
                            child: Text(s.label),
                          ),
                        )
                        .toList(),
                    onChanged: (v) {
                      if (v != null) setState(() => _status = v);
                    },
                  ),
                ],
              ),
            ),
            const SizedBox(height: 16),
            BimoraCard(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Text('Ringkasan & Tindak Lanjut',
                      style: Theme.of(context).textTheme.titleMedium),
                  const SizedBox(height: 12),
                  TextFormField(
                    controller: _singkatCtrl,
                    maxLines: 3,
                    maxLength: 5000,
                    decoration: const InputDecoration(
                      labelText: BimoraStrings.shortSummaryLabel,
                      hintText: 'Inti bahasan pada catatan kali ini...',
                    ),
                  ),
                  const SizedBox(height: 10),
                  TextFormField(
                    controller: _poinCtrl,
                    maxLines: 4,
                    decoration: const InputDecoration(
                      labelText: 'Poin Bahasan (1 poin per baris)',
                    ),
                  ),
                  const SizedBox(height: 10),
                  TextFormField(
                    controller: _keputusanCtrl,
                    maxLines: 3,
                    decoration: const InputDecoration(
                      labelText: 'Keputusan (1 keputusan per baris)',
                    ),
                  ),
                  const SizedBox(height: 10),
                  TextFormField(
                    controller: _pertanyaanCtrl,
                    maxLines: 2,
                    decoration: const InputDecoration(
                      labelText: 'Pertanyaan Terbuka (1 per baris)',
                    ),
                  ),
                  const SizedBox(height: 10),
                  TextFormField(
                    key: const Key('session_revisi_field'),
                    controller: _revisiCtrl,
                    maxLines: 4,
                    decoration: const InputDecoration(
                      labelText: 'Tindak Lanjut (1 item per baris)',
                      hintText: 'Contoh: Kirim laporan progres sebelum Jumat',
                    ),
                  ),
                ],
              ),
            ),
            const SizedBox(height: 16),
            BimoraCard(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Text('Transkrip Teks',
                      style: Theme.of(context).textTheme.titleMedium),
                  const SizedBox(height: 12),
                  TextFormField(
                    controller: _transkripCtrl,
                    maxLines: 6,
                    decoration: const InputDecoration(
                      labelText: 'Isi Transkrip (opsional)',
                      hintText: 'Tulis atau tempel transkrip percakapan...',
                    ),
                  ),
                ],
              ),
            ),
            const SizedBox(height: 20),
            BimoraButton(
              key: const Key('session_save_button'),
              label: BimoraStrings.save,
              icon: Icons.check,
              expand: true,
              loading: _saving,
              onPressed: _save,
            ),
            const SizedBox(height: 24),
          ],
        ),
      ),
    );
  }
}
