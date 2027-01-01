import 'package:deliveryflow/core/update/post_update_welcome.dart';
import 'package:deliveryflow/l10n/gen/app_localizations.dart';
import 'package:deliveryflow/theme/app_theme.dart';
import 'package:flutter/material.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// v27.41 (item 9): one-time post-update welcome dialog
/// «أي خدمة يا اخواتي مغربي وأبانوب» / «خلصانة». Existing users only, once,
/// never again after dismissal; fresh installs store silently.
void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  setUp(() {
    SharedPreferences.setMockInitialValues({});
  });

  group('decidePostUpdateWelcome (pure)', () {
    test('existing user upgrading to 75, nothing stored → show', () {
      expect(
        decidePostUpdateWelcome(
            storedCode: null, currentCode: 75, existingUser: true),
        PostUpdateWelcomeDecision.show,
      );
    });

    test('fresh install on 75 → store silently, never show', () {
      expect(
        decidePostUpdateWelcome(
            storedCode: null, currentCode: 75, existingUser: false),
        PostUpdateWelcomeDecision.storeSilently,
      );
    });

    test('already seen (stored 75) → nothing, even for existing user',
        () {
      expect(
        decidePostUpdateWelcome(
            storedCode: 75, currentCode: 75, existingUser: true),
        PostUpdateWelcomeDecision.nothing,
      );
      // And it stays nothing on every later version.
      expect(
        decidePostUpdateWelcome(
            storedCode: 75, currentCode: 90, existingUser: true),
        PostUpdateWelcomeDecision.nothing,
      );
    });

    test('skip-version: existing user jumps 73 → 76 → show once', () {
      expect(
        decidePostUpdateWelcome(
            storedCode: null, currentCode: 76, existingUser: true),
        PostUpdateWelcomeDecision.show,
      );
      // Fresh install straight onto 76: silent store, no show.
      expect(
        decidePostUpdateWelcome(
            storedCode: null, currentCode: 76, existingUser: false),
        PostUpdateWelcomeDecision.storeSilently,
      );
    });

    test('saw the 74 test build (stored 74) → shows again on 75', () {
      expect(
        decidePostUpdateWelcome(
            storedCode: 74, currentCode: 75, existingUser: true),
        PostUpdateWelcomeDecision.show,
      );
    });

    test('build predating the welcome (74) → nothing, stores nothing',
        () {
      expect(
        decidePostUpdateWelcome(
            storedCode: null, currentCode: 74, existingUser: true),
        PostUpdateWelcomeDecision.nothing,
      );
      expect(
        decidePostUpdateWelcome(
            storedCode: null, currentCode: 74, existingUser: false),
        PostUpdateWelcomeDecision.nothing,
      );
    });
  });

  group('welcome dialog (widget)', () {
    Future<void> pumpHost(
      WidgetTester tester, {
      required bool? existingUser,
      required int currentCode,
    }) async {
      await tester.pumpWidget(
        MaterialApp(
          theme: AppTheme.light(),
          locale: const Locale('ar'),
          supportedLocales: const [Locale('ar'), Locale('en')],
          localizationsDelegates: const [
            AppLocalizations.delegate,
            GlobalMaterialLocalizations.delegate,
            GlobalWidgetsLocalizations.delegate,
            GlobalCupertinoLocalizations.delegate,
          ],
          home: Scaffold(
            body: Builder(
              builder: (context) => ElevatedButton(
                key: const ValueKey('launch'),
                onPressed: () => maybeShowPostUpdateWelcome(
                  context,
                  existingUserAtLaunch: existingUser,
                  currentCodeOverride: currentCode,
                ),
                child: const Text('launch'),
              ),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();
    }

    Future<void> launch(WidgetTester tester) async {
      await tester.tap(find.byKey(const ValueKey('launch')));
      await tester.pumpAndSettle();
    }

    testWidgets('upgrade: shows text + button; خلصانة dismisses, '
        'persists seen, second launch shows nothing', (tester) async {
      await pumpHost(tester, existingUser: true, currentCode: 75);
      await launch(tester);
      expect(find.text('أي خدمة يا اخواتي مغربي وأبانوب'), findsOneWidget);
      expect(find.text('خلصانة'), findsOneWidget);

      // Barrier tap does NOT dismiss (button is the way out).
      await tester.tapAt(const Offset(8, 8));
      await tester.pumpAndSettle();
      expect(find.text('أي خدمة يا اخواتي مغربي وأبانوب'), findsOneWidget);

      await tester
          .tap(find.byKey(const ValueKey('post-update-welcome-done')));
      await tester.pumpAndSettle();
      expect(find.text('أي خدمة يا اخواتي مغربي وأبانوب'), findsNothing);
      final prefs = await SharedPreferences.getInstance();
      expect(prefs.getInt(postUpdateSeenCodeKey), 75);

      // Second launch: never again.
      await launch(tester);
      expect(find.text('أي خدمة يا اخواتي مغربي وأبانوب'), findsNothing);
    });

    testWidgets('Android Back dismisses and marks seen (no trap)',
        (tester) async {
      await pumpHost(tester, existingUser: true, currentCode: 75);
      await launch(tester);
      expect(find.text('أي خدمة يا اخواتي مغربي وأبانوب'), findsOneWidget);
      await tester.binding.handlePopRoute();
      await tester.pumpAndSettle();
      expect(find.text('أي خدمة يا اخواتي مغربي وأبانوب'), findsNothing);
      final prefs = await SharedPreferences.getInstance();
      expect(prefs.getInt(postUpdateSeenCodeKey), 75);
    });

    testWidgets('fresh install: no dialog, code stored silently',
        (tester) async {
      await pumpHost(tester, existingUser: false, currentCode: 75);
      await launch(tester);
      expect(find.text('أي خدمة يا اخواتي مغربي وأبانوب'), findsNothing);
      final prefs = await SharedPreferences.getInstance();
      expect(prefs.getInt(postUpdateSeenCodeKey), 75);
    });

    testWidgets('already seen: no dialog', (tester) async {
      SharedPreferences.setMockInitialValues(
          {postUpdateSeenCodeKey: 75});
      await pumpHost(tester, existingUser: true, currentCode: 75);
      await launch(tester);
      expect(find.text('أي خدمة يا اخواتي مغربي وأبانوب'), findsNothing);
    });

    testWidgets('skip-version 76: shows once, stores 76',
        (tester) async {
      await pumpHost(tester, existingUser: true, currentCode: 76);
      await launch(tester);
      expect(find.text('أي خدمة يا اخواتي مغربي وأبانوب'), findsOneWidget);
      await tester
          .tap(find.byKey(const ValueKey('post-update-welcome-done')));
      await tester.pumpAndSettle();
      final prefs = await SharedPreferences.getInstance();
      expect(prefs.getInt(postUpdateSeenCodeKey), 76);
      await launch(tester);
      expect(find.text('أي خدمة يا اخواتي مغربي وأبانوب'), findsNothing);
    });

    testWidgets('unknown snapshot (null): does nothing at all',
        (tester) async {
      await pumpHost(tester, existingUser: null, currentCode: 75);
      await launch(tester);
      expect(find.text('أي خدمة يا اخواتي مغربي وأبانوب'), findsNothing);
      final prefs = await SharedPreferences.getInstance();
      expect(prefs.getInt(postUpdateSeenCodeKey), isNull);
    });
  });
}
