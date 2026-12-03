import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../app/theme.dart';
import '../../core/strings.dart';
import '../../data/repositories/auth_repository.dart';
import '../../shared/widgets/bimora_components.dart';
import '../auth/delete_account_dialog.dart';

class SettingsContent extends ConsumerWidget {
  const SettingsContent({super.key, required this.isWebReader});

  final bool isWebReader;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final user = ref.watch(authStateProvider).asData?.value;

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
        const SizedBox(height: 14),
        BimoraCard(
          color: BimoraColors.lavenderMist,
          child: Text(
            isWebReader
                ? BimoraStrings.webReaderNote
                : BimoraStrings.firebasePrivacyNote,
            style: Theme.of(context).textTheme.bodyMedium,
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
          onPressed: () => showDeleteAccountDialog(context: context, ref: ref),
        ),
        const SizedBox(height: 18),
        Text(
          'Bimora v1.0.0',
          textAlign: TextAlign.center,
          style: Theme.of(context).textTheme.labelSmall,
        ),
      ],
    );
  }
}
