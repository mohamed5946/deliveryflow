import 'dart:convert';

import 'package:deliveryflow/features/registration/invite_api.dart';
import 'package:deliveryflow/features/registration/invite_entry.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';

void main() {
  group('InviteApiConfig', () {
    test('unset define is not configured (safe default)', () {
      expect(const InviteApiConfig('').isConfigured, isFalse);
      expect(const InviteApiConfig('  ').isConfigured, isFalse);
      expect(const InviteApiConfig('not a url').isConfigured, isFalse);
      expect(const InviteApiConfig('ftp://x.example').isConfigured, isFalse);
    });

    test('https base builds the redeem URI without double slashes', () {
      const config = InviteApiConfig('https://invite.example.workers.dev/');
      expect(config.isConfigured, isTrue);
      expect(
        config.redeemUri().toString(),
        'https://invite.example.workers.dev/v1/invite/redeem',
      );
    });
  });

  group('InviteRedeemResult.fromResponse', () {
    test('parses every Worker status', () {
      expect(
        InviteRedeemResult.fromResponse(
          200,
          jsonEncode({'ok': true, 'status': 'success'}),
        ).status,
        InviteRedeemStatus.success,
      );
      expect(
        InviteRedeemResult.fromResponse(
          200,
          jsonEncode({'ok': true, 'status': 'redeemed'}),
        ).status,
        InviteRedeemStatus.success,
      );
      final wrong = InviteRedeemResult.fromResponse(
        200,
        jsonEncode({'ok': false, 'status': 'wrong', 'attemptsLeft': 2}),
      );
      expect(wrong.status, InviteRedeemStatus.wrong);
      expect(wrong.attemptsLeft, 2);
      expect(
        InviteRedeemResult.fromResponse(
          200,
          jsonEncode({'ok': false, 'status': 'expired'}),
        ).status,
        InviteRedeemStatus.expired,
      );
      expect(
        InviteRedeemResult.fromResponse(
          200,
          jsonEncode({'ok': false, 'status': 'used'}),
        ).status,
        InviteRedeemStatus.used,
      );
      final locked = InviteRedeemResult.fromResponse(
        429,
        jsonEncode({'ok': false, 'status': 'locked', 'retryAfterSeconds': 600}),
      );
      expect(locked.status, InviteRedeemStatus.lockout);
      expect(locked.retryAfterSeconds, 600);
    });

    test('success contradicted by ok:false is never trusted', () {
      expect(
        InviteRedeemResult.fromResponse(
          200,
          jsonEncode({'ok': false, 'status': 'success'}),
        ).status,
        InviteRedeemStatus.unavailable,
      );
    });

    test('garbage body maps by HTTP status only', () {
      expect(
        InviteRedeemResult.fromResponse(429, 'nope').status,
        InviteRedeemStatus.lockout,
      );
      expect(
        InviteRedeemResult.fromResponse(500, 'nope').status,
        InviteRedeemStatus.unavailable,
      );
    });
  });

  group('InviteApiClient', () {
    test('posts code + deviceId to the Worker contract path', () async {
      late http.Request captured;
      final client = InviteApiClient(
        config: const InviteApiConfig('https://invite.example.workers.dev'),
        client: MockClient((request) async {
          captured = request;
          return http.Response(
            jsonEncode({'ok': true, 'status': 'success'}),
            200,
          );
        }),
      );
      final result = await client.redeem(code: '123456', deviceId: 'dev-1');
      expect(result.isSuccess, isTrue);
      expect(captured.method, 'POST');
      expect(captured.url.path, '/v1/invite/redeem');
      expect(jsonDecode(captured.body), {
        'code': '123456',
        'deviceId': 'dev-1',
      });
    });

    test('unconfigured client makes no call and reports unavailable', () async {
      var called = false;
      final client = InviteApiClient(
        config: const InviteApiConfig(''),
        client: MockClient((request) async {
          called = true;
          return http.Response('{}', 200);
        }),
      );
      final result = await client.redeem(code: '123456');
      expect(called, isFalse);
      expect(result.status, InviteRedeemStatus.unavailable);
    });

    test('network failure is unavailable, never wrong', () async {
      final client = InviteApiClient(
        config: const InviteApiConfig('https://invite.example.workers.dev'),
        client: MockClient((request) async => throw Exception('offline')),
      );
      final result = await client.redeem(code: '123456');
      expect(result.status, InviteRedeemStatus.unavailable);
    });
  });

  group('InviteEntry (Design C)', () {
    Widget wrap({
      required InviteVerifier verify,
      VoidCallback? onVerified,
      InviteSupportLauncher? supportLauncher,
    }) {
      return MaterialApp(
        home: Scaffold(
          body: InviteEntry(
            verify: verify,
            onVerified: onVerified ?? () {},
            supportLauncher: supportLauncher,
          ),
        ),
      );
    }

    Future<void> tapVerify(WidgetTester tester) async {
      final button = find.byKey(const ValueKey('inviteVerifyButton'));
      await tester.ensureVisible(button);
      await tester.pump();
      await tester.tap(button);
    }

    Future<void> enterCode(WidgetTester tester, String code) async {
      await tester.enterText(find.byKey(const ValueKey('inviteBox-0')), code);
      await tester.pump();
    }

    testWidgets('boxes have one outer surface and new logo, no DF badge', (
      tester,
    ) async {
      await tester.pumpWidget(
        wrap(
          verify: (_) async =>
              const InviteRedeemResult(InviteRedeemStatus.wrong),
        ),
      );
      await tester.pump();
      expect(find.byKey(const ValueKey('inviteNewLogo')), findsOneWidget);
      expect(find.text('DF'), findsNothing);
      for (var i = 0; i < 6; i++) {
        final field = tester.widget<TextField>(
          find.byKey(ValueKey('inviteBox-$i')),
        );
        final decoration = field.decoration!;
        expect(decoration.filled, isFalse);
        expect(decoration.border, InputBorder.none);
        expect(decoration.enabledBorder, InputBorder.none);
        expect(decoration.focusedBorder, InputBorder.none);
        expect(decoration.disabledBorder, InputBorder.none);
      }
    });

    testWidgets('no-code help opens WhatsApp support with prefilled text', (
      tester,
    ) async {
      Uri? launched;
      await tester.pumpWidget(
        wrap(
          verify: (_) async =>
              const InviteRedeemResult(InviteRedeemStatus.wrong),
          supportLauncher: (uri) async {
            launched = uri;
            return true;
          },
        ),
      );
      await tester.pump();
      final help = find.text('معنديش كود — أعمل إيه؟');
      await tester.ensureVisible(help);
      await tester.pump();
      await tester.tap(help);
      await tester.pumpAndSettle();
      expect(find.byType(BackdropFilter), findsWidgets);
      expect(
        find.byKey(const ValueKey('inviteSupportWhatsAppButton')),
        findsOneWidget,
      );
      await tester.tap(
        find.byKey(const ValueKey('inviteSupportWhatsAppButton')),
      );
      await tester.pump();
      expect(launched?.scheme, 'https');
      expect(launched?.host, 'wa.me');
      expect(launched?.path, '/201557887719');
      expect(
        launched?.queryParameters['text'],
        contains('كود دعوة'),
      );
    });

    testWidgets('paste into first box distributes across 6 boxes', (
      tester,
    ) async {
      await tester.pumpWidget(
        wrap(
          verify: (_) async =>
              const InviteRedeemResult(InviteRedeemStatus.wrong),
        ),
      );
      await tester.pump();
      await enterCode(tester, '482916');
      for (var i = 0; i < 6; i++) {
        final field = tester.widget<TextField>(
          find.byKey(ValueKey('inviteBox-$i')),
        );
        expect(field.controller!.text, '482916'[i]);
      }
      expect(find.text('تأكيد الكود'), findsOneWidget);
    });

    testWidgets('success shows acceptance then fires onVerified once', (
      tester,
    ) async {
      var verified = 0;
      await tester.pumpWidget(
        wrap(
          verify: (_) async {
            await Future<void>.delayed(const Duration(milliseconds: 300));
            return const InviteRedeemResult(InviteRedeemStatus.success);
          },
          onVerified: () => verified++,
        ),
      );
      await tester.pump();
      await enterCode(tester, '123456');
      await tapVerify(tester);
      await tester.pump();
      expect(find.text('جارٍ التحقق من الكود…'), findsOneWidget);
      await tester.pump(const Duration(milliseconds: 350));
      expect(find.text('تم قبول الكود'), findsOneWidget);
      await tester.pump(const Duration(milliseconds: 900));
      expect(verified, 1);
    });

    testWidgets('wrong code shakes, clears, shows attempts left', (
      tester,
    ) async {
      await tester.pumpWidget(
        wrap(
          verify: (_) async => const InviteRedeemResult(
            InviteRedeemStatus.wrong,
            attemptsLeft: 2,
          ),
        ),
      );
      await tester.pump();
      await enterCode(tester, '000000');
      await tapVerify(tester);
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 400));
      expect(find.text('الكود غير صحيح'), findsOneWidget);
      expect(find.textContaining('المحاولات المتبقية: 2'), findsOneWidget);
      final field = tester.widget<TextField>(
        find.byKey(const ValueKey('inviteBox-0')),
      );
      expect(field.controller!.text, isEmpty);
    });

    testWidgets('expired and used states render their banners', (tester) async {
      for (final (status, title) in [
        (InviteRedeemStatus.expired, 'انتهت صلاحية الكود'),
        (InviteRedeemStatus.used, 'الكود اتستخدم قبل كده'),
      ]) {
        await tester.pumpWidget(
          wrap(verify: (_) async => InviteRedeemResult(status)),
        );
        await tester.pump();
        await enterCode(tester, '123456');
        await tapVerify(tester);
        await tester.pump();
        await tester.pump(const Duration(milliseconds: 100));
        expect(find.text(title), findsOneWidget, reason: '$status');
      }
    });

    testWidgets('lockout disables input and counts down', (tester) async {
      await tester.pumpWidget(
        wrap(
          verify: (_) async => const InviteRedeemResult(
            InviteRedeemStatus.lockout,
            retryAfterSeconds: 90,
          ),
        ),
      );
      await tester.pump();
      await enterCode(tester, '123456');
      await tapVerify(tester);
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 100));
      expect(find.text('محاولات كتير غلط'), findsOneWidget);
      expect(find.text('العودة بعد 01:30'), findsOneWidget);
      final field = tester.widget<TextField>(
        find.byKey(const ValueKey('inviteBox-0')),
      );
      expect(field.enabled, isFalse);
      await tester.pump(const Duration(seconds: 2));
      expect(find.text('العودة بعد 01:28'), findsOneWidget);
    });

    testWidgets('unavailable keeps digits for retry', (tester) async {
      await tester.pumpWidget(
        wrap(
          verify: (_) async =>
              const InviteRedeemResult(InviteRedeemStatus.unavailable),
        ),
      );
      await tester.pump();
      await enterCode(tester, '123456');
      await tapVerify(tester);
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 100));
      expect(find.text('مقدرناش نتحقق دلوقتي'), findsOneWidget);
      final field = tester.widget<TextField>(
        find.byKey(const ValueKey('inviteBox-0')),
      );
      expect(field.controller!.text, '1');
    });

    testWidgets('paste button reads clipboard digits', (tester) async {
      tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(
        SystemChannels.platform,
        (call) async {
          if (call.method == 'Clipboard.getData') {
            return {'text': 'الكود: 482-916'};
          }
          return null;
        },
      );
      addTearDown(() {
        tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(
          SystemChannels.platform,
          null,
        );
      });
      await tester.pumpWidget(
        wrap(
          verify: (_) async =>
              const InviteRedeemResult(InviteRedeemStatus.wrong),
        ),
      );
      await tester.pump();
      await tester.ensureVisible(find.text('لصق الكود'));
      await tester.pump();
      await tester.tap(find.text('لصق الكود'));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 100));
      final last = tester.widget<TextField>(
        find.byKey(const ValueKey('inviteBox-5')),
      );
      expect(last.controller!.text, '6');
    });
  });
}
