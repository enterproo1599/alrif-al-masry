import 'dart:async';

import 'package:supabase_flutter/supabase_flutter.dart' as sb;

import '../app_config.dart';
import '../models/app_user.dart';

class AuthFailure implements Exception {
  const AuthFailure(this.message, {this.code});
  final String message;
  final String? code;

  @override
  String toString() => message;
}

abstract class AuthRepository {
  Stream<AppUser?> get authChanges;
  Future<AppUser?> restoreSession();
  Future<AppUser> signIn({required String email, required String password});
  Future<AppUser?> signUp({
    required String fullName,
    required String email,
    required String password,
    required String phone,
    required Affiliation affiliation,
    String? entityName,
  });
  Future<AppUser> signInAsGuest();
  Future<void> signOut();
  Future<void> requestPasswordReset(String email);
  Future<void> resendConfirmation(String email);
}

class SupabaseAuthRepository implements AuthRepository {
  SupabaseAuthRepository(this._client);
  final sb.SupabaseClient _client;

  @override
  Stream<AppUser?> get authChanges async* {
    yield* _client.auth.onAuthStateChange
        .asyncMap<AppUser?>((sb.AuthState event) async {
      if (event.session == null) return null;
      return _loadProfile(event.session!.user.id);
    });
  }

  @override
  Future<AppUser?> restoreSession() async {
    final session = _client.auth.currentSession;
    if (session == null) return null;
    return _loadProfile(session.user.id);
  }

  @override
  Future<AppUser> signIn({
    required String email,
    required String password,
  }) async {
    try {
      final response = await _client.auth.signInWithPassword(
        email: email.trim(),
        password: password,
      );
      final user = response.user;
      if (user == null)
        throw const AuthFailure('تعذر تسجيل الدخول. حاول مرة أخرى.');
      return _loadProfile(user.id);
    } on sb.AuthException catch (error) {
      throw AuthFailure(_messageFor(error), code: error.code);
    }
  }

  @override
  Future<AppUser?> signUp({
    required String fullName,
    required String email,
    required String password,
    required String phone,
    required Affiliation affiliation,
    String? entityName,
  }) async {
    try {
      final response = await _client.auth.signUp(
        email: email.trim(),
        password: password,
        data: {
          'full_name': fullName.trim(),
          'phone': phone.trim(),
          'affiliation': affiliation.dbValue,
          'entity_name': entityName?.trim(),
        },
      );
      if (response.session == null) return null;
      return _loadProfile(response.user!.id);
    } on sb.AuthException catch (error) {
      throw AuthFailure(_messageFor(error), code: error.code);
    }
  }

  @override
  Future<AppUser> signInAsGuest() async {
    try {
      final response = await _client.auth.signInAnonymously();
      final user = response.user;
      if (user == null) throw const AuthFailure('تعذر بدء جلسة الضيف.');
      return _loadProfile(user.id);
    } on sb.AuthException catch (error) {
      throw AuthFailure(_messageFor(error), code: error.code);
    }
  }

  @override
  Future<void> signOut() => _client.auth.signOut();

  @override
  Future<void> requestPasswordReset(String email) async {
    try {
      await _client.auth.resetPasswordForEmail(email.trim());
    } on sb.AuthException catch (error) {
      throw AuthFailure(_messageFor(error), code: error.code);
    }
  }

  @override
  Future<void> resendConfirmation(String email) async {
    try {
      await _client.auth.resend(type: sb.OtpType.signup, email: email.trim());
    } on sb.AuthException catch (error) {
      throw AuthFailure(_messageFor(error), code: error.code);
    }
  }

  Future<AppUser> _loadProfile(String userId) async {
    // The auth trigger and the client can race on first sign-in. Retry briefly
    // instead of showing a false "profile missing" error.
    for (var attempt = 0; attempt < 6; attempt++) {
      final row = await _client
          .from('profiles')
          .select('*, companies(id, name, code)')
          .eq('id', userId)
          .maybeSingle();
      if (row != null) return AppUser.fromProfileJson(row);
      await Future<void>.delayed(const Duration(milliseconds: 250));
    }
    throw const AuthFailure(
        'تم إنشاء الحساب لكن تعذر تحميل الملف الشخصي. أعد المحاولة.');
  }

  String _messageFor(sb.AuthException error) {
    final code = error.code ?? '';
    if (code == 'invalid_credentials') {
      return 'البريد الإلكتروني أو كلمة المرور غير صحيحة.';
    }
    if (code == 'email_not_confirmed') {
      return 'افتح رابط التأكيد المرسل إلى بريدك أولًا.';
    }
    if (code == 'user_already_exists') {
      return 'يوجد حساب بهذا البريد بالفعل.';
    }
    if (code == 'over_email_send_rate_limit') {
      return 'تم إرسال رسائل كثيرة. انتظر دقيقة ثم حاول.';
    }
    if (code == 'weak_password') {
      return 'كلمة المرور ضعيفة: استخدم 8 أحرف على الأقل مع رقم وحرف.';
    }
    return error.message.isNotEmpty ? error.message : 'تعذر إكمال العملية.';
  }
}

class UnavailableAuthRepository implements AuthRepository {
  const UnavailableAuthRepository(this.reason);
  final String reason;

  @override
  Stream<AppUser?> get authChanges => const Stream.empty();

  Never _fail() => throw AuthFailure(reason);

  @override
  Future<AppUser?> restoreSession() async => null;

  @override
  Future<AppUser> signIn(
          {required String email, required String password}) async =>
      _fail();

  @override
  Future<AppUser?> signUp({
    required String fullName,
    required String email,
    required String password,
    required String phone,
    required Affiliation affiliation,
    String? entityName,
  }) async =>
      _fail();

  @override
  Future<AppUser> signInAsGuest() async => _fail();

  @override
  Future<void> signOut() async {}

  @override
  Future<void> requestPasswordReset(String email) async => _fail();

  @override
  Future<void> resendConfirmation(String email) async => _fail();
}

class AuthRepositoryFactory {
  static AuthRepository create(AppConfig config) {
    if (!config.hasSupabase) {
      return const UnavailableAuthRepository(
        'لم تُضبط بيانات Supabase. شغّل التطبيق مع SUPABASE_URL وSUPABASE_ANON_KEY.',
      );
    }
    return SupabaseAuthRepository(sb.Supabase.instance.client);
  }
}
