import 'dart:async';

import 'package:flutter/foundation.dart';

import '../models/app_user.dart';
import 'auth_repository.dart';

enum SessionStatus { initializing, signedOut, pending, ready, error }

class AuthController extends ChangeNotifier {
  AuthController(this._repository);

  final AuthRepository _repository;
  SessionStatus status = SessionStatus.initializing;
  AppUser? user;
  String? errorMessage;
  bool busy = false;
  StreamSubscription<AppUser?>? _subscription;

  bool get isBusy => busy;

  Future<void> initialize() async {
    status = SessionStatus.initializing;
    errorMessage = null;
    notifyListeners();
    try {
      user = await _repository.restoreSession();
      _applyUser();
      _subscription = _repository.authChanges.listen(
        (next) {
          user = next;
          _applyUser();
        },
        onError: (Object error) {
          errorMessage =
              error is AuthFailure ? error.message : 'انقطعت الجلسة.';
          status = SessionStatus.error;
          notifyListeners();
        },
      );
    } on AuthFailure catch (error) {
      errorMessage = error.message;
      status = SessionStatus.error;
      notifyListeners();
    } catch (_) {
      errorMessage = 'تعذر استعادة الجلسة. تحقق من الاتصال.';
      status = SessionStatus.error;
      notifyListeners();
    }
  }

  Future<bool> signIn({required String email, required String password}) async {
    return _run(() async {
      final signed = await _repository.signIn(email: email, password: password);
      user = signed;
      _applyUser();
      return true;
    });
  }

  /// Returns true when a session exists, false when email confirmation is
  /// required. The caller shows the pending screen in both cases.
  Future<bool> signUp({
    required String fullName,
    required String email,
    required String password,
    required String phone,
    required Affiliation affiliation,
    String? entityName,
  }) async {
    return _run(() async {
      final signed = await _repository.signUp(
        fullName: fullName,
        email: email,
        password: password,
        phone: phone,
        affiliation: affiliation,
        entityName: entityName,
      );
      if (signed == null) {
        status = SessionStatus.pending;
        notifyListeners();
        return false;
      }
      user = signed;
      _applyUser();
      return true;
    });
  }

  Future<bool> continueAsGuest() async {
    return _run(() async {
      user = await _repository.signInAsGuest();
      _applyUser();
      return true;
    });
  }

  Future<void> signOut() async {
    busy = true;
    notifyListeners();
    try {
      await _repository.signOut();
    } finally {
      user = null;
      status = SessionStatus.signedOut;
      busy = false;
      notifyListeners();
    }
  }

  Future<void> refreshProfile() async {
    final current = await _repository.restoreSession();
    user = current;
    _applyUser();
  }

  Future<void> requestPasswordReset(String email) async {
    await _run(() async {
      await _repository.requestPasswordReset(email);
      return true;
    });
  }

  Future<void> resendConfirmation(String email) async {
    await _run(() async {
      await _repository.resendConfirmation(email);
      return true;
    });
  }

  Future<bool> _run(Future<bool> Function() action) async {
    busy = true;
    errorMessage = null;
    notifyListeners();
    try {
      return await action();
    } on AuthFailure catch (error) {
      errorMessage = error.message;
      notifyListeners();
      return false;
    } catch (_) {
      errorMessage = 'حدث خطأ غير متوقع. تحقق من الاتصال وحاول مرة أخرى.';
      notifyListeners();
      return false;
    } finally {
      busy = false;
      notifyListeners();
    }
  }

  void _applyUser() {
    if (user == null) {
      status = SessionStatus.signedOut;
    } else if (user!.canEnter) {
      status = SessionStatus.ready;
    } else {
      status = SessionStatus.pending;
    }
    notifyListeners();
  }

  void dispose() {
    unawaited(_subscription?.cancel());
    super.dispose();
  }
}
