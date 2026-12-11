import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'providers/auth_provider.dart';
import 'routes/app_routes.dart';
import 'screens/dashboard_screen.dart';
import 'screens/login_screen.dart';

class ChiScanApp extends ConsumerWidget {
  const ChiScanApp({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    return MaterialApp(
      title: 'ChiScan',
      theme: ThemeData(useMaterial3: true, colorSchemeSeed: Colors.teal),
      home: const _AuthGate(),
      onGenerateRoute: AppRoutes.onGenerateRoute,
    );
  }
}

class _AuthGate extends ConsumerWidget {
  const _AuthGate();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final authState = ref.watch(authProvider);

    return authState.when(
      loading: () => const Scaffold(
        body: Center(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              CircularProgressIndicator(),
              SizedBox(height: 16),
              Text('Memeriksa sesi login...'),
            ],
          ),
        ),
      ),
      error: (_, __) => const LoginScreen(),
      data: (session) =>
          session != null ? const DashboardScreen() : const LoginScreen(),
    );
  }
}
