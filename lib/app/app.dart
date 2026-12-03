import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../core/strings.dart';
import 'theme.dart';

class BimoraApp extends ConsumerWidget {
  const BimoraApp({super.key, required this.routerProvider});

  final Provider<GoRouter> routerProvider;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final router = ref.watch(routerProvider);
    return MaterialApp.router(
      title: BimoraStrings.appName,
      debugShowCheckedModeBanner: false,
      theme: BimoraTheme.light(),
      routerConfig: router,
    );
  }
}
