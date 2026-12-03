import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../data/repositories/auth_repository.dart';

class AuthRouterRefresh extends ChangeNotifier {
  AuthRouterRefresh(Ref ref) {
    _sub = ref.listen<AsyncValue<AuthUser?>>(
      authStateProvider,
      (_, _) => notifyListeners(),
    );
  }

  late final ProviderSubscription<AsyncValue<AuthUser?>> _sub;

  @override
  void dispose() {
    _sub.close();
    super.dispose();
  }
}

String? authRedirectGuard(Ref ref, GoRouterState state) {
  final authAsync = ref.read(authStateProvider);
  if (authAsync.isLoading) return null;

  final user = authAsync.asData?.value;
  final location = state.matchedLocation;

  if (user == null) {
    return location == '/auth' ? null : '/auth';
  }
  if (!user.emailVerified) {
    return location == '/verify-email' ? null : '/verify-email';
  }
  if (location == '/auth' || location == '/verify-email') {
    return '/';
  }
  return null;
}
