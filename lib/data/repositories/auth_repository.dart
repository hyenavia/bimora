import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

class AuthUser {
  const AuthUser({
    required this.uid,
    required this.email,
    required this.emailVerified,
  });

  final String uid;
  final String email;
  final bool emailVerified;

  factory AuthUser.fromFirebase(User user) => AuthUser(
        uid: user.uid,
        email: user.email ?? '',
        emailVerified: user.emailVerified,
      );
}

class AuthFailure implements Exception {
  const AuthFailure(this.message);
  final String message;

  @override
  String toString() => message;
}

abstract class AuthRepository {
  Stream<AuthUser?> watchAuthState();
  AuthUser? get currentUser;

  Future<void> signInWithEmail({
    required String email,
    required String password,
  });

  Future<void> registerWithEmail({
    required String email,
    required String password,
  });

  Future<void> sendEmailVerification();
  Future<bool> reloadAndCheckEmailVerified();
  Future<void> sendPasswordResetEmail(String email);
  Future<void> reauthenticateWithPassword(String password);
  Future<void> deleteCurrentUser();
  Future<void> signOut();
}

class FirebaseAuthRepository implements AuthRepository {
  FirebaseAuthRepository(this._auth);

  final FirebaseAuth _auth;

  @override
  Stream<AuthUser?> watchAuthState() => _auth
      .userChanges()
      .map((u) => u == null ? null : AuthUser.fromFirebase(u));

  @override
  AuthUser? get currentUser {
    final u = _auth.currentUser;
    return u == null ? null : AuthUser.fromFirebase(u);
  }

  @override
  Future<void> signInWithEmail({
    required String email,
    required String password,
  }) async {
    try {
      await _auth.signInWithEmailAndPassword(
        email: email.trim(),
        password: password,
      );
    } on FirebaseAuthException catch (e) {
      throw AuthFailure(mapFirebaseAuthError(e.code));
    }
  }

  @override
  Future<void> registerWithEmail({
    required String email,
    required String password,
  }) async {
    try {
      final credential = await _auth.createUserWithEmailAndPassword(
        email: email.trim(),
        password: password,
      );
      await credential.user?.sendEmailVerification();
    } on FirebaseAuthException catch (e) {
      throw AuthFailure(mapFirebaseAuthError(e.code));
    }
  }

  @override
  Future<void> sendEmailVerification() async {
    try {
      await _auth.currentUser?.sendEmailVerification();
    } on FirebaseAuthException catch (e) {
      throw AuthFailure(mapFirebaseAuthError(e.code));
    }
  }

  @override
  Future<bool> reloadAndCheckEmailVerified() async {
    try {
      final user = _auth.currentUser;
      if (user == null) return false;
      await user.reload();
      return _auth.currentUser?.emailVerified ?? false;
    } on FirebaseAuthException catch (e) {
      throw AuthFailure(mapFirebaseAuthError(e.code));
    }
  }

  @override
  Future<void> sendPasswordResetEmail(String email) async {
    try {
      await _auth.sendPasswordResetEmail(email: email.trim());
    } on FirebaseAuthException catch (e) {
      throw AuthFailure(mapFirebaseAuthError(e.code));
    }
  }

  @override
  Future<void> reauthenticateWithPassword(String password) async {
    final user = _auth.currentUser;
    final email = user?.email;
    if (user == null || email == null || email.isEmpty) {
      throw const AuthFailure('Sesi login tidak ditemukan. Silakan masuk ulang.');
    }
    try {
      final credential = EmailAuthProvider.credential(
        email: email,
        password: password,
      );
      await user.reauthenticateWithCredential(credential);
    } on FirebaseAuthException catch (e) {
      throw AuthFailure(mapFirebaseAuthError(e.code));
    }
  }

  @override
  Future<void> deleteCurrentUser() async {
    final user = _auth.currentUser;
    if (user == null) return;
    try {
      await user.delete();
    } on FirebaseAuthException catch (e) {
      throw AuthFailure(mapFirebaseAuthError(e.code));
    }
  }

  @override
  Future<void> signOut() => _auth.signOut();
}

String mapFirebaseAuthError(String code) {
  return switch (code) {
    'invalid-email' => 'Format email tidak valid.',
    'user-disabled' => 'Akun ini dinonaktifkan.',
    'user-not-found' || 'wrong-password' || 'invalid-credential' =>
      'Email atau kata sandi salah.',
    'email-already-in-use' => 'Email ini sudah terdaftar. Silakan masuk.',
    'weak-password' => 'Kata sandi terlalu lemah. Gunakan minimal 6 karakter.',
    'too-many-requests' => 'Terlalu banyak percobaan. Tunggu sebentar lalu coba lagi.',
    'requires-recent-login' =>
      'Demi keamanan, masukkan ulang kata sandi sebelum menghapus akun.',
    'network-request-failed' => 'Koneksi internet bermasalah. Periksa jaringan kamu.',
    _ => 'Terjadi galat autentikasi ($code). Coba lagi.',
  };
}

final authRepositoryProvider = Provider<AuthRepository>(
  (ref) => FirebaseAuthRepository(FirebaseAuth.instance),
);

final authStateProvider = StreamProvider<AuthUser?>(
  (ref) => ref.watch(authRepositoryProvider).watchAuthState(),
);
