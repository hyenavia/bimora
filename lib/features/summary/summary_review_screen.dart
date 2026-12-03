import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../app/theme.dart';
import '../../core/session_utils.dart';
import '../../core/strings.dart';
import '../../data/local/audio_chunk.dart';
import '../../data/local/audio_chunk_db.dart';
import '../../data/models/guidance_session.dart';
import '../../data/repositories/auth_repository.dart';
import '../../data/repositories/session_repository.dart';
import '../../shared/widgets/bimora_components.dart';
import '../recording/audio_player_controller.dart';
import '../recording/mini_audio_player.dart';
import '../transcription/gemini_ai_service.dart';

class SummaryReviewScreen extends ConsumerStatefulWidget {
  const SummaryReviewScreen({
    super.key,
    required this.sessionId,
    this.autoGenerate = false,
  });

  final String sessionId;
  final bool autoGenerate;

  @override
  ConsumerState<SummaryReviewScreen> createState() =>
      _SummaryReviewScreenState();
}

class _SummaryReviewScreenState extends ConsumerState<SummaryReviewScreen> {
  final _singkatCtrl = TextEditingController();
  List<TimedPoint> _poinBahasan = [];
  List<TimedPoint> _keputusan = [];
  List<TimedPoint> _pertanyaanTerbuka = [];
  List<RevisionItem> _revisi = [];

  bool _hasGenerated = false;
  bool _generating = false;
  bool _saving = false;
  bool _autoTriggered = false;
  String? _errorMessage;

  @override
  void dispose() {
    _singkatCtrl.dispose();
    super.dispose();
  }

  Future<void> _generate(GuidanceSession session) async {
    setState(() {
      _generating = true;
      _errorMessage = null;
    });

    try {
      final result = await ref.read(geminiAiServiceProvider).summarizeTranscript(
            transcript: session.transkrip,
            topik: session.topik,
            dosen: session.dosen,
            bab: session.bab,
          );
      if (!mounted) return;
      setState(() {
        _singkatCtrl.text = result.summary.singkat;
        _poinBahasan = List<TimedPoint>.from(result.summary.poinBahasan);
        _keputusan = List<TimedPoint>.from(result.summary.keputusan);
        _pertanyaanTerbuka =
            List<TimedPoint>.from(result.summary.pertanyaanTerbuka);
        _revisi = List<RevisionItem>.from(result.revisions);
        _hasGenerated = true;
      });
    } on AiServiceFailure catch (e) {
      if (mounted) setState(() => _errorMessage = e.message);
    } catch (e) {
      if (mounted) {
        setState(() => _errorMessage = 'Gagal merangkum transkrip: $e');
      }
    } finally {
      if (mounted) setState(() => _generating = false);
    }
  }

  Future<String?> _promptTextDialog(String title, {String initial = ''}) async {
    final ctrl = TextEditingController(text: initial);
    final result = await showDialog<String>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        backgroundColor: BimoraColors.ivory,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(12),
          side: const BorderSide(color: BimoraColors.ink, width: 2),
        ),
        title: Text(title, style: const TextStyle(fontWeight: FontWeight.w800)),
        content: TextField(
          controller: ctrl,
          maxLines: 3,
          autofocus: true,
          decoration: const InputDecoration(hintText: 'Tulis isi poin...'),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(dialogContext),
            child: const Text(BimoraStrings.cancel),
          ),
          BimoraButton(
            label: BimoraStrings.save,
            compact: true,
            onPressed: () => Navigator.pop(dialogContext, ctrl.text.trim()),
          ),
        ],
      ),
    );
    ctrl.dispose();
    return result;
  }

  Future<void> _saveToFirestore(GuidanceSession session) async {
    final user = ref.read(authStateProvider).asData?.value;
    if (user == null) return;

    setState(() => _saving = true);
    try {
      final summary = SessionSummary(
        singkat: _singkatCtrl.text.trim(),
        poinBahasan: _poinBahasan,
        keputusan: _keputusan,
        pertanyaanTerbuka: _pertanyaanTerbuka,
      );
      await ref.read(sessionRepositoryProvider).updateSession(
            user.uid,
            session.copyWith(
              ringkasan: summary,
              revisi: _revisi,
              status: SessionStatus.selesai,
            ),
          );
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text('Rangkuman dan tindak lanjut tersimpan ke catatan.'),
          ),
        );
        context.go('/session/${session.id}');
      }
    } catch (_) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('Gagal menyimpan rangkuman ke Firestore.')),
        );
      }
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final sessionsAsync = ref.watch(sessionsStreamProvider);
    final chunks = ref
            .watch(sessionAudioChunksProvider(widget.sessionId))
            .asData
            ?.value ??
        const <LocalAudioChunk>[];
    final modelName = ref.watch(geminiAiServiceProvider).activeSummaryModel;

    return Scaffold(
      appBar: AppBar(
        title: const Text('Rangkuman AI (Tahap 2)'),
        bottom: const PreferredSize(
          preferredSize: Size.fromHeight(2),
          child: Divider(height: 2, thickness: 2, color: BimoraColors.ink),
        ),
      ),
      body: sessionsAsync.when(
        loading: () => const Center(child: CircularProgressIndicator()),
        error: (err, _) => Padding(
          padding: const EdgeInsets.all(16),
          child: BimoraEmptyState(
            title: 'Gagal memuat sesi',
            description: err.toString(),
            color: BimoraColors.coral,
          ),
        ),
        data: (sessions) {
          final session =
              sessions.where((s) => s.id == widget.sessionId).firstOrNull;
          if (session == null) {
            return const Padding(
              padding: EdgeInsets.all(16),
              child: BimoraEmptyState(
                title: 'Sesi tidak ditemukan',
                description: 'Catatan ini mungkin sudah dihapus.',
              ),
            );
          }

          if (widget.autoGenerate && !_autoTriggered && !_hasGenerated) {
            _autoTriggered = true;
            WidgetsBinding.instance.addPostFrameCallback((_) {
              if (mounted) _generate(session);
            });
          }

          if (_generating) {
            return Center(
              child: Padding(
                padding: const EdgeInsets.all(24),
                child: BimoraCard(
                  color: BimoraColors.lavender,
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      const CircularProgressIndicator(color: BimoraColors.ink),
                      const SizedBox(height: 16),
                      Text(
                        'Merangkum transkrip...',
                        style: Theme.of(context).textTheme.titleMedium,
                      ),
                      const SizedBox(height: 6),
                      Text(
                        'Model $modelName sedang menyusun poin bahasan, keputusan, dan tindak lanjut.',
                        textAlign: TextAlign.center,
                        style: Theme.of(context).textTheme.bodyMedium,
                      ),
                    ],
                  ),
                ),
              ),
            );
          }

          if (_errorMessage != null && !_hasGenerated) {
            return Padding(
              padding: const EdgeInsets.all(16),
              child: BimoraEmptyState(
                title: 'Rangkuman gagal dibuat',
                description: _errorMessage!,
                icon: Icons.error_outline,
                color: BimoraColors.coral,
                action: BimoraButton(
                  label: BimoraStrings.retryButton,
                  compact: true,
                  onPressed: () => _generate(session),
                ),
              ),
            );
          }

          if (!_hasGenerated) {
            return ListView(
              padding: const EdgeInsets.all(16),
              children: [
                BimoraCard(
                  color: BimoraColors.lavenderMist,
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(session.topik,
                          style: Theme.of(context).textTheme.titleMedium),
                      const SizedBox(height: 6),
                      Text(
                        'Model aktif: $modelName (Remote Config). Hasil rangkuman dapat kamu tinjau dan sunting sebelum disimpan.',
                        style: Theme.of(context).textTheme.bodyMedium,
                      ),
                    ],
                  ),
                ),
                const SizedBox(height: 16),
                BimoraButton(
                  key: const Key('generate_summary_button'),
                  label: 'Buat Rangkuman dengan Gemini',
                  icon: Icons.auto_awesome_outlined,
                  expand: true,
                  onPressed: session.transkrip.trim().isEmpty
                      ? null
                      : () => _generate(session),
                ),
                if (session.transkrip.trim().isEmpty) ...[
                  const SizedBox(height: 10),
                  const Text(
                    'Transkrip masih kosong. Jalankan transkripsi atau isi teks transkrip terlebih dahulu.',
                    style: TextStyle(
                      fontSize: 13,
                      fontWeight: FontWeight.w700,
                      color: BimoraColors.errorText,
                    ),
                  ),
                ],
              ],
            );
          }

          return ListView(
            padding: const EdgeInsets.all(16),
            children: [
              if (_errorMessage != null) ...[
                BimoraCard(
                  color: BimoraColors.coral,
                  child: Text(_errorMessage!),
                ),
                const SizedBox(height: 12),
              ],
              BimoraCard(
                color: BimoraColors.lavenderMist,
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    Row(
                      children: [
                        Expanded(
                          child: Text(
                            BimoraStrings.shortSummaryLabel,
                            style: Theme.of(context).textTheme.labelLarge,
                          ),
                        ),
                        BimoraButton(
                          label: 'Buat Ulang',
                          compact: true,
                          color: BimoraColors.white,
                          foregroundColor: BimoraColors.ink,
                          onPressed: () => _generate(session),
                        ),
                      ],
                    ),
                    const SizedBox(height: 10),
                    TextField(
                      controller: _singkatCtrl,
                      maxLines: 4,
                      decoration: const InputDecoration(
                        hintText: 'Ringkasan singkat isi catatan...',
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 14),
              _EditablePointsSection(
                title: BimoraStrings.discussionPointsLabel,
                items: _poinBahasan,
                chunks: chunks,
                onPlay: (sec, label) => ref
                    .read(audioPlayerControllerProvider.notifier)
                    .playAtSessionSecond(chunks, sec, label: label),
                onAdd: () async {
                  final text = await _promptTextDialog('Tambah Poin Bahasan');
                  if (text != null && text.isNotEmpty) {
                    setState(() => _poinBahasan.add(TimedPoint(teks: text)));
                  }
                },
                onEdit: (idx) async {
                  final text = await _promptTextDialog(
                    'Ubah Poin Bahasan',
                    initial: _poinBahasan[idx].teks,
                  );
                  if (text != null && text.isNotEmpty) {
                    setState(() {
                      _poinBahasan[idx] = TimedPoint(
                        teks: text,
                        waktuDetik: _poinBahasan[idx].waktuDetik,
                      );
                    });
                  }
                },
                onDelete: (idx) => setState(() => _poinBahasan.removeAt(idx)),
              ),
              const SizedBox(height: 14),
              _EditablePointsSection(
                title: BimoraStrings.decisionsLabel,
                items: _keputusan,
                chunks: chunks,
                onPlay: (sec, label) => ref
                    .read(audioPlayerControllerProvider.notifier)
                    .playAtSessionSecond(chunks, sec, label: label),
                onAdd: () async {
                  final text = await _promptTextDialog('Tambah Keputusan');
                  if (text != null && text.isNotEmpty) {
                    setState(() => _keputusan.add(TimedPoint(teks: text)));
                  }
                },
                onEdit: (idx) async {
                  final text = await _promptTextDialog(
                    'Ubah Keputusan',
                    initial: _keputusan[idx].teks,
                  );
                  if (text != null && text.isNotEmpty) {
                    setState(() {
                      _keputusan[idx] = TimedPoint(
                        teks: text,
                        waktuDetik: _keputusan[idx].waktuDetik,
                      );
                    });
                  }
                },
                onDelete: (idx) => setState(() => _keputusan.removeAt(idx)),
              ),
              const SizedBox(height: 14),
              _EditablePointsSection(
                title: BimoraStrings.openQuestionsLabel,
                color: BimoraColors.lemon,
                items: _pertanyaanTerbuka,
                chunks: chunks,
                onPlay: (sec, label) => ref
                    .read(audioPlayerControllerProvider.notifier)
                    .playAtSessionSecond(chunks, sec, label: label),
                onAdd: () async {
                  final text =
                      await _promptTextDialog('Tambah Pertanyaan Terbuka');
                  if (text != null && text.isNotEmpty) {
                    setState(
                      () => _pertanyaanTerbuka.add(TimedPoint(teks: text)),
                    );
                  }
                },
                onEdit: (idx) async {
                  final text = await _promptTextDialog(
                    'Ubah Pertanyaan Terbuka',
                    initial: _pertanyaanTerbuka[idx].teks,
                  );
                  if (text != null && text.isNotEmpty) {
                    setState(() {
                      _pertanyaanTerbuka[idx] = TimedPoint(
                        teks: text,
                        waktuDetik: _pertanyaanTerbuka[idx].waktuDetik,
                      );
                    });
                  }
                },
                onDelete: (idx) =>
                    setState(() => _pertanyaanTerbuka.removeAt(idx)),
              ),
              const SizedBox(height: 14),
              BimoraCard(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    Row(
                      children: [
                        Expanded(
                          child: Text(
                            'Tindak Lanjut (${_revisi.length})',
                            style: Theme.of(context).textTheme.labelLarge,
                          ),
                        ),
                        BimoraButton(
                          label: '+ Tambah',
                          compact: true,
                          color: BimoraColors.lemon,
                          foregroundColor: BimoraColors.ink,
                          onPressed: () async {
                            final text = await _promptTextDialog('Tambah Tindak Lanjut');
                            if (text != null && text.isNotEmpty) {
                              setState(() {
                                _revisi.add(
                                  RevisionItem(
                                    id: 'rev_${DateTime.now().millisecondsSinceEpoch}',
                                    teks: text,
                                  ),
                                );
                              });
                            }
                          },
                        ),
                      ],
                    ),
                    const SizedBox(height: 10),
                    if (_revisi.isEmpty)
                      Text(
                        'Tidak ada butir tindak lanjut yang terdeteksi.',
                        style: Theme.of(context).textTheme.labelSmall,
                      )
                    else
                      for (var i = 0; i < _revisi.length; i++) ...[
                        if (i > 0) const Divider(height: 16),
                        Row(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Expanded(
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Text(
                                    _revisi[i].teks,
                                    style: Theme.of(context)
                                        .textTheme
                                        .bodyMedium
                                        ?.copyWith(fontWeight: FontWeight.w700),
                                  ),
                                  if (_revisi[i].waktuDetik != null) ...[
                                    const SizedBox(height: 4),
                                    InkWell(
                                      onTap: chunks.isEmpty
                                          ? null
                                          : () => ref
                                              .read(
                                                audioPlayerControllerProvider
                                                    .notifier,
                                              )
                                              .playAtSessionSecond(
                                                chunks,
                                                _revisi[i].waktuDetik!,
                                                label: _revisi[i].teks,
                                              ),
                                      child: BimoraTagBadge(
                                        label: formatMMSS(
                                            _revisi[i].waktuDetik),
                                        icon: chunks.isEmpty
                                            ? null
                                            : Icons.play_arrow,
                                        backgroundColor:
                                            BimoraColors.lavenderMist,
                                      ),
                                    ),
                                  ],
                                ],
                              ),
                            ),
                            IconButton(
                              tooltip: 'Ubah tindak lanjut',
                              icon: const Icon(Icons.edit_outlined, size: 18),
                              onPressed: () async {
                                final text = await _promptTextDialog(
                                  'Ubah Tindak Lanjut',
                                  initial: _revisi[i].teks,
                                );
                                if (text != null && text.isNotEmpty) {
                                  setState(() {
                                    _revisi[i] =
                                        _revisi[i].copyWith(teks: text);
                                  });
                                }
                              },
                            ),
                            IconButton(
                              tooltip: 'Hapus tindak lanjut',
                              icon: const Icon(Icons.delete_outline, size: 18),
                              onPressed: () =>
                                  setState(() => _revisi.removeAt(i)),
                            ),
                          ],
                        ),
                      ],
                  ],
                ),
              ),
              const SizedBox(height: 20),
              BimoraButton(
                key: const Key('save_summary_button'),
                label: 'Simpan Rangkuman (Status: Selesai)',
                icon: Icons.check,
                expand: true,
                loading: _saving,
                onPressed: () => _saveToFirestore(session),
              ),
              const SizedBox(height: 24),
            ],
          );
        },
      ),
      bottomNavigationBar: const MiniAudioPlayerBar(),
    );
  }
}

class _EditablePointsSection extends StatelessWidget {
  const _EditablePointsSection({
    required this.title,
    required this.items,
    required this.chunks,
    required this.onPlay,
    required this.onAdd,
    required this.onEdit,
    required this.onDelete,
    this.color = BimoraColors.white,
  });

  final String title;
  final List<TimedPoint> items;
  final List<LocalAudioChunk> chunks;
  final void Function(int seconds, String label) onPlay;
  final VoidCallback onAdd;
  final ValueChanged<int> onEdit;
  final ValueChanged<int> onDelete;
  final Color color;

  @override
  Widget build(BuildContext context) {
    return BimoraCard(
      color: color,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              Expanded(
                child: Text(title, style: Theme.of(context).textTheme.labelLarge),
              ),
              BimoraButton(
                label: '+ Tambah',
                compact: true,
                color: BimoraColors.white,
                foregroundColor: BimoraColors.ink,
                onPressed: onAdd,
              ),
            ],
          ),
          const SizedBox(height: 10),
          if (items.isEmpty)
            Text(
              'Belum ada item.',
              style: Theme.of(context).textTheme.labelSmall,
            )
          else
            for (var i = 0; i < items.length; i++) ...[
              if (i > 0) const Divider(height: 14),
              Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(items[i].teks,
                            style: Theme.of(context).textTheme.bodyMedium),
                        if (items[i].waktuDetik != null) ...[
                          const SizedBox(height: 4),
                          InkWell(
                            onTap: chunks.isEmpty
                                ? null
                                : () => onPlay(
                                      items[i].waktuDetik!,
                                      items[i].teks,
                                    ),
                            child: BimoraTagBadge(
                              label: formatMMSS(items[i].waktuDetik),
                              icon: chunks.isEmpty ? null : Icons.play_arrow,
                              backgroundColor: BimoraColors.lavenderMist,
                            ),
                          ),
                        ],
                      ],
                    ),
                  ),
                  IconButton(
                    tooltip: 'Ubah poin',
                    icon: const Icon(Icons.edit_outlined, size: 18),
                    onPressed: () => onEdit(i),
                  ),
                  IconButton(
                    tooltip: 'Hapus poin',
                    icon: const Icon(Icons.delete_outline, size: 18),
                    onPressed: () => onDelete(i),
                  ),
                ],
              ),
            ],
        ],
      ),
    );
  }
}
