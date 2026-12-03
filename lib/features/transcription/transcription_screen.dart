import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../app/theme.dart';
import '../../core/session_utils.dart';
import '../../data/local/audio_chunk.dart';
import '../../data/local/audio_chunk_db.dart';
import '../../data/models/guidance_session.dart';
import '../../data/repositories/auth_repository.dart';
import '../../data/repositories/session_repository.dart';
import '../../shared/widgets/bimora_components.dart';
import 'ai_prompts.dart';
import 'gemini_ai_service.dart';

class TranscriptionScreen extends ConsumerStatefulWidget {
  const TranscriptionScreen({super.key, required this.sessionId});

  final String sessionId;

  @override
  ConsumerState<TranscriptionScreen> createState() =>
      _TranscriptionScreenState();
}

class _TranscriptionScreenState extends ConsumerState<TranscriptionScreen> {
  final Map<int, String> _chunkErrors = {};
  bool _runningBatch = false;
  int? _runningChunkId;
  bool _merging = false;

  Future<void> _transcribeSingle(LocalAudioChunk chunk) async {
    final chunkId = chunk.id;
    if (chunkId == null) return;

    final chunkRepo = ref.read(audioChunkRepositoryProvider);
    final ai = ref.read(geminiAiServiceProvider);

    setState(() {
      _runningChunkId = chunkId;
      _chunkErrors.remove(chunkId);
    });

    await chunkRepo.updateTranscription(
      chunkId: chunkId,
      status: ChunkTranscriptionStatus.proses,
      transcriptText: chunk.transcriptText,
    );

    try {
      final text = await ai.transcribeChunk(chunk);
      await chunkRepo.updateTranscription(
        chunkId: chunkId,
        status: ChunkTranscriptionStatus.selesai,
        transcriptText: text,
      );
    } on AiServiceFailure catch (e) {
      await chunkRepo.updateTranscription(
        chunkId: chunkId,
        status: ChunkTranscriptionStatus.gagal,
        transcriptText: chunk.transcriptText,
      );
      if (mounted) {
        setState(() => _chunkErrors[chunkId] = e.message);
      }
    } catch (e) {
      await chunkRepo.updateTranscription(
        chunkId: chunkId,
        status: ChunkTranscriptionStatus.gagal,
        transcriptText: chunk.transcriptText,
      );
      if (mounted) {
        setState(() => _chunkErrors[chunkId] = 'Gagal transkripsi: $e');
      }
    } finally {
      if (mounted && _runningChunkId == chunkId) {
        setState(() => _runningChunkId = null);
      }
    }
  }

  Future<void> _transcribeAllPending(List<LocalAudioChunk> chunks) async {
    if (_runningBatch) return;
    final pending = chunks
        .where(
          (c) =>
              c.transcriptionStatus == ChunkTranscriptionStatus.belum ||
              c.transcriptionStatus == ChunkTranscriptionStatus.gagal,
        )
        .toList();
    if (pending.isEmpty) return;

    setState(() => _runningBatch = true);
    try {
      for (var i = 0; i < pending.length; i++) {
        if (!mounted) break;
        if (i > 0) {
          // Small pacing pause to reduce free-tier RPM spikes between chunks.
          await Future<void>.delayed(const Duration(seconds: 2));
          if (!mounted) break;
        }
        await _transcribeSingle(pending[i]);
      }
    } finally {
      if (mounted) setState(() => _runningBatch = false);
    }
  }

  Future<void> _mergeAndProceed(
    GuidanceSession session,
    List<LocalAudioChunk> chunks,
  ) async {
    final user = ref.read(authStateProvider).asData?.value;
    if (user == null) return;

    final merged = mergeChunkTranscripts(chunks);
    if (merged.isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('Belum ada potongan yang selesai ditranskripsi.'),
        ),
      );
      return;
    }

    setState(() => _merging = true);
    try {
      final nextStatus = session.status == SessionStatus.draf
          ? SessionStatus.ditranskripsi
          : session.status;
      await ref.read(sessionRepositoryProvider).updateSession(
            user.uid,
            session.copyWith(transkrip: merged, status: nextStatus),
          );
      if (mounted) {
        context.push('/session/${session.id}/correct');
      }
    } catch (_) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('Gagal menyimpan transkrip gabungan.')),
        );
      }
    } finally {
      if (mounted) setState(() => _merging = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final sessionsAsync = ref.watch(sessionsStreamProvider);
    final chunksAsync = ref.watch(sessionAudioChunksProvider(widget.sessionId));
    final modelName = ref.watch(geminiAiServiceProvider).activeTranscriptionModel;

    return Scaffold(
      appBar: AppBar(
        title: const Text('Transkripsi AI (Tahap 1)'),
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

          return chunksAsync.when(
            loading: () => const Center(child: CircularProgressIndicator()),
            error: (err, _) => Padding(
              padding: const EdgeInsets.all(16),
              child: BimoraEmptyState(
                title: 'Gagal membaca potongan audio lokal',
                description: err.toString(),
                color: BimoraColors.coral,
              ),
            ),
            data: (chunks) {
              if (chunks.isEmpty) {
                return Padding(
                  padding: const EdgeInsets.all(16),
                  child: BimoraEmptyState(
                    title: 'Belum ada potongan audio',
                    description:
                        'Rekam atau impor audio terlebih dahulu di tab Audio sebelum menjalankan transkripsi.',
                    icon: Icons.mic_off_outlined,
                    action: BimoraButton(
                      label: 'Kembali',
                      compact: true,
                      onPressed: () => context.pop(),
                    ),
                  ),
                );
              }

              final completedCount = chunks
                  .where(
                    (c) =>
                        c.transcriptionStatus == ChunkTranscriptionStatus.selesai,
                  )
                  .length;
              final pendingCount = chunks.length - completedCount;
              final progress = completedCount / chunks.length;
              final isBusy = _runningBatch || _runningChunkId != null;

              return ListView(
                padding: const EdgeInsets.all(16),
                children: [
                  BimoraProgressCard(
                    title: 'Progres Transkripsi',
                    progress: progress,
                    subtitle:
                        '$completedCount dari ${chunks.length} potongan selesai · Model $modelName',
                  ),
                  const SizedBox(height: 12),
                  BimoraCard(
                    color: BimoraColors.lavenderMist,
                    shadowOffset: 3,
                    padding: const EdgeInsets.all(12),
                    child: const Text(
                      'Audio dikirim per potongan ke Gemini Developer API (paket Spark). Hindari mengunggah diskusi yang bersifat rahasia/NDA.',
                      style: TextStyle(fontSize: 12, fontWeight: FontWeight.w600),
                    ),
                  ),
                  const SizedBox(height: 14),
                  if (pendingCount > 0) ...[
                    BimoraButton(
                      key: const Key('transcribe_all_button'),
                      label: _runningBatch
                          ? 'Memproses Potongan...'
                          : 'Transkripsi Semua ($pendingCount belum)',
                      icon: Icons.auto_awesome_outlined,
                      expand: true,
                      loading: _runningBatch,
                      onPressed: isBusy ? null : () => _transcribeAllPending(chunks),
                    ),
                    const SizedBox(height: 14),
                  ],
                  for (final chunk in chunks) ...[
                    _ChunkTranscriptionTile(
                      chunk: chunk,
                      errorText: chunk.id != null ? _chunkErrors[chunk.id!] : null,
                      isBusy: isBusy,
                      onRun: () => _transcribeSingle(chunk),
                    ),
                    const SizedBox(height: 10),
                  ],
                  const SizedBox(height: 8),
                  BimoraButton(
                    key: const Key('merge_and_correct_button'),
                    label: completedCount == chunks.length
                        ? 'Gabung & Koreksi Transkrip'
                        : 'Gabung $completedCount Potongan Selesai & Koreksi',
                    icon: Icons.edit_note_outlined,
                    color: completedCount > 0
                        ? BimoraColors.purpleAction
                        : BimoraColors.lavenderMist,
                    expand: true,
                    loading: _merging,
                    onPressed: (completedCount == 0 || isBusy)
                        ? null
                        : () => _mergeAndProceed(session, chunks),
                  ),
                  const SizedBox(height: 24),
                ],
              );
            },
          );
        },
      ),
    );
  }
}

class _ChunkTranscriptionTile extends StatelessWidget {
  const _ChunkTranscriptionTile({
    required this.chunk,
    required this.errorText,
    required this.isBusy,
    required this.onRun,
  });

  final LocalAudioChunk chunk;
  final String? errorText;
  final bool isBusy;
  final VoidCallback onRun;

  @override
  Widget build(BuildContext context) {
    final (badgeLabel, badgeColor) = switch (chunk.transcriptionStatus) {
      ChunkTranscriptionStatus.belum => ('MENUNGGU', BimoraColors.lavenderMist),
      ChunkTranscriptionStatus.proses => ('MEMPROSES...', BimoraColors.lavender),
      ChunkTranscriptionStatus.selesai => ('SELESAI', BimoraColors.mint),
      ChunkTranscriptionStatus.gagal => ('GAGAL', BimoraColors.coral),
    };

    final actionLabel = switch (chunk.transcriptionStatus) {
      ChunkTranscriptionStatus.gagal => 'Ulangi',
      ChunkTranscriptionStatus.selesai => 'Proses Ulang',
      _ => 'Proses',
    };

    return BimoraCard(
      shadowOffset: 3,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      'Potongan ${chunk.urutan}',
                      style: Theme.of(context).textTheme.titleMedium,
                    ),
                    const SizedBox(height: 2),
                    Text(
                      '${formatMMSS(chunk.durasiDetik)} · ${formatBytesReadable(chunk.ukuranBytes)} · offset +${formatMMSS(chunk.offsetMulaiDetik)}',
                      style: Theme.of(context).textTheme.labelSmall,
                    ),
                  ],
                ),
              ),
              BimoraTagBadge(label: badgeLabel, backgroundColor: badgeColor),
            ],
          ),
          if (errorText != null) ...[
            const SizedBox(height: 8),
            Text(
              errorText!,
              style: const TextStyle(
                fontSize: 12,
                fontWeight: FontWeight.w700,
                color: BimoraColors.errorText,
              ),
            ),
          ] else if (chunk.transcriptionStatus == ChunkTranscriptionStatus.selesai &&
              (chunk.transcriptText ?? '').isNotEmpty) ...[
            const SizedBox(height: 8),
            Text(
              chunk.transcriptText!.trim(),
              maxLines: 2,
              overflow: TextOverflow.ellipsis,
              style: Theme.of(context).textTheme.bodyMedium?.copyWith(
                    fontSize: 13,
                    color: BimoraColors.textSecondary,
                  ),
            ),
          ],
          const SizedBox(height: 10),
          Align(
            alignment: Alignment.centerRight,
            child: BimoraButton(
              label: actionLabel,
              compact: true,
              color: chunk.transcriptionStatus == ChunkTranscriptionStatus.gagal
                  ? BimoraColors.lemon
                  : BimoraColors.white,
              foregroundColor: BimoraColors.ink,
              loading: chunk.transcriptionStatus == ChunkTranscriptionStatus.proses,
              onPressed: isBusy ? null : onRun,
            ),
          ),
        ],
      ),
    );
  }
}
