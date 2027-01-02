import 'dart:io';

import 'package:deliveryflow/features/registration/invite_api.dart';
import 'package:deliveryflow/features/registration/invite_entry.dart';
import 'package:deliveryflow/splash/deliveryflow_splash_screen.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  setUpAll(() async {
    final loader = FontLoader('Cairo')
      ..addFont(rootBundle.load('assets/fonts/Cairo.ttf'));
    await loader.load();
    await _loadGeminiSplashFontsForGolden();
  });

  testWidgets('invite trial screenshot evidence', (tester) async {
    tester.view.physicalSize = const Size(390, 844);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    await tester.pumpWidget(
      MaterialApp(
        theme: ThemeData(fontFamily: 'Cairo'),
        home: Scaffold(
          body: InviteEntry(
            verify: (_) async =>
                const InviteRedeemResult(InviteRedeemStatus.wrong),
            onVerified: () {},
            supportLauncher: (_) async => true,
          ),
        ),
      ),
    );
    await tester.pump();
    await tester.runAsync(() async {
      await precacheImage(
        const AssetImage('assets/branding/deliveryflow_logo.png'),
        tester.element(find.byType(InviteEntry)),
      );
    });
    await tester.enterText(find.byKey(const ValueKey('inviteBox-0')), '1');
    await tester.pumpAndSettle();
    await expectLater(
      find.byType(InviteEntry),
      matchesGoldenFile('goldens/invite_trial_boxes_logo.png'),
    );

    final help = find.text('معنديش كود — أعمل إيه؟');
    await tester.ensureVisible(help);
    await tester.pump();
    await tester.tap(help);
    await tester.pumpAndSettle();
    await expectLater(
      find.byType(MaterialApp),
      matchesGoldenFile('goldens/invite_trial_glass_whatsapp.png'),
    );
  });

  testWidgets('Gemini splash exact frame screenshot evidence', (tester) async {
    tester.view.physicalSize = const Size(390, 844);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    await tester.pumpWidget(
      MaterialApp(
        theme: ThemeData(fontFamily: 'Cairo'),
        home: DeliveryFlowSplashScreen(onCompleted: () {}),
      ),
    );

    final frames = <(int, String)>[
      (700, 'gemini_splash_0700ms.png'),
      (1600, 'gemini_splash_1600ms.png'),
      (2400, 'gemini_splash_2400ms.png'),
      (3400, 'gemini_splash_3400ms.png'),
      (4300, 'gemini_splash_4300ms.png'),
    ];
    var elapsed = 0;
    for (final (atMs, file) in frames) {
      await tester.pump(Duration(milliseconds: atMs - elapsed));
      elapsed = atMs;
      await expectLater(
        find.byType(DeliveryFlowSplashScreen),
        matchesGoldenFile('goldens/$file'),
      );
    }
    await tester.pump(const Duration(milliseconds: 700));
  });
}

/// Test-harness only: the app bundles no splash font — on Android
/// the splash resolves to the device system Roboto, with the system
/// Arabic fallback (Noto Sans Arabic) for the tagline, exactly as
/// in Gemini's kit. The test environment has neither, so without
/// this the goldens render Ahem bars/boxes and even shift the logo
/// (the invisible text still takes layout space). Loading the
/// Flutter SDK's Roboto italic faces plus the host's Noto Sans
/// Arabic under the 'Roboto' family makes the frame screenshots
/// show the real device glyphs. Nothing here ships in the app.
Future<void> _loadGeminiSplashFontsForGolden() async {
  Future<ByteData> file(String path) async =>
      ByteData.sublistView(await File(path).readAsBytes());

  final loader = FontLoader('Roboto');
  var added = false;
  final flutterRoot = Platform.environment['FLUTTER_ROOT'];
  if (flutterRoot != null) {
    for (final name in ['Roboto-BoldItalic.ttf', 'Roboto-BlackItalic.ttf']) {
      final path = '$flutterRoot/bin/cache/artifacts/material_fonts/$name';
      if (File(path).existsSync()) {
        loader.addFont(file(path));
        added = true;
      }
    }
  }
  // Deterministic Arabic glyphs in every test host (CI has no
  // Noto Sans Arabic); test harness only, app still uses system.
  loader.addFont(rootBundle.load('assets/fonts/Cairo.ttf'));
  added = true;
  for (final path in <String>[]) {
    if (File(path).existsSync()) {
      loader.addFont(file(path));
      added = true;
    }
  }
  if (added) await loader.load();
}
