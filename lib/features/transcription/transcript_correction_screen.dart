import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../app/theme.dart';
import '../../core/strings.dart';
import '../../data/local/audio_chunk.dart';
import '../../data/local/audio_chunk_db.dart';
import '../../data/models/guidance_session.dart';
import '../../data/repositories/auth_repository.dart';
import '../../data/repositories/session_repository.dart';
import '../../shared/widgets/bimora_components.dart';
import '../recording/audio_player_controller.dart';
import '../recording/mini_audio_player.dart';
import 'ai_prompts.dart';

class TranscriptCorrectionScreen extends ConsumerStatefulWidget {
  const TranscriptCorrectionScreen({super.key, required this.sessionId});

  final String sessionId;

  @override
  ConsumerState<TranscriptCorrectionScreen> createState() =>
      _TranscriptCorrectionScreenState();
}

class _TranscriptCorrectionScreenState
    extends ConsumerState<TranscriptCorrectionScreen> {
  final _editorCtrl = TextEditingController();
  bool _initializedText = false;
  bool _fullEditorMode = false;
  bool _saving = false;

  @override
  void dispose() {
    _editorCtrl.dispose();
    super.dispose();
  }

  void _syncInitialTranscript(GuidanceSession session) {
    if (_initializedText) return;
    _editorCtrl.text = session.transkrip;
    _initializedText = true;
  }

  Future<void> _editSingleSegment(int segmentIndex) async {
    final lines = _editorCtrl.text
        .split('\n')
        .map((l) => l.trim())
        .where((l) => l.isNotEmpty)
        .toList();
    if (segmentIndex < 0 || segmentIndex >= lines.length) return;

    final lineCtrl = TextEditingController(text: lines[segmentIndex]);
    final updatedLine = await showDialog<String>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        backgroundColor: BimoraColors.ivory,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(12),
          side: const BorderSide(color: BimoraColors.ink, width: 2),
        ),
        title: const Text(
          'Koreksi Baris Transkrip',
          style: TextStyle(fontWeight: FontWeight.w800),
        ),
        content: TextField(
          controller: lineCtrl,
          maxLines: 5,
          autofocus: true,
          decoration: const InputDecoration(
            hintText: 'Perbaiki istilah teknis, nama, atau [tidak jelas]...',
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(dialogContext),
            child: const Text(BimoraStrings.cancel),
          ),
          BimoraButton(
            label: BimoraStrings.save,
            compact: true,
            onPressed: () => Navigator.pop(dialogContext, lineCtrl.text.trim()),
          ),
        ],
      ),
    );
    lineCtrl.dispose();

    if (updatedLine != null) {
      lines[segmentIndex] = updatedLine;
      setState(() {
        _editorCtrl.text = lines.where((l) => l.isNotEmpty).join('\n\n');
      });
    }
  }

  Future<void> _saveCorrection(
    GuidanceSession session, {
    required bool goToSummary,
  }) async {
    final user = ref.read(authStateProvider).asData?.value;
    if (user == null) return;

    final text = _editorCtrl.text.trim();
    if (text.isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Transkrip tidak boleh kosong.')),
      );
      return;
    }

    setState(() => _saving = true);
    try {
      final nextStatus = (session.status == SessionStatus.draf ||
              session.status == SessionStatus.ditranskripsi)
          ? SessionStatus.dikoreksi
          : session.status;
      await ref.read(sessionRepositoryProvider).updateSession(
            user.uid,
            session.copyWith(transkrip: text, status: nextStatus),
          );
      if (!mounted) return;
      if (goToSummary) {
        context.push('/session/${session.id}/summarize?auto=1');
      } else {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('Koreksi transkrip disimpan.')),
        );
        if (context.canPop()) context.pop();
      }
    } catch (_) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('Gagal menyimpan koreksi transkrip.')),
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

    return Scaffold(
      appBar: AppBar(
        title: const Text('Koreksi Transkrip'),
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

          _syncInitialTranscript(session);
          final unclearCount = countUnclearMarkers(_editorCtrl.text);
          final segments = parseTranscriptSegments(_editorCtrl.text);

          return Column(
            children: [
              Padding(
                padding: const EdgeInsets.fromLTRB(16, 12, 16, 8),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    Row(
                      children: [
                        Expanded(
                          child: BimoraTagBadge(
                            label: unclearCount > 0
                                ? '$unclearCount BAGIAN [TIDAK JELAS]'
                                : 'TIDAK ADA [TIDAK JELAS]',
                            backgroundColor: unclearCount > 0
                                ? BimoraColors.lemon
                                : BimoraColors.mint,
                          ),
                        ),
                        const SizedBox(width: 8),
                        BimoraButton(
                          label: _fullEditorMode ? 'Mode Segmen' : 'Editor Penuh',
                          compact: true,
                          color: BimoraColors.white,
                          foregroundColor: BimoraColors.ink,
                          onPressed: () => setState(
                            () => _fullEditorMode = !_fullEditorMode,
                          ),
                        ),
                      ],
                    ),
                  ],
                ),
              ),
              Expanded(
                child: _fullEditorMode
                    ? Padding(
                        padding: const EdgeInsets.fromLTRB(16, 4, 16, 12),
                        child: TextField(
                          controller: _editorCtrl,
                          maxLines: null,
                          expands: true,
                          textAlignVertical: TextAlignVertical.top,
                          decoration: const InputDecoration(
                            hintText: 'Sunting transkrip di sini...',
                          ),
                          onChanged: (_) => setState(() {}),
                        ),
                      )
                    : segments.isEmpty
                        ? const Padding(
                            padding: EdgeInsets.all(16),
                            child: BimoraEmptyState(
                              title: 'Transkrip masih kosong',
                              description:
                                  'Beralih ke Editor Penuh untuk mengetik atau jalankan transkripsi AI terlebih dahulu.',
                              color: BimoraColors.lavenderMist,
                            ),
                          )
                        : ListView.separated(
                            padding: const EdgeInsets.fromLTRB(16, 4, 16, 16),
                            itemCount: segments.length,
                            separatorBuilder: (_, _) =>
                                const SizedBox(height: 10),
                            itemBuilder: (context, index) {
                              final seg = segments[index];
                              return BimoraCard(
                                shadowOffset: 3,
                                color: seg.hasUnclear
                                    ? BimoraColors.lemon
                                    : BimoraColors.white,
                                padding: const EdgeInsets.all(12),
                                child: Column(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    Row(
                                      children: [
                                        if (seg.timestampSeconds != null)
                                          BimoraButton(
                                            label:
                                                'Putar ${seg.timestampLabel}',
                                            icon: Icons.play_arrow,
                                            compact: true,
                                            color: BimoraColors.lavenderMist,
                                            foregroundColor: BimoraColors.ink,
                                            onPressed: chunks.isEmpty
                                                ? null
                                                : () => ref
                                                    .read(
                                                      audioPlayerControllerProvider
                                                          .notifier,
                                                    )
                                                    .playAtSessionSecond(
                                                      chunks,
                                                      seg.timestampSeconds!,
                                                      label: seg.rawLine,
                                                    ),
                                          )
                                        else
                                          const SizedBox.shrink(),
                                        const Spacer(),
                                        BimoraButton(
                                          label: 'Ubah',
                                          icon: Icons.edit_outlined,
                                          compact: true,
                                          color: BimoraColors.white,
                                          foregroundColor: BimoraColors.ink,
                                          onPressed: () =>
                                              _editSingleSegment(seg.index),
                                        ),
                                      ],
                                    ),
                                    const SizedBox(height: 8),
                                    Text(
                                      seg.rawLine,
                                      style: Theme.of(context)
                                          .textTheme
                                          .bodyMedium,
                                    ),
                                  ],
                                ),
                              );
                            },
                          ),
              ),
              Container(
                padding: const EdgeInsets.fromLTRB(16, 10, 16, 12),
                decoration: const BoxDecoration(
                  color: BimoraColors.ivory,
                  border: Border(
                    top: BorderSide(color: BimoraColors.ink, width: 2),
                  ),
                ),
                child: SafeArea(
                  top: false,
                  child: Row(
                    children: [
                      Expanded(
                        child: BimoraButton(
                          label: 'Simpan Saja',
                          color: BimoraColors.white,
                          foregroundColor: BimoraColors.ink,
                          compact: true,
                          onPressed: _saving
                              ? null
                              : () => _saveCorrection(
                                    session,
                                    goToSummary: false,
                                  ),
                        ),
                      ),
                      const SizedBox(width: 10),
                      Expanded(
                        flex: 2,
                        child: BimoraButton(
                          key: const Key('save_and_summarize_button'),
                          label: 'Lanjut Rangkum AI',
                          icon: Icons.auto_awesome_outlined,
                          compact: true,
                          loading: _saving,
                          onPressed: () =>
                              _saveCorrection(session, goToSummary: true),
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ],
          );
        },
      ),
      bottomNavigationBar: const MiniAudioPlayerBar(),
    );
  }
}
