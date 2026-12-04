import 'package:flutter/material.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import 'app_config.dart';
import 'auth/auth_repository.dart';

/// Initializes Supabase only when real compile-time credentials are present.
/// Returns the matching repository so tests can inject a fake.
Future<AuthRepository> bootstrapAuth(AppConfig config) async {
  if (!config.hasSupabase) {
    return AuthRepositoryFactory.create(config);
  }
  await Supabase.initialize(
    url: config.supabaseUrl,
    anonKey: config.supabaseAnonKey,
    debug: false,
  );
  return AuthRepositoryFactory.create(config);
}

/// Kept here so widget tests can build the app without Supabase initialization.
Widget buildConfiguredApp({
  required AuthRepository repository,
  required Widget home,
}) {
  return _RepositoryScope(repository: repository, child: home);
}

class _RepositoryScope extends InheritedWidget {
  const _RepositoryScope({required this.repository, required super.child});
  final AuthRepository repository;

  bool updateShouldNotify(_RepositoryScope oldWidget) =>
      oldWidget.repository != repository;
}
