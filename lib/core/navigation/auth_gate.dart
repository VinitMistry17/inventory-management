import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:inventory_management/core/storage/provider/storage_providers.dart';
import 'package:inventory_management/features/auth/presentation/screens/login_screen.dart';
import 'main_shell.dart';

class AuthGate extends ConsumerWidget {
  const AuthGate({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    return FutureBuilder<String?>(
      future: ref.read(tokenStorageProvider).getToken(),
      builder: (context, snapshot) {
        if (snapshot.connectionState == ConnectionState.waiting) {
          return const Scaffold(body: Center(child: CircularProgressIndicator()));
        }

        final hasToken = snapshot.data != null;
        return hasToken ? const MainShell() : const LoginScreen();
      },
    );
  }
}
