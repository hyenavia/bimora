import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../app/theme.dart';
import '../../core/session_utils.dart';
import '../../core/strings.dart';
import '../../data/models/guidance_session.dart';
import '../../data/repositories/auth_repository.dart';
import '../../data/repositories/session_repository.dart';
import '../../shared/widgets/bimora_components.dart';

class PendingRevisionsContent extends ConsumerWidget {
  const PendingRevisionsContent({
    super.key,
    required this.sessions,
    required this.onOpenSession,
  });

  final List<GuidanceSession> sessions;
  final ValueChanged<String> onOpenSession;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final allEntries = collectAllRevisions(sessions);
    final doneCount = allEntries.where((e) => e.item.selesai).length;
    final openCount = allEntries.length - doneCount;
    final progress = allEntries.isEmpty ? 1.0 : doneCount / allEntries.length;

    Future<void> toggle(PendingRevisionEntry entry) async {
      final user = ref.read(authStateProvider).asData?.value;
      if (user == null) return;
      try {
        await ref
            .read(sessionRepositoryProvider)
            .toggleRevision(user.uid, entry.session, entry.item.id);
      } catch (_) {
        if (context.mounted) {
          ScaffoldMessenger.of(context).showSnackBar(
            const SnackBar(content: Text('Gagal memperbarui status tindak lanjut.')),
          );
        }
      }
    }

    return ListView(
      padding: const EdgeInsets.all(16),
      children: [
        Row(
          children: [
            Expanded(
              child: Text(
                BimoraStrings.pendingRevisionsScreenTitle,
                style: Theme.of(context).textTheme.headlineMedium,
              ),
            ),
            BimoraTagBadge(
              label: '$openCount AKTIF',
              backgroundColor:
                  openCount > 0 ? BimoraColors.lemon : BimoraColors.mint,
            ),
          ],
        ),
        const SizedBox(height: 14),
        BimoraProgressCard(
          title: BimoraStrings.revisionProgressTitle,
          progress: progress,
          subtitle: allEntries.isEmpty
              ? 'Belum ada tindak lanjut yang tercatat.'
              : '$doneCount dari ${allEntries.length} item selesai',
        ),
        const SizedBox(height: 16),
        if (allEntries.isEmpty)
          const BimoraEmptyState(
            title: 'Belum ada tindak lanjut',
            description:
                'Tambahkan butir tindak lanjut pada catatan agar tugas dan progres mudah dipantau.',
            icon: Icons.task_alt_outlined,
          )
        else
          for (final entry in allEntries) ...[
            BimoraCard(
              shadowOffset: 3,
              padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
              onTap: () => toggle(entry),
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Checkbox(
                    value: entry.item.selesai,
                    onChanged: (_) => toggle(entry),
                  ),
                  Expanded(
                    child: Padding(
                      padding: const EdgeInsets.only(top: 10, right: 6),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            entry.item.teks,
                            style: Theme.of(context)
                                .textTheme
                                .bodyMedium
                                ?.copyWith(
                                  fontWeight: FontWeight.w700,
                                  decoration: entry.item.selesai
                                      ? TextDecoration.lineThrough
                                      : null,
                                  color: entry.item.selesai
                                      ? BimoraColors.textSecondary
                                      : BimoraColors.ink,
                                ),
                          ),
                          const SizedBox(height: 6),
                          InkWell(
                            onTap: () => onOpenSession(entry.session.id),
                            child: Text(
                              [
                                entry.session.topik,
                                if (entry.session.bab.isNotEmpty)
                                  entry.session.bab,
                                if (entry.session.dosen.isNotEmpty)
                                  entry.session.dosen,
                              ].join(' · '),
                              style: const TextStyle(
                                fontSize: 12,
                                fontWeight: FontWeight.w800,
                                color: BimoraColors.purpleAction,
                                decoration: TextDecoration.underline,
                              ),
                            ),
                          ),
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
