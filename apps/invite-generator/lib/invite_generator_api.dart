import 'dart:async';
import 'dart:convert';
import 'dart:io';

/// Worker contract (owner-only endpoints):
///   GET  /v1/invite/current  Authorization: Bearer OWNER_KEY
///   POST /v1/invite/reset    Authorization: Bearer OWNER_KEY
/// Both return `{ok, status, code?, expiresAt?, createdAt?, ttlSeconds?}`
/// where status is `active` / `used` / `expired` / `none`.
///
/// Configuration is build-time only (no secrets in source):
///   --dart-define=INVITE_API_BASE_URL=https://WORKER_HOST
///   --dart-define=INVITE_OWNER_KEY=OWNER_KEY   (optional; in-app
///   entry stored in Android Keystore is preferred — a dart-define
///   value is embedded in the APK and extractable from it.)
class GeneratorConfig {
  const GeneratorConfig({required this.baseUrl, required this.ownerKey});

  static const GeneratorConfig fromEnvironment = GeneratorConfig(
    baseUrl: String.fromEnvironment('INVITE_API_BASE_URL'),
    ownerKey: String.fromEnvironment('INVITE_OWNER_KEY'),
  );

  final String baseUrl;
  final String ownerKey;

  bool get hasBaseUrl {
    final uri = Uri.tryParse(baseUrl.trim());
    return uri != null &&
        (uri.scheme == 'https' || uri.scheme == 'http') &&
        uri.host.isNotEmpty;
  }

  bool get hasOwnerKey => ownerKey.trim().isNotEmpty;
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
  Map<String, String> headers,
);

Future<({int status, String body})> _ioTransport(
  String method,
  Uri uri,
  Map<String, String> headers,
) async {
  final client = HttpClient()..connectionTimeout = const Duration(seconds: 10);
  try {
    final request = await client.openUrl(method, uri);
    headers.forEach(request.headers.set);
    final response = await request.close().timeout(const Duration(seconds: 12));
    final body = await response.transform(utf8.decoder).join();
    return (status: response.statusCode, body: body);
  } finally {
    client.close(force: true);
  }
}

class InviteGeneratorApi {
  InviteGeneratorApi({
    required this.baseUrl,
    required this.ownerKey,
    JsonTransport? transport,
  }) : _transport = transport ?? _ioTransport;

  final String baseUrl;
  final String ownerKey;
  final JsonTransport _transport;

  Uri _uri(String path) {
    final base = baseUrl.trim().replaceAll(RegExp(r'/+$'), '');
    return Uri.parse('$base$path');
  }

  Map<String, String> get _headers => {
        'Authorization': 'Bearer ${ownerKey.trim()}',
        'Accept': 'application/json',
      };

  Future<InviteCodeState> current() => _call('GET', '/v1/invite/current');

  Future<InviteCodeState> reset() => _call('POST', '/v1/invite/reset');

  Future<InviteCodeState> _call(String method, String path) async {
    if (ownerKey.trim().isEmpty) {
      throw const GeneratorApiException('مفتاح المالك مش متظبط.');
    }
    final ({int status, String body}) response;
    try {
      response = await _transport(method, _uri(path), _headers);
    } catch (_) {
      throw const GeneratorApiException(
        'مقدرناش نوصل للسيرفر. اتأكد من النت ومن عنوان السيرفر.',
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
        'مفتاح المالك غير صحيح أو مش مصرح له.',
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
