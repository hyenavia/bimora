import 'package:flutter/material.dart';

import '../../../app/theme.dart';
import '../../../core/session_utils.dart';
import '../../../data/models/guidance_session.dart';
import '../../../shared/widgets/bimora_components.dart';

class GuidanceSessionCard extends StatelessWidget {
  const GuidanceSessionCard({
    super.key,
    required this.session,
    required this.onTap,
    this.selected = false,
    this.showAudioBadge = true,
  });

  final GuidanceSession session;
  final VoidCallback onTap;
  final bool selected;
  final bool showAudioBadge;

  @override
  Widget build(BuildContext context) {
    final openRevisions = session.pendingRevisionCount;
    final metaParts = <String>[
      formatDateId(session.tanggal),
      if (session.dosen.isNotEmpty) session.dosen,
      if (session.bab.isNotEmpty) session.bab,
    ];

    return BimoraCard(
      color: selected ? BimoraColors.lavenderMist : BimoraColors.white,
      onTap: onTap,
      semanticsLabel: 'Catatan ${session.topik}',
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Expanded(
                child: Text(
                  session.topik,
                  style: Theme.of(context).textTheme.titleMedium,
                ),
              ),
              const SizedBox(width: 8),
              BimoraStatusBadge(status: session.status),
            ],
          ),
          const SizedBox(height: 6),
          Text(
            metaParts.join(' · '),
            style: Theme.of(context).textTheme.labelSmall?.copyWith(
                  fontSize: 12,
                  color: BimoraColors.textSecondary,
                ),
          ),
          if (session.ringkasan.singkat.trim().isNotEmpty) ...[
            const SizedBox(height: 8),
            Text(
              session.ringkasan.singkat.trim(),
              maxLines: 2,
              overflow: TextOverflow.ellipsis,
              style: Theme.of(context).textTheme.bodyMedium,
            ),
          ],
          const SizedBox(height: 12),
          Wrap(
            spacing: 8,
            runSpacing: 6,
            children: [
              if (openRevisions > 0)
                BimoraTagBadge(
                  label: '$openRevisions TINDAK LANJUT',
                  backgroundColor: BimoraColors.lemon,
                )
              else if (session.revisi.isNotEmpty)
                const BimoraTagBadge(
                  label: 'TUNTAS',
                  backgroundColor: BimoraColors.mint,
                ),
              if (showAudioBadge && session.audio.isNotEmpty)
                BimoraTagBadge(
                  label: session.hasUnbackedAudio
                      ? 'AUDIO BELUM DICADANGKAN'
                      : 'AUDIO TERCADANG',
                  backgroundColor: session.hasUnbackedAudio
                      ? BimoraColors.coral
                      : BimoraColors.mint,
                ),
            ],
          ),
        ],
      ),
    );
  }
}
