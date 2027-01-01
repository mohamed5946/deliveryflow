import 'package:deliveryflow/features/onboarding/elite_trial_splash_visual.dart';
import 'package:deliveryflow/features/registration/invite_api.dart';
import 'package:deliveryflow/features/registration/invite_entry.dart';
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

  testWidgets('trial splash final logo screenshot evidence', (tester) async {
    tester.view.physicalSize = const Size(390, 844);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    await tester.pumpWidget(
      MaterialApp(
        theme: ThemeData(fontFamily: 'Cairo'),
        home: const Scaffold(
          backgroundColor: Color(0xFF071426),
          body: EliteTrialSplashVisual(progress: 1, tagline: 'DeliveryFlow'),
        ),
      ),
    );
    await tester.runAsync(() async {
      await precacheImage(
        const AssetImage('assets/branding/deliveryflow_logo.png'),
        tester.element(find.byType(EliteTrialSplashVisual)),
      );
    });
    await tester.pump(const Duration(milliseconds: 100));
    await expectLater(
      find.byType(EliteTrialSplashVisual),
      matchesGoldenFile('goldens/elite_trial_splash_new_logo.png'),
    );
  });
}
