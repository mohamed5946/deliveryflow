import 'dart:ui';

import 'package:deliveryflow/theme/app_theme.dart';
import 'package:deliveryflow/theme/design_system.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

/// v27.41 item 8: glass tokens, pinned. PlayHub v1.3.2 structure
/// tuned to Apple's system-glass degree at Mohamed's request:
/// blur sigma 28, 3-stop fill with top sheen (dark white
/// .10 → .045 → .02, tint .18 → .08 → .04; light white
/// .30 → .16 → .09, tint .26 → .15 → .09), specular rim (dark
/// white .22, light primary .26), radius 22/16/30, shadow black
/// .35 (light .16) blur 28 offset (0,14) OUTSIDE the clip,
/// dialog/sheet backdrop sigma 20 + barrier black .32.
void main() {
  Future<void> pump(
    WidgetTester tester,
    Widget child, {
    ThemeMode themeMode = ThemeMode.dark,
  }) async {
    await tester.pumpWidget(
      MaterialApp(
        theme: AppTheme.light(),
        darkTheme: AppTheme.dark(),
        themeMode: themeMode,
        home: Scaffold(body: Center(child: child)),
      ),
    );
    await tester.pump();
  }

  BoxDecoration glassFill(WidgetTester tester) {
    // The fill Container is the one carrying a LinearGradient.
    final containers = tester.widgetList<Container>(
      find.descendant(
        of: find.byType(Glass),
        matching: find.byType(Container),
      ),
    );
    for (final c in containers) {
      final d = c.decoration;
      if (d is BoxDecoration && d.gradient is LinearGradient) return d;
    }
    fail('no gradient fill Container inside Glass');
  }

  group('Glass tokens', () {
    test('token constants match Apple glass degree', () {
      expect(GlassTokens.blurSigma, 28);
      expect(GlassTokens.dialogBackdropSigma, 20);
      expect(GlassTokens.radiusL, 22);
      expect(GlassTokens.radiusM, 16);
      expect(GlassTokens.radiusDialog, 30);
      expect(GlassTokens.dialogBarrier, const Color(0x52000000));
    });

    testWidgets('dark fill/border/shadow, vertical gradient',
        (tester) async {
      await pump(tester, const Glass(child: Text('x')));
      final fill = glassFill(tester);
      final gradient = fill.gradient! as LinearGradient;
      expect(gradient.begin, Alignment.topCenter);
      expect(gradient.end, Alignment.bottomCenter);
      expect(gradient.colors, [
        Colors.white.withValues(alpha: 0.10),
        Colors.white.withValues(alpha: 0.045),
        Colors.white.withValues(alpha: 0.02),
      ]);
      expect(gradient.stops, GlassTokens.fillStops);
      expect(
        (fill.border! as Border).top.color,
        Colors.white.withValues(alpha: 0.22),
      );
      // Shadow is OUTSIDE the ClipRRect (DecoratedBox ancestor),
      // never inside the clipped fill (corner wedges).
      expect(fill.boxShadow, isNull);
      final outer = tester.widget<DecoratedBox>(
        find
            .ancestor(
              of: find.byType(ClipRRect),
              matching: find.byType(DecoratedBox),
            )
            .first,
      );
      final shadow =
          (outer.decoration as BoxDecoration).boxShadow!.single;
      expect(shadow.color, Colors.black.withValues(alpha: 0.35));
      expect(shadow.blurRadius, 28);
      expect(shadow.offset, const Offset(0, 14));
      // Default radius 22, and no blur for a non-floating surface.
      final clip = tester.widget<ClipRRect>(find.byType(ClipRRect));
      expect(clip.borderRadius, BorderRadius.circular(22));
      expect(find.byType(BackdropFilter), findsNothing);
      // No RepaintBoundary wrapping the glass surface/blur.
      expect(
        find.descendant(
          of: find.byType(Glass),
          matching: find.byType(RepaintBoundary),
        ),
        findsNothing,
      );
    });

    testWidgets('light fill/border/shadow adaptation', (tester) async {
      await pump(
        tester,
        const Glass(child: Text('x')),
        themeMode: ThemeMode.light,
      );
      final fill = glassFill(tester);
      final gradient = fill.gradient! as LinearGradient;
      expect(gradient.colors, [
        Colors.white.withValues(alpha: 0.30),
        Colors.white.withValues(alpha: 0.16),
        Colors.white.withValues(alpha: 0.09),
      ]);
      expect(
        (fill.border! as Border).top.color,
        LiquidPalette.primaryBlue.withValues(alpha: 0.26),
      );
      final outer = tester.widget<DecoratedBox>(
        find
            .ancestor(
              of: find.byType(ClipRRect),
              matching: find.byType(DecoratedBox),
            )
            .first,
      );
      final shadow =
          (outer.decoration as BoxDecoration).boxShadow!.single;
      expect(shadow.color, Colors.black.withValues(alpha: 0.16));
      expect(shadow.blurRadius, 28);
      expect(shadow.offset, const Offset(0, 14));
    });

    testWidgets('blur: true uses sigma 28 BackdropFilter',
        (tester) async {
      await pump(
        tester,
        const Glass(blur: true, child: Text('x')),
      );
      final filter =
          tester.widget<BackdropFilter>(find.byType(BackdropFilter));
      expect(
        filter.filter,
        ImageFilter.blur(sigmaX: 28, sigmaY: 28),
      );
    });

    testWidgets('dark tint fill is .18 → .08 → .04', (tester) async {
      await pump(
        tester,
        const Glass(
          blur: true,
          tint: GlassTokens.dialogTint,
          child: Text('x'),
        ),
      );
      final gradient = glassFill(tester).gradient! as LinearGradient;
      expect(gradient.colors, [
        GlassTokens.dialogTint.withValues(alpha: 0.18),
        GlassTokens.dialogTint.withValues(alpha: 0.08),
        GlassTokens.dialogTint.withValues(alpha: 0.04),
      ]);
    });

    testWidgets('GlassCard defaults to no blur (scrolling lists)',
        (tester) async {
      await pump(tester, const GlassCard(child: Text('x')));
      expect(find.byType(BackdropFilter), findsNothing);
    });

    testWidgets('GlassNavBar is blurred glass, radius 30',
        (tester) async {
      await pump(
        tester,
        const GlassNavBar(
          selectedIndex: 0,
          onDestinationSelected: _noop,
          icons: [Icons.home_outlined],
          selectedIcons: [Icons.home],
          labels: ['Home'],
        ),
      );
      final filter =
          tester.widget<BackdropFilter>(find.byType(BackdropFilter));
      expect(filter.filter, ImageFilter.blur(sigmaX: 28, sigmaY: 28));
      final clip = tester.widget<ClipRRect>(find.byType(ClipRRect));
      expect(clip.borderRadius, BorderRadius.circular(30));
    });
  });

  group('showGlassDialog two-layer treatment', () {
    testWidgets('backdrop sigma 20 + body sigma 28, barrier .32, '
        'result and dismissal preserved', (tester) async {
      bool? result;
      var completed = false;
      await pump(
        tester,
        Builder(
          builder: (context) => ElevatedButton(
            onPressed: () async {
              result = await showGlassDialog<bool>(
                context: context,
                title: const Text('Title'),
                content: const Text('Body'),
                actions: [
                  TextButton(
                    onPressed: () => Navigator.pop(context, true),
                    child: const Text('OK'),
                  ),
                ],
              );
              completed = true;
            },
            child: const Text('open'),
          ),
        ),
      );
      await tester.tap(find.text('open'));
      await tester.pumpAndSettle();

      final filters = tester
          .widgetList<BackdropFilter>(find.byType(BackdropFilter))
          .map((f) => f.filter)
          .toList();
      expect(filters, contains(ImageFilter.blur(sigmaX: 20, sigmaY: 20)));
      expect(filters, contains(ImageFilter.blur(sigmaX: 28, sigmaY: 28)));
      expect(filters.length, 2);

      // Barrier color: the modal barrier paints black at .32.
      final barrier = tester.widget<ModalBarrier>(
        find.byType(ModalBarrier).last,
      );
      expect(barrier.color, GlassTokens.dialogBarrier);

      // Body radius 30.
      final clips = tester
          .widgetList<ClipRRect>(find.byType(ClipRRect))
          .map((c) => c.borderRadius)
          .toList();
      expect(clips, contains(BorderRadius.circular(30)));

      await tester.tap(find.text('OK'));
      await tester.pumpAndSettle();
      expect(completed, isTrue);
      expect(result, isTrue);
    });

    testWidgets('GlassAlertDialog barrier tap dismisses with null',
        (tester) async {
      var completed = false;
      bool? result = true;
      await pump(
        tester,
        Builder(
          builder: (context) => ElevatedButton(
            onPressed: () async {
              result = await showDialog<bool>(
                context: context,
                builder: (ctx) => const GlassAlertDialog(
                  title: Text('T'),
                  content: Text('C'),
                ),
              );
              completed = true;
            },
            child: const Text('open'),
          ),
        ),
      );
      await tester.tap(find.text('open'));
      await tester.pumpAndSettle();
      // Tap far outside the dialog body: must reach the barrier
      // (the backdrop blur layer is IgnorePointer).
      await tester.tapAt(const Offset(10, 10));
      await tester.pumpAndSettle();
      expect(completed, isTrue);
      expect(result, isNull);
    });
  });


  group('floating nav pill (no backdrop strip)', () {
    testWidgets('pill floats inset from edges over content',
        (tester) async {
      await tester.pumpWidget(
        MaterialApp(
          theme: AppTheme.light(),
          home: const Scaffold(
            extendBody: true,
            body: Stack(
              children: [
                Positioned.fill(
                  child: ColoredBox(color: Colors.blue),
                ),
                Positioned(
                  left: 0,
                  right: 0,
                  bottom: 0,
                  child: GlassNavBar(
                    selectedIndex: 0,
                    onDestinationSelected: _noop,
                    icons: [Icons.home_outlined],
                    selectedIcons: [Icons.home],
                    labels: ['Home'],
                  ),
                ),
              ],
            ),
          ),
        ),
      );
      await tester.pump();
      // The glass pill itself is inset 16/16/14 from the screen
      // edges: no full-width rectangle/strip behind it, content
      // shows around and below the pill.
      final pill = tester.getRect(find.byType(Glass));
      final screen = tester.getRect(find.byType(Scaffold));
      expect(pill.left - screen.left, 16);
      expect(screen.right - pill.right, 16);
      expect(screen.bottom - pill.bottom, 14);
    });
  });

  group('showGlassBottomSheet Apple presentation', () {
    testWidgets('backdrop blur sigma 20 + barrier .32, tap dismisses',
        (tester) async {
      var completed = false;
      await pump(
        tester,
        Builder(
          builder: (context) => ElevatedButton(
            onPressed: () async {
              await showGlassBottomSheet<void>(
                context: context,
                builder: (ctx) => const GlassCard(
                  blur: true,
                  child: Text('sheet body'),
                ),
              );
              completed = true;
            },
            child: const Text('open sheet'),
          ),
        ),
      );
      await tester.tap(find.text('open sheet'));
      await tester.pumpAndSettle();
      expect(find.text('sheet body'), findsOneWidget);
      final filters = tester
          .widgetList<BackdropFilter>(find.byType(BackdropFilter))
          .map((f) => f.filter)
          .toList();
      expect(filters, contains(ImageFilter.blur(sigmaX: 20, sigmaY: 20)));
      final barrier = tester.widget<ModalBarrier>(
        find.byType(ModalBarrier).last,
      );
      expect(barrier.color, GlassTokens.dialogBarrier);
      // Tap far above the sheet: barrier dismissal still works.
      await tester.tapAt(const Offset(10, 10));
      await tester.pumpAndSettle();
      expect(completed, isTrue);
      expect(find.text('sheet body'), findsNothing);
    });
  });

  group('theme surfaces are transparent glass', () {
    for (final (name, theme) in [
      ('dark', AppTheme.dark()),
      ('light', AppTheme.light()),
    ]) {
      test('$name dialogTheme/bottomSheetTheme', () {
        final dialog = theme.dialogTheme;
        expect(dialog.backgroundColor, Colors.transparent);
        expect(dialog.elevation, 0);
        expect(dialog.surfaceTintColor, Colors.transparent);
        final sheet = theme.bottomSheetTheme;
        expect(sheet.backgroundColor, Colors.transparent);
        expect(sheet.modalBackgroundColor, Colors.transparent);
        expect(sheet.elevation, 0);
        expect(sheet.modalElevation, 0);
        expect(sheet.surfaceTintColor, Colors.transparent);
        expect(sheet.modalBarrierColor, const Color(0x52000000));
      });
    }
  });
}

void _noop(int _) {}
