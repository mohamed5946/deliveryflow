import 'dart:io';

import 'package:deliveryflow/core/app_lock/app_lock_service.dart';
import 'package:deliveryflow/core/database/database_service.dart';
import 'package:deliveryflow/core/notifications/notification_service.dart';
import 'package:deliveryflow/core/providers.dart';
import 'package:deliveryflow/features/profile/profile_screen.dart';
import 'package:deliveryflow/theme/app_theme.dart';
import 'package:flutter/material.dart';
import 'package:deliveryflow/l10n/gen/app_localizations.dart';
import 'package:flutter/services.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:hive/hive.dart';
import 'package:local_auth/local_auth.dart';

/// Fake OS client that can throw a plugin error, return no biometrics,
/// or succeed — drives the v27.26 structured-result mapping.
class _ThrowingClient implements AppLockAuthClient {
  _ThrowingClient({
    this.enrolled = const [],
    this.throwCode,
    this.authResult = true,
  });

  final List<BiometricType> enrolled;
  final String? throwCode;
  final bool authResult;

  @override
  Future<bool> isDeviceSupported() async => true;

  @override
  Future<bool> authenticate({required String localizedReason}) async {
    if (throwCode != null) {
      throw PlatformException(code: throwCode!, message: 'test $throwCode');
    }
    return authResult;
  }

  @override
  Future<List<BiometricType>> getAvailableBiometrics() async => enrolled;

  @override
  Future<AppLockAuthResult> authenticateDetailed({
    required String localizedReason,
  }) async {
    try {
      final ok = await authenticate(localizedReason: localizedReason);
      return AppLockAuthResult(
        ok: ok,
        failure: ok ? null : AppLockFailure.cancelled,
      );
    } on PlatformException catch (e) {
      return AppLockAuthResult(
        ok: false,
        failure: mapAuthException(e),
        detail: '${e.code}: ${e.message}',
      );
    }
  }
}

/// Pumps [screen] inside a minimal localized app with real (temp-dir)
/// Hive-backed providers (same shape as widget_test's pumpScreen).
Future<void> _pumpScreen(
  WidgetTester tester,
  Widget screen, {
  required DatabaseService db,
}) async {
  await tester.pumpWidget(
    ProviderScope(
      overrides: [
        databaseServiceProvider.overrideWithValue(db),
        notificationServiceProvider.overrideWithValue(NotificationService()),
      ],
      child: MaterialApp(
        theme: AppTheme.light(),
        darkTheme: AppTheme.dark(),
        themeMode: ThemeMode.system,
        locale: const Locale('ar'),
        supportedLocales: const [Locale('ar'), Locale('en')],
        localizationsDelegates: const [
          AppLocalizations.delegate,
          GlobalMaterialLocalizations.delegate,
          GlobalWidgetsLocalizations.delegate,
          GlobalCupertinoLocalizations.delegate,
        ],
        home: screen,
      ),
    ),
  );
  await tester.pump();
  await tester.pump(const Duration(milliseconds: 500));
}

void main() {
  group('v27.26 fingerprint: exception mapping', () {
    test('plugin codes map to specific failures', () {
      expect(mapAuthException(PlatformException(code: 'NotEnrolled')),
          AppLockFailure.notEnrolled);
      expect(mapAuthException(PlatformException(code: 'NotAvailable')),
          AppLockFailure.notAvailable);
      expect(mapAuthException(PlatformException(code: 'LockedOut')),
          AppLockFailure.lockedOut);
      expect(mapAuthException(PlatformException(code: 'PermanentlyLockedOut')),
          AppLockFailure.lockedOut);
      expect(mapAuthException(PlatformException(code: 'auth_in_progress')),
          AppLockFailure.busy);
      expect(mapAuthException(PlatformException(code: 'no_activity')),
          AppLockFailure.busy);
      expect(mapAuthException(PlatformException(code: 'SomethingElse')),
          AppLockFailure.unknown);
      expect(mapAuthException(StateError('boom')), AppLockFailure.unknown);
    });

    test('throwing client yields structured result with detail', () async {
      final svc = AppLockService(_ThrowingClient(throwCode: 'NotAvailable'));
      final r = await svc.authenticateDetailed(localizedReason: 'test');
      expect(r.ok, isFalse);
      expect(r.failure, AppLockFailure.notAvailable);
      expect(r.detail, contains('NotAvailable'));
    });

    test('empty enrolled biometrics is reported, success stays ok', () async {
      final empty = AppLockService(_ThrowingClient(enrolled: const []));
      expect(await empty.enrolledBiometrics(), isEmpty);
      final okSvc = AppLockService(
          _ThrowingClient(enrolled: const [BiometricType.fingerprint]));
      expect(await okSvc.enrolledBiometrics(), [BiometricType.fingerprint]);
      final r = await okSvc.authenticateDetailed(localizedReason: 'test');
      expect(r.ok, isTrue);
      expect(r.failure, isNull);
    });

    test('plain false without exception maps to cancelled', () async {
      final svc = AppLockService(_ThrowingClient(authResult: false));
      final r = await svc.authenticateDetailed(localizedReason: 'test');
      expect(r.ok, isFalse);
      expect(r.failure, AppLockFailure.cancelled);
    });
  });

  group('v27.26 fingerprint: wiring', () {
    test('service exposes detailed auth + enrolled precheck, gate uses it', () {
      final service =
          File('lib/core/app_lock/app_lock_service.dart').readAsStringSync();
      expect(service, contains('authenticateDetailed'));
      expect(service, contains('getAvailableBiometrics'));
      expect(service, contains('mapAuthException'));
      // No more swallowed errors in the production client.
      expect(
          service,
          isNot(contains(
              'catch (_) {\n      return false;\n    }\n  }\n\n  @override\n  Future<AppLockAuthResult>')));
      final gate =
          File('lib/core/app_lock/app_lock_gate.dart').readAsStringSync();
      expect(gate, contains('authenticateDetailed'));
      expect(gate, contains('App lock unlock failed'));
      // Lock semantics unchanged: no disable from inside the lock screen.
      expect(gate, isNot(contains('appLockEnabled = false')));
    });

    test('profile toggle logs the exact failure and shows specifics', () {
      final profile =
          File('lib/features/profile/profile_screen.dart').readAsStringSync();
      expect(profile, contains('enrolledBiometrics()'));
      expect(profile, contains('authenticateDetailed'));
      expect(profile, contains('App lock enable failed'));
      expect(profile, contains('appLockNoBiometrics'));
      expect(profile, contains('appLockHardwareUnavailable'));
      expect(profile, contains('appLockLockedOut'));
      expect(profile, contains('appLockAuthCancelled'));
    });
  });

  group('elite-settings profile groups', () {
    late Directory tmp;
    late DatabaseService db;

    setUp(() async {
      tmp = Directory('/tmp/df_v2726_${DateTime.now().microsecondsSinceEpoch}');
      tmp.createSync(recursive: true);
      db = DatabaseService();
      await db.init(hivePath: tmp.path);
    });

    tearDown(() async {
      await Hive.close();
      tmp.deleteSync(recursive: true);
    });

    testWidgets('seven group cards hold only main buttons', (tester) async {
      tester.view.physicalSize = const Size(800, 4000);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.reset);
      await _pumpScreen(tester, const ProfileScreen(), db: db);
      for (final title in [
        'الحساب والشغل',
        'التوصيل والموقع',
        'الإشعارات والتذكيرات',
        'المظهر واللغة',
        'الأمان والخصوصية',
        'البيانات والمزامنة',
        'الدعم والتشخيص',
      ]) {
        expect(find.text(title), findsOneWidget, reason: title);
      }
      // Main buttons are inside the cards; inner controls are not
      // on the main page (they live in each button's page).
      expect(find.text('المظهر'), findsOneWidget);
      expect(find.text('التطبيق'), findsOneWidget);
      expect(find.text('المرتب'), findsOneWidget);
      expect(find.text('الوضع الداكن'), findsNothing);
      expect(find.text('الوضع الفاتح'), findsNothing);
      expect(find.text('قفل التطبيق بالبصمة'), findsOneWidget);
      // Removed duplicate entries.
      expect(find.text('مساعدة ودعم'), findsNothing);
      expect(find.text('وقت الإشعار'), findsNothing);
    });

    testWidgets('theme reveal still works from the appearance group',
        (tester) async {
      tester.view.physicalSize = const Size(800, 4000);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.reset);
      await _pumpScreen(tester, const ProfileScreen(), db: db);
      // Theme controls live inside the Appearance button's page.
      final appearance =
          find.byKey(const ValueKey('settingsMain-appearance'));
      await tester.ensureVisible(appearance);
      await tester.pump(const Duration(seconds: 1));
      await tester.tap(appearance);
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 600));
      expect(find.text('اختار الثيم'), findsOneWidget);
      await tester.ensureVisible(find.text('الوضع الداكن'));
      await tester.pump();
      await tester.runAsync(() async {
        await tester.tap(find.text('الوضع الداكن'));
        for (var i = 0; i < 50; i++) {
          await tester.pump(const Duration(milliseconds: 100));
          if (db.settings.themeMode == 2) break;
        }
      });
      expect(db.settings.themeMode, 2);
    });

    testWidgets('language and notification rows are in their pages',
        (tester) async {
      tester.view.physicalSize = const Size(800, 4000);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.reset);
      await _pumpScreen(tester, const ProfileScreen(), db: db);
      // Not on the main page.
      expect(find.text('العربية', skipOffstage: false), findsNothing);
      expect(find.text('تفعيل الإشعارات'), findsNothing);
      // App lock button in الأمان والخصوصية, present once.
      expect(find.text('قفل التطبيق بالبصمة'), findsOneWidget);
      final language = find.byKey(const ValueKey('settingsMain-language'));
      await tester.ensureVisible(language);
      await tester.pump(const Duration(seconds: 1));
      await tester.tap(language);
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 600));
      expect(find.text('العربية'), findsOneWidget);
      expect(find.text('English'), findsOneWidget);
      await tester.tap(find.byType(BackButton));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 600));
      await tester.pump(const Duration(milliseconds: 600));
      final notifications =
          find.byKey(const ValueKey('settingsMain-notifications'));
      await tester.ensureVisible(notifications);
      await tester.pump(const Duration(seconds: 1));
      await tester.tap(notifications);
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 600));
      expect(find.text('تفعيل الإشعارات'), findsOneWidget);
      expect(find.text('تذكير الأوردرات اليومي'), findsOneWidget);
    });

    testWidgets('about rows: contact stays one line, no stacking',
        (tester) async {
      tester.view.physicalSize = const Size(1080, 2400);
      tester.view.devicePixelRatio = 3.0;
      addTearDown(tester.view.reset);
      await _pumpScreen(tester, const ProfileScreen(), db: db);
      final about = find.byKey(const ValueKey('settingsMain-about'));
      await tester.ensureVisible(about);
      await tester.pump(const Duration(seconds: 1));
      await tester.tap(about);
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 600));
      expect(tester.takeException(), isNull);
      expect(find.text('mohamed5946.github.io/portfolio'), findsOneWidget);
      expect(find.text('ma4670156@gmail.com'), findsOneWidget);
      for (final label in ['الموقع الشخصي', 'البريد الإلكتروني']) {
        final box = tester.getSize(find.text(label));
        expect(box.height, lessThan(40), reason: label);
        expect(box.width, greaterThan(20), reason: label);
      }
    });

    test('group wiring: seven groups, detail pages, no sheets', () {
      final profile =
          File('lib/features/profile/profile_screen.dart').readAsStringSync();
      for (final id in [
        'accountWork',
        'deliveryLocation',
        'notificationsReminders',
        'appearanceLanguage',
        'securityPrivacy',
        'dataSync',
        'supportDiagnostics',
      ]) {
        expect(profile, contains("id: '$id'"), reason: id);
      }
      expect(profile, isNot(contains('_ProfileDetailPage')));
      expect(profile, isNot(contains('_quickLinksBody')));
      // Inner setting cards wrap labels/values in full; the old
      // ellipsis truncation must not return.
      expect(profile, contains('SettingsInnerCard'));
      expect(profile, isNot(contains('TextOverflow.ellipsis')));
    });
  });
}
