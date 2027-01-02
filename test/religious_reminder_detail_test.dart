import 'package:deliveryflow/features/reminders/religious_reminder_engine.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  testWidgets('detail shows full hadith and source, golden', (tester) async {
    tester.view.physicalSize = const Size(390, 844);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(
      const MaterialApp(
        home: Directionality(
          textDirection: TextDirection.rtl,
          child: ReligiousReminderDetailScreen(
              itemId: 'hadith-subhanallah-wa-bihamdih'),
        ),
      ),
    );
    expect(find.textContaining('سبحان الله وبحمده، سبحان الله العظيم'),
        findsOneWidget);
    expect(find.textContaining('صحيح البخاري 6406'), findsOneWidget);
    await expectLater(
      find.byType(ReligiousReminderDetailScreen),
      matchesGoldenFile('goldens/religious_reminder_detail_ar.png'),
    );
  });
}
