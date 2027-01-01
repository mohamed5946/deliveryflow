import 'package:deliveryflow/theme/tactile_buttons.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  testWidgets('mark all read is a real 48dp button', (tester) async {
    var taps = 0;
    await tester.pumpWidget(MaterialApp(
      home: Scaffold(
        body: TactileMarkAllReadButton(
          label: 'Mark all as read',
          unreadCount: 3,
          onPressed: () async => taps++,
        ),
      ),
    ));
    expect(tester.getSize(find.byType(TactileMarkAllReadButton)).height,
        greaterThanOrEqualTo(48));
    await tester.tap(find.text('Mark all as read'));
    await tester.pump();
    expect(taps, 1);
    expect(find.byIcon(Icons.check_circle_rounded), findsOneWidget);
  });

  testWidgets('hold delete ignores tap and fires after hold', (tester) async {
    var fired = 0;
    await tester.pumpWidget(MaterialApp(
      home: Scaffold(
        body: TactileHoldDeleteButton(
          label: 'Delete',
          holdLabel: 'Hold to delete',
          onConfirmed: () => fired++,
        ),
      ),
    ));
    await tester.tap(find.text('Delete'));
    await tester.pump(const Duration(milliseconds: 300));
    expect(fired, 0);
    final gesture = await tester
        .startGesture(tester.getCenter(find.byType(TactileHoldDeleteButton)));
    for (var i = 0; i < 14; i++) {
      await tester.pump(const Duration(milliseconds: 100));
    }
    await gesture.up();
    await tester.pump();
    expect(fired, 1);
  });

  testWidgets('archive swipe surface shows archive semantics text',
      (tester) async {
    await tester.pumpWidget(const MaterialApp(
      home: Scaffold(
        body: SizedBox(
          height: 80,
          child: TactileArchiveSwipeBackground(label: 'Archive'),
        ),
      ),
    ));
    expect(find.text('Archive'), findsOneWidget);
    expect(find.byIcon(Icons.archive_rounded), findsOneWidget);
  });
}
