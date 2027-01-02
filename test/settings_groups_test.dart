import 'dart:io';

import 'package:deliveryflow/core/database/database_service.dart';
import 'package:deliveryflow/core/database/models.dart';
import 'package:deliveryflow/core/notifications/notification_service.dart';
import 'package:deliveryflow/core/providers.dart';
import 'package:deliveryflow/features/profile/profile_screen.dart';
import 'package:deliveryflow/features/reminders/religious_reminders.dart';
import 'package:deliveryflow/l10n/gen/app_localizations.dart';
import 'package:deliveryflow/theme/app_theme.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:hive/hive.dart';

/// Elite-settings trial settings MAIN page: profile fixed at the
/// top, only the main setting buttons on the main page, related
/// buttons grouped inside seven large outer cards with the group
/// name above them, and every inner setting inside its own
/// button's page (weekly goals in Application, salary internals in
/// Salary). No inner controls and no duplicated entries on main.
const groupTitles = [
  'الحساب والشغل',
  'التوصيل والموقع',
  'الإشعارات والتذكيرات',
  'المظهر واللغة',
  'الأمان والخصوصية',
  'البيانات والمزامنة',
  'الدعم والتشخيص',
];
const groupIds = [
  'accountWork',
  'deliveryLocation',
  'notificationsReminders',
  'appearanceLanguage',
  'securityPrivacy',
  'dataSync',
  'supportDiagnostics',
];

Future<void> _pumpProfile(
  WidgetTester tester,
  DatabaseService db, {
  bool withRouter = false,
  Locale locale = const Locale('ar'),
  ThemeData? theme,
}) async {
  final overrides = [
    databaseServiceProvider.overrideWithValue(db),
    notificationServiceProvider.overrideWithValue(NotificationService()),
  ];
  const delegates = [
    AppLocalizations.delegate,
    GlobalMaterialLocalizations.delegate,
    GlobalWidgetsLocalizations.delegate,
    GlobalCupertinoLocalizations.delegate,
  ];
  if (withRouter) {
    final router = GoRouter(routes: [
      GoRoute(path: '/', builder: (_, __) => const ProfileScreen()),
      GoRoute(
        path: '/updates',
        builder: (_, __) => const Scaffold(body: Text('UPDATES PAGE')),
      ),
    ]);
    await tester.pumpWidget(
      ProviderScope(
        overrides: overrides,
        child: MaterialApp.router(
          theme: theme ?? AppTheme.light(),
          locale: locale,
          supportedLocales: const [Locale('ar'), Locale('en')],
          localizationsDelegates: delegates,
          routerConfig: router,
        ),
      ),
    );
  } else {
    await tester.pumpWidget(
      ProviderScope(
        overrides: overrides,
        child: MaterialApp(
          theme: theme ?? AppTheme.light(),
          locale: locale,
          supportedLocales: const [Locale('ar'), Locale('en')],
          localizationsDelegates: delegates,
          home: const ProfileScreen(),
        ),
      ),
    );
  }
  await tester.pump();
  await tester.pump(const Duration(milliseconds: 600));
}

Future<void> _back(WidgetTester tester) async {
  // pageBack() looks for the English 'Back' tooltip; the Arabic
  // locale localizes it, so tap the BackButton widget itself.
  expect(find.byType(BackButton), findsOneWidget);
  await tester.pump(const Duration(seconds: 1));
  await tester.tap(find.byType(BackButton), warnIfMissed: false);
  await tester.pump();
  await tester.pump(const Duration(milliseconds: 400));
  await tester.pump(const Duration(milliseconds: 400));
}

Future<void> _openMain(WidgetTester tester, String id) async {
  final button = find.byKey(ValueKey('settingsMain-$id'));
  await tester.ensureVisible(button);
  await tester.pump();
  await tester.tap(button);
  await tester.pump();
  await tester.pump(const Duration(milliseconds: 600));
}

void main() {
  setUpAll(() async {
    final loader = FontLoader('Cairo')
      ..addFont(rootBundle.load('assets/fonts/Cairo.ttf'));
    await loader.load();
  });

  late Directory tmp;
  late DatabaseService db;

  setUp(() async {
    tmp = Directory(
        '/tmp/df_settings_groups_${DateTime.now().microsecondsSinceEpoch}');
    tmp.createSync(recursive: true);
    db = DatabaseService();
    await db.init(hivePath: tmp.path);
  });

  tearDown(() async {
    await Hive.close();
    tmp.deleteSync(recursive: true);
  });

  testWidgets('exactly 7 group cards, titled, in order, items inside',
      (tester) async {
    tester.view.physicalSize = const Size(800, 4000);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.reset);
    await _pumpProfile(tester, db);

    // Seven cards, each title exactly once, top-to-bottom order.
    var lastDy = -1.0;
    for (var i = 0; i < 7; i++) {
      final card = find.byKey(ValueKey('settingsGroup-${groupIds[i]}'));
      expect(card, findsOneWidget, reason: groupIds[i]);
      final innerCards = find.descendant(
        of: card,
        matching: find.byType(SettingsInnerCard),
      );
      expect(innerCards, findsWidgets,
          reason: 'main buttons inside ${groupIds[i]}');
      final title = find.text(groupTitles[i]);
      expect(title, findsOneWidget, reason: groupTitles[i]);
      expect(
        find.descendant(of: card, matching: title),
        findsOneWidget,
        reason: 'title inside its card: ${groupTitles[i]}',
      );
      final dy = tester.getTopLeft(card).dy;
      expect(dy, greaterThan(lastDy), reason: 'order ${groupTitles[i]}');
      expect(
        tester.getTopLeft(title).dy,
        lessThan(tester.getTopLeft(innerCards.first).dy),
        reason: 'group name above main buttons: ${groupTitles[i]}',
      );
      lastDy = dy;
    }
    expect(find.byType(SettingsGroupCard), findsNWidgets(7));

    // Main-button inventory preserved exactly once, grouped inside
    // its outer card. Inner settings are NOT on the main page.
    final inside = <String, List<String>>{
      'accountWork': ['حساب السحابة', 'التطبيق', 'المرتب'],
      'deliveryLocation': ['الملاحة التلقائية', 'موقع المارت'],
      'notificationsReminders': ['الإشعارات'],
      'appearanceLanguage': ['المظهر', 'اللغة', 'صيغة الوقت'],
      'securityPrivacy': ['قفل التطبيق بالبصمة', 'الخصوصية'],
      'dataSync': ['إدارة البيانات', 'التحديثات'],
      'supportDiagnostics': ['عن DeliveryFlow', 'نسخة المطور'],
    };
    inside.forEach((id, labels) {
      final card = find.byKey(ValueKey('settingsGroup-$id'));
      for (final label in labels) {
        expect(
          find.descendant(of: card, matching: find.text(label)),
          findsOneWidget,
          reason: '$label inside $id',
        );
      }
    });
    // No inner controls on the main page: no switches at all, and
    // none of the inner labels/values that live in detail pages.
    expect(find.byType(Switch), findsNothing);
    for (final inner in [
      'تفضيلات العمل',
      'هدف الأوردرات الأسبوعي',
      'هدف الساعات الأسبوعي',
      'الراحة الافتراضية (بالدقائق)',
      'سعر الأوردر (جنيه)',
      'الثابت اليومي (جنيه)',
      'تسعير بالأوردر',
      'بونص المسافة',
      'تفعيل الإشعارات',
      'التذكيرات الدينية',
      'اختار الثيم',
      'حسب النظام',
      'العربية',
      'English',
      'تصدير السجلات (CSV)',
      'مسح جميع البيانات',
      'اتصل بنا',
      '01557887719',
      'ma4670156@gmail.com',
    ]) {
      expect(find.text(inner), findsNothing, reason: 'inner on main: $inner');
    }
    expect(tester.takeException(), isNull);
  });

  testWidgets('Application page holds weekly goals, Salary holds internals',
      (tester) async {
    tester.view.physicalSize = const Size(800, 4000);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.reset);
    await _pumpProfile(tester, db);

    await _openMain(tester, 'application');
    expect(find.byType(SettingsDetailPage), findsOneWidget);
    for (final label in [
      'تفضيلات العمل',
      'هدف الأوردرات الأسبوعي',
      'هدف الساعات الأسبوعي',
      'الراحة الافتراضية (بالدقائق)',
    ]) {
      expect(find.text(label), findsOneWidget, reason: label);
    }
    // Salary internals are not inside Application.
    expect(find.text('سعر الأوردر (جنيه)'), findsNothing);
    await _back(tester);

    await _openMain(tester, 'salary');
    expect(find.byType(SettingsDetailPage), findsOneWidget);
    for (final label in [
      'تسعير بالأوردر',
      'سعر الأوردر (جنيه)',
      'الثابت اليومي (جنيه)',
      'بونص المسافة',
      'بونص ثابت لكل أوردر',
    ]) {
      expect(find.text(label), findsOneWidget, reason: label);
    }
    // Weekly goals are not inside Salary.
    expect(find.text('هدف الأوردرات الأسبوعي'), findsNothing);
    expect(tester.takeException(), isNull);
  });

  testWidgets('phone Arabic: Application and Salary page goldens',
      (tester) async {
    tester.view.physicalSize = const Size(390, 844);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    await tester.runAsync(
        () => db.saveSettings(db.settings..displayName = 'Mohamed El Sayed'));
    await _pumpProfile(tester, db, theme: AppTheme.dark());
    await _openMain(tester, 'application');
    await tester.pump(const Duration(seconds: 1));
    await expectLater(
      find.byType(SettingsDetailPage),
      matchesGoldenFile('goldens/settings_application_ar_dark_phone.png'),
    );
    await _back(tester);
    await _openMain(tester, 'salary');
    await tester.pump(const Duration(seconds: 1));
    await expectLater(
      find.byType(SettingsDetailPage),
      matchesGoldenFile('goldens/settings_salary_ar_dark_phone.png'),
    );
    expect(tester.takeException(), isNull);
  });

  testWidgets('every detail button opens its own inner settings',
      (tester) async {
    tester.view.physicalSize = const Size(800, 4000);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.reset);
    await _pumpProfile(tester, db);

    final pages = <String, List<String>>{
      'notifications': ['تفعيل الإشعارات', 'التذكيرات الدينية'],
      'appearance': ['حسب النظام', 'اختار الثيم'],
      'language': ['العربية', 'English'],
      'timeFormat': ['حسب الجهاز', '24 ساعة', '12 ساعة'],
      'appLock': ['قفل التطبيق بالبصمة'],
      'privacy': ['الخصوصية'],
      'dataManagement': [
        'تصدير السجلات (CSV)',
        'نسخ احتياطي للبيانات',
        'السجلات المخزنة',
        'مسح جميع البيانات',
      ],
      'about': ['اتصل بنا', '01557887719', 'ma4670156@gmail.com'],
      'developerMode': ['نسخة المطور'],
    };
    for (final entry in pages.entries) {
      await _openMain(tester, entry.key);
      expect(find.byType(SettingsDetailPage), findsOneWidget,
          reason: entry.key);
      for (final label in entry.value) {
        expect(find.text(label), findsWidgets,
            reason: '$label inside ${entry.key}');
      }
      await _back(tester);
      expect(find.byType(SettingsDetailPage), findsNothing,
          reason: 'back from ${entry.key}');
    }
    expect(tester.takeException(), isNull);
  });

  testWidgets('no duplicated entries or labels', (tester) async {
    tester.view.physicalSize = const Size(800, 4000);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.reset);
    await _pumpProfile(tester, db);

    // Removed duplicates stay removed.
    for (final gone in [
      'مساعدة ودعم', // help sheet (duplicated About)
      'التقارير والإحصائيات', // bottom-nav tab already
      'وقت الإشعار', // second daily-reminder time row
      'Cloud account',
      'Management',
    ]) {
      expect(find.text(gone), findsNothing, reason: gone);
    }
    // Canonical entries appear exactly once.
    for (final once in [
      'حساب السحابة',
      'التطبيق',
      'المرتب',
      'الملاحة التلقائية',
      'موقع المارت',
      'الإشعارات',
      'المظهر',
      'اللغة',
      'صيغة الوقت',
      'قفل التطبيق بالبصمة',
      'الخصوصية',
      'إدارة البيانات',
      'التحديثات',
      'عن DeliveryFlow',
      'نسخة المطور',
    ]) {
      expect(find.text(once), findsOneWidget, reason: once);
    }
    // No exact-duplicate visible label anywhere on the screen,
    // apart from repeated value/unit texts that are not entries.
    final texts = tester
        .widgetList<Text>(find.byType(Text))
        .map((t) => t.data?.trim())
        .whereType<String>()
        .where((t) => t.isNotEmpty)
        .toList();
    final counts = <String, int>{};
    for (final t in texts) {
      counts[t] = (counts[t] ?? 0) + 1;
    }
    final dupes = counts.entries
        // '–' is the empty-value placeholder, not an entry label.
        .where((e) => e.value > 1 && e.key != '–')
        .map((e) => '${e.key} x${e.value}')
        .toList();
    expect(dupes, isEmpty, reason: 'duplicate labels: $dupes');
  });

  test('each settings route has exactly one entry in the profile', () {
    final profile =
        File('lib/features/profile/profile_screen.dart').readAsStringSync();
    for (final route in [
      '/cloud-account',
      '/management',
      '/updates',
      '/diagnostics-log',
      '/mart-picker',
    ]) {
      expect(route.allMatches(profile).length, 1, reason: route);
    }
    // The cloud screen no longer duplicates the Management entry.
    final cloud =
        File('lib/features/cloud/cloud_account_screen.dart').readAsStringSync();
    expect(cloud, isNot(contains("push('/management')")));
    expect(cloud, isNot(contains('Open Management')));
    // Inner settings live in detail pages, never duplicated as
    // sheets; the trial invite entry is preserved exactly once.
    expect(profile, contains('class SettingsDetailPage'));
    expect('EliteTrialInviteButton()'.allMatches(profile).length, 1);
    expect(profile, isNot(contains('_showNotificationsSheet')));
    expect(profile, isNot(contains('_showHelpSheet')));
    expect(profile, isNot(contains('TabReplayScope')));
  });

  testWidgets('updates row navigates to the Updates screen', (tester) async {
    tester.view.physicalSize = const Size(800, 4000);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.reset);
    await _pumpProfile(tester, db, withRouter: true);
    await tester.ensureVisible(find.text('التحديثات'));
    await tester.pump();
    await tester.tap(find.text('التحديثات'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 500));
    expect(find.text('UPDATES PAGE'), findsOneWidget);
  });

  testWidgets('phone Arabic RTL: main buttons only, golden',
      (tester) async {
    tester.view.physicalSize = const Size(390, 844);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    await tester.runAsync(
        () => db.saveSettings(db.settings..displayName = 'Mohamed El Sayed'));
    await _pumpProfile(tester, db, theme: AppTheme.dark());

    final account = find.byKey(const ValueKey('settingsGroup-accountWork'));
    expect(
      find.descendant(of: account, matching: find.byType(SettingsInnerCard)),
      findsWidgets,
    );
    for (final label in ['حساب السحابة', 'التطبيق', 'المرتب']) {
      final finder = find.text(label);
      expect(finder, findsOneWidget, reason: label);
      final text = tester.widget<Text>(finder);
      expect(text.softWrap, isTrue, reason: label);
      expect(text.overflow, isNot(TextOverflow.ellipsis), reason: label);
      expect(text.maxLines, isNull, reason: label);
    }
    expect(tester.takeException(), isNull);
    await tester.pump(const Duration(seconds: 2));
    await expectLater(
      find.byType(ProfileScreen),
      matchesGoldenFile('goldens/settings_groups_ar_dark_phone.png'),
    );
    await tester.drag(
        find.byType(SingleChildScrollView), const Offset(0, -1500));
    await tester.pump(const Duration(seconds: 2));
    expect(find.text('الدعم والتشخيص'), findsOneWidget);
    await expectLater(
      find.byType(ProfileScreen),
      matchesGoldenFile('goldens/settings_groups_ar_dark_phone_bottom.png'),
    );
  });

  testWidgets('phone English: grouped main buttons and golden', (tester) async {
    tester.view.physicalSize = const Size(390, 844);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    await tester.runAsync(() => db.saveSettings(db.settings
      ..displayName = 'Mohamed El Sayed'
      ..languageCode = 'en'));
    await _pumpProfile(tester, db, locale: const Locale('en'));

    expect(find.text('Account & work'), findsOneWidget);
    expect(find.text('Application'), findsOneWidget);
    expect(find.text('Salary'), findsOneWidget);
    expect(find.text('Weekly order goal'), findsNothing);
    expect(find.text('Default break (minutes)'), findsNothing);
    final label = tester.widget<Text>(find.text('Application'));
    expect(label.softWrap, isTrue);
    expect(label.overflow, isNot(TextOverflow.ellipsis));
    expect(tester.takeException(), isNull);
    await tester.pump(const Duration(seconds: 2));
    await expectLater(
      find.byType(ProfileScreen),
      matchesGoldenFile('goldens/settings_groups_en_light_phone.png'),
    );
  });

  testWidgets('profile card stays fixed while groups scroll', (tester) async {
    tester.view.physicalSize = const Size(390, 844);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    await tester.runAsync(
        () => db.saveSettings(db.settings..displayName = 'Mohamed El Sayed'));
    await _pumpProfile(tester, db, locale: const Locale('en'));
    final name = find.text('Mohamed El Sayed');
    expect(name, findsOneWidget);
    expect(find.text('Full Name'), findsOneWidget);
    expect(find.text('Delivery Driver'), findsOneWidget);
    final before = tester.getTopLeft(name).dy;
    await tester.drag(find.byKey(const ValueKey('settingsGroupsScroll')),
        const Offset(0, -1200));
    await tester.pump(const Duration(seconds: 1));
    expect(tester.getTopLeft(name).dy, before);
    expect(find.text('Full Name'), findsOneWidget);
  });

  testWidgets('automatic navigation button opens its own page', (tester) async {
    tester.view.physicalSize = const Size(800, 4000);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.reset);
    await _pumpProfile(tester, db);
    final button = find.text('الملاحة التلقائية');
    await tester.ensureVisible(button);
    await tester.pump();
    await tester.tap(button);
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 600));
    expect(find.byType(AutomaticNavigationSettingsPage), findsOneWidget);
    expect(find.text('داخل التطبيق'), findsOneWidget);
    expect(find.text('خرائط جوجل'), findsOneWidget);
  });

  testWidgets('religious reminder controls persist every choice',
      (tester) async {
    tester.view.physicalSize = const Size(800, 4000);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.reset);
    await _pumpProfile(tester, db);
    await _openMain(tester, 'notifications');
    expect(find.byType(SettingsDetailPage), findsOneWidget);

    // Off by default: sub-controls hidden.
    expect(db.settings.religiousRemindersEnabled, isFalse);
    expect(find.byKey(const ValueKey('religiousInterval-30')), findsNothing);

    // Settings writes go through Hive (real async): tap inside
    // runAsync and pump until the stored value lands (same pattern
    // as the theme-reveal test).
    Future<void> tapAndWait(Finder finder, bool Function() done) async {
      await tester.ensureVisible(finder);
      await tester.pump(const Duration(seconds: 1));
      await tester.runAsync(() async {
        await tester.tap(finder);
        for (var i = 0; i < 50; i++) {
          // Real delay lets Hive IO finish; pump rebuilds the UI.
          await Future<void>.delayed(const Duration(milliseconds: 50));
          await tester.pump(const Duration(milliseconds: 100));
          if (done()) break;
        }
        await tester.pump(const Duration(milliseconds: 300));
      });
      await tester.pump();
    }

    // Enable (iOS-style adaptive switch).
    final toggle = find.byKey(const ValueKey('religiousEnabledToggle'));
    final switchFinder =
        find.descendant(of: toggle, matching: find.byType(Switch));
    expect(switchFinder, findsOneWidget);
    await tapAndWait(switchFinder, () => db.settings.religiousRemindersEnabled);
    expect(db.settings.religiousRemindersEnabled, isTrue);
    expect(find.byKey(const ValueKey('religiousInterval-30')), findsOneWidget);
    expect(find.text('كل قد إيه؟'), findsOneWidget);
    expect(find.text('نوع التذكير'), findsOneWidget);

    // Interval + content type.
    await tapAndWait(find.byKey(const ValueKey('religiousInterval-30')),
        () => db.settings.religiousReminderIntervalMinutes == 30);
    expect(db.settings.religiousReminderIntervalMinutes, 30);
    await tapAndWait(
        find.byKey(const ValueKey('religiousContent-dhikr')),
        () =>
            db.settings.religiousReminderContentType ==
            ReminderContentType.dhikr.index);
    expect(
      db.settings.religiousReminderContentType,
      ReminderContentType.dhikr.index,
    );

    // Sound + vibration toggles.
    await tapAndWait(find.byKey(const ValueKey('religiousSoundToggle')),
        () => db.settings.religiousReminderSound);
    expect(db.settings.religiousReminderSound, isTrue);
    await tapAndWait(find.byKey(const ValueKey('religiousVibrationToggle')),
        () => db.settings.religiousReminderVibration);
    expect(db.settings.religiousReminderVibration, isTrue);

    // Pause for an hour, then resume.
    await tapAndWait(find.text('إيقاف ساعة'),
        () => db.settings.religiousReminderPausedUntilMillis > 0);
    final pausedUntil = db.settings.religiousReminderPausedUntilMillis;
    expect(pausedUntil, greaterThan(DateTime.now().millisecondsSinceEpoch));
    expect(find.text('التذكيرات الدينية متوقفة مؤقتًا'), findsOneWidget);
    await tapAndWait(find.text('استئناف التذكيرات'),
        () => db.settings.religiousReminderPausedUntilMillis == 0);
    expect(db.settings.religiousReminderPausedUntilMillis, 0);
    expect(find.text('إيقاف لآخر اليوم'), findsOneWidget);

    // Pause until end of day lands today at 23:59.
    await tapAndWait(find.text('إيقاف لآخر اليوم'),
        () => db.settings.religiousReminderPausedUntilMillis > 0);
    final endOfDay = DateTime.fromMillisecondsSinceEpoch(
        db.settings.religiousReminderPausedUntilMillis);
    expect(endOfDay.hour, 23);
    expect(endOfDay.day, DateTime.now().day);
  });

  test('religious settings survive JSON round-trip (settings store)', () {
    final s = UserSettings(
      religiousRemindersEnabled: true,
      religiousReminderIntervalMinutes: 120,
      religiousReminderContentType: ReminderContentType.hadith.index,
      religiousReminderSound: true,
      religiousReminderVibration: true,
      religiousReminderPausedUntilMillis: 123456789,
    );
    final back = UserSettings.fromJson(s.toJson());
    expect(back.religiousRemindersEnabled, isTrue);
    expect(back.religiousReminderIntervalMinutes, 120);
    expect(back.religiousReminderContentType, ReminderContentType.hadith.index);
    expect(back.religiousReminderSound, isTrue);
    expect(back.religiousReminderVibration, isTrue);
    expect(back.religiousReminderPausedUntilMillis, 123456789);
    // Old backups without the fields read the model defaults.
    final old = UserSettings.fromJson(const {});
    expect(old.religiousRemindersEnabled, isFalse);
    expect(old.religiousReminderIntervalMinutes, 60);
    expect(old.religiousReminderContentType, ReminderContentType.all.index);
  });
}
