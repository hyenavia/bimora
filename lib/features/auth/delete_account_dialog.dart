import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../app/theme.dart';
import '../../core/strings.dart';
import '../../data/repositories/auth_repository.dart';
import '../../data/repositories/session_repository.dart';
import '../../shared/widgets/bimora_components.dart';

Future<void> showDeleteAccountDialog({
  required BuildContext context,
  required WidgetRef ref,
  Future<void> Function()? onBeforeAuthDelete,
}) {
  return showDialog<void>(
    context: context,
    barrierDismissible: false,
    builder: (_) => _DeleteAccountDialog(
      onBeforeAuthDelete: onBeforeAuthDelete,
    ),
  );
}

class _DeleteAccountDialog extends ConsumerStatefulWidget {
  const _DeleteAccountDialog({this.onBeforeAuthDelete});

  final Future<void> Function()? onBeforeAuthDelete;

  @override
  ConsumerState<_DeleteAccountDialog> createState() =>
      _DeleteAccountDialogState();
}

class _DeleteAccountDialogState extends ConsumerState<_DeleteAccountDialog> {
  final _passwordCtrl = TextEditingController();
  final _formKey = GlobalKey<FormState>();
  bool _deleting = false;
  String? _errorMessage;

  @override
  void dispose() {
    _passwordCtrl.dispose();
    super.dispose();
  }

  Future<void> _submit() async {
    if (!_formKey.currentState!.validate()) return;
    final user = ref.read(authStateProvider).asData?.value;
    if (user == null) return;

    setState(() {
      _deleting = true;
      _errorMessage = null;
    });

    final authRepo = ref.read(authRepositoryProvider);
    final sessionRepo = ref.read(sessionRepositoryProvider);
    try {
      // Step 1: re-authenticate before deleting any user data.
      await authRepo.reauthenticateWithPassword(_passwordCtrl.text);
      // Step 2: batch-delete all Firestore sessions while still authenticated.
      await sessionRepo.deleteAllSessionsForUser(user.uid);
      // Step 3: clean up local mobile files, sqflite, and Drive link.
      await widget.onBeforeAuthDelete?.call();
      // Step 4: pop dialog cleanly before Auth state redirects router to /auth.
      if (mounted) Navigator.of(context).pop();
      await authRepo.deleteCurrentUser();
    } on AuthFailure catch (e) {
      if (mounted) {
        setState(() {
          _deleting = false;
          _errorMessage = e.message;
        });
      }
    } catch (e) {
      if (mounted) {
        setState(() {
          _deleting = false;
          _errorMessage = 'Gagal menghapus akun: $e';
        });
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    return AlertDialog(
      backgroundColor: BimoraColors.ivory,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(12),
        side: const BorderSide(color: BimoraColors.ink, width: 2),
      ),
      title: const Text(
        'Hapus Akun & Semua Data?',
        style: TextStyle(fontWeight: FontWeight.w800),
      ),
      content: Form(
        key: _formKey,
        child: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              const Text(
                'Tindakan ini permanen. Seluruh catatan, transkrip, ringkasan, tindak lanjut, audio lokal di HP, dan akun Bimora akan dihapus.',
              ),
              const SizedBox(height: 8),
              const Text(
                'File cadangan di folder Google Drive / Bimora/ tetap berada di Google Drive milikmu dan dapat dihapus manual bila diperlukan.',
                style: TextStyle(
                  fontSize: 12,
                  color: BimoraColors.textSecondary,
                  fontWeight: FontWeight.w600,
                ),
              ),
              const SizedBox(height: 14),
              TextFormField(
                key: const Key('delete_account_password_field'),
                controller: _passwordCtrl,
                obscureText: true,
                enabled: !_deleting,
                decoration: const InputDecoration(
                  labelText: 'Konfirmasi kata sandi saat ini',
                ),
                validator: (v) {
                  if ((v ?? '').isEmpty) {
                    return 'Masukkan kata sandi untuk melanjutkan.';
                  }
                  return null;
                },
              ),
              if (_errorMessage != null) ...[
                const SizedBox(height: 10),
                Text(
                  _errorMessage!,
                  style: const TextStyle(
                    color: BimoraColors.errorText,
                    fontWeight: FontWeight.w700,
                    fontSize: 13,
                  ),
                ),
              ],
            ],
          ),
        ),
      ),
      actions: [
        TextButton(
          onPressed: _deleting ? null : () => Navigator.of(context).pop(),
          child: const Text(BimoraStrings.cancel),
        ),
        BimoraButton(
          key: const Key('confirm_delete_account_button'),
          label: 'Hapus Permanen',
          compact: true,
          color: BimoraColors.coral,
          foregroundColor: BimoraColors.ink,
          loading: _deleting,
          onPressed: _submit,
        ),
      ],
    );
  }
}
