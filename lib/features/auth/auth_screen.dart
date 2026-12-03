import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../app/theme.dart';
import '../../core/strings.dart';
import '../../data/repositories/auth_repository.dart';
import '../../shared/widgets/bimora_components.dart';

class AuthScreen extends ConsumerStatefulWidget {
  const AuthScreen({super.key});

  @override
  ConsumerState<AuthScreen> createState() => _AuthScreenState();
}

class _AuthScreenState extends ConsumerState<AuthScreen> {
  final _formKey = GlobalKey<FormState>();
  final _emailController = TextEditingController();
  final _passwordController = TextEditingController();
  final _confirmController = TextEditingController();

  bool _isRegister = false;
  bool _obscurePassword = true;
  bool _submitting = false;
  String? _errorMessage;

  @override
  void dispose() {
    _emailController.dispose();
    _passwordController.dispose();
    _confirmController.dispose();
    super.dispose();
  }

  Future<void> _submit() async {
    if (!_formKey.currentState!.validate()) return;
    setState(() {
      _submitting = true;
      _errorMessage = null;
    });

    final repo = ref.read(authRepositoryProvider);
    try {
      if (_isRegister) {
        await repo.registerWithEmail(
          email: _emailController.text,
          password: _passwordController.text,
        );
      } else {
        await repo.signInWithEmail(
          email: _emailController.text,
          password: _passwordController.text,
        );
      }
    } on AuthFailure catch (e) {
      if (mounted) setState(() => _errorMessage = e.message);
    } catch (_) {
      if (mounted) {
        setState(() => _errorMessage = 'Gagal menghubungi layanan autentikasi.');
      }
    } finally {
      if (mounted) setState(() => _submitting = false);
    }
  }

  Future<void> _showForgotPasswordDialog() async {
    final resetEmailCtrl = TextEditingController(text: _emailController.text);
    final dialogFormKey = GlobalKey<FormState>();
    bool sending = false;
    String? dialogError;

    await showDialog<void>(
      context: context,
      builder: (dialogContext) => StatefulBuilder(
        builder: (context, setDialogState) => AlertDialog(
          backgroundColor: BimoraColors.ivory,
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(12),
            side: const BorderSide(color: BimoraColors.ink, width: 2),
          ),
          title: const Text(
            BimoraStrings.resetPasswordTitle,
            style: TextStyle(fontWeight: FontWeight.w800),
          ),
          content: Form(
            key: dialogFormKey,
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const Text(BimoraStrings.resetPasswordDesc),
                const SizedBox(height: 12),
                TextFormField(
                  controller: resetEmailCtrl,
                  keyboardType: TextInputType.emailAddress,
                  decoration: const InputDecoration(
                    labelText: BimoraStrings.emailLabel,
                    hintText: BimoraStrings.emailHint,
                  ),
                  validator: (v) {
                    final text = v?.trim() ?? '';
                    if (text.isEmpty || !text.contains('@')) {
                      return 'Masukkan alamat email yang valid.';
                    }
                    return null;
                  },
                ),
                if (dialogError != null) ...[
                  const SizedBox(height: 10),
                  Text(
                    dialogError!,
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
          actions: [
            TextButton(
              onPressed: sending ? null : () => Navigator.pop(dialogContext),
              child: const Text(BimoraStrings.cancel),
            ),
            BimoraButton(
              label: BimoraStrings.sendResetLink,
              compact: true,
              loading: sending,
              onPressed: () async {
                if (!dialogFormKey.currentState!.validate()) return;
                setDialogState(() {
                  sending = true;
                  dialogError = null;
                });
                try {
                  await ref
                      .read(authRepositoryProvider)
                      .sendPasswordResetEmail(resetEmailCtrl.text);
                  if (dialogContext.mounted) Navigator.pop(dialogContext);
                  if (mounted) {
                    ScaffoldMessenger.of(this.context).showSnackBar(
                      const SnackBar(content: Text(BimoraStrings.resetSentMessage)),
                    );
                  }
                } on AuthFailure catch (e) {
                  setDialogState(() {
                    sending = false;
                    dialogError = e.message;
                  });
                } catch (_) {
                  setDialogState(() {
                    sending = false;
                    dialogError = 'Gagal mengirim tautan reset. Coba lagi.';
                  });
                }
              },
            ),
          ],
        ),
      ),
    );
    resetEmailCtrl.dispose();
  }

  @override
  Widget build(BuildContext context) {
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
                  const SizedBox(height: 8),
                  Text(
                    BimoraStrings.appTagline,
                    textAlign: TextAlign.center,
                    style: Theme.of(context).textTheme.bodyMedium?.copyWith(
                          color: BimoraColors.textSecondary,
                        ),
                  ),
                  const SizedBox(height: 24),
                  BimoraCard(
                    child: Form(
                      key: _formKey,
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: [
                          Text(
                            _isRegister
                                ? BimoraStrings.registerTitle
                                : BimoraStrings.loginTitle,
                            style: Theme.of(context).textTheme.headlineMedium,
                          ),
                          const SizedBox(height: 16),
                          if (_errorMessage != null) ...[
                            Container(
                              padding: const EdgeInsets.all(12),
                              decoration: BoxDecoration(
                                color: BimoraColors.coral,
                                borderRadius: BorderRadius.circular(8),
                                border: Border.all(
                                  color: BimoraColors.ink,
                                  width: 2,
                                ),
                              ),
                              child: Text(
                                _errorMessage!,
                                style: const TextStyle(
                                  color: BimoraColors.ink,
                                  fontWeight: FontWeight.w700,
                                  fontSize: 13,
                                ),
                              ),
                            ),
                            const SizedBox(height: 14),
                          ],
                          TextFormField(
                            key: const Key('auth_email_field'),
                            controller: _emailController,
                            keyboardType: TextInputType.emailAddress,
                            autofillHints: const [AutofillHints.email],
                            decoration: const InputDecoration(
                              labelText: BimoraStrings.emailLabel,
                              hintText: BimoraStrings.emailHint,
                            ),
                            validator: (v) {
                              final text = v?.trim() ?? '';
                              if (text.isEmpty || !text.contains('@')) {
                                return 'Masukkan email yang valid.';
                              }
                              return null;
                            },
                          ),
                          const SizedBox(height: 12),
                          TextFormField(
                            key: const Key('auth_password_field'),
                            controller: _passwordController,
                            obscureText: _obscurePassword,
                            autofillHints: _isRegister
                                ? const [AutofillHints.newPassword]
                                : const [AutofillHints.password],
                            decoration: InputDecoration(
                              labelText: BimoraStrings.passwordLabel,
                              suffixIcon: IconButton(
                                tooltip: _obscurePassword
                                    ? 'Tampilkan kata sandi'
                                    : 'Sembunyikan kata sandi',
                                icon: Icon(
                                  _obscurePassword
                                      ? Icons.visibility_outlined
                                      : Icons.visibility_off_outlined,
                                  color: BimoraColors.ink,
                                ),
                                onPressed: () => setState(
                                  () => _obscurePassword = !_obscurePassword,
                                ),
                              ),
                            ),
                            validator: (v) {
                              if ((v ?? '').length < 6) {
                                return 'Kata sandi minimal 6 karakter.';
                              }
                              return null;
                            },
                          ),
                          if (_isRegister) ...[
                            const SizedBox(height: 12),
                            TextFormField(
                              key: const Key('auth_confirm_password_field'),
                              controller: _confirmController,
                              obscureText: _obscurePassword,
                              decoration: const InputDecoration(
                                labelText: BimoraStrings.confirmPasswordLabel,
                              ),
                              validator: (v) {
                                if (v != _passwordController.text) {
                                  return 'Konfirmasi kata sandi tidak cocok.';
                                }
                                return null;
                              },
                            ),
                          ],
                          if (!_isRegister) ...[
                            const SizedBox(height: 6),
                            Align(
                              alignment: Alignment.centerRight,
                              child: TextButton(
                                onPressed: _submitting
                                    ? null
                                    : _showForgotPasswordDialog,
                                child: const Text(
                                  BimoraStrings.forgotPassword,
                                  style: TextStyle(
                                    fontWeight: FontWeight.w700,
                                    color: BimoraColors.purpleAction,
                                  ),
                                ),
                              ),
                            ),
                          ] else
                            const SizedBox(height: 16),
                          BimoraButton(
                            key: const Key('auth_submit_button'),
                            label: _isRegister
                                ? BimoraStrings.registerButton
                                : BimoraStrings.loginButton,
                            expand: true,
                            loading: _submitting,
                            onPressed: _submit,
                          ),
                          const SizedBox(height: 12),
                          BimoraButton(
                            label: _isRegister
                                ? BimoraStrings.switchToLogin
                                : BimoraStrings.switchToRegister,
                            color: BimoraColors.white,
                            foregroundColor: BimoraColors.ink,
                            expand: true,
                            onPressed: _submitting
                                ? null
                                : () {
                                    setState(() {
                                      _isRegister = !_isRegister;
                                      _errorMessage = null;
                                    });
                                  },
                          ),
                        ],
                      ),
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
