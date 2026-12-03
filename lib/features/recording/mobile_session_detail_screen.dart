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
import '../sessions/session_detail_screen.dart';
import 'audio_import_service.dart';
import 'audio_player_controller.dart';
import 'mini_audio_player.dart';

class MobileSessionDetailScreen extends ConsumerStatefulWidget {
  const MobileSessionDetailScreen({
    super.key,
    required this.sessionId,
    this.initialTabIndex = 0,
  });

  final String sessionId;
  final int initialTabIndex;

  @override
  ConsumerState<MobileSessionDetailScreen> createState() =>
      _MobileSessionDetailScreenState();
}

class _MobileSessionDetailScreenState
    extends ConsumerState<MobileSessionDetailScreen> {
  bool _importing = false;

  Future<void> _importAudio(GuidanceSession session) async {
    final user = ref.read(authStateProvider).asData?.value;
    if (user == null) return;
    setState(() => _importing = true);
    try {
      final count = await ref
          .read(audioImportServiceProvider)
          .pickAndImportForSession(uid: user.uid, session: session);
      if (mounted && count > 0) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('$count potongan audio berhasil diimpor.')),
        );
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
      if (mounted) setState(() => _importing = false);
    }
  }

  Future<void> _deleteLocalChunk(
    GuidanceSession session,
    LocalAudioChunk chunk,
  ) async {
    if (chunk.id == null) return;
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        backgroundColor: BimoraColors.ivory,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(12),
          side: const BorderSide(color: BimoraColors.ink, width: 2),
        ),
        title: Text(
          'Hapus Potongan ${chunk.urutan}?',
          style: const TextStyle(fontWeight: FontWeight.w800),
        ),
        content: const Text(
          'Berkas audio lokal untuk potongan ini akan dihapus permanen dari HP.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(dialogContext, false),
            child: const Text(BimoraStrings.cancel),
          ),
          BimoraButton(
            label: BimoraStrings.delete,
            compact: true,
            color: BimoraColors.coral,
            foregroundColor: BimoraColors.ink,
            onPressed: () => Navigator.pop(dialogContext, true),
          ),
        ],
      ),
    );
    if (confirmed != true) return;

    final user = ref.read(authStateProvider).asData?.value;
    if (user == null) return;

    final player = ref.read(audioPlayerControllerProvider);
    if (player.activeChunk?.id == chunk.id) {
      await ref.read(audioPlayerControllerProvider.notifier).close();
    }

    final chunkRepo = ref.read(audioChunkRepositoryProvider);
    await chunkRepo.deleteChunk(chunk.id!, deleteLocalFile: true);
    final remaining = await chunkRepo.getChunksForSession(session.id);
    await ref.read(sessionRepositoryProvider).updateSession(
          user.uid,
          session.copyWith(audio: remaining.map((c) => c.toAudioRef()).toList()),
        );
  }

  Future<void> _playAtSecond(
    List<LocalAudioChunk> chunks,
    int seconds,
    String label,
  ) async {
    if (chunks.isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('Belum ada berkas audio lokal di perangkat ini.'),
        ),
      );
      return;
    }
    await ref
        .read(audioPlayerControllerProvider.notifier)
        .playAtSessionSecond(chunks, seconds, label: label);
  }

  @override
  Widget build(BuildContext context) {
    final sessionsAsync = ref.watch(sessionsStreamProvider);
    final chunksAsync = ref.watch(sessionAudioChunksProvider(widget.sessionId));
    final localChunks = chunksAsync.asData?.value ?? const <LocalAudioChunk>[];

    return Scaffold(
      appBar: AppBar(
        title: const Text('Detail Catatan'),
        bottom: const PreferredSize(
          preferredSize: Size.fromHeight(2),
          child: Divider(height: 2, thickness: 2, color: BimoraColors.ink),
        ),
      ),
      body: sessionsAsync.when(
        loading: () => const Center(child: CircularProgressIndicator()),
        error: (err, _) => Padding(
          padding: const EdgeInsets.all(20),
          child: BimoraEmptyState(
            title: BimoraStrings.loadErrorTitle,
            description: err.toString(),
            icon: Icons.error_outline,
            color: BimoraColors.coral,
          ),
        ),
        data: (sessions) {
          final match = sessions.where((s) => s.id == widget.sessionId).toList();
          if (match.isEmpty) {
            return const Padding(
              padding: EdgeInsets.all(20),
              child: BimoraEmptyState(
                title: 'Catatan tidak ditemukan',
                description: 'Catatan ini mungkin sudah dihapus.',
                icon: Icons.search_off,
              ),
            );
          }
          final session = match.first;
          return SessionDetailContent(
            session: session,
            isWebReader: false,
            initialTabIndex: widget.initialTabIndex,
            summaryActionBar: session.transkrip.trim().isNotEmpty
                ? BimoraButton(
                    label: session.ringkasan.isEmpty
                        ? 'Rangkum dengan Gemini AI'
                        : 'Rangkum Ulang dengan AI',
                    icon: Icons.auto_awesome_outlined,
                    compact: true,
                    expand: true,
                    onPressed: () => context.push('/session/${session.id}/summarize'),
                  )
                : null,
            transcriptActionBar: (session.transkrip.trim().isNotEmpty ||
                    localChunks.isNotEmpty)
                ? Wrap(
                    spacing: 8,
                    runSpacing: 8,
                    children: [
                      if (localChunks.isNotEmpty)
                        BimoraButton(
                          label: 'Transkripsi AI',
                          icon: Icons.auto_awesome_outlined,
                          compact: true,
                          onPressed: () =>
                              context.push('/session/${session.id}/transcribe'),
                        ),
                      if (session.transkrip.trim().isNotEmpty)
                        BimoraButton(
                          label: 'Koreksi Transkrip',
                          icon: Icons.edit_note_outlined,
                          color: BimoraColors.lemon,
                          foregroundColor: BimoraColors.ink,
                          compact: true,
                          onPressed: () =>
                              context.push('/session/${session.id}/correct'),
                        ),
                      if (session.transkrip.trim().isNotEmpty)
                        BimoraButton(
                          label: 'Rangkum AI',
                          icon: Icons.summarize_outlined,
                          color: BimoraColors.white,
                          foregroundColor: BimoraColors.ink,
                          compact: true,
                          onPressed: () =>
                              context.push('/session/${session.id}/summarize'),
                        ),
                    ],
                  )
                : null,
            onPlayTimestamp: (sec, label) =>
                _playAtSecond(localChunks, sec, label),
            onEdit: () => context.push('/session/${session.id}/edit'),
            onBeforeDelete: () async {
              await ref.read(audioPlayerControllerProvider.notifier).close();
              await ref
                  .read(audioChunkRepositoryProvider)
                  .deleteChunksForSession(session.id, deleteLocalFiles: true);
            },
            onDeleted: () {
              if (context.canPop()) {
                context.pop();
              } else {
                context.go('/');
              }
            },
            audioTabContent: _AudioTabView(
              session: session,
              chunksAsync: chunksAsync,
              importing: _importing,
              onRecordMore: () => context.push('/session/${session.id}/record'),
              onImportAudio: () => _importAudio(session),
              onTranscribe: () =>
                  context.push('/session/${session.id}/transcribe'),
              onPlayChunk: (chunk) => ref
                  .read(audioPlayerControllerProvider.notifier)
                  .playChunk(chunk, label: session.topik),
              onDeleteChunk: (chunk) => _deleteLocalChunk(session, chunk),
            ),
          );
        },
      ),
      bottomNavigationBar: const MiniAudioPlayerBar(),
    );
  }
}

class _AudioTabView extends StatelessWidget {
  const _AudioTabView({
    required this.session,
    required this.chunksAsync,
    required this.importing,
    required this.onRecordMore,
    required this.onImportAudio,
    required this.onTranscribe,
    required this.onPlayChunk,
    required this.onDeleteChunk,
  });

  final GuidanceSession session;
  final AsyncValue<List<LocalAudioChunk>> chunksAsync;
  final bool importing;
  final VoidCallback onRecordMore;
  final VoidCallback onImportAudio;
  final VoidCallback onTranscribe;
  final ValueChanged<LocalAudioChunk> onPlayChunk;
  final ValueChanged<LocalAudioChunk> onDeleteChunk;

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Row(
          children: [
            Expanded(
              child: BimoraButton(
                label: 'Rekam Audio',
                icon: Icons.mic_none_outlined,
                compact: true,
                onPressed: importing ? null : onRecordMore,
              ),
            ),
            const SizedBox(width: 10),
            Expanded(
              child: BimoraButton(
                label: 'Impor File',
                icon: Icons.audio_file_outlined,
                color: BimoraColors.lemon,
                foregroundColor: BimoraColors.ink,
                compact: true,
                loading: importing,
                onPressed: onImportAudio,
              ),
            ),
          ],
        ),
        const SizedBox(height: 14),
        chunksAsync.when(
          loading: () => const Center(
            child: Padding(
              padding: EdgeInsets.all(24),
              child: CircularProgressIndicator(),
            ),
          ),
          error: (err, _) => BimoraEmptyState(
            title: 'Gagal membaca daftar audio lokal',
            description: err.toString(),
            icon: Icons.error_outline,
            color: BimoraColors.coral,
          ),
          data: (chunks) {
            if (chunks.isEmpty) {
              return const BimoraEmptyState(
                title: 'Belum ada rekaman audio',
                description:
                    'Rekam percakapan langsung dari HP atau impor file audio dari perekam bawaan.',
                icon: Icons.mic_off_outlined,
                color: BimoraColors.lavenderMist,
              );
            }

            return Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                BimoraButton(
                  key: const Key('open_transcription_button'),
                  label: 'Transkripsi AI (${chunks.length} potongan)',
                  icon: Icons.auto_awesome_outlined,
                  expand: true,
                  onPressed: onTranscribe,
                ),
                const SizedBox(height: 12),
                for (final chunk in chunks) ...[
                  BimoraCard(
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
                                    style:
                                        Theme.of(context).textTheme.titleMedium,
                                  ),
                                  const SizedBox(height: 2),
                                  Text(
                                    '${formatMMSS(chunk.durasiDetik)} · ${formatBytesReadable(chunk.ukuranBytes)} · mulai ${formatMMSS(chunk.offsetMulaiDetik)}',
                                    style:
                                        Theme.of(context).textTheme.labelSmall,
                                  ),
                                ],
                              ),
                            ),
                            BimoraTagBadge(
                              label: chunk.isBackedUp
                                  ? 'TERCADANG'
                                  : 'LOKAL DI HP',
                              backgroundColor: chunk.isBackedUp
                                  ? BimoraColors.mint
                                  : BimoraColors.lemon,
                            ),
                          ],
                        ),
                        const SizedBox(height: 12),
                        Row(
                          children: [
                            Expanded(
                              child: BimoraButton(
                                label: 'Putar',
                                icon: Icons.play_arrow,
                                color: BimoraColors.white,
                                foregroundColor: BimoraColors.ink,
                                compact: true,
                                onPressed: () => onPlayChunk(chunk),
                              ),
                            ),
                            const SizedBox(width: 8),
                            BimoraButton(
                              label: 'Hapus',
                              icon: Icons.delete_outline,
                              color: BimoraColors.coral,
                              foregroundColor: BimoraColors.ink,
                              compact: true,
                              onPressed: () => onDeleteChunk(chunk),
                            ),
                          ],
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(height: 10),
                ],
                Text(
                  'Audio disimpan di penyimpanan internal HP. Pencadangan ke Google Drive tersedia di tahap berikutnya.',
                  style: Theme.of(context).textTheme.labelSmall,
                ),
              ],
            );
          },
        ),
      ],
    );
  }
}
