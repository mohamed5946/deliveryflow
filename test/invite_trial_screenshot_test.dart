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
