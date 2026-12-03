import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../features/auth/auth_screen.dart';
import '../features/auth/verify_email_screen.dart';
import '../features/sessions/home_screen.dart';
import '../features/sessions/session_detail_screen.dart';
import 'auth_guard.dart';

final webRouterProvider = Provider<GoRouter>((ref) {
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
        builder: (_, _) => const HomeScreen(isWebReader: true),
      ),
      GoRoute(
        path: '/session/:id',
        builder: (_, state) {
          final id = state.pathParameters['id']!;
          return SessionDetailScreen(
            sessionId: id,
            isWebReader: true,
          );
        },
      ),
    ],
  );
});
