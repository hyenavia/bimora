import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../app/theme.dart';
import '../../core/strings.dart';
import '../../data/repositories/auth_repository.dart';
import '../../shared/widgets/bimora_components.dart';

class VerifyEmailScreen extends ConsumerStatefulWidget {
  const VerifyEmailScreen({super.key});

  @override
  ConsumerState<VerifyEmailScreen> createState() => _VerifyEmailScreenState();
}

class _VerifyEmailScreenState extends ConsumerState<VerifyEmailScreen> {
  bool _checking = false;
  bool _resending = false;

  Future<void> _checkVerified() async {
    setState(() => _checking = true);
    try {
      final verified =
          await ref.read(authRepositoryProvider).reloadAndCheckEmailVerified();
      if (!verified && mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text(BimoraStrings.verificationNotYet)),
        );
      }
    } on AuthFailure catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context)
            .showSnackBar(SnackBar(content: Text(e.message)));
      }
    } finally {
      if (mounted) setState(() => _checking = false);
    }
  }

  Future<void> _resend() async {
    setState(() => _resending = true);
    try {
      await ref.read(authRepositoryProvider).sendEmailVerification();
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text(BimoraStrings.verificationResent)),
        );
      }
    } on AuthFailure catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context)
            .showSnackBar(SnackBar(content: Text(e.message)));
      }
    } finally {
      if (mounted) setState(() => _resending = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final user = ref.watch(authStateProvider).asData?.value;
    return Scaffold(
      body: SafeArea(
        child: Center(
          child: SingleChildScrollView(
            padding: const EdgeInsets.all(20),
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 440),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  const Center(child: BimoraLogo()),
                  const SizedBox(height: 24),
                  BimoraCard(
                    color: BimoraColors.lemon,
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        const Icon(
                          Icons.mark_email_unread_outlined,
                          size: 40,
                          color: BimoraColors.ink,
                        ),
                        const SizedBox(height: 12),
                        Text(
                          BimoraStrings.verifyEmailTitle,
                          textAlign: TextAlign.center,
                          style: Theme.of(context).textTheme.headlineMedium,
                        ),
                        const SizedBox(height: 8),
                        if (user != null && user.email.isNotEmpty) ...[
                          Text(
                            user.email,
                            textAlign: TextAlign.center,
                            style: const TextStyle(
                              fontWeight: FontWeight.w800,
                              fontSize: 14,
                              color: BimoraColors.midnightIndigo,
                            ),
                          ),
                          const SizedBox(height: 8),
                        ],
                        const Text(
                          BimoraStrings.verifyEmailDesc,
                          textAlign: TextAlign.center,
                        ),
                        const SizedBox(height: 20),
                        BimoraButton(
                          label: BimoraStrings.checkVerificationButton,
                          expand: true,
                          loading: _checking,
                          onPressed: _checkVerified,
                        ),
                        const SizedBox(height: 10),
                        BimoraButton(
                          label: BimoraStrings.resendVerificationButton,
                          color: BimoraColors.white,
                          foregroundColor: BimoraColors.ink,
                          expand: true,
                          loading: _resending,
                          onPressed: _resend,
                        ),
                        const SizedBox(height: 10),
                        TextButton(
                          onPressed: () =>
                              ref.read(authRepositoryProvider).signOut(),
                          child: const Text(
                            'Ganti Akun / Keluar',
                            style: TextStyle(
                              fontWeight: FontWeight.w800,
                              color: BimoraColors.ink,
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}
