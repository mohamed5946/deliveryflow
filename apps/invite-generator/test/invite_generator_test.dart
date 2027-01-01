import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:invite_generator/invite_generator_api.dart';
import 'package:invite_generator/main.dart';
import 'package:invite_generator/owner_key_store.dart';

class _MemoryKeyStore implements OwnerKeyStore {
  String? value;
  @override
  Future<String?> read() async => value;
  @override
  Future<void> write(String key) async => value = key;
  @override
  Future<void> clear() async => value = null;
}

void main() {
  group('InviteCodeState', () {
    test('parses active code with expiry and TTL', () {
      final state = InviteCodeState.fromJson({
        'ok': true,
        'status': 'active',
        'code': '482916',
        'expiresAt': '2027-01-01T12:05:00Z',
        'createdAt': '2027-01-01T12:00:00Z',
      });
      expect(state.status, InviteCodeStatus.active);
      expect(state.code, '482916');
      expect(state.effectiveTtlSeconds, 300);
      expect(state.remainingSeconds(DateTime.utc(2027, 1, 1, 12, 3)), 120);
    });

    test('active past expiry displays as expired', () {
      final state = InviteCodeState.fromJson({
        'status': 'active',
        'code': '482916',
        'expiresAt': '2027-01-01T12:05:00Z',
      });
      expect(
        state.displayStatus(DateTime.utc(2027, 1, 1, 12, 6)),
        InviteCodeStatus.expired,
      );
    });

    test('used / expired / none statuses parse', () {
      expect(
        InviteCodeState.fromJson({'status': 'used'}).status,
        InviteCodeStatus.used,
      );
      expect(
        InviteCodeState.fromJson({'status': 'expired'}).status,
        InviteCodeStatus.expired,
      );
      expect(
        InviteCodeState.fromJson({'status': 'none'}).status,
        InviteCodeStatus.none,
      );
    });
  });

  group('InviteGeneratorApi', () {
    test('current/reset hit contract paths with Bearer owner key', () async {
      final calls = <(String, String, String?)>[];
      final api = InviteGeneratorApi(
        baseUrl: 'https://invite.example.workers.dev/',
        deviceSecret: 'test-device-secret',
        transport: (method, uri, headers, [body]) async {
          calls.add((method, uri.path, headers['Authorization']));
          return (
            status: 200,
            body: jsonEncode({
              'ok': true,
              'status': 'active',
              'code': '111222',
              'expiresAt': DateTime.now()
                  .add(const Duration(minutes: 5))
                  .toIso8601String(),
            }),
          );
        },
      );
      final current = await api.current();
      expect(current.code, '111222');
      await api.reset();
      final auth = 'Bear' 'er ' 'test-device-secret';
      expect(calls, [
        ('GET', '/v1/invite/current', auth),
        ('POST', '/v1/invite/reset', auth),
      ]);
    });

    test('401 is an unauthorized error, not a code state', () async {
      final api = InviteGeneratorApi(
        baseUrl: 'https://invite.example.workers.dev',
        deviceSecret: 'wrong',
        transport: (method, uri, headers, [body]) async =>
            (status: 401, body: '{"ok":false}'),
      );
      expect(
        () => api.current(),
        throwsA(
          isA<GeneratorApiException>().having(
            (e) => e.isUnauthorized,
            'isUnauthorized',
            isTrue,
          ),
        ),
      );
    });
  });

  group('GeneratorScreen', () {
    InviteGeneratorApi fakeApi(String baseUrl, String deviceSecret) {
      return InviteGeneratorApi(
        baseUrl: baseUrl,
        deviceSecret: deviceSecret,
        transport: (method, uri, headers, [body]) async {
          final code = uri.path.endsWith('/reset') ? '999888' : '482916';
          return (
            status: 200,
            body: jsonEncode({
              'ok': true,
              'status': 'active',
              'code': code,
              'expiresAt': DateTime.now()
                  .add(const Duration(minutes: 4, seconds: 37))
                  .toIso8601String(),
              'ttlSeconds': 300,
            }),
          );
        },
      );
    }

    testWidgets('shows current code, active status and countdown', (
      tester,
    ) async {
      await tester.pumpWidget(
        InviteGeneratorApp(
          config: const GeneratorConfig(
            baseUrl: 'https://invite.example.workers.dev',
          ),
          keyStore: _MemoryKeyStore(),
          apiFactory: fakeApi,
          enablePolling: false,
        ),
      );
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 100));
      expect(find.byKey(const ValueKey('currentCode')), findsOneWidget);
      expect(find.text('482916'), findsOneWidget);
      expect(find.byKey(const ValueKey('inviteGeneratorLogo')), findsOneWidget);
      expect(find.text('DF'), findsNothing);
      expect(find.text('الكود شغال'), findsOneWidget);
      expect(find.textContaining('متبقي 04:'), findsOneWidget);
      expect(find.byType(LinearProgressIndicator), findsOneWidget);
      // Copy/share enabled for an active code.
      final copy = tester.widget<OutlinedButton>(
        find.byKey(const ValueKey('copyButton')),
      );
      expect(copy.onPressed, isNotNull);
    });

    testWidgets('reset asks first, then shows the fresh code', (tester) async {
      await tester.pumpWidget(
        InviteGeneratorApp(
          config: const GeneratorConfig(
            baseUrl: 'https://invite.example.workers.dev',
          ),
          keyStore: _MemoryKeyStore(),
          apiFactory: fakeApi,
          enablePolling: false,
        ),
      );
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 100));
      await tester.tap(find.byKey(const ValueKey('resetButton')));
      await tester.pumpAndSettle();
      expect(find.text('إصدار كود جديد؟'), findsOneWidget);
      await tester.tap(find.descendant(
        of: find.byKey(const ValueKey('generatorGlassDialog')),
        matching: find.widgetWithText(FilledButton, 'إصدار كود جديد'),
      ));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 100));
      expect(find.text('999888'), findsOneWidget);
    });

    testWidgets('zero setup: no manual fields, device auto-enrolls', (
      tester,
    ) async {
      final store = _MemoryKeyStore();
      await tester.pumpWidget(
        InviteGeneratorApp(
          config: const GeneratorConfig(
            baseUrl: 'https://invite.example.workers.dev',
          ),
          keyStore: store,
          apiFactory: fakeApi,
          enablePolling: false,
        ),
      );
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 100));
      // No server URL / owner key fields anywhere in normal UI.
      expect(find.byType(TextField), findsNothing);
      expect(find.textContaining('INVITE_API_BASE_URL'), findsNothing);
      expect(find.textContaining('مفتاح المالك'), findsNothing);
      expect(find.textContaining('مش متظبط'), findsNothing);
      // Device secret generated + stored automatically, code shown.
      expect(store.value, isNotNull);
      expect(store.value!.length, greaterThan(30));
      expect(find.text('482916'), findsOneWidget);
    });

    testWidgets('pending service: honest message, still no fields', (
      tester,
    ) async {
      await tester.pumpWidget(
        InviteGeneratorApp(
          config: const GeneratorConfig(
            baseUrl: 'https://deliveryflow-invite-trial.PENDING.workers.dev',
          ),
          keyStore: _MemoryKeyStore(),
          apiFactory: fakeApi,
          enablePolling: false,
        ),
      );
      await tester.pump();
      await tester.pump(const Duration(seconds: 1));
      expect(find.byType(TextField), findsNothing);
      expect(find.textContaining('بتتجهز'), findsWidgets);
      final reset = tester.widget<FilledButton>(
        find.byKey(const ValueKey('resetButton')),
      );
      expect(reset.onPressed, isNull);
    });
  });
}
