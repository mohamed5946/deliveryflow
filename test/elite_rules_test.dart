// elite-rules branch: static Firestore-rules guard + the Dart-side
// privacy/tenancy helpers. The behavioural rules suite lives in
// rules-tests/ (emulator); this file runs with the normal Flutter
// suite and fails fast if the P0 delete bug class ever returns.
import 'dart:convert';
import 'dart:io';

import 'package:deliveryflow/core/cloud/cloud_types.dart';
import 'package:deliveryflow/core/logging/app_log_service.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  group('firestore.rules static guard', () {
    final rules = File('firestore.rules').readAsStringSync();
    // Strip comment lines so prose mentioning `write` cannot trip
    // (or satisfy) the checks below.
    final code = rules
        .split('\n')
        .where((l) => !l.trimLeft().startsWith('//'))
        .join('\n');

    test('no blanket `write` grant anywhere (P0 delete bug class)', () {
      expect(
        RegExp(r'allow[^:]*\bwrite\b').hasMatch(code),
        isFalse,
        reason:
            'write = create+update+delete and rules are OR-ed; '
            'list operations explicitly',
      );
    });

    test('weekRollups delete is denied and never granted', () {
      final start = code.indexOf('match /weekRollups/');
      expect(start, greaterThanOrEqualTo(0));
      final end = code.indexOf('match /usernames/', start);
      final block = code.substring(start, end);
      expect(block, contains('allow delete: if false;'));
      expect(RegExp(r'allow delete: if (?!false)').hasMatch(block), isFalse);
    });

    test('salary arithmetic + locked + officeId gates present', () {
      expect(code, contains('validSummary'));
      expect(code, contains('validRollup'));
      expect(code, contains('notLocked()'));
      expect(code, contains('sameOffice(uid)'));
      expect(code, contains('lastLocationExpiresAtMillis'));
    });

    test('lookup docs are shape-locked, list denied', () {
      expect(code, contains("hasOnly(['email', 'uid'])"));
      expect(code, contains("hasOnly(['username', 'uid'])"));
      expect(
        RegExp(r'allow list: if false;').allMatches(code).length,
        greaterThanOrEqualTo(3),
      );
    });

    test('firebase.json wires rules + emulators, no prod default', () {
      final cfg = jsonDecode(File('firebase.json').readAsStringSync())
          as Map<String, dynamic>;
      expect((cfg['firestore'] as Map)['rules'], 'firestore.rules');
      expect(cfg.containsKey('emulators'), isTrue);
      expect(
        File('.firebaserc').existsSync(),
        isFalse,
        reason: 'no default project: deploy must name --project',
      );
    });
  });

  group('diagnostics redaction', () {
    test('masks email, phone, coords, secrets, url query, hex', () {
      final out = redactLogText(
        'user ahmed@example.com phone 01012345678 alt +201112345678 '
        'at 30.044420, 31.235712 password=hunter2 '
        'Authorization: Bearer abc.def '
        'link https://maps.example.com/p/xyz?token=secret123&x=1 '
        'hash ${'a' * 64}',
      );
      expect(out, isNot(contains('ahmed@example.com')));
      expect(out, isNot(contains('01012345678')));
      expect(out, isNot(contains('1112345678')));
      expect(out, isNot(contains('30.044420')));
      expect(out, isNot(contains('hunter2')));
      expect(out, isNot(contains('abc.def')));
      expect(out, isNot(contains('secret123')));
      expect(out, contains('[email]'));
      expect(out, contains('[phone]'));
      expect(out, contains('[coords]'));
      expect(out, contains('https://maps.example.com/p/xyz?[redacted]'));
    });

    test('keeps diagnostic signal: codes, counts, categories', () {
      const line = 'Live sync failed [permission-denied] after 3 retries';
      expect(redactLogText(line), line);
    });
  });

  group('officeId carriage', () {
    test('round-trips and copyWith preserves it', () {
      const account = CloudAccount(
        uid: 'u1',
        email: 'a@example.com',
        username: 'ahmed',
        officeId: 'office-7',
        payoutNumber: '1012345678',
      );
      final back = CloudAccount.fromJson('u1', account.toJson());
      expect(back.officeId, 'office-7');
      final renamed = account.copyWith(username: 'ahmed2');
      expect(renamed.officeId, 'office-7');
      expect(renamed.payoutNumber, '1012345678');
      // Legacy doc without the field reads as unassigned.
      final legacy = CloudAccount.fromJson('u2', {'email': 'b@x.co'});
      expect(legacy.officeId, '');
    });
  });

  group('live location freshness', () {
    test('expiry field bounds staleness; legacy docs fall back', () {
      const t0 = 1000000;
      expect(
        isLiveLocationFresh(
          lastLocationAtMillis: t0,
          lastLocationExpiresAtMillis: t0 + liveLocationExpiryMillis,
          nowMillis: t0 + 1000,
        ),
        isTrue,
      );
      expect(
        isLiveLocationFresh(
          lastLocationAtMillis: t0,
          lastLocationExpiresAtMillis: t0 + liveLocationExpiryMillis,
          nowMillis: t0 + liveLocationExpiryMillis + 1,
        ),
        isFalse,
      );
      // No expiry field (old build): same horizon from write time.
      expect(
        isLiveLocationFresh(
          lastLocationAtMillis: t0,
          lastLocationExpiresAtMillis: null,
          nowMillis: t0 + liveLocationExpiryMillis + 1,
        ),
        isFalse,
      );
      expect(
        isLiveLocationFresh(
          lastLocationAtMillis: null,
          lastLocationExpiresAtMillis: null,
          nowMillis: t0,
        ),
        isFalse,
      );
    });
  });
}
