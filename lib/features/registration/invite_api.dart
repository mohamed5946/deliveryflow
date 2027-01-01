import 'dart:async';
import 'dart:convert';

import 'package:http/http.dart' as http;

/// Invite endpoint configuration.
///
/// The trial Worker URL is embedded (public identifier, not a secret)
/// and used automatically in ELITE_TRIAL builds — no manual server
/// entry anywhere. Production builds keep the existing local gate
/// unless INVITE_API_BASE_URL is explicitly passed at build time.
const String kTrialInviteApiBaseUrl =
    'https://deliveryflow-invite-trial.mohqwe2004.workers.dev';

class InviteApiConfig {
  const InviteApiConfig(this.baseUrl);

  /// Raw value of `--dart-define=INVITE_API_BASE_URL=...` ('' if unset).
  static const String _fromEnvironment = String.fromEnvironment(
    'INVITE_API_BASE_URL',
  );

  static const bool _eliteTrial = bool.fromEnvironment('ELITE_TRIAL');

  static const InviteApiConfig fromEnvironment = InviteApiConfig(
    _fromEnvironment != ''
        ? _fromEnvironment
        : (_eliteTrial ? kTrialInviteApiBaseUrl : ''),
  );

  final String baseUrl;

  bool get isConfigured {
    final uri = Uri.tryParse(baseUrl.trim());
    return uri != null &&
        uri.scheme == 'https' &&
        uri.host.isNotEmpty &&
        !uri.host.toLowerCase().contains('pending');
  }

  Uri redeemUri() {
    final base = baseUrl.trim().replaceAll(RegExp(r'/+$'), '');
    return Uri.parse('$base/v1/invite/redeem');
  }
}

/// Outcome of one invite-code redemption attempt, mirroring the Worker
/// contract: `POST /v1/invite/redeem {code, deviceId?}` returns
/// `{ok, status, expiresAt?, attemptsLeft?, retryAfterSeconds?}`.
enum InviteRedeemStatus {
  success,
  wrong,
  expired,
  used,
  lockout,

  /// Network failure, timeout, or an unreadable/unexpected response.
  /// Never treated as success and never as a wrong code.
  unavailable,
}

class InviteRedeemResult {
  const InviteRedeemResult(
    this.status, {
    this.expiresAt,
    this.attemptsLeft,
    this.retryAfterSeconds,
  });

  final InviteRedeemStatus status;
  final DateTime? expiresAt;
  final int? attemptsLeft;
  final int? retryAfterSeconds;

  bool get isSuccess => status == InviteRedeemStatus.success;

  /// Parses the Worker JSON body. Unknown statuses map to
  /// [InviteRedeemStatus.unavailable] unless the HTTP status itself is
  /// unambiguous (429 → lockout). A body with `ok: true` is success
  /// only when its status does not contradict it.
  factory InviteRedeemResult.fromResponse(int httpStatus, String body) {
    Map<String, dynamic> json = const {};
    try {
      final decoded = jsonDecode(body);
      if (decoded is Map<String, dynamic>) json = decoded;
    } catch (_) {
      // Non-JSON body: fall through to HTTP-status mapping below.
    }

    final rawStatus = (json['status'] as String?)?.trim().toLowerCase();
    final ok = json['ok'] == true;
    final expiresAt = _parseDate(json['expiresAt']);
    final attemptsLeft = _parseInt(json['attemptsLeft']);
    final retryAfter =
        _parseInt(json['retryAfterSeconds']) ?? _parseInt(json['retryAfter']);

    InviteRedeemStatus status;
    switch (rawStatus) {
      case 'success':
      case 'accepted':
      case 'redeemed_ok':
      case 'ok':
        status = InviteRedeemStatus.success;
        break;
      case 'wrong':
      case 'invalid':
      case 'incorrect':
      case 'not_found':
        status = InviteRedeemStatus.wrong;
        break;
      case 'expired':
        status = InviteRedeemStatus.expired;
        break;
      case 'used':
      case 'already_used':
      case 'already_redeemed':
      case 'redeemed':
        status = InviteRedeemStatus.used;
        break;
      case 'locked':
      case 'lockout':
      case 'rate_limited':
      case 'too_many_attempts':
        status = InviteRedeemStatus.lockout;
        break;
      default:
        if (ok && httpStatus >= 200 && httpStatus < 300) {
          status = InviteRedeemStatus.success;
        } else if (httpStatus == 429) {
          status = InviteRedeemStatus.lockout;
        } else if (httpStatus == 410) {
          status = InviteRedeemStatus.expired;
        } else if (httpStatus == 409) {
          status = InviteRedeemStatus.used;
        } else {
          status = InviteRedeemStatus.unavailable;
        }
    }
    // A success status contradicted by ok:false is never trusted.
    if (status == InviteRedeemStatus.success && json['ok'] == false) {
      status = InviteRedeemStatus.unavailable;
    }
    return InviteRedeemResult(
      status,
      expiresAt: expiresAt,
      attemptsLeft: attemptsLeft,
      retryAfterSeconds: retryAfter,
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
      // Epoch seconds or milliseconds.
      final ms = value > 100000000000 ? value.round() : (value * 1000).round();
      return DateTime.fromMillisecondsSinceEpoch(ms, isUtc: true);
    }
    return null;
  }
}

/// Thin client for the invite Worker. The code is sent once, over the
/// configured base URL, and is never logged.
class InviteApiClient {
  InviteApiClient({
    required this.config,
    http.Client? client,
    this.timeout = const Duration(seconds: 12),
  }) : _client = client ?? http.Client();

  final InviteApiConfig config;
  final Duration timeout;
  final http.Client _client;

  Future<InviteRedeemResult> redeem({
    required String code,
    String? deviceId,
  }) async {
    if (!config.isConfigured) {
      return const InviteRedeemResult(InviteRedeemStatus.unavailable);
    }
    try {
      final response = await _client
          .post(
            config.redeemUri(),
            headers: const {'Content-Type': 'application/json'},
            body: jsonEncode({
              'code': code,
              if (deviceId != null && deviceId.isNotEmpty) 'deviceId': deviceId,
            }),
          )
          .timeout(timeout);
      return InviteRedeemResult.fromResponse(
        response.statusCode,
        response.body,
      );
    } catch (_) {
      // Timeout / socket / TLS: the code was not judged either way.
      return const InviteRedeemResult(InviteRedeemStatus.unavailable);
    }
  }
}
