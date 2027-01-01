import 'dart:async';
import 'dart:math' as math;
import 'dart:ui';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import 'invite_generator_api.dart';
import 'owner_key_store.dart';

void main() {
  runApp(const InviteGeneratorApp());
}

/// DeliveryFlow invite generator — owner-only companion app (trial).
///
/// Shows the current 6-digit invite code with a 5-minute countdown
/// ring/bar and its status (active / used / expired), and can reset
/// (issue a fresh code), copy, or share it. Talks only to the Worker
/// owner endpoints; no code is generated on-device.
class InviteGeneratorApp extends StatelessWidget {
  const InviteGeneratorApp({
    super.key,
    this.config = GeneratorConfig.fromEnvironment,
    this.keyStore = const PlatformOwnerKeyStore(),
    this.apiFactory,
    this.enablePolling = true,
  });

  final GeneratorConfig config;
  final OwnerKeyStore keyStore;

  /// Injectable for tests: builds the API for a base URL + owner key.
  final InviteGeneratorApi Function(String baseUrl, String ownerKey)?
      apiFactory;
  final bool enablePolling;

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      title: 'DF Invite TRIAL',
      debugShowCheckedModeBanner: false,
      theme: ThemeData(
        useMaterial3: true,
        colorScheme: ColorScheme.fromSeed(seedColor: const Color(0xFF2563EB)),
      ),
      home: GeneratorScreen(
        config: config,
        keyStore: keyStore,
        apiFactory: apiFactory,
        enablePolling: enablePolling,
      ),
    );
  }
}

class GeneratorScreen extends StatefulWidget {
  const GeneratorScreen({
    super.key,
    required this.config,
    required this.keyStore,
    this.apiFactory,
    this.enablePolling = true,
  });

  final GeneratorConfig config;
  final OwnerKeyStore keyStore;
  final InviteGeneratorApi Function(String baseUrl, String ownerKey)?
      apiFactory;
  final bool enablePolling;

  @override
  State<GeneratorScreen> createState() => _GeneratorScreenState();
}

class _GeneratorScreenState extends State<GeneratorScreen> {
  static const _sky = Color(0xFF4F94FF);
  static const _blue = Color(0xFF2563EB);
  static const _deep = Color(0xFF1D4ED8);
  static const _gold = Color(0xFFD4A017);
  static const _ink = Color(0xFF0F172A);
  static const _muted = Color(0xFF64748B);
  static const _ok = Color(0xFF1E9E4A);
  static const _err = Color(0xFFE0332B);
  static const _warn = Color(0xFFB57E00);
  static const _used = Color(0xFF7C4DBE);

  final _urlController = TextEditingController();
  final _keyController = TextEditingController();
  bool _keyVisible = false;
  bool _loading = false;
  bool _ready = false;
  String _ownerKey = '';
  InviteCodeState? _state;
  String? _error;
  Timer? _tick;
  Timer? _poll;
  DateTime _now = DateTime.now();

  bool get _keyFromDefine => widget.config.hasOwnerKey;
  String get _baseUrl => _urlController.text.trim();
  bool get _configured =>
      GeneratorConfig(baseUrl: _baseUrl, ownerKey: _ownerKey).hasBaseUrl &&
      _ownerKey.trim().isNotEmpty;

  InviteGeneratorApi get _api =>
      widget.apiFactory?.call(_baseUrl, _ownerKey) ??
      InviteGeneratorApi(baseUrl: _baseUrl, ownerKey: _ownerKey);

  @override
  void initState() {
    super.initState();
    _urlController.text = widget.config.baseUrl;
    _init();
    _tick = Timer.periodic(const Duration(seconds: 1), (_) {
      if (!mounted) return;
      setState(() => _now = DateTime.now());
      // At expiry, ask the server for the authoritative status once.
      final state = _state;
      if (state != null &&
          state.status == InviteCodeStatus.active &&
          state.remainingSeconds(_now) == 0 &&
          !_loading) {
        _refresh(silent: true);
      }
    });
    if (widget.enablePolling) {
      _poll = Timer.periodic(const Duration(seconds: 10), (_) {
        if (mounted && _configured && !_loading) _refresh(silent: true);
      });
    }
  }

  Future<void> _init() async {
    if (_keyFromDefine) {
      _ownerKey = widget.config.ownerKey;
    } else {
      _ownerKey = (await widget.keyStore.read()) ?? '';
      if (_ownerKey.isNotEmpty) _keyController.text = _ownerKey;
    }
    if (!mounted) return;
    setState(() => _ready = true);
    if (_configured) await _refresh();
  }

  @override
  void dispose() {
    _tick?.cancel();
    _poll?.cancel();
    _urlController.dispose();
    _keyController.dispose();
    super.dispose();
  }

  Future<void> _refresh({bool silent = false}) async {
    if (!_configured || _loading) return;
    setState(() {
      _loading = true;
      if (!silent) _error = null;
    });
    try {
      final state = await _api.current();
      if (!mounted) return;
      setState(() {
        _state = state;
        _error = null;
        _now = DateTime.now();
      });
    } on GeneratorApiException catch (e) {
      if (!mounted) return;
      setState(() => _error = e.message);
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  Future<void> _reset() async {
    if (!_configured || _loading) return;
    final confirmed = await showDialog<bool>(
      context: context,
      barrierColor: const Color(0x66071426),
      builder: (ctx) => Directionality(
        textDirection: TextDirection.rtl,
        child: Stack(
          children: [
            Positioned.fill(
              child: IgnorePointer(
                child: BackdropFilter(
                  filter: ImageFilter.blur(sigmaX: 28, sigmaY: 28),
                  child: const ColoredBox(color: Color(0x38071426)),
                ),
              ),
            ),
            Center(
              child: Padding(
                padding: const EdgeInsets.all(28),
                child: Material(
                  key: const ValueKey('generatorGlassDialog'),
                  color: const Color(0xF7FFFFFF),
                  elevation: 24,
                  shadowColor: const Color(0x660F2A63),
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(30),
                    side:
                        const BorderSide(color: Color(0xBFFFFFFF), width: 1.5),
                  ),
                  child: Padding(
                    padding: const EdgeInsets.fromLTRB(22, 22, 22, 16),
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        const Text(
                          'إصدار كود جديد؟',
                          style: TextStyle(
                            color: _ink,
                            fontSize: 21,
                            fontWeight: FontWeight.w900,
                          ),
                        ),
                        const SizedBox(height: 12),
                        const Text(
                          'الكود الحالي هيتلغي فورًا، وهيطلع كود جديد صالح 5 دقائق.',
                          style: TextStyle(
                            color: _ink,
                            fontSize: 15.5,
                            height: 1.6,
                            fontWeight: FontWeight.w600,
                          ),
                        ),
                        const SizedBox(height: 20),
                        Row(
                          children: [
                            Expanded(
                              child: OutlinedButton(
                                onPressed: () => Navigator.of(ctx).pop(false),
                                child: const Text('إلغاء'),
                              ),
                            ),
                            const SizedBox(width: 10),
                            Expanded(
                              child: FilledButton(
                                onPressed: () => Navigator.of(ctx).pop(true),
                                child: const Text('إصدار كود جديد'),
                              ),
                            ),
                          ],
                        ),
                      ],
                    ),
                  ),
                ),
              ),
            ),
          ],
        ),
      ),
    );
    if (confirmed != true || !mounted) return;
    setState(() {
      _loading = true;
      _error = null;
    });
    try {
      final state = await _api.reset();
      if (!mounted) return;
      setState(() {
        _state = state;
        _now = DateTime.now();
      });
      _snack('اتصدر كود جديد، صالح 5 دقائق.');
    } on GeneratorApiException catch (e) {
      if (!mounted) return;
      setState(() => _error = e.message);
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  Future<void> _saveSettings() async {
    final key = _keyController.text.trim();
    if (!_keyFromDefine) {
      if (key.isEmpty) {
        await widget.keyStore.clear();
      } else {
        await widget.keyStore.write(key);
      }
      _ownerKey = key;
    }
    if (!mounted) return;
    setState(() => _error = null);
    _snack('اتحفظت الإعدادات على الجهاز.');
    await _refresh();
  }

  Future<void> _clearKey() async {
    await widget.keyStore.clear();
    if (!mounted) return;
    setState(() {
      _ownerKey = '';
      _keyController.clear();
      _state = null;
    });
    _snack('اتمسح مفتاح المالك من الجهاز.');
  }

  String? get _shareableCode {
    final state = _state;
    if (state == null) return null;
    if (state.displayStatus(_now) != InviteCodeStatus.active) return null;
    final code = state.code;
    return (code != null && code.length == 6) ? code : null;
  }

  Future<void> _copy() async {
    final code = _shareableCode;
    if (code == null) return;
    await Clipboard.setData(ClipboardData(text: code));
    if (mounted) _snack('اتنسخ الكود.');
  }

  Future<void> _share() async {
    final code = _shareableCode;
    if (code == null) return;
    final shared = await shareText(
      'كود دعوة DeliveryFlow: $code\nصالح لمدة 5 دقائق من إصداره.',
    );
    if (!shared && mounted) {
      await Clipboard.setData(ClipboardData(text: code));
      if (mounted) _snack('المشاركة مش متاحة هنا — اتنسخ الكود بدلها.');
    }
  }

  void _snack(String message) {
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(content: Text(message, textDirection: TextDirection.rtl)),
    );
  }

  @override
  Widget build(BuildContext context) {
    return Directionality(
      textDirection: TextDirection.rtl,
      child: Scaffold(
        body: Container(
          decoration: const BoxDecoration(
            gradient: LinearGradient(
              begin: Alignment.topCenter,
              end: Alignment.bottomCenter,
              colors: [_sky, _blue, _deep],
              stops: [0, 0.48, 1],
            ),
          ),
          child: SafeArea(
            child: SingleChildScrollView(
              padding: const EdgeInsets.fromLTRB(20, 18, 20, 24),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  _header(),
                  const SizedBox(height: 14),
                  const _TrialBanner(),
                  const SizedBox(height: 16),
                  _codeCard(),
                  const SizedBox(height: 16),
                  _settingsCard(),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }

  Widget _header() {
    return const Row(
      children: [
        _GeneratorLogo(),
        SizedBox(width: 10),
        Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              'DeliveryFlow',
              textDirection: TextDirection.ltr,
              style: TextStyle(
                color: Colors.white,
                fontSize: 19,
                fontWeight: FontWeight.w800,
              ),
            ),
            Text(
              'مولّد أكواد الدعوة — نسخة تجربة للمالك فقط',
              style: TextStyle(color: Color(0xB8FFFFFF), fontSize: 12.5),
            ),
          ],
        ),
      ],
    );
  }

  Widget _codeCard() {
    final state = _state;
    final status = state?.displayStatus(_now);
    final remaining = state?.remainingSeconds(_now) ?? 0;
    final ttl = state?.effectiveTtlSeconds ?? InviteCodeState.defaultTtlSeconds;
    final fraction =
        status == InviteCodeStatus.active ? (remaining / ttl).clamp(0, 1) : 0.0;

    final (statusColor, statusLabel) = switch (status) {
      InviteCodeStatus.active => (_ok, 'الكود شغال'),
      InviteCodeStatus.used => (_used, 'الكود اتستخدم'),
      InviteCodeStatus.expired => (_warn, 'الكود انتهت صلاحيته'),
      InviteCodeStatus.none => (_muted, 'مفيش كود حاليًا'),
      _ => (_muted, _configured ? 'لسه مجبناش الحالة' : 'مش متظبط'),
    };

    return Container(
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(28),
        boxShadow: const [
          BoxShadow(
            color: Color(0x400F2A63),
            blurRadius: 36,
            offset: Offset(0, 16),
          ),
        ],
      ),
      padding: const EdgeInsets.fromLTRB(18, 20, 18, 18),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              const Icon(Icons.shield_outlined, color: _blue, size: 26),
              const SizedBox(width: 8),
              const Expanded(
                child: Text(
                  'كود الدعوة الحالي',
                  style: TextStyle(
                    color: _ink,
                    fontSize: 18,
                    fontWeight: FontWeight.w900,
                  ),
                ),
              ),
              Container(
                key: const ValueKey('statusChip'),
                padding: const EdgeInsets.symmetric(
                  horizontal: 12,
                  vertical: 6,
                ),
                decoration: BoxDecoration(
                  color: statusColor.withValues(alpha: 0.12),
                  borderRadius: BorderRadius.circular(999),
                  border: Border.all(
                    color: statusColor.withValues(alpha: 0.55),
                  ),
                ),
                child: Text(
                  statusLabel,
                  style: TextStyle(
                    color: statusColor,
                    fontSize: 13,
                    fontWeight: FontWeight.w800,
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 18),
          Center(
            child: SizedBox(
              width: 196,
              height: 196,
              child: Stack(
                alignment: Alignment.center,
                children: [
                  CustomPaint(
                    size: const Size(196, 196),
                    painter: _CountdownRingPainter(
                      fraction: fraction.toDouble(),
                      color:
                          remaining <= 30 && status == InviteCodeStatus.active
                              ? _err
                              : _blue,
                    ),
                  ),
                  Column(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Directionality(
                        textDirection: TextDirection.ltr,
                        child: Text(
                          state?.code ?? '------',
                          key: const ValueKey('currentCode'),
                          style: const TextStyle(
                            color: _ink,
                            fontSize: 38,
                            fontWeight: FontWeight.w900,
                            letterSpacing: 6,
                          ),
                        ),
                      ),
                      const SizedBox(height: 4),
                      Text(
                        status == InviteCodeStatus.active
                            ? 'متبقي ${_mmss(remaining)}'
                            : 'صلاحية الكود 5 دقائق',
                        key: const ValueKey('countdownLabel'),
                        style: const TextStyle(
                          color: _muted,
                          fontSize: 14,
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                    ],
                  ),
                ],
              ),
            ),
          ),
          const SizedBox(height: 14),
          ClipRRect(
            borderRadius: BorderRadius.circular(999),
            child: LinearProgressIndicator(
              value: fraction.toDouble(),
              minHeight: 8,
              backgroundColor: const Color(0xFFE9F0FB),
              color: remaining <= 30 && status == InviteCodeStatus.active
                  ? _err
                  : _blue,
            ),
          ),
          if (_error != null) ...[
            const SizedBox(height: 14),
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
              decoration: BoxDecoration(
                color: _err.withValues(alpha: 0.1),
                borderRadius: BorderRadius.circular(16),
                border: Border.all(color: _err.withValues(alpha: 0.55)),
              ),
              child: Row(
                children: [
                  const Icon(Icons.error_outline_rounded, color: _err),
                  const SizedBox(width: 10),
                  Expanded(
                    child: Text(
                      _error!,
                      style: const TextStyle(color: _ink, height: 1.6),
                    ),
                  ),
                ],
              ),
            ),
          ],
          if (!_configured && _ready) ...[
            const SizedBox(height: 14),
            const Text(
              'ظبط عنوان السيرفر ومفتاح المالك تحت، وبعدين اضغط «حفظ وجلب الكود».',
              style: TextStyle(color: _muted, height: 1.7),
            ),
          ],
          const SizedBox(height: 16),
          Row(
            children: [
              Expanded(
                child: SizedBox(
                  height: 54,
                  child: FilledButton.icon(
                    key: const ValueKey('resetButton'),
                    onPressed: _configured && !_loading ? _reset : null,
                    icon: const Icon(Icons.refresh_rounded),
                    label: const Text(
                      'إصدار كود جديد',
                      style: TextStyle(
                        fontSize: 16,
                        fontWeight: FontWeight.w900,
                      ),
                    ),
                    style: FilledButton.styleFrom(
                      backgroundColor: _gold,
                      foregroundColor: const Color(0xFF2A1E00),
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(16),
                      ),
                    ),
                  ),
                ),
              ),
              const SizedBox(width: 10),
              SizedBox(
                height: 54,
                child: OutlinedButton.icon(
                  key: const ValueKey('refreshButton'),
                  onPressed: _configured && !_loading ? _refresh : null,
                  icon: _loading
                      ? const SizedBox(
                          width: 18,
                          height: 18,
                          child: CircularProgressIndicator(strokeWidth: 2.4),
                        )
                      : const Icon(Icons.sync_rounded),
                  label: const Text('تحديث'),
                  style: OutlinedButton.styleFrom(
                    foregroundColor: _deep,
                    side: const BorderSide(
                      color: Color(0xFFBFD4F2),
                      width: 1.5,
                    ),
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(16),
                    ),
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 10),
          Row(
            children: [
              Expanded(
                child: SizedBox(
                  height: 52,
                  child: OutlinedButton.icon(
                    key: const ValueKey('copyButton'),
                    onPressed: _shareableCode != null ? _copy : null,
                    icon: const Icon(Icons.copy_rounded),
                    label: const Text('نسخ الكود'),
                    style: OutlinedButton.styleFrom(
                      foregroundColor: _deep,
                      side: const BorderSide(
                        color: Color(0xFFBFD4F2),
                        width: 1.5,
                      ),
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(16),
                      ),
                    ),
                  ),
                ),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: SizedBox(
                  height: 52,
                  child: OutlinedButton.icon(
                    key: const ValueKey('shareButton'),
                    onPressed: _shareableCode != null ? _share : null,
                    icon: const Icon(Icons.share_rounded),
                    label: const Text('مشاركة الكود'),
                    style: OutlinedButton.styleFrom(
                      foregroundColor: _deep,
                      side: const BorderSide(
                        color: Color(0xFFBFD4F2),
                        width: 1.5,
                      ),
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(16),
                      ),
                    ),
                  ),
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }

  Widget _settingsCard() {
    return Container(
      decoration: BoxDecoration(
        color: Colors.white.withValues(alpha: 0.96),
        borderRadius: BorderRadius.circular(28),
      ),
      padding: const EdgeInsets.fromLTRB(18, 18, 18, 18),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          const Text(
            'إعدادات الاتصال',
            style: TextStyle(
              color: _ink,
              fontSize: 17,
              fontWeight: FontWeight.w900,
            ),
          ),
          const SizedBox(height: 12),
          TextField(
            key: const ValueKey('baseUrlField'),
            controller: _urlController,
            keyboardType: TextInputType.url,
            textDirection: TextDirection.ltr,
            decoration: const InputDecoration(
              labelText: 'عنوان السيرفر (INVITE_API_BASE_URL)',
              hintText: 'https://…workers.dev',
              border: OutlineInputBorder(),
            ),
          ),
          const SizedBox(height: 12),
          if (_keyFromDefine)
            const Row(
              children: [
                Icon(Icons.lock_outline_rounded, color: _muted, size: 20),
                SizedBox(width: 8),
                Expanded(
                  child: Text(
                    'مفتاح المالك جاي من إعدادات البناء '
                    '(--dart-define) ومش بيتحفظ على الجهاز.',
                    style: TextStyle(color: _muted, height: 1.6),
                  ),
                ),
              ],
            )
          else
            TextField(
              key: const ValueKey('ownerKeyField'),
              controller: _keyController,
              obscureText: !_keyVisible,
              textDirection: TextDirection.ltr,
              decoration: InputDecoration(
                labelText: 'مفتاح المالك',
                helperText:
                    'بيتحفظ مشفّر بمفتاح Android Keystore على الجهاز ده بس.',
                border: const OutlineInputBorder(),
                suffixIcon: IconButton(
                  onPressed: () => setState(() => _keyVisible = !_keyVisible),
                  icon: Icon(
                    _keyVisible
                        ? Icons.visibility_off_rounded
                        : Icons.visibility_rounded,
                  ),
                ),
              ),
            ),
          const SizedBox(height: 14),
          SizedBox(
            height: 52,
            child: FilledButton(
              key: const ValueKey('saveButton'),
              onPressed: _loading ? null : _saveSettings,
              style: FilledButton.styleFrom(
                backgroundColor: _blue,
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(16),
                ),
              ),
              child: const Text(
                'حفظ وجلب الكود',
                style: TextStyle(fontSize: 16, fontWeight: FontWeight.w900),
              ),
            ),
          ),
          if (!_keyFromDefine && _ownerKey.isNotEmpty)
            TextButton(
              onPressed: _clearKey,
              child: const Text('مسح مفتاح المالك من الجهاز'),
            ),
        ],
      ),
    );
  }

  static String _mmss(int seconds) {
    final m = (seconds ~/ 60).toString().padLeft(2, '0');
    final s = (seconds % 60).toString().padLeft(2, '0');
    return '$m:$s';
  }
}

class _GeneratorLogo extends StatelessWidget {
  const _GeneratorLogo();

  @override
  Widget build(BuildContext context) {
    return ClipRRect(
      borderRadius: BorderRadius.circular(14),
      child: Image.asset(
        'assets/invite_generator_logo.png',
        key: const ValueKey('inviteGeneratorLogo'),
        width: 46,
        height: 46,
        fit: BoxFit.cover,
      ),
    );
  }
}

class _CountdownRingPainter extends CustomPainter {
  const _CountdownRingPainter({required this.fraction, required this.color});

  final double fraction;
  final Color color;

  @override
  void paint(Canvas canvas, Size size) {
    const stroke = 12.0;
    final rect = Offset.zero & size;
    final track = Paint()
      ..color = const Color(0xFFE9F0FB)
      ..style = PaintingStyle.stroke
      ..strokeWidth = stroke;
    canvas.drawCircle(rect.center, (size.width - stroke) / 2, track);
    if (fraction <= 0) return;
    final arc = Paint()
      ..color = color
      ..style = PaintingStyle.stroke
      ..strokeWidth = stroke
      ..strokeCap = StrokeCap.round;
    canvas.drawArc(
      rect.deflate(stroke / 2),
      -math.pi / 2,
      2 * math.pi * fraction.clamp(0, 1),
      false,
      arc,
    );
  }

  @override
  bool shouldRepaint(_CountdownRingPainter old) =>
      old.fraction != fraction || old.color != color;
}

class _TrialBanner extends StatelessWidget {
  const _TrialBanner();

  @override
  Widget build(BuildContext context) {
    return Container(
      key: const ValueKey('trialBanner'),
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
      decoration: BoxDecoration(
        color: const Color(0xFFFFF7D6),
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: const Color(0xFFD4A017)),
      ),
      child: const Row(
        children: [
          Icon(Icons.science_outlined, color: Color(0xFF7A5A00)),
          SizedBox(width: 10),
          Expanded(
            child: Text(
              'نسخة تجربة: الأكواد الحية هتشتغل بعد نشر خدمة Cloudflare. '
              'حاليًا صفحة إدخال الكود في DeliveryFlow بتتحقق محليًا للمحاكاة فقط.',
              style: TextStyle(
                color: Color(0xFF4A3700),
                height: 1.6,
                fontWeight: FontWeight.w700,
              ),
            ),
          ),
        ],
      ),
    );
  }
}
