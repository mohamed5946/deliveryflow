import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:math';

import 'package:crypto/crypto.dart' as crypto;

/// Worker contract (owner-device endpoints):
///   POST /v1/owner/enroll    {secretHash}  (one device, deploy window)
///   GET  /v1/invite/current  Authorization: Bearer DEVICE_SECRET
///   POST /v1/invite/reset    Authorization: Bearer DEVICE_SECRET
///
/// The Worker URL is embedded below (public identifier, not a secret).
/// There is NO owner key in the APK: on first open the app generates a
/// device secret, stores it encrypted in Android Keystore, and enrolls
/// its SHA-256 hash with the Worker. Mohamed just opens the app.
const String kInviteApiBaseUrl =
    'https://deliveryflow-invite-trial.mohqwe2004.workers.dev';

class GeneratorConfig {
  const GeneratorConfig({this.baseUrl = kInviteApiBaseUrl});

  static const GeneratorConfig fromEnvironment = GeneratorConfig(
    baseUrl: String.fromEnvironment(
      'INVITE_API_BASE_URL',
      defaultValue: kInviteApiBaseUrl,
    ),
  );

  final String baseUrl;

  bool get hasBaseUrl {
    final uri = Uri.tryParse(baseUrl.trim());
    return uri != null &&
        uri.scheme == 'https' &&
        uri.host.isNotEmpty &&
        !uri.host.toLowerCase().contains('pending');
  }
}

/// Generates a fresh 256-bit device secret (base64url, no padding).
String generateDeviceSecret() {
  final random = Random.secure();
  final bytes = List<int>.generate(32, (_) => random.nextInt(256));
  return base64UrlEncode(bytes).replaceAll('=', '');
}

enum InviteCodeStatus { active, used, expired, none, unknown }

class InviteCodeState {
  const InviteCodeState({
    required this.status,
    this.code,
    this.expiresAt,
    this.createdAt,
    this.ttlSeconds,
  });

  final InviteCodeStatus status;
  final String? code;
  final DateTime? expiresAt;
  final DateTime? createdAt;
  final int? ttlSeconds;

  /// Default code lifetime when the server does not say otherwise.
  static const int defaultTtlSeconds = 300;

  int get effectiveTtlSeconds {
    if (ttlSeconds != null && ttlSeconds! > 0) return ttlSeconds!;
    if (expiresAt != null && createdAt != null) {
      final seconds = expiresAt!.difference(createdAt!).inSeconds;
      if (seconds > 0) return seconds;
    }
    return defaultTtlSeconds;
  }

  /// Seconds left at [now]; 0 when expired or unknown.
  int remainingSeconds(DateTime now) {
    if (expiresAt == null) return 0;
    final seconds = expiresAt!.difference(now).inSeconds;
    return seconds < 0 ? 0 : seconds;
  }

  /// Status as displayed: an `active` code past its expiry is expired,
  /// even if the last server response has not caught up yet.
  InviteCodeStatus displayStatus(DateTime now) {
    if (status == InviteCodeStatus.active &&
        expiresAt != null &&
        !expiresAt!.isAfter(now)) {
      return InviteCodeStatus.expired;
    }
    return status;
  }

  factory InviteCodeState.fromJson(Map<String, dynamic> json) {
    final raw = (json['status'] as String?)?.trim().toLowerCase();
    final status = switch (raw) {
      'active' => InviteCodeStatus.active,
      'used' || 'redeemed' || 'already_used' => InviteCodeStatus.used,
      'expired' => InviteCodeStatus.expired,
      'none' || 'empty' || 'no_code' => InviteCodeStatus.none,
      _ => (json['code'] as String?)?.isNotEmpty == true
          ? InviteCodeStatus.active
          : InviteCodeStatus.unknown,
    };
    return InviteCodeState(
      status: status,
      code: (json['code'] as String?)?.trim(),
      expiresAt: _parseDate(json['expiresAt']),
      createdAt: _parseDate(json['createdAt']) ?? _parseDate(json['issuedAt']),
      ttlSeconds: _parseInt(json['ttlSeconds']),
    );
  }

  static int? _parseInt(Object? value) {
    if (value is int) return value;
    if (value is num) return value.round();
    if (value is String) return int.tryParse(value);
    return null;
  }

  static DateTime? _parseDate(Object? value) {
    if (value is String) return DateTime.tryParse(value);
    if (value is num) {
      final ms = value > 100000000000 ? value.round() : (value * 1000).round();
      return DateTime.fromMillisecondsSinceEpoch(ms, isUtc: true);
    }
    return null;
  }
}

class GeneratorApiException implements Exception {
  const GeneratorApiException(this.message, {this.httpStatus});

  final String message;
  final int? httpStatus;

  bool get isUnauthorized => httpStatus == 401 || httpStatus == 403;

  @override
  String toString() => message;
}

/// Injectable transport so tests never touch the network.
typedef JsonTransport = Future<({int status, String body})> Function(
  String method,
  Uri uri,
  Map<String, String> headers, [
  String? body,
]);

Future<({int status, String body})> _ioTransport(
  String method,
  Uri uri,
  Map<String, String> headers, [
  String? body,
]) async {
  final client = HttpClient()..connectionTimeout = const Duration(seconds: 10);
  try {
    final request = await client.openUrl(method, uri);
    headers.forEach(request.headers.set);
    if (body != null) request.write(body);
    final response = await request.close().timeout(const Duration(seconds: 12));
    final responseBody = await response.transform(utf8.decoder).join();
    return (status: response.statusCode, body: responseBody);
  } finally {
    client.close(force: true);
  }
}

class InviteGeneratorApi {
  InviteGeneratorApi({
    required this.baseUrl,
    required this.deviceSecret,
    JsonTransport? transport,
  }) : _transport = transport ?? _ioTransport;

  final String baseUrl;
  final String deviceSecret;
  final JsonTransport _transport;

  Uri _uri(String path) {
    final base = baseUrl.trim().replaceAll(RegExp(r'/+$'), '');
    return Uri.parse('$base$path');
  }

  Map<String, String> get _headers => {
        'Authorization': 'Bearer ${deviceSecret.trim()}',
        'Accept': 'application/json',
      };

  /// Enrolls this device's secret hash (one device only, deploy window).
  /// Returns true when enrolled or already the enrolled device.
  Future<bool> enroll() async {
    final hash =
        crypto.sha256.convert(utf8.encode(deviceSecret.trim())).toString();
    try {
      final response = await _transport(
        'POST',
        _uri('/v1/owner/enroll'),
        const {
          'Content-Type': 'application/json',
          'Accept': 'application/json'
        },
        jsonEncode({'secretHash': hash}),
      );
      return response.status >= 200 && response.status < 300;
    } catch (_) {
      return false;
    }
  }

  Future<InviteCodeState> current() => _call('GET', '/v1/invite/current');

  Future<InviteCodeState> reset() => _call('POST', '/v1/invite/reset');

  Future<InviteCodeState> _call(String method, String path) async {
    if (deviceSecret.trim().isEmpty) {
      throw const GeneratorApiException('الجهاز لسه مش متسجل.');
    }
    final ({int status, String body}) response;
    try {
      response = await _transport(method, _uri(path), _headers);
    } catch (_) {
      throw const GeneratorApiException(
        'مقدرناش نوصل للسيرفر. اتأكد من النت وحاول تاني.',
      );
    }
    Map<String, dynamic> json = const {};
    try {
      final decoded = jsonDecode(response.body);
      if (decoded is Map<String, dynamic>) json = decoded;
    } catch (_) {
      // Non-JSON body handled by the status checks below.
    }
    if (response.status == 401 || response.status == 403) {
      throw GeneratorApiException(
        'الجهاز ده مش مصرح له يجيب أكواد.',
        httpStatus: response.status,
      );
    }
    if (response.status < 200 || response.status >= 300) {
      throw GeneratorApiException(
        'السيرفر رجّع خطأ (${response.status}). حاول تاني.',
        httpStatus: response.status,
      );
    }
    if (json['ok'] == false) {
      throw const GeneratorApiException('السيرفر رفض الطلب. حاول تاني.');
    }
    return InviteCodeState.fromJson(json);
  }
}
