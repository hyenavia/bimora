import 'dart:async';

import 'package:bimora/app/app.dart';
import 'package:bimora/app/router.dart';
import 'package:bimora/app/router_web.dart';
import 'package:bimora/core/strings.dart';
import 'package:bimora/data/local/audio_chunk.dart';
import 'package:bimora/data/local/audio_chunk_db.dart';
import 'package:bimora/data/models/guidance_session.dart';
import 'package:bimora/data/repositories/auth_repository.dart';
import 'package:bimora/data/repositories/session_repository.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

class _FakeAuthRepository implements AuthRepository {
  _FakeAuthRepository(AuthUser? initialUser) : _user = initialUser;

  final _controller = StreamController<AuthUser?>.broadcast();
  AuthUser? _user;

  @override
  AuthUser? get currentUser => _user;

  @override
  Stream<AuthUser?> watchAuthState() async* {
    yield _user;
    yield* _controller.stream;
  }

  @override
  Future<void> signInWithEmail({
    required String email,
    required String password,
  }) async {
    _user = AuthUser(uid: 'u1', email: email, emailVerified: true);
    _controller.add(_user);
  }

  @override
  Future<void> registerWithEmail({
    required String email,
    required String password,
  }) async {
    _user = AuthUser(uid: 'u1', email: email, emailVerified: false);
    _controller.add(_user);
  }

  @override
  Future<bool> reloadAndCheckEmailVerified() async => _user?.emailVerified ?? false;

  @override
  Future<void> sendEmailVerification() async {}

  @override
  Future<void> sendPasswordResetEmail(String email) async {}

  @override
  Future<void> signOut() async {
    _user = null;
    _controller.add(null);
  }
}

class _FakeSessionRepository implements SessionRepository {
  _FakeSessionRepository(List<GuidanceSession> initial)
      : _sessions = List<GuidanceSession>.from(initial);

  final _controller = StreamController<List<GuidanceSession>>.broadcast();
  final List<GuidanceSession> _sessions;

  void _emit() => _controller.add(List<GuidanceSession>.unmodifiable(_sessions));

  @override
  Stream<List<GuidanceSession>> watchSessions(String uid) async* {
    yield List<GuidanceSession>.unmodifiable(_sessions);
    yield* _controller.stream;
  }

  @override
  Future<String> createSession(String uid, GuidanceSession session) async {
    final id = 's_${_sessions.length + 1}';
    _sessions.insert(0, session.copyWith(id: id));
    _emit();
    return id;
  }

  @override
  Future<void> updateSession(String uid, GuidanceSession session) async {
    final idx = _sessions.indexWhere((s) => s.id == session.id);
    if (idx != -1) {
      _sessions[idx] = session;
      _emit();
    }
  }

  @override
  Future<void> toggleRevision(
    String uid,
    GuidanceSession session,
    String revisionId,
  ) async {
    final idx = _sessions.indexWhere((s) => s.id == session.id);
    if (idx == -1) return;
    final current = _sessions[idx];
    final updated = current.copyWith(
      revisi: current.revisi
          .map((r) => r.id == revisionId ? r.copyWith(selesai: !r.selesai) : r)
          .toList(),
    );
    _sessions[idx] = updated;
    _emit();
  }

  @override
  Future<void> deleteSession(String uid, String sessionId) async {
    _sessions.removeWhere((s) => s.id == sessionId);
    _emit();
  }
}

class _FakeAudioChunkRepository implements AudioChunkRepository {
  _FakeAudioChunkRepository(List<LocalAudioChunk> initial)
      : _chunks = List<LocalAudioChunk>.from(initial);

  final List<LocalAudioChunk> _chunks;
  final _changes = StreamController<void>.broadcast();

  @override
  Future<LocalAudioChunk> insertChunk(LocalAudioChunk chunk) async {
    final inserted = chunk.copyWith(id: _chunks.length + 1);
    _chunks.add(inserted);
    _changes.add(null);
    return inserted;
  }

  @override
  Future<List<LocalAudioChunk>> getChunksForSession(String sessionId) async {
    return _chunks.where((c) => c.sessionId == sessionId).toList();
  }

  @override
  Stream<List<LocalAudioChunk>> watchChunksForSession(String sessionId) async* {
    yield await getChunksForSession(sessionId);
    await for (final _ in _changes.stream) {
      yield await getChunksForSession(sessionId);
    }
  }

  @override
  Future<List<LocalAudioChunk>> getAllUnbackedChunks() async =>
      _chunks.where((c) => !c.isBackedUp).toList();

  @override
  Future<void> updateTranscription({
    required int chunkId,
    required ChunkTranscriptionStatus status,
    String? transcriptText,
  }) async {}

  @override
  Future<void> updateBackupStatus({
    required int chunkId,
    required ChunkBackupStatus status,
    String? driveFileId,
  }) async {}

  @override
  Future<void> deleteChunk(int chunkId, {bool deleteLocalFile = false}) async {
    _chunks.removeWhere((c) => c.id == chunkId);
    _changes.add(null);
  }

  @override
  Future<void> deleteChunksForSession(
    String sessionId, {
    bool deleteLocalFiles = true,
  }) async {
    _chunks.removeWhere((c) => c.sessionId == sessionId);
    _changes.add(null);
  }
}

GuidanceSession _buildTestSession() {
  final now = DateTime(2026, 12, 3);
  return GuidanceSession(
    id: 's1',
    tanggal: now,
    dosen: 'Pembimbing 1',
    bab: 'Bab 3',
    topik: 'Revisi Metodologi TA',
    status: SessionStatus.selesai,
    transkrip: 'Diskusi metrik F1-score.',
    ringkasan: const SessionSummary(
      singkat: 'Perlu tambah diagram alur.',
      poinBahasan: [TimedPoint(teks: 'Pembahasan F1-score', waktuDetik: 120)],
    ),
    revisi: const [
      RevisionItem(id: 'r1', teks: 'Tambahkan diagram alur sistem', selesai: false),
    ],
    audio: const [],
    dibuat: now,
    diubah: now,
  );
}

void main() {
  testWidgets('unauthenticated user lands on login screen and sees validation', (tester) async {
    final authRepo = _FakeAuthRepository(null);
    final sessionRepo = _FakeSessionRepository(const []);
    final chunkRepo = _FakeAudioChunkRepository(const []);

    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          authRepositoryProvider.overrideWithValue(authRepo),
          sessionRepositoryProvider.overrideWithValue(sessionRepo),
          audioChunkRepositoryProvider.overrideWithValue(chunkRepo),
        ],
        child: BimoraApp(routerProvider: mobileRouterProvider),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.text(BimoraStrings.loginTitle), findsOneWidget);

    await tester.tap(find.byKey(const Key('auth_submit_button')));
    await tester.pumpAndSettle();

    expect(find.text('Masukkan email yang valid.'), findsOneWidget);
    expect(find.text('Kata sandi minimal 6 karakter.'), findsOneWidget);
  });

  testWidgets('verified user sees sessions, searches, and toggles revision', (tester) async {
    final authRepo = _FakeAuthRepository(
      const AuthUser(uid: 'u1', email: 'mahasiswa@kampus.ac.id', emailVerified: true),
    );
    final sessionRepo = _FakeSessionRepository([_buildTestSession()]);
    final chunkRepo = _FakeAudioChunkRepository([
      LocalAudioChunk(
        id: 1,
        sessionId: 's1',
        urutan: 1,
        pathFile: '/tmp/part1.m4a',
        ukuranBytes: 3145728,
        durasiDetik: 600,
        offsetMulaiDetik: 0,
        updatedAt: DateTime(2026, 12, 3),
      ),
    ]);

    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          authRepositoryProvider.overrideWithValue(authRepo),
          sessionRepositoryProvider.overrideWithValue(sessionRepo),
          audioChunkRepositoryProvider.overrideWithValue(chunkRepo),
        ],
        child: BimoraApp(routerProvider: mobileRouterProvider),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.text('Revisi Metodologi TA'), findsOneWidget);
    expect(find.text('1 item aktif lintas sesi'), findsOneWidget);

    // Search miss shows empty search state
    await tester.enterText(find.byKey(const Key('sessions_search_field')), 'tidakada');
    await tester.pumpAndSettle();
    expect(find.text(BimoraStrings.emptySearchTitle), findsOneWidget);

    // Reset search and open session detail
    await tester.tap(find.text('Reset Filter'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Revisi Metodologi TA'));
    await tester.pumpAndSettle();

    expect(find.text('Detail Catatan'), findsOneWidget);

    // Switch to Tindak Lanjut tab and toggle checkbox
    await tester.tap(find.text('Tindak Lanjut (1)'));
    await tester.pumpAndSettle();
    expect(find.text('Tambahkan diagram alur sistem'), findsOneWidget);

    await tester.tap(find.byType(Checkbox));
    await tester.pumpAndSettle();
    expect(find.text('1 dari 1 tindak lanjut selesai'), findsOneWidget);

    // Switch to Audio tab on mobile and verify local chunk is displayed
    await tester.tap(find.text('Audio'));
    await tester.pumpAndSettle();
    expect(find.text('Potongan 1'), findsOneWidget);
    expect(find.text('LOKAL DI HP'), findsOneWidget);
  });

  testWidgets('web reader renders desktop split-view without mobile audio/edit controls', (tester) async {
    tester.view.physicalSize = const Size(1280, 800);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    final authRepo = _FakeAuthRepository(
      const AuthUser(uid: 'u1', email: 'pengguna@email.com', emailVerified: true),
    );
    final sessionRepo = _FakeSessionRepository([_buildTestSession()]);

    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          authRepositoryProvider.overrideWithValue(authRepo),
          sessionRepositoryProvider.overrideWithValue(sessionRepo),
        ],
        child: BimoraApp(routerProvider: webRouterProvider),
      ),
    );
    await tester.pumpAndSettle();

    // Split view displays list card + detail pane simultaneously
    expect(find.text('Revisi Metodologi TA'), findsNWidgets(2));
    expect(find.byKey(const Key('copy_markdown_button')), findsOneWidget);
    expect(find.byKey(const Key('add_session_fab')), findsNothing);
    expect(find.text('Audio'), findsNothing);
    expect(find.text(BimoraStrings.edit), findsNothing);
    expect(find.text(BimoraStrings.delete), findsNothing);

    // Web reader can check off action items directly
    await tester.tap(find.text('Tindak Lanjut (1)'));
    await tester.pumpAndSettle();
    await tester.tap(find.byType(Checkbox));
    await tester.pumpAndSettle();
    expect(find.text('1 dari 1 tindak lanjut selesai'), findsOneWidget);
  });
}
