import 'dart:io';

import 'package:deliveryflow/theme/blanket_refresh.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

/// v27.43: blanket pull-to-refresh (rotating phrases/movements),
/// first-run glass warm-up, PDF scope sheet nav clearance.
void main() {
  Widget harness(Future<void> Function() onRefresh) {
    return MaterialApp(
      home: Scaffold(
        body: BlanketRefresh(
          onRefresh: onRefresh,
          child: SingleChildScrollView(
            physics: const AlwaysScrollableScrollPhysics(),
            child: Column(
              children: [
                for (var i = 0; i < 20; i++)
                  SizedBox(height: 60, child: Text('row $i')),
              ],
            ),
          ),
        ),
      ),
    );
  }

  testWidgets('pull past threshold refreshes (Frost Clay hand)',
      (tester) async {
    var refreshed = 0;
    await tester.pumpWidget(harness(() async => refreshed++));
    await tester.pump();

    // Dispatch scroll notifications directly: synthetic drag
    // gestures produce no overscroll in the test binding, while
    // RefreshIndicator-style overscroll is what the widget consumes.
    final element = tester.element(find.byType(SingleChildScrollView));
    final metrics = FixedScrollMetrics(
      minScrollExtent: 0,
      maxScrollExtent: 600,
      pixels: 0,
      viewportDimension: 600,
      axisDirection: AxisDirection.down,
      devicePixelRatio: 1,
    );
    ScrollStartNotification(
      metrics: metrics,
      context: element,
      dragDetails: DragStartDetails(),
    ).dispatch(element);
    OverscrollNotification(
      metrics: metrics,
      context: element,
      overscroll: -200,
    ).dispatch(element);
    await tester.pump();
    // Frost Clay hand replaces the mascot speech bubble: no
    // bubble text widget in the refresh overlay anymore.
    expect(find.byKey(const ValueKey('blanket-bubble-text')),
        findsNothing);
    await tester.pump(const Duration(milliseconds: 300));

    ScrollEndNotification(metrics: metrics, context: element)
        .dispatch(element);
    await tester.pump();
    // Shared exit: lift screen, sleep under it, settle (700ms).
    await tester.pump(const Duration(milliseconds: 800));
    expect(refreshed, 1);
  });

  testWidgets('small pull springs back without refreshing', (tester) async {
    var refreshed = 0;
    await tester.pumpWidget(harness(() async => refreshed++));
    await tester.pump();
    final element = tester.element(find.byType(SingleChildScrollView));
    final metrics = FixedScrollMetrics(
      minScrollExtent: 0,
      maxScrollExtent: 600,
      pixels: 0,
      viewportDimension: 600,
      axisDirection: AxisDirection.down,
      devicePixelRatio: 1,
    );
    ScrollStartNotification(
      metrics: metrics,
      context: element,
      dragDetails: DragStartDetails(),
    ).dispatch(element);
    OverscrollNotification(
      metrics: metrics,
      context: element,
      overscroll: -60,
    ).dispatch(element);
    await tester.pump();
    ScrollEndNotification(metrics: metrics, context: element)
        .dispatch(element);
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 800));
    expect(refreshed, 0);
  });

  test('phrases rotate and stay playful Egyptian', () {
    expect(BlanketRefresh.phrases.length, greaterThanOrEqualTo(5));
    expect(BlanketRefresh.phrases.first, 'يسطا متشدش البطانية');
    expect(
        BlanketRefresh.phrases.toSet().length, BlanketRefresh.phrases.length);
  });

  test('warm-up + rim cache + sheet clearance source pins', () {
    final app = File('lib/app/app.dart').readAsStringSync();
    expect(app, contains('GlassWarmUp'));
    final warm = File('lib/theme/glass_warmup.dart').readAsStringSync();
    expect(warm, contains('Glass(blur: true'));
    expect(warm, contains('addPostFrameCallback'));
    final ds = File('lib/theme/design_system.dart').readAsStringSync();
    expect(ds, contains('RepaintBoundary'));
    expect(ds, contains('Value compare'));
    final report = File('lib/features/weekly_reports/report_screen.dart')
        .readAsStringSync();
    expect(report, contains('navClearanceOf(sheetContext)'));
    final dash =
        File('lib/features/dashboard/dashboard_screen.dart').readAsStringSync();
    expect(dash, contains('BlanketRefresh'));
    expect(dash, isNot(contains('RefreshIndicator')));
  });
}
