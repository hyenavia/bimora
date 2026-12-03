import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../app/theme.dart';
import '../../core/strings.dart';
import '../../data/local/audio_chunk.dart';
import '../../data/local/audio_chunk_db.dart';
import '../../data/models/guidance_session.dart';
import '../../data/repositories/auth_repository.dart';
import '../../data/repositories/session_repository.dart';
import '../../shared/widgets/bimora_components.dart';
import '../auth/delete_account_dialog.dart';
import '../recording/audio_player_controller.dart';
import '../transcription/gemini_ai_service.dart';
import 'backup_controller.dart';

final unbackedChunksCountProvider = FutureProvider<int>((ref) async {
  ref.watch(sessionsStreamProvider);
  ref.watch(backupControllerProvider);
  final unbacked =
      await ref.watch(audioChunkRepositoryProvider).getAllUnbackedChunks();
  return unbacked.length;
});

class MobileSettingsContent extends ConsumerStatefulWidget {
  const MobileSettingsContent({super.key});

  @override
  ConsumerState<MobileSettingsContent> createState() =>
      _MobileSettingsContentState();
}

class _MobileSettingsContentState extends ConsumerState<MobileSettingsContent> {
  static const _deviceSettingsChannel = MethodChannel('id.bimora/device_settings');

  bool _cleaning = false;

  Future<void> _openBatterySettings() async {
    try {
      await _deviceSettingsChannel.invokeMethod<void>('openBatterySettings');
    } catch (_) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text(
              'Buka Pengaturan HP -> Aplikasi -> Bimora -> Baterai -> Tanpa batasan.',
            ),
          ),
        );
      }
    }
  }

  Future<void> _connectDrive() async {
    final ok = await ref.read(backupControllerProvider.notifier).connectDrive();
    if (!mounted) return;
    if (ok) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Google Drive berhasil dihubungkan.')),
      );
    }
  }

  Future<void> _backupAll(List<GuidanceSession> sessions) async {
    final user = ref.read(authStateProvider).asData?.value;
    if (user == null) return;
    final res = await ref
        .read(backupControllerProvider.notifier)
        .backupAllPending(uid: user.uid, sessions: sessions);
    if (!mounted) return;
    if (res.succeeded == 0 && res.failed == 0) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Semua potongan audio sudah tercadang.')),
      );
    } else if (res.failed == 0) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            '${res.succeeded} potongan berhasil dicadangkan ke Google Drive / Bimora/.',
          ),
        ),
      );
    } else {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            '${res.succeeded} berhasil, ${res.failed} gagal dicadangkan.',
          ),
        ),
      );
    }
  }

  Future<void> _cleanupLocalBackedUp(List<GuidanceSession> sessions) async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        backgroundColor: BimoraColors.ivory,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(12),
          side: const BorderSide(color: BimoraColors.ink, width: 2),
        ),
        title: const Text(
          'Hapus salinan audio lokal yang sudah tercadang?',
          style: TextStyle(fontWeight: FontWeight.w800),
        ),
        content: const Text(
          'Hanya file audio yang sudah berstatus TERCADANG di Google Drive yang akan dihapus dari HP. Audio yang belum dicadangkan tidak akan disentuh.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(dialogContext, false),
            child: const Text(BimoraStrings.cancel),
          ),
          BimoraButton(
            label: 'Hapus Lokal',
            compact: true,
            color: BimoraColors.lemon,
            foregroundColor: BimoraColors.ink,
            onPressed: () => Navigator.pop(dialogContext, true),
          ),
        ],
      ),
    );
    if (confirmed != true) return;

    setState(() => _cleaning = true);
    try {
      final result = await ref
          .read(backupControllerProvider.notifier)
          .cleanupAllBackedUpLocalFiles(sessions);
      if (!mounted) return;
      final msg = result.filesDeleted == 0
          ? 'Tidak ada salinan lokal tercadang yang perlu dibersihkan.'
          : '${result.filesDeleted} salinan lokal dihapus (${formatBytesReadable(result.bytesFreed)} ruang dibebaskan).';
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(msg)));
      ref.invalidate(unbackedChunksCountProvider);
    } finally {
      if (mounted) setState(() => _cleaning = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final user = ref.watch(authStateProvider).asData?.value;
    final backup = ref.watch(backupControllerProvider);
    final ai = ref.watch(geminiAiServiceProvider);
    final sessions =
        ref.watch(sessionsStreamProvider).asData?.value ?? const <GuidanceSession>[];
    final unbackedCount =
        ref.watch(unbackedChunksCountProvider).asData?.value ?? 0;

    return ListView(
      padding: const EdgeInsets.all(16),
      children: [
        Text(
          BimoraStrings.settingsTitle,
          style: Theme.of(context).textTheme.headlineMedium,
        ),
        const SizedBox(height: 16),
        BimoraCard(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                BimoraStrings.accountSection,
                style: Theme.of(context).textTheme.labelSmall,
              ),
              const SizedBox(height: 6),
              Text(
                user?.email ?? '-',
                style: Theme.of(context).textTheme.titleMedium,
              ),
              const SizedBox(height: 10),
              BimoraTagBadge(
                label: (user?.emailVerified ?? false)
                    ? BimoraStrings.emailVerifiedBadge
                    : BimoraStrings.emailUnverifiedBadge,
                backgroundColor: (user?.emailVerified ?? false)
                    ? BimoraColors.mint
                    : BimoraColors.lemon,
              ),
            ],
          ),
        ),
        const SizedBox(height: 16),
        BimoraCard(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Row(
                children: [
                  Expanded(
                    child: Text(
                      'Cadangan Google Drive',
                      style: Theme.of(context).textTheme.titleMedium,
                    ),
                  ),
                  BimoraTagBadge(
                    label: backup.isConnected ? 'TERHUBUNG' : 'BELUM TERHUBUNG',
                    backgroundColor: backup.isConnected
                        ? BimoraColors.mint
                        : BimoraColors.lemon,
                  ),
                ],
              ),
              const SizedBox(height: 8),
              Text(
                backup.isConnected
                    ? 'Akun Drive: ${backup.connectedEmail}\nFolder terlihat: Google Drive / Bimora/'
                    : 'Hubungkan akun Google (izin drive.file) untuk mencadangkan audio ke folder terlihat Google Drive / Bimora/.',
                style: Theme.of(context).textTheme.bodyMedium?.copyWith(
                      fontSize: 13,
                      color: BimoraColors.textSecondary,
                    ),
              ),
              if (backup.errorMessage != null) ...[
                const SizedBox(height: 10),
                Container(
                  padding: const EdgeInsets.all(10),
                  decoration: BoxDecoration(
                    color: BimoraColors.coral,
                    borderRadius: BorderRadius.circular(8),
                    border: Border.all(color: BimoraColors.ink, width: 2),
                  ),
                  child: Text(
                    backup.errorMessage!,
                    style: const TextStyle(
                      fontSize: 12,
                      fontWeight: FontWeight.w700,
                      color: BimoraColors.ink,
                    ),
                  ),
                ),
              ],
              if (backup.backingUpAll && backup.totalCount > 0) ...[
                const SizedBox(height: 12),
                BimoraProgressCard(
                  title: 'Mengunggah ke Google Drive',
                  progress: backup.completedCount / backup.totalCount,
                  subtitle:
                      '${backup.completedCount} dari ${backup.totalCount} potongan diproses',
                ),
              ],
              const SizedBox(height: 14),
              if (!backup.isConnected || backup.needsReconnect)
                BimoraButton(
                  key: const Key('connect_drive_button'),
                  label: backup.needsReconnect
                      ? 'Hubungkan Ulang Google Drive'
                      : 'Hubungkan Google Drive',
                  icon: Icons.cloud_outlined,
                  expand: true,
                  loading: backup.connecting,
                  onPressed: backup.isBusy ? null : _connectDrive,
                )
              else ...[
                BimoraButton(
                  key: const Key('backup_all_drive_button'),
                  label: unbackedCount > 0
                      ? 'Cadangkan Semua ($unbackedCount belum)'
                      : 'Semua Audio Sudah Tercadang',
                  icon: Icons.cloud_upload_outlined,
                  expand: true,
                  loading: backup.backingUpAll,
                  onPressed: (backup.isBusy || unbackedCount == 0)
                      ? null
                      : () => _backupAll(sessions),
                ),
                const SizedBox(height: 10),
                BimoraButton(
                  label: 'Hapus Salinan Lokal Tercadang',
                  icon: Icons.cleaning_services_outlined,
                  color: BimoraColors.white,
                  foregroundColor: BimoraColors.ink,
                  expand: true,
                  loading: _cleaning,
                  onPressed: backup.isBusy
                      ? null
                      : () => _cleanupLocalBackedUp(sessions),
                ),
                const SizedBox(height: 8),
                Align(
                  alignment: Alignment.centerRight,
                  child: TextButton(
                    onPressed: backup.isBusy
                        ? null
                        : () => ref
                            .read(backupControllerProvider.notifier)
                            .disconnectDrive(),
                    child: const Text(
                      'Putuskan Akun Drive',
                      style: TextStyle(
                        fontWeight: FontWeight.w800,
                        color: BimoraColors.errorText,
                      ),
                    ),
                  ),
                ),
              ],
            ],
          ),
        ),
        const SizedBox(height: 14),
        BimoraCard(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Text(
                'Stabilitas Perekaman Latar',
                style: Theme.of(context).textTheme.titleMedium,
              ),
              const SizedBox(height: 6),
              Text(
                'Agar OS Android tidak mematikan perekaman saat layar terkunci lama (khususnya Xiaomi/Oppo/Vivo), atur baterai Bimora ke Tanpa Batasan.',
                style: Theme.of(context).textTheme.bodyMedium?.copyWith(
                      fontSize: 13,
                      color: BimoraColors.textSecondary,
                    ),
              ),
              const SizedBox(height: 12),
              BimoraButton(
                label: 'Buka Pengaturan Baterai',
                icon: Icons.battery_saver_outlined,
                color: BimoraColors.lemon,
                foregroundColor: BimoraColors.ink,
                compact: true,
                expand: true,
                onPressed: _openBatterySettings,
              ),
            ],
          ),
        ),
        const SizedBox(height: 14),
        BimoraCard(
          color: BimoraColors.lavenderMist,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                'Model AI Aktif (Remote Config)',
                style: Theme.of(context).textTheme.labelLarge,
              ),
              const SizedBox(height: 4),
              Text(
                'Transkripsi: ${ai.activeTranscriptionModel}\nRangkuman: ${ai.activeSummaryModel}',
                style: const TextStyle(fontSize: 13, fontWeight: FontWeight.w600),
              ),
            ],
          ),
        ),
        const SizedBox(height: 20),
        BimoraButton(
          key: const Key('logout_button'),
          label: BimoraStrings.logout,
          icon: Icons.logout,
          color: BimoraColors.white,
          foregroundColor: BimoraColors.ink,
          expand: true,
          onPressed: () => ref.read(authRepositoryProvider).signOut(),
        ),
        const SizedBox(height: 10),
        BimoraButton(
          key: const Key('delete_account_button'),
          label: 'Hapus Akun & Semua Data',
          icon: Icons.delete_forever_outlined,
          color: BimoraColors.coral,
          foregroundColor: BimoraColors.ink,
          expand: true,
          onPressed: () => showDeleteAccountDialog(
            context: context,
            ref: ref,
            onBeforeAuthDelete: () async {
              await ref.read(audioPlayerControllerProvider.notifier).close();
              await ref
                  .read(audioChunkRepositoryProvider)
                  .deleteAllChunks(deleteLocalFiles: true);
              await ref
                  .read(backupControllerProvider.notifier)
                  .disconnectDrive();
            },
          ),
        ),
        const SizedBox(height: 18),
        Text(
          'Bimora v1.0.0',
          textAlign: TextAlign.center,
          style: Theme.of(context).textTheme.labelSmall,
        ),
        const SizedBox(height: 12),
      ],
    );
  }
}
