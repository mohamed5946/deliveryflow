import 'dart:io';

import 'package:deliveryflow/theme/app_theme.dart';
import 'package:deliveryflow/theme/design_system.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

/// v27.42 fixes, pinned:
/// 1. «لا» arrival action receiver declared (manifest test) +
///    background handler re-registered by the tracking poster.
/// 2. Pushed-over-shell screens add nav clearance so the floating
///    pill never covers their last content/action.
/// 3. Liquid Glass: near-clear fill, emphasis fill for floating
///    surfaces, dialog body text readable, «No» a distinct pill.
/// 4. Schedule day name one line (schedule_screen_test).
void main() {
  group('Frost Clay fill law', () {
    test('light plain fill is frost clay porcelain', () {
      expect(GlassTokens.fillColors(isDark: false), const [
        Color(0xFCFFFFFF),
        Color(0xF8F7FAFF),
        Color(0xF5E9F0FB),
      ]);
    });

    test('light emphasis fill stays bright for dialog text', () {
      expect(GlassTokens.fillColors(isDark: false, emphasis: true),
          const [
            Color(0xFAFFFFFF),
            Color(0xF5F7FAFF),
            Color(0xF0E9F0FB),
          ]);
    });

    test('dark plain fill is slate clay, tinted emphasis present',
        () {
      expect(GlassTokens.fillColors(isDark: true), const [
        Color(0xE6222938),
        Color(0xE01B212E),
        Color(0xDC151A25),
      ]);
      expect(
        GlassTokens.fillColors(
            isDark: true, tint: GlassTokens.dialogTint, emphasis: true),
        [
          GlassTokens.dialogTint.withValues(alpha: 0.44),
          GlassTokens.dialogTint.withValues(alpha: 0.32),
          GlassTokens.dialogTint.withValues(alpha: 0.24),
        ],
      );
    });

    test('rim is brightest at the top edge in both themes', () {
      for (final isDark in [true, false]) {
        final rim = GlassTokens.rimColors(isDark);
        expect(rim.first.a, greaterThan(rim[1].a));
        if (!isDark) {
          expect(rim[1].a, greaterThan(rim.last.a));
        }
      }
    });
  });

  group('dialog readability (light)', () {
    testWidgets('body text strong, No is a distinct glass pill',
        (tester) async {
      await tester.pumpWidget(
        MaterialApp(
          theme: AppTheme.light(),
          home: Scaffold(
            body: Builder(
              builder: (context) => ElevatedButton(
                onPressed: () => showGlassDialog<bool>(
                  context: context,
                  title: const Text('Cancel order'),
                  content: const Text('Cancel this order?'),
                  actions: [
                    TextButton(
                      onPressed: () => Navigator.pop(context, false),
                      child: const Text('No'),
                    ),
                    FilledButton(
                      onPressed: () => Navigator.pop(context, true),
                      child: const Text('Yes'),
                    ),
                  ],
                ),
                child: const Text('open'),
              ),
            ),
          ),
        ),
      );
      await tester.tap(find.text('open'));
      // Bounded pumps, never pumpAndSettle: glass backdrop blur /
      // entrance animations must not be able to hang CI.
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 600));

      // Body text: bigger, heavier, full-strength near-black.
      final bodyStyle = tester
          .widget<DefaultTextStyle>(
            find
                .ancestor(
                  of: find.text('Cancel this order?'),
                  matching: find.byType(DefaultTextStyle),
                )
                .first,
          )
          .style;
      expect(bodyStyle.fontSize, 15.5);
      expect(bodyStyle.fontWeight, FontWeight.w600);
      expect(bodyStyle.color, LiquidPalette.textPrimary);

      // «No» action theme: glass pill background + dark text.
      final actionTheme = tester
          .widgetList<Theme>(
            find.ancestor(
              of: find.text('No'),
              matching: find.byType(Theme),
            ),
          )
          .first
          .data;
      final noStyle = actionTheme.textButtonTheme.style!;
      expect(
        noStyle.backgroundColor!.resolve(<WidgetState>{}),
        Colors.white.withValues(alpha: 0.55),
      );
      expect(
        noStyle.foregroundColor!.resolve(<WidgetState>{}),
        LiquidPalette.textPrimary,
      );
      expect(noStyle.shape!.resolve(<WidgetState>{}),
          isA<StadiumBorder>());
    });
  });

  group('nav clearance on pushed-over-shell screens', () {
    // Source pins: each of these screens is pushed on a shell
    // branch navigator, so the floating pill overlays it; the
    // scrollable/floating stack must add navClearanceOf.
    const screens = [
      'lib/features/daily_orders/order_detail_screen.dart',
      'lib/features/notifications/notifications_screen.dart',
      'lib/features/history/day_orders_screen.dart',
      'lib/features/history/history_screen.dart',
      'lib/features/search/customer_search_screen.dart',
      'lib/features/weekly_reports/weekly_heatmap_screen.dart',
      'lib/features/profile/profile_screen.dart',
      'lib/features/navigation/navigation_screen.dart',
      'lib/core/update/software_update_screen.dart',
    ];
    for (final path in screens) {
      test('$path adds nav clearance', () {
        expect(File(path).readAsStringSync(),
            contains('GlassTokens.navClearanceOf(context)'));
      });
    }
  });

  group('arrival «لا» hardening', () {
    test('poster re-registers background handler, failures logged',
        () {
      final src = File('lib/core/tracking/arrival_notifications.dart')
          .readAsStringSync();
      expect(src, contains('onDidReceiveBackgroundNotificationResponse:'));
      expect(src, contains('arrival_diagnostics.log'));
    });
  });
}
