import 'dart:io';

import 'package:deliveryflow/core/app_lock/app_lock_service.dart';
import 'package:deliveryflow/core/elite_trial.dart';
import 'package:deliveryflow/features/onboarding/splash_screen.dart';
import 'package:deliveryflow/features/registration/elite_trial_invite_button.dart';
import 'package:deliveryflow/features/registration/invite_entry.dart';
import 'package:deliveryflow/l10n/gen/app_localizations.dart';
import 'package:deliveryflow/splash/deliveryflow_splash_screen.dart';
import 'package:flutter/material.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';

/// Elite-assets trial work: DF2 icons in the eliteTrial flavor only,
/// trial splash visual behind ELITE_TRIAL, trial invite-page button.
void main() {
  group('trial flag', () {
    test('off by default (no dart-define in tests/prod)', () {
      expect(kEliteTrial, isFalse);
    });

    test('trial splash is Gemini exact 4.9s + 520ms, prod stays 2.5s', () {
      expect(
        SplashScreen.trialTotalDuration,
        const Duration(milliseconds: 4900),
      );
      expect(
        SplashScreen.trialTransitionDuration,
        const Duration(milliseconds: 520),
      );
      expect(SplashScreen.totalDuration, const Duration(milliseconds: 2500));
    });
  });

  group('EliteTrialInviteButton', () {
    Widget app(bool enabled) => MaterialApp(
          home: Scaffold(body: EliteTrialInviteButton(enabled: enabled)),
        );

    testWidgets('hidden without the trial flag', (tester) async {
      await tester.pumpWidget(app(false));
      expect(
          find.byKey(const ValueKey('eliteTrialInviteButton')), findsNothing);
      expect(find.text('تجربة: صفحة كود الدعوة'), findsNothing);
    });

    testWidgets('shown with trial badge when enabled, opens invite page',
        (tester) async {
      await tester.pumpWidget(app(true));
      expect(find.text('تجربة: صفحة كود الدعوة'), findsOneWidget);
      expect(find.text('TRIAL'), findsOneWidget);

      await tester.tap(find.byKey(const ValueKey('eliteTrialInviteButton')));
      await tester.pumpAndSettle();
      expect(find.byType(InviteEntry), findsOneWidget);
      expect(find.textContaining('وضع تجربة'), findsOneWidget);
    });
  });

  group('trial splash', () {
    GoRouter router({required bool eliteTrial}) => GoRouter(
          initialLocation: '/splash',
          routes: [
            GoRoute(
              path: '/splash',
              builder: (context, state) => SplashScreen(eliteTrial: eliteTrial),
            ),
            GoRoute(
              path: '/home',
              builder: (context, state) =>
                  const Scaffold(body: Center(child: Text('home-screen'))),
            ),
          ],
        );

    Widget app(GoRouter r, {ValueNotifier<bool>? gate}) => ProviderScope(
          overrides: [
            if (gate != null) appLockGateOpenProvider.overrideWithValue(gate),
          ],
          child: MaterialApp.router(
            locale: const Locale('ar'),
            supportedLocales: const [Locale('ar'), Locale('en')],
            localizationsDelegates: const [
              AppLocalizations.delegate,
              GlobalMaterialLocalizations.delegate,
              GlobalWidgetsLocalizations.delegate,
              GlobalCupertinoLocalizations.delegate,
            ],
            routerConfig: r,
          ),
        );

    testWidgets('Gemini splash exact, no Welcome login, home at 4900ms',
        (tester) async {
      await tester.pumpWidget(app(router(eliteTrial: true)));
      await tester.pump();
      expect(find.byKey(const ValueKey('geminiExactSplash')), findsOneWidget);
      expect(find.byKey(const ValueKey('dfMonogram')), findsNothing);
      expect(find.text('Welcome back.'), findsNothing);
      expect(find.text('Sign In'), findsNothing);
      expect(find.text('Sign Up'), findsNothing);

      await tester.pump(const Duration(milliseconds: 3400));
      expect(
          find.text('إدارة السواقين والطلبات والمرتبات بذكاء'), findsOneWidget);
      await tester.pump(const Duration(milliseconds: 1400));
      expect(find.text('home-screen'), findsNothing);
      await tester.pump(const Duration(milliseconds: 200));
      await tester.pump();
      expect(find.text('home-screen'), findsOneWidget);
    });

    testWidgets(
        'Gemini splash text uses original platform font, not app Cairo',
        (tester) async {
      // The kit specified no fontFamily and bundled no font, so its
      // vanilla MaterialApp rendered the platform default (Roboto
      // on Android). Under DeliveryFlow's Cairo theme the splash
      // must still pin that family — splash only, app keeps Cairo.
      await tester.pumpWidget(
        MaterialApp(
          theme: ThemeData(fontFamily: 'Cairo'),
          home: DeliveryFlowSplashScreen(onCompleted: () {}),
        ),
      );
      await tester.pump(const Duration(milliseconds: 3400));

      expect(geminiSplashFontFamily, 'Roboto');
      final wordmark = tester.widget<RichText>(
        find.byWidgetPredicate(
          (w) => w is RichText && w.text.toPlainText() == 'DeliveryFlow',
        ),
      );
      final wordStyle = (wordmark.text as TextSpan).style!;
      expect(wordStyle.fontFamily, 'Roboto');
      expect(wordStyle.fontFamily, isNot('Cairo'));
      expect(wordStyle.fontFamilyFallback, isEmpty);
      expect(wordStyle.fontSize, 28);
      expect(wordStyle.fontWeight, FontWeight.w800);
      expect(wordStyle.fontStyle, FontStyle.italic);

      final tagline = tester.widget<Text>(
        find.text('إدارة السواقين والطلبات والمرتبات بذكاء'),
      );
      expect(tagline.style!.fontFamily, 'Roboto');
      expect(tagline.style!.fontFamilyFallback, isEmpty);

      // Only Gemini's Welcome/Sign In/Sign Up page is removed; the
      // existing login/app-lock flow follows (covered above).
      expect(find.text('Welcome back.'), findsNothing);
      expect(find.text('Sign In'), findsNothing);
      expect(find.text('Sign Up'), findsNothing);

      await tester.pump(const Duration(milliseconds: 1600));
    });

    testWidgets('tap does not skip or shorten Gemini splash', (tester) async {
      await tester.pumpWidget(app(router(eliteTrial: true)));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 300));
      await tester.tapAt(const Offset(200, 300));
      await tester.pump(const Duration(milliseconds: 300));
      expect(find.text('home-screen'), findsNothing);
      await tester.pump(const Duration(milliseconds: 4400));
      await tester.pump();
      expect(find.text('home-screen'), findsOneWidget);
    });

    testWidgets('tap does NOT skip production splash', (tester) async {
      await tester.pumpWidget(app(router(eliteTrial: false)));
      await tester.pump();
      expect(find.byKey(const ValueKey('dfMonogram')), findsOneWidget);
      await tester.tapAt(const Offset(200, 300));
      await tester.pump(const Duration(milliseconds: 300));
      expect(find.text('home-screen'), findsNothing);
      // Drain the production controller so no timer leaks.
      await tester.pump(const Duration(milliseconds: 2300));
      await tester.pump();
      expect(find.text('home-screen'), findsOneWidget);
    });

    testWidgets('trial tap cannot bypass a closed lock gate', (tester) async {
      final gate = ValueNotifier<bool>(false);
      await tester.pumpWidget(app(router(eliteTrial: true), gate: gate));
      await tester.pump();
      await tester.tapAt(const Offset(200, 300));
      await tester.pump(const Duration(milliseconds: 500));
      expect(find.text('home-screen'), findsNothing);

      gate.value = true;
      await tester.pump();
      expect(find.byKey(const ValueKey('geminiExactSplash')), findsOneWidget);
      await tester.pump(const Duration(milliseconds: 5000));
      await tester.pump();
      expect(find.text('home-screen'), findsOneWidget);
    });
  });

  group('icons', () {
    test('DF2 icons only in eliteTrial flavor, prod res untouched', () {
      for (final density in ['mdpi', 'hdpi', 'xhdpi', 'xxhdpi', 'xxxhdpi']) {
        for (final name in [
          'ic_launcher.png',
          'ic_launcher_round.png',
          'ic_launcher_foreground.png',
        ]) {
          expect(
            File('android/app/src/eliteTrial/res/mipmap-$density/$name')
                .existsSync(),
            isTrue,
            reason: 'missing eliteTrial $density/$name',
          );
        }
        // Prod flavor has no adaptive/round resources added.
        expect(
          File('android/app/src/main/res/mipmap-$density/'
                  'ic_launcher_foreground.png')
              .existsSync(),
          isFalse,
        );
      }
      expect(
        File('android/app/src/eliteTrial/res/mipmap-anydpi-v26/'
                'ic_launcher.xml')
            .existsSync(),
        isTrue,
      );
      expect(
        File('android/app/src/main/res/mipmap-anydpi-v26/ic_launcher.xml')
            .existsSync(),
        isFalse,
      );
    });

    test('branding masters kept out of pubspec assets (no APK bloat)', () {
      expect(
        File('assets/branding/deliveryflow_icon_1024x1024.png').existsSync(),
        isTrue,
      );
      final pubspec = File('pubspec.yaml').readAsStringSync();
      expect(pubspec, contains('assets/branding/deliveryflow_logo.png'));
      expect(pubspec, isNot(contains('deliveryflow_icon_1024x1024.png')));
      expect(pubspec, isNot(contains('invite_generator_icon_1024x1024.png')));
    });
  });
}
