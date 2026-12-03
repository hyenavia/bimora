import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../data/repositories/session_repository.dart';
import '../features/auth/auth_screen.dart';
import '../features/auth/verify_email_screen.dart';
import '../features/backup/mobile_settings_content.dart';
import '../features/recording/mobile_session_detail_screen.dart';
import '../features/recording/recorder_screen.dart';
import '../features/sessions/home_screen.dart';
import '../features/sessions/session_form_screen.dart';
import '../features/summary/summary_review_screen.dart';
import '../features/transcription/transcript_correction_screen.dart';
import '../features/transcription/transcription_screen.dart';
import 'auth_guard.dart';

final mobileRouterProvider = Provider<GoRouter>((ref) {
  final refresh = AuthRouterRefresh(ref);
  ref.onDispose(refresh.dispose);

  return GoRouter(
    initialLocation: '/',
    refreshListenable: refresh,
    redirect: (_, state) => authRedirectGuard(ref, state),
    routes: [
      GoRoute(
        path: '/auth',
        builder: (_, _) => const AuthScreen(),
      ),
      GoRoute(
        path: '/verify-email',
        builder: (_, _) => const VerifyEmailScreen(),
      ),
      GoRoute(
        path: '/',
        builder: (_, _) => const HomeScreen(
          isWebReader: false,
          mobileSettingsContent: MobileSettingsContent(),
        ),
      ),
      GoRoute(
        path: '/session/new',
        builder: (_, _) => const SessionFormScreen(),
      ),
      GoRoute(
        path: '/session/record',
        builder: (_, _) => const RecorderScreen(importMode: false),
      ),
      GoRoute(
        path: '/session/import',
        builder: (_, _) => const RecorderScreen(importMode: true),
      ),
      GoRoute(
        path: '/session/:id',
        builder: (_, state) {
          final id = state.pathParameters['id']!;
          final tabParam =
              int.tryParse(state.uri.queryParameters['tab'] ?? '0') ?? 0;
          return MobileSessionDetailScreen(
            sessionId: id,
            initialTabIndex: tabParam,
          );
        },
      ),
      GoRoute(
        path: '/session/:id/record',
        builder: (_, state) {
          final id = state.pathParameters['id']!;
          return RecorderScreen(existingSessionId: id);
        },
      ),
      GoRoute(
        path: '/session/:id/transcribe',
        builder: (_, state) {
          final id = state.pathParameters['id']!;
          return TranscriptionScreen(sessionId: id);
        },
      ),
      GoRoute(
        path: '/session/:id/correct',
        builder: (_, state) {
          final id = state.pathParameters['id']!;
          return TranscriptCorrectionScreen(sessionId: id);
        },
      ),
      GoRoute(
        path: '/session/:id/summarize',
        builder: (_, state) {
          final id = state.pathParameters['id']!;
          final auto = state.uri.queryParameters['auto'] == '1';
          return SummaryReviewScreen(sessionId: id, autoGenerate: auto);
        },
      ),
      GoRoute(
        path: '/session/:id/edit',
        builder: (_, state) {
          final id = state.pathParameters['id']!;
          final sessions =
              ref.read(sessionsStreamProvider).asData?.value ?? const [];
          final existing = sessions.where((s) => s.id == id).firstOrNull;
          return SessionFormScreen(existing: existing);
        },
      ),
    ],
  );
});
