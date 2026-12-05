import 'package:alrif_app/core/auth/auth_controller.dart';
import 'package:alrif_app/core/auth/auth_repository.dart';
import 'package:alrif_app/core/models/app_user.dart';
import 'package:alrif_app/ui/auth/login_screen.dart';
import 'package:flutter/material.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:flutter_test/flutter_test.dart';

const _readyUser = AppUser(
  id: 'u1',
  fullName: 'م. أحمد علي',
  email: 'engineer@example.com',
  role: UserRole.consultantEngineer,
  affiliation: Affiliation.consultantOffice,
  activationStatus: ActivationStatus.active,
  isActive: true,
  companyId: 'c1',
  companyName: 'مكتب النيل',
);

const _guestUser = AppUser(
  id: 'guest1',
  fullName: 'ضيف',
  role: UserRole.guest,
  affiliation: Affiliation.guest,
  activationStatus: ActivationStatus.active,
  isActive: true,
  isAnonymous: true,
);

class _FakeAuthRepository implements AuthRepository {
  _FakeAuthRepository({
    this.restoreUser,
    this.signInUser,
    this.signInError,
    this.guestUser,
    this.guestError,
    this.resetError,
  });

  final AppUser? restoreUser;
  final AppUser? signInUser;
  final AuthFailure? signInError;
  final AppUser? guestUser;
  final AuthFailure? guestError;
  final AuthFailure? resetError;

  final List<String> emails = <String>[];
  final List<String> passwords = <String>[];
  final List<String> resetEmails = <String>[];

  @override
  Stream<AppUser?> get authChanges => const Stream<AppUser?>.empty();

  @override
  Future<AppUser?> restoreSession() async => restoreUser;

  @override
  Future<AppUser> signIn({
    required String email,
    required String password,
  }) async {
    emails.add(email);
    passwords.add(password);
    final error = signInError;
    if (error != null) throw error;
    final user = signInUser;
    if (user == null) throw StateError('signInUser not configured');
    return user;
  }

  @override
  Future<AppUser?> signUp({
    required String fullName,
    required String email,
    required String password,
    required String phone,
    required Affiliation affiliation,
    String? entityName,
  }) async =>
      signInUser;

  @override
  Future<AppUser> signInAsGuest() async {
    final error = guestError;
    if (error != null) throw error;
    final user = guestUser;
    if (user == null) throw StateError('guestUser not configured');
    return user;
  }

  @override
  Future<void> signOut() async {}

  @override
  Future<void> requestPasswordReset(String email) async {
    resetEmails.add(email);
    final error = resetError;
    if (error != null) throw error;
  }

  @override
  Future<void> resendConfirmation(String email) async {}
}

Future<AuthController> _pumpLogin(
  WidgetTester tester,
  _FakeAuthRepository repository, {
  VoidCallback? onAuthenticated,
  VoidCallback? onGuest,
  VoidCallback? onSignUpRequested,
}) async {
  tester.view.physicalSize = const Size(1100, 1900);
  tester.view.devicePixelRatio = 1.0;
  addTearDown(tester.view.resetPhysicalSize);
  addTearDown(tester.view.resetDevicePixelRatio);

  final controller = AuthController(repository);
  addTearDown(controller.dispose);
  await controller.initialize();

  await tester.pumpWidget(MaterialApp(
    locale: const Locale('ar'),
    supportedLocales: const [Locale('ar'), Locale('en')],
    localizationsDelegates: GlobalMaterialLocalizations.delegates,
    home: LoginScreen(
      controller: controller,
      onAuthenticated: onAuthenticated ?? () {},
      onGuest: onGuest ?? () {},
      onSignUpRequested: onSignUpRequested ?? () {},
    ),
  ));
  await tester.pumpAndSettle();
  return controller;
}

Future<void> _tapVisible(WidgetTester tester, Finder finder) async {
  await tester.ensureVisible(finder);
  await tester.pumpAndSettle();
  await tester.tap(finder);
  await tester.pumpAndSettle();
}

void main() {
  testWidgets('renders the Arabic login screen right-to-left', (tester) async {
    await _pumpLogin(tester, _FakeAuthRepository());

    expect(find.text('الريف المصرى'), findsOneWidget);
    expect(find.text('تسجيل الدخول'), findsWidgets);
    expect(find.text('البريد الإلكتروني'), findsOneWidget);
    expect(find.text('كلمة المرور'), findsOneWidget);
    expect(find.text('المتابعة كضيف'), findsOneWidget);

    final context = tester.element(find.text('تسجيل الدخول').first);
    expect(Directionality.of(context), TextDirection.rtl);
    expect(tester.takeException(), isNull);
  });

  testWidgets('empty submit shows field errors and never calls the server',
      (tester) async {
    final repository = _FakeAuthRepository();
    await _pumpLogin(tester, repository);

    await _tapVisible(
      tester,
      find.widgetWithText(FilledButton, 'تسجيل الدخول'),
    );

    expect(find.text('أدخل البريد الإلكتروني.'), findsOneWidget);
    expect(find.text('أدخل كلمة المرور.'), findsOneWidget);
    expect(repository.emails, isEmpty);
    expect(repository.passwords, isEmpty);
  });

  testWidgets('valid credentials sign in and call onAuthenticated',
      (tester) async {
    final repository = _FakeAuthRepository(signInUser: _readyUser);
    var authenticated = 0;
    await _pumpLogin(
      tester,
      repository,
      onAuthenticated: () => authenticated++,
    );

    await tester.enterText(
      find.byType(TextFormField).at(0),
      'engineer@example.com',
    );
    await tester.enterText(find.byType(TextFormField).at(1), 'Password123');
    await _tapVisible(
      tester,
      find.widgetWithText(FilledButton, 'تسجيل الدخول'),
    );

    expect(repository.emails.single, 'engineer@example.com');
    expect(repository.passwords.single, 'Password123');
    expect(authenticated, 1);
    expect(find.text('تعذر تسجيل الدخول'), findsNothing);
  });

  testWidgets('a rejected sign-in shows the failure banner and stays put',
      (tester) async {
    final repository = _FakeAuthRepository(
      signInError: const AuthFailure('تعذر الاتصال بالخادم.'),
    );
    var authenticated = 0;
    await _pumpLogin(
      tester,
      repository,
      onAuthenticated: () => authenticated++,
    );

    await tester.enterText(
      find.byType(TextFormField).at(0),
      'engineer@example.com',
    );
    await tester.enterText(find.byType(TextFormField).at(1), 'Password123');
    await _tapVisible(
      tester,
      find.widgetWithText(FilledButton, 'تسجيل الدخول'),
    );

    expect(authenticated, 0);
    expect(find.text('تعذر تسجيل الدخول'), findsOneWidget);
    expect(find.text('تعذر الاتصال بالخادم.'), findsOneWidget);
  });

  testWidgets('guest button opens the read-only gate with its own warning',
      (tester) async {
    await _pumpLogin(tester, _FakeAuthRepository());

    await _tapVisible(
      tester,
      find.widgetWithText(OutlinedButton, 'المتابعة كضيف'),
    );

    expect(find.text('دخول للاستعراض فقط'), findsOneWidget);
    expect(find.text('متابعة كضيف'), findsOneWidget);
    expect(find.text('غير المسموح'), findsOneWidget);
  });

  testWidgets('creating a guest session calls onGuest exactly once',
      (tester) async {
    final repository = _FakeAuthRepository(guestUser: _guestUser);
    var guestEntries = 0;
    await _pumpLogin(
      tester,
      repository,
      onGuest: () => guestEntries++,
    );

    await _tapVisible(
      tester,
      find.widgetWithText(OutlinedButton, 'المتابعة كضيف'),
    );
    await _tapVisible(
      tester,
      find.widgetWithText(FilledButton, 'متابعة كضيف'),
    );

    expect(guestEntries, 1);
  });

  testWidgets('password reset dialog validates and reports that email was sent',
      (tester) async {
    final repository = _FakeAuthRepository();
    await _pumpLogin(tester, repository);

    await _tapVisible(tester, find.text('نسيت كلمة المرور؟'));
    expect(find.text('إعادة تعيين كلمة المرور'), findsOneWidget);

    final dialogField = find.descendant(
      of: find.byType(AlertDialog),
      matching: find.byType(TextFormField),
    );
    await tester.enterText(dialogField, 'forgot@example.com');
    await _tapVisible(tester, find.text('إرسال الرابط'));

    expect(repository.resetEmails.single, 'forgot@example.com');
    expect(find.text('تحقق من بريدك'), findsOneWidget);
  });
}
