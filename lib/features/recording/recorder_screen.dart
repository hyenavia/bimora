import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../app/theme.dart';
import '../../core/session_utils.dart';
import '../../data/models/guidance_session.dart';
import '../../data/repositories/auth_repository.dart';
import '../../data/repositories/session_repository.dart';
import '../../shared/widgets/bimora_components.dart';
import 'audio_import_service.dart';
import 'recording_controller.dart';

class RecorderScreen extends ConsumerStatefulWidget {
  const RecorderScreen({
    super.key,
    this.existingSessionId,
    this.importMode = false,
  });

  final String? existingSessionId;
  final bool importMode;

  @override
  ConsumerState<RecorderScreen> createState() => _RecorderScreenState();
}

class _RecorderScreenState extends ConsumerState<RecorderScreen> {
  static const _quickCategoryOptions = [
    'Rapat',
    'Kuliah',
    'Diskusi',
    'Wawancara',
    'Seminar',
    'Pribadi',
  ];

  final _formKey = GlobalKey<FormState>();
  final _topikCtrl = TextEditingController();
  final _dosenCtrl = TextEditingController();
  final _babCtrl = TextEditingController();

  GuidanceSession? _activeSession;
  bool _preparing = false;

  @override
  void initState() {
    super.initState();
    if (widget.existingSessionId != null) {
      final sessions =
          ref.read(sessionsStreamProvider).asData?.value ?? const [];
      _activeSession =
          sessions.where((s) => s.id == widget.existingSessionId).firstOrNull;
    }
  }

  @override
  void dispose() {
    _topikCtrl.dispose();
    _dosenCtrl.dispose();
    _babCtrl.dispose();
    super.dispose();
  }

  Future<GuidanceSession?> _ensureSessionCreated() async {
    if (_activeSession != null) return _activeSession;
    if (!_formKey.currentState!.validate()) return null;

    final user = ref.read(authStateProvider).asData?.value;
    if (user == null) return null;

    final now = DateTime.now();
    final draft = GuidanceSession(
      id: '',
      tanggal: now,
      dosen: _dosenCtrl.text.trim(),
      bab: _babCtrl.text.trim(),
      topik: _topikCtrl.text.trim(),
      status: SessionStatus.draf,
      transkrip: '',
      ringkasan: const SessionSummary(),
      revisi: const [],
      audio: const [],
      dibuat: now,
      diubah: now,
    );

    final id =
        await ref.read(sessionRepositoryProvider).createSession(user.uid, draft);
    final created = draft.copyWith(id: id);
    _activeSession = created;
    return created;
  }

  Future<void> _handleStartRecording() async {
    setState(() => _preparing = true);
    try {
      final session = await _ensureSessionCreated();
      if (session == null) return;
      await ref
          .read(recordingControllerProvider.notifier)
          .startRecording(sessionId: session.id);
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('Gagal menyiapkan sesi: $e')),
        );
      }
    } finally {
      if (mounted) setState(() => _preparing = false);
    }
  }

  Future<void> _handleImportAudio() async {
    final user = ref.read(authStateProvider).asData?.value;
    if (user == null) return;

    setState(() => _preparing = true);
    try {
      final session = await _ensureSessionCreated();
      if (session == null) return;
      final count = await ref
          .read(audioImportServiceProvider)
          .pickAndImportForSession(uid: user.uid, session: session);
      if (!mounted) return;
      if (count > 0) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('$count potongan audio berhasil diimpor.')),
        );
        context.go('/session/${session.id}?tab=3');
      }
    } on AudioImportFailure catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context)
            .showSnackBar(SnackBar(content: Text(e.message)));
      }
    } catch (_) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('Gagal mengimpor file audio.')),
        );
      }
    } finally {
      if (mounted) setState(() => _preparing = false);
    }
  }

  Future<void> _handleFinishRecording() async {
    final user = ref.read(authStateProvider).asData?.value;
    final session = _activeSession;
    if (user == null || session == null) return;

    final ok = await ref
        .read(recordingControllerProvider.notifier)
        .stopAndSave(uid: user.uid, session: session);
    if (!mounted) return;
    if (ok) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Rekaman selesai dan tersimpan lokal.')),
      );
      if (widget.existingSessionId != null && context.canPop()) {
        context.pop();
      } else {
        context.go('/session/${session.id}?tab=3');
      }
    }
  }

  Future<void> _confirmCancelRecording() async {
    final rec = ref.read(recordingControllerProvider);
    if (!rec.isActive) {
      if (context.canPop()) context.pop();
      return;
    }
    final discard = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        backgroundColor: BimoraColors.ivory,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(12),
          side: const BorderSide(color: BimoraColors.ink, width: 2),
        ),
        title: const Text(
          'Batalkan potongan yang sedang direkam?',
          style: TextStyle(fontWeight: FontWeight.w800),
        ),
        content: const Text(
          'Potongan aktif saat ini akan dibuang. Potongan 10 menit sebelumnya (jika ada) tetap tersimpan.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(dialogContext, false),
            child: const Text('Lanjut Merekam'),
          ),
          BimoraButton(
            label: 'Batalkan',
            compact: true,
            color: BimoraColors.coral,
            foregroundColor: BimoraColors.ink,
            onPressed: () => Navigator.pop(dialogContext, true),
          ),
        ],
      ),
    );
    if (discard == true) {
      await ref.read(recordingControllerProvider.notifier).cancelRecording();
      if (mounted && context.canPop()) context.pop();
    }
  }

  @override
  Widget build(BuildContext context) {
    final rec = ref.watch(recordingControllerProvider);
    final isRecordingUi = rec.isActive || rec.phase == RecordingPhase.saving;

    return PopScope(
      canPop: !rec.isActive,
      onPopInvokedWithResult: (didPop, _) {
        if (!didPop && rec.isActive) {
          _confirmCancelRecording();
        }
      },
      child: Scaffold(
        appBar: AppBar(
          title: Text(
            widget.importMode && !isRecordingUi
                ? 'Impor Audio'
                : 'Perekam Audio',
          ),
          leading: IconButton(
            tooltip: 'Kembali',
            icon: const Icon(Icons.arrow_back),
            onPressed: _confirmCancelRecording,
          ),
          bottom: const PreferredSize(
            preferredSize: Size.fromHeight(2),
            child: Divider(height: 2, thickness: 2, color: BimoraColors.ink),
          ),
        ),
        body: isRecordingUi
            ? _buildActiveRecorder(context, rec)
            : _buildSetupView(context, rec),
      ),
    );
  }

  Widget _buildSetupView(BuildContext context, RecordingState rec) {
    final existingSessions =
        ref.watch(sessionsStreamProvider).asData?.value ?? const [];
    final knownDosen = extractDistinctDosen(existingSessions);

    return ListView(
      padding: const EdgeInsets.all(16),
      children: [
        if (rec.errorMessage != null) ...[
          BimoraCard(
            color: BimoraColors.coral,
            child: Text(
              rec.errorMessage!,
              style: const TextStyle(fontWeight: FontWeight.w700),
            ),
          ),
          const SizedBox(height: 14),
        ],
        if (_activeSession != null) ...[
          BimoraCard(
            color: BimoraColors.lavenderMist,
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  'Menambah audio ke sesi:',
                  style: Theme.of(context).textTheme.labelSmall,
                ),
                const SizedBox(height: 4),
                Text(
                  _activeSession!.topik,
                  style: Theme.of(context).textTheme.titleMedium,
                ),
                if (_activeSession!.dosen.isNotEmpty ||
                    _activeSession!.bab.isNotEmpty) ...[
                  const SizedBox(height: 4),
                  Text(
                    [
                      if (_activeSession!.dosen.isNotEmpty)
                        _activeSession!.dosen,
                      if (_activeSession!.bab.isNotEmpty) _activeSession!.bab,
                    ].join(' · '),
                    style: Theme.of(context).textTheme.labelSmall,
                  ),
                ],
              ],
            ),
          ),
          const SizedBox(height: 16),
        ] else ...[
          BimoraCard(
            child: Form(
              key: _formKey,
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Text('Info Catatan',
                      style: Theme.of(context).textTheme.titleMedium),
                  const SizedBox(height: 12),
                  TextFormField(
                    key: const Key('recorder_topik_field'),
                    controller: _topikCtrl,
                    maxLength: 200,
                    decoration: const InputDecoration(
                      labelText: 'Judul Catatan *',
                      hintText: 'Contoh: Rapat Tim atau Diskusi Proyek',
                    ),
                    validator: (v) {
                      if ((v ?? '').trim().isEmpty) {
                        return 'Isi judul catatan terlebih dahulu.';
                      }
                      return null;
                    },
                  ),
                  const SizedBox(height: 10),
                  TextFormField(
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
                  const SizedBox(height: 10),
                  TextFormField(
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
                ],
              ),
            ),
          ),
          const SizedBox(height: 14),
        ],
        BimoraCard(
          color: BimoraColors.lemon,
          child: const Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Icon(Icons.info_outline, color: BimoraColors.ink),
              SizedBox(width: 10),
              Expanded(
                child: Text(
                  'Pastikan pihak yang terlibat mengetahui dan menyetujui perekaman. Audio direkam AAC mono 40 kbps dan otomatis dipotong setiap 10 menit (~3 MB).',
                  style: TextStyle(fontSize: 13, fontWeight: FontWeight.w600),
                ),
              ),
            ],
          ),
        ),
        const SizedBox(height: 18),
        if (widget.importMode) ...[
          BimoraButton(
            label: 'Pilih File Audio',
            icon: Icons.audio_file_outlined,
            expand: true,
            loading: _preparing,
            onPressed: _handleImportAudio,
          ),
          const SizedBox(height: 10),
          BimoraButton(
            label: 'Atau Rekam Langsung',
            icon: Icons.mic_none_outlined,
            color: BimoraColors.white,
            foregroundColor: BimoraColors.ink,
            expand: true,
            onPressed: _preparing ? null : _handleStartRecording,
          ),
        ] else ...[
          BimoraButton(
            key: const Key('start_recording_button'),
            label: 'Mulai Merekam',
            icon: Icons.mic_none_outlined,
            expand: true,
            loading: _preparing,
            onPressed: _handleStartRecording,
          ),
          const SizedBox(height: 10),
          BimoraButton(
            label: 'Impor dari File Audio',
            icon: Icons.audio_file_outlined,
            color: BimoraColors.white,
            foregroundColor: BimoraColors.ink,
            expand: true,
            onPressed: _preparing ? null : _handleImportAudio,
          ),
        ],
      ],
    );
  }

  Widget _buildActiveRecorder(BuildContext context, RecordingState rec) {
    final isPaused = rec.phase == RecordingPhase.paused;
    final isSaving = rec.phase == RecordingPhase.saving;
    final isRotating = rec.phase == RecordingPhase.rotating;

    final badgeLabel = isSaving
        ? 'MENYIMPAN...'
        : isRotating
            ? 'BERPINDAH POTONGAN...'
            : isPaused
                ? 'DIJEDA'
                : 'MEREKAM';
    final badgeColor = isPaused
        ? BimoraColors.lemon
        : (isRotating || isSaving)
            ? BimoraColors.lavender
            : BimoraColors.coral;

    return Padding(
      padding: const EdgeInsets.all(20),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          if (_activeSession != null)
            BimoraCard(
              shadowOffset: 3,
              padding: const EdgeInsets.all(12),
              child: Row(
                children: [
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          _activeSession!.topik,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: Theme.of(context).textTheme.titleMedium,
                        ),
                        if (_activeSession!.dosen.isNotEmpty)
                          Text(
                            _activeSession!.dosen,
                            style: Theme.of(context).textTheme.labelSmall,
                          ),
                      ],
                    ),
                  ),
                  const SizedBox(width: 8),
                  BimoraTagBadge(label: badgeLabel, backgroundColor: badgeColor),
                ],
              ),
            ),
          const Spacer(),
          Center(
            child: Column(
              children: [
                Text(
                  formatMMSS(rec.totalSeconds),
                  style: Theme.of(context).textTheme.displayLarge?.copyWith(
                        fontSize: 54,
                        letterSpacing: -1,
                        fontFeatures: const [FontFeature.tabularFigures()],
                        color: BimoraColors.midnightIndigo,
                      ),
                ),
                const SizedBox(height: 12),
                BimoraTagBadge(
                  label:
                      'Potongan ke-${rec.chunkIndex} (${formatMMSS(rec.chunkSeconds)} / 10:00)',
                  backgroundColor: BimoraColors.lavenderMist,
                ),
                const SizedBox(height: 24),
                _LiveLevelBars(
                  amplitude: isPaused ? 0.05 : rec.amplitude,
                  paused: isPaused,
                ),
                const SizedBox(height: 12),
                Text(
                  'AAC Mono 40 kbps · Potong otomatis tiap 10 menit',
                  style: Theme.of(context).textTheme.labelSmall,
                ),
              ],
            ),
          ),
          const Spacer(),
          Row(
            children: [
              Expanded(
                child: BimoraButton(
                  label: isPaused ? 'Lanjut' : 'Jeda',
                  icon: isPaused ? Icons.play_arrow : Icons.pause,
                  color: BimoraColors.white,
                  foregroundColor: BimoraColors.ink,
                  onPressed: isSaving || isRotating
                      ? null
                      : () => ref
                          .read(recordingControllerProvider.notifier)
                          .togglePause(),
                ),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: BimoraButton(
                  label: 'Selesai',
                  icon: Icons.stop,
                  loading: isSaving,
                  onPressed: isRotating ? null : _handleFinishRecording,
                ),
              ),
            ],
          ),
          const SizedBox(height: 14),
          BimoraCard(
            color: BimoraColors.mint,
            shadowOffset: 3,
            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
            child: const Row(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                Icon(Icons.lock_outline, size: 16, color: BimoraColors.ink),
                SizedBox(width: 6),
                Flexible(
                  child: Text(
                    'Layar boleh dikunci · Perekaman tetap berjalan di latar',
                    textAlign: TextAlign.center,
                    style: TextStyle(fontSize: 12, fontWeight: FontWeight.w800),
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class _LiveLevelBars extends StatelessWidget {
  const _LiveLevelBars({required this.amplitude, required this.paused});

  final double amplitude;
  final bool paused;

  static const _weights = [
    0.45, 0.72, 0.58, 0.95, 0.65, 1.0, 0.85, 0.55, 0.90, 0.62, 0.78, 0.42,
  ];

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      height: 44,
      child: Row(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.center,
        children: [
          for (final w in _weights)
            AnimatedContainer(
              duration: const Duration(milliseconds: 160),
              width: 6,
              height: paused ? 8 : (8 + (36 * amplitude * w)).clamp(8.0, 44.0),
              margin: const EdgeInsets.symmetric(horizontal: 3),
              decoration: BoxDecoration(
                color: paused ? BimoraColors.textSecondary : BimoraColors.ink,
                borderRadius: BorderRadius.circular(3),
              ),
            ),
        ],
      ),
    );
  }
}
