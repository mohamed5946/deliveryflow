import 'dart:ui';

import 'package:deliveryflow/theme/app_theme.dart';
import 'package:deliveryflow/theme/design_system.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

/// Glass tokens, pinned. v27.41 item 8 structure, retuned in
/// v27.42 to Mohamed's Liquid Glass Kit reference: near-clear
/// fill (dark white .08 → .04 → .015, tint .14 → .06 → .03;
/// light white .18 → .10 → .05, tint .16 → .09 → .05), brighter
/// emphasis fill for floating/blurred surfaces (light
/// .46 → .34 → .24, dark tint .30 → .20 → .14), gradient
/// specular rim (brightest at top), radius 22/16/30, shadow
/// black .32 dark / .10 light OUTSIDE the clip, dialog/sheet
/// backdrop sigma 20 + barrier black .20.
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
      expect(GlassTokens.dialogBarrier, const Color(0x33000000));
    });

    testWidgets('dark fill/border/shadow, vertical gradient',
        (tester) async {
      await pump(tester, const Glass(child: Text('x')));
      final fill = glassFill(tester);
      final gradient = fill.gradient! as LinearGradient;
      expect(gradient.begin, Alignment.topCenter);
      expect(gradient.end, Alignment.bottomCenter);
      expect(gradient.colors, const [
        Color(0xE6222938),
        Color(0xE01B212E),
        Color(0xDC151A25),
      ]);
      expect(gradient.stops, GlassTokens.fillStops);
      // v27.42: no flat border — the rim is a gradient CustomPaint
      // overlay, brightest at the top edge.
      expect(fill.border, isNull);
      expect(
        find.descendant(
          of: find.byType(Glass),
          matching: find.byType(CustomPaint),
        ),
        findsOneWidget,
      );
      expect(GlassTokens.rimColors(true), [
        Colors.white.withValues(alpha: 0.26),
        Colors.white.withValues(alpha: 0.10),
        Colors.black.withValues(alpha: 0.32),
      ]);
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
      final shadows = (outer.decoration as BoxDecoration).boxShadow!;
      expect(shadows, hasLength(2));
      expect(shadows.first.color, Colors.black.withValues(alpha: 0.48));
      expect(shadows.first.blurRadius, 24);
      expect(shadows.first.offset, const Offset(0, 12));
      // Default radius 22, and no blur for a non-floating surface.
      final clip = tester.widget<ClipRRect>(find.byType(ClipRRect));
      expect(clip.borderRadius, BorderRadius.circular(22));
      expect(find.byType(BackdropFilter), findsNothing);
      // v27.43: exactly one RepaintBoundary, caching the rim
      // painter only — never wrapping the glass surface/blur.
      expect(
        find.descendant(
          of: find.byType(Glass),
          matching: find.byType(RepaintBoundary),
        ),
        findsOneWidget,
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
      expect(gradient.colors, const [
        Color(0xFCFFFFFF),
        Color(0xF8F7FAFF),
        Color(0xF5E9F0FB),
      ]);
      expect(fill.border, isNull);
      expect(GlassTokens.rimColors(false), [
        Colors.white.withValues(alpha: 0.98),
        const Color(0xFFE2ECFA).withValues(alpha: 0.85),
        const Color(0xFFADC1E4).withValues(alpha: 0.52),
      ]);
      final outer = tester.widget<DecoratedBox>(
        find
            .ancestor(
              of: find.byType(ClipRRect),
              matching: find.byType(DecoratedBox),
            )
            .first,
      );
      final shadows = (outer.decoration as BoxDecoration).boxShadow!;
      expect(shadows, hasLength(3));
      expect(shadows.first.color,
          const Color(0xFF6780B2).withValues(alpha: 0.28));
      expect(shadows.first.blurRadius, 22);
      expect(shadows.first.offset, const Offset(0, 11));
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

    testWidgets('dark tinted floating fill is emphasis '
        '.44 → .32 → .24', (tester) async {
      await pump(
        tester,
        const Glass(
          blur: true,
          tint: GlassTokens.dialogTint,
          child: Text('x'),
        ),
      );
      final gradient = glassFill(tester).gradient! as LinearGradient;
      // blur: true = floating surface = emphasis fill (v27.42).
      expect(gradient.colors, [
        GlassTokens.dialogTint.withValues(alpha: 0.44),
        GlassTokens.dialogTint.withValues(alpha: 0.32),
        GlassTokens.dialogTint.withValues(alpha: 0.24),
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
    testWidgets('backdrop sigma 20 + body sigma 28, barrier .20, '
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

      // Barrier color: the modal barrier paints black at .20.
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
    testWidgets('backdrop blur sigma 20 + barrier .20, tap dismisses',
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
        expect(sheet.modalBarrierColor, const Color(0x33000000));
      });
    }
  });
}

void _noop(int _) {}
