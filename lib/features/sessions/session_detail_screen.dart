import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../app/theme.dart';
import '../../core/session_utils.dart';
import '../../core/strings.dart';
import '../../data/models/guidance_session.dart';
import '../../data/repositories/auth_repository.dart';
import '../../data/repositories/session_repository.dart';
import '../../shared/widgets/bimora_components.dart';

class SessionDetailScreen extends ConsumerWidget {
  const SessionDetailScreen({
    super.key,
    required this.sessionId,
    required this.isWebReader,
    this.onEdit,
    this.onDeleted,
  });

  final String sessionId;
  final bool isWebReader;
  final VoidCallback? onEdit;
  final VoidCallback? onDeleted;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final sessionsAsync = ref.watch(sessionsStreamProvider);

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
          final match = sessions.where((s) => s.id == sessionId).toList();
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
          return SessionDetailContent(
            session: match.first,
            isWebReader: isWebReader,
            onEdit: onEdit,
            onDeleted: onDeleted,
          );
        },
      ),
    );
  }
}

class SessionDetailContent extends ConsumerStatefulWidget {
  const SessionDetailContent({
    super.key,
    required this.session,
    required this.isWebReader,
    this.initialTabIndex = 0,
    this.summaryActionBar,
    this.transcriptActionBar,
    this.audioTabContent,
    this.onPlayTimestamp,
    this.onEdit,
    this.onBeforeDelete,
    this.onDeleted,
  });

  final GuidanceSession session;
  final bool isWebReader;
  final int initialTabIndex;
  final Widget? summaryActionBar;
  final Widget? transcriptActionBar;
  final Widget? audioTabContent;
  final void Function(int seconds, String label)? onPlayTimestamp;
  final VoidCallback? onEdit;
  final Future<void> Function()? onBeforeDelete;
  final VoidCallback? onDeleted;

  @override
  ConsumerState<SessionDetailContent> createState() =>
      _SessionDetailContentState();
}

class _SessionDetailContentState extends ConsumerState<SessionDetailContent> {
  late int _tabIndex;
  bool _deleting = false;

  bool get _hasAudioTab => widget.audioTabContent != null;

  @override
  void initState() {
    super.initState();
    final maxTab = _hasAudioTab ? 3 : 2;
    _tabIndex = widget.initialTabIndex.clamp(0, maxTab);
  }

  Future<void> _copyMarkdown() async {
    final md = formatSessionAsMarkdown(widget.session);
    await Clipboard.setData(ClipboardData(text: md));
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(
      const SnackBar(content: Text(BimoraStrings.markdownCopied)),
    );
  }

  Future<void> _toggleRevision(String revisionId) async {
    final user = ref.read(authStateProvider).asData?.value;
    if (user == null) return;
    try {
      await ref
          .read(sessionRepositoryProvider)
          .toggleRevision(user.uid, widget.session, revisionId);
    } catch (_) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('Gagal memperbarui status tindak lanjut.')),
        );
      }
    }
  }

  Future<void> _confirmDelete() async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        backgroundColor: BimoraColors.ivory,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(12),
          side: const BorderSide(color: BimoraColors.ink, width: 2),
        ),
        title: const Text(
          BimoraStrings.deleteSessionConfirmTitle,
          style: TextStyle(fontWeight: FontWeight.w800),
        ),
        content: const Text(BimoraStrings.deleteSessionConfirmDesc),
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
    setState(() => _deleting = true);
    try {
      await widget.onBeforeDelete?.call();
      await ref
          .read(sessionRepositoryProvider)
          .deleteSession(user.uid, widget.session.id);
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('Catatan dihapus.')),
        );
        widget.onDeleted?.call();
      }
    } catch (_) {
      if (mounted) {
        setState(() => _deleting = false);
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('Gagal menghapus catatan.')),
        );
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final session = widget.session;
    final metaParts = <String>[
      formatDateId(session.tanggal),
      if (session.dosen.isNotEmpty) session.dosen,
      if (session.bab.isNotEmpty) session.bab,
    ];

    return SelectionArea(
      child: ListView(
        padding: const EdgeInsets.all(16),
        children: [
          BimoraCard(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Wrap(
                  spacing: 8,
                  runSpacing: 6,
                  crossAxisAlignment: WrapCrossAlignment.center,
                  children: [
                    BimoraStatusBadge(status: session.status),
                    if (session.bab.isNotEmpty)
                      BimoraTagBadge(
                        label: session.bab,
                        backgroundColor: BimoraColors.lavenderMist,
                      ),
                  ],
                ),
                const SizedBox(height: 10),
                Text(
                  session.topik,
                  style: Theme.of(context).textTheme.headlineMedium,
                ),
                const SizedBox(height: 4),
                Text(
                  metaParts.join(' · '),
                  style: Theme.of(context).textTheme.labelSmall,
                ),
                const SizedBox(height: 14),
                Wrap(
                  spacing: 8,
                  runSpacing: 8,
                  children: [
                    BimoraButton(
                      key: const Key('copy_markdown_button'),
                      label: BimoraStrings.copyMarkdown,
                      icon: Icons.copy_outlined,
                      color: BimoraColors.lemon,
                      foregroundColor: BimoraColors.ink,
                      compact: true,
                      onPressed: _copyMarkdown,
                    ),
                    if (!widget.isWebReader && widget.onEdit != null)
                      BimoraButton(
                        label: BimoraStrings.edit,
                        icon: Icons.edit_outlined,
                        color: BimoraColors.white,
                        foregroundColor: BimoraColors.ink,
                        compact: true,
                        onPressed: widget.onEdit,
                      ),
                    if (!widget.isWebReader)
                      BimoraButton(
                        label: BimoraStrings.delete,
                        icon: Icons.delete_outline,
                        color: BimoraColors.coral,
                        foregroundColor: BimoraColors.ink,
                        compact: true,
                        loading: _deleting,
                        onPressed: _confirmDelete,
                      ),
                  ],
                ),
              ],
            ),
          ),
          const SizedBox(height: 16),
          Row(
            children: [
              _SegmentTab(
                label: BimoraStrings.tabSummary,
                selected: _tabIndex == 0,
                onTap: () => setState(() => _tabIndex = 0),
              ),
              const SizedBox(width: 6),
              _SegmentTab(
                label: BimoraStrings.tabTranscript,
                selected: _tabIndex == 1,
                onTap: () => setState(() => _tabIndex = 1),
              ),
              const SizedBox(width: 6),
              _SegmentTab(
                label:
                    '${BimoraStrings.tabRevisions} (${session.pendingRevisionCount})',
                selected: _tabIndex == 2,
                onTap: () => setState(() => _tabIndex = 2),
              ),
              if (_hasAudioTab) ...[
                const SizedBox(width: 6),
                _SegmentTab(
                  label: 'Audio',
                  selected: _tabIndex == 3,
                  onTap: () => setState(() => _tabIndex = 3),
                ),
              ],
            ],
          ),
          const SizedBox(height: 16),
          if (_tabIndex == 0) ...[
            if (widget.summaryActionBar != null) ...[
              widget.summaryActionBar!,
              const SizedBox(height: 12),
            ],
            _SummaryTabView(
              summary: session.ringkasan,
              onPlayTimestamp: widget.onPlayTimestamp,
            ),
          ],
          if (_tabIndex == 1) ...[
            if (widget.transcriptActionBar != null) ...[
              widget.transcriptActionBar!,
              const SizedBox(height: 12),
            ],
            _TranscriptTabView(transcript: session.transkrip),
          ],
          if (_tabIndex == 2)
            _RevisionsTabView(
              revisions: session.revisi,
              onToggle: _toggleRevision,
              onPlayTimestamp: widget.onPlayTimestamp,
            ),
          if (_tabIndex == 3 && _hasAudioTab) widget.audioTabContent!,
          if (widget.isWebReader) ...[
            const SizedBox(height: 20),
            Text(
              BimoraStrings.webReaderNote,
              style: Theme.of(context).textTheme.labelSmall,
            ),
          ],
        ],
      ),
    );
  }
}

class _SegmentTab extends StatelessWidget {
  const _SegmentTab({
    required this.label,
    required this.selected,
    required this.onTap,
  });

  final String label;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return Expanded(
      child: Material(
        color: selected ? BimoraColors.purpleAction : BimoraColors.white,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(8),
          side: const BorderSide(color: BimoraColors.ink, width: 2),
        ),
        clipBehavior: Clip.antiAlias,
        child: InkWell(
          onTap: onTap,
          child: Container(
            constraints: const BoxConstraints(minHeight: 44),
            padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 8),
            alignment: Alignment.center,
            child: Text(
              label,
              overflow: TextOverflow.ellipsis,
              style: TextStyle(
                fontSize: 12,
                fontWeight: FontWeight.w800,
                color: selected ? BimoraColors.white : BimoraColors.ink,
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class _TimestampPill extends StatelessWidget {
  const _TimestampPill({
    required this.seconds,
    required this.label,
    this.onPlay,
  });

  final int seconds;
  final String label;
  final void Function(int seconds, String label)? onPlay;

  @override
  Widget build(BuildContext context) {
    final text = formatMMSS(seconds);
    if (onPlay == null) {
      return BimoraTagBadge(
        label: text,
        backgroundColor: BimoraColors.lavenderMist,
      );
    }

    return Semantics(
      button: true,
      label: 'Putar audio dari $text',
      child: Material(
        color: BimoraColors.lavenderMist,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(6),
          side: const BorderSide(color: BimoraColors.ink, width: 1.8),
        ),
        clipBehavior: Clip.antiAlias,
        child: InkWell(
          onTap: () => onPlay!(seconds, label),
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                const Icon(Icons.play_arrow, size: 14, color: BimoraColors.ink),
                const SizedBox(width: 2),
                Text(
                  text,
                  style: const TextStyle(
                    fontSize: 11,
                    fontWeight: FontWeight.w800,
                    color: BimoraColors.ink,
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class _SummaryTabView extends StatelessWidget {
  const _SummaryTabView({
    required this.summary,
    this.onPlayTimestamp,
  });

  final SessionSummary summary;
  final void Function(int seconds, String label)? onPlayTimestamp;

  @override
  Widget build(BuildContext context) {
    if (summary.isEmpty) {
      return const BimoraEmptyState(
        title: 'Belum ada ringkasan',
        description:
            'Tambahkan ringkasan singkat, poin bahasan, atau keputusan pada catatan ini.',
        icon: Icons.notes_outlined,
        color: BimoraColors.lavenderMist,
      );
    }

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        if (summary.singkat.trim().isNotEmpty) ...[
          BimoraCard(
            color: BimoraColors.lavenderMist,
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  BimoraStrings.shortSummaryLabel,
                  style: Theme.of(context).textTheme.labelLarge,
                ),
                const SizedBox(height: 6),
                Text(
                  summary.singkat.trim(),
                  style: Theme.of(context).textTheme.bodyMedium,
                ),
              ],
            ),
          ),
          const SizedBox(height: 12),
        ],
        if (summary.poinBahasan.isNotEmpty) ...[
          _PointsCard(
            title: BimoraStrings.discussionPointsLabel,
            points: summary.poinBahasan,
            onPlayTimestamp: onPlayTimestamp,
          ),
          const SizedBox(height: 12),
        ],
        if (summary.keputusan.isNotEmpty) ...[
          _PointsCard(
            title: BimoraStrings.decisionsLabel,
            points: summary.keputusan,
            onPlayTimestamp: onPlayTimestamp,
          ),
          const SizedBox(height: 12),
        ],
        if (summary.pertanyaanTerbuka.isNotEmpty)
          _PointsCard(
            title: BimoraStrings.openQuestionsLabel,
            points: summary.pertanyaanTerbuka,
            color: BimoraColors.lemon,
            onPlayTimestamp: onPlayTimestamp,
          ),
      ],
    );
  }
}

class _PointsCard extends StatelessWidget {
  const _PointsCard({
    required this.title,
    required this.points,
    this.color = BimoraColors.white,
    this.onPlayTimestamp,
  });

  final String title;
  final List<TimedPoint> points;
  final Color color;
  final void Function(int seconds, String label)? onPlayTimestamp;

  @override
  Widget build(BuildContext context) {
    return BimoraCard(
      color: color,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(title, style: Theme.of(context).textTheme.labelLarge),
          const SizedBox(height: 8),
          for (var i = 0; i < points.length; i++) ...[
            if (i > 0) const SizedBox(height: 8),
            Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const Text('• ', style: TextStyle(fontWeight: FontWeight.w800)),
                Expanded(
                  child: Text(
                    points[i].teks,
                    style: Theme.of(context).textTheme.bodyMedium,
                  ),
                ),
                if (points[i].waktuDetik != null) ...[
                  const SizedBox(width: 8),
                  _TimestampPill(
                    seconds: points[i].waktuDetik!,
                    label: points[i].teks,
                    onPlay: onPlayTimestamp,
                  ),
                ],
              ],
            ),
          ],
        ],
      ),
    );
  }
}

class _TranscriptTabView extends StatelessWidget {
  const _TranscriptTabView({required this.transcript});

  final String transcript;

  @override
  Widget build(BuildContext context) {
    if (transcript.trim().isEmpty) {
      return const BimoraEmptyState(
        title: 'Belum ada transkrip',
        description: BimoraStrings.emptyTranscriptText,
        icon: Icons.subject_outlined,
        color: BimoraColors.lavenderMist,
      );
    }

    return BimoraCard(
      child: Text(
        transcript.trim(),
        style: Theme.of(context).textTheme.bodyMedium?.copyWith(height: 1.65),
      ),
    );
  }
}

class _RevisionsTabView extends StatelessWidget {
  const _RevisionsTabView({
    required this.revisions,
    required this.onToggle,
    this.onPlayTimestamp,
  });

  final List<RevisionItem> revisions;
  final ValueChanged<String> onToggle;
  final void Function(int seconds, String label)? onPlayTimestamp;

  @override
  Widget build(BuildContext context) {
    if (revisions.isEmpty) {
      return const BimoraEmptyState(
        title: 'Belum ada tindak lanjut',
        description: BimoraStrings.emptyRevisionsText,
        icon: Icons.checklist_outlined,
        color: BimoraColors.lavenderMist,
      );
    }

    final doneCount = revisions.where((r) => r.selesai).length;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Text(
          '$doneCount dari ${revisions.length} tindak lanjut selesai',
          style: Theme.of(context).textTheme.labelLarge,
        ),
        const SizedBox(height: 10),
        for (final item in revisions) ...[
          BimoraCard(
            shadowOffset: 3,
            padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
            onTap: () => onToggle(item.id),
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Checkbox(
                  value: item.selesai,
                  onChanged: (_) => onToggle(item.id),
                ),
                Expanded(
                  child: Padding(
                    padding: const EdgeInsets.only(top: 10, right: 6),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          item.teks,
                          style: Theme.of(context).textTheme.bodyMedium?.copyWith(
                                fontWeight: FontWeight.w700,
                                decoration: item.selesai
                                    ? TextDecoration.lineThrough
                                    : null,
                                color: item.selesai
                                    ? BimoraColors.textSecondary
                                    : BimoraColors.ink,
                              ),
                        ),
                        if (item.waktuDetik != null) ...[
                          const SizedBox(height: 6),
                          _TimestampPill(
                            seconds: item.waktuDetik!,
                            label: item.teks,
                            onPlay: onPlayTimestamp,
                          ),
                        ],
                      ],
                    ),
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(height: 10),
        ],
      ],
    );
  }
}
