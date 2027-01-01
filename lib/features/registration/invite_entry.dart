import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:url_launcher/url_launcher.dart';

import '../../theme/design_system.dart';

import 'invite_api.dart';

/// Verifies one complete 6-digit code. Implemented by the registration
/// screen: the Worker redeem call when a trial endpoint is configured,
/// otherwise the existing local gate check.
typedef InviteVerifier = Future<InviteRedeemResult> Function(String code);

enum _Phase { entering, verifying, success }

/// DeliveryFlow invite entry — Design C («جريء بالهوية»): full brand
/// gradient, white bottom sheet, gold confirm button, 6 digit boxes
/// (filled = brand gradient, active = gold ring), paste distributes
/// across the boxes.
///
/// States: entering / loading / success / wrong (shake + clear +
/// attempts left) / expired / used / lockout (countdown, input
/// disabled) / unavailable (network — code not judged).
typedef InviteSupportLauncher = Future<bool> Function(Uri uri);

class InviteEntry extends StatefulWidget {
  const InviteEntry({
    super.key,
    required this.verify,
    required this.onVerified,
    this.supportLauncher,
  });

  final InviteVerifier verify;

  /// Injectable for tests; defaults to opening WhatsApp externally.
  final InviteSupportLauncher? supportLauncher;

  static final Uri supportWhatsAppUri = Uri.parse(
    'https://wa.me/201557887719?text=${Uri.encodeComponent('أهلًا، محتاج كود دعوة لتفعيل حسابي في DeliveryFlow.')}',
  );

  /// Called once, after the success state has been shown briefly.
  final VoidCallback onVerified;

  static const int digitCount = 6;

  @override
  State<InviteEntry> createState() => _InviteEntryState();
}

class _InviteEntryState extends State<InviteEntry>
    with SingleTickerProviderStateMixin {
  // Design C palette (Frost Clay identity).
  static const _sky = Color(0xFF4F94FF);
  static const _blue = Color(0xFF2563EB);
  static const _deep = Color(0xFF1D4ED8);
  static const _gold = Color(0xFFD4A017);
  static const _goldLight = Color(0xFFF2C94C);
  static const _ink = Color(0xFF0F172A);
  static const _muted = Color(0xFF64748B);
  static const _boxBg = Color(0xFFE9F0FB);
  static const _boxBorder = Color(0xFFD3E2F7);
  static const _ok = Color(0xFF1E9E4A);
  static const _err = Color(0xFFE0332B);
  static const _warn = Color(0xFFB57E00);
  static const _used = Color(0xFF7C4DBE);

  final _controllers = List.generate(
    InviteEntry.digitCount,
    (_) => TextEditingController(),
  );
  final _focusNodes = List.generate(InviteEntry.digitCount, (_) => FocusNode());
  late final AnimationController _shake = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 340),
  );

  _Phase _phase = _Phase.entering;
  InviteRedeemResult? _result; // last non-success result (banner)
  Timer? _lockoutTimer;
  int _lockoutSecondsLeft = 0;
  bool _updating = false;
  bool _verifiedFired = false;

  String get _digits => _controllers.map((c) => c.text).join();
  bool get _complete => _digits.length == InviteEntry.digitCount;
  bool get _locked => _lockoutSecondsLeft > 0;
  bool get _busy => _phase != _Phase.entering;
  bool get _inputEnabled => !_busy && !_locked;

  @override
  void initState() {
    super.initState();
    for (var i = 0; i < _focusNodes.length; i++) {
      final index = i;
      _focusNodes[i].addListener(() {
        if (mounted) setState(() {});
      });
      _focusNodes[i].onKeyEvent = (node, event) {
        if (event is KeyDownEvent &&
            event.logicalKey == LogicalKeyboardKey.backspace &&
            _controllers[index].text.isEmpty &&
            index > 0 &&
            _inputEnabled) {
          _controllers[index - 1].clear();
          _focusBox(index - 1);
          setState(() {});
          return KeyEventResult.handled;
        }
        return KeyEventResult.ignored;
      };
    }
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted && _inputEnabled) _focusBox(0);
    });
  }

  @override
  void dispose() {
    _lockoutTimer?.cancel();
    _shake.dispose();
    for (final c in _controllers) {
      c.dispose();
    }
    for (final f in _focusNodes) {
      f.dispose();
    }
    super.dispose();
  }

  void _focusBox(int index) {
    if (index < 0 || index >= _focusNodes.length) return;
    _focusNodes[index].requestFocus();
    SystemChannels.textInput.invokeMethod('TextInput.show').catchError((_) {});
  }

  void _setDigits(String digits, {int from = 0}) {
    final clean = digits.replaceAll(RegExp(r'[^0-9]'), '');
    _updating = true;
    for (var i = from; i < InviteEntry.digitCount; i++) {
      final pos = i - from;
      _controllers[i].text = pos < clean.length ? clean[pos] : '';
    }
    _updating = false;
    setState(() {});
    final next = math.min(from + clean.length, InviteEntry.digitCount - 1);
    if (_inputEnabled) _focusBox(next);
  }

  void _clear() {
    if (!_inputEnabled) return;
    _setDigits('');
    _focusBox(0);
  }

  void _onBoxChanged(int index, String value) {
    if (_updating || !_inputEnabled) return;
    final clean = value.replaceAll(RegExp(r'[^0-9]'), '');
    if (clean.length > 1) {
      // Paste (or autofill) into one box: distribute from here.
      _setDigits(clean, from: index);
      return;
    }
    _updating = true;
    _controllers[index].text = clean;
    _updating = false;
    setState(() {});
    if (clean.isEmpty) return;
    if (index + 1 < InviteEntry.digitCount) _focusBox(index + 1);
  }

  Future<void> _paste() async {
    if (!_inputEnabled) return;
    final data = await Clipboard.getData(Clipboard.kTextPlain);
    if (!mounted) return;
    final clean = (data?.text ?? '').replaceAll(RegExp(r'[^0-9]'), '');
    if (clean.isEmpty) {
      _showInfo(
        'مفيش كود في الحافظة',
        'انسخ الكود اللي وصلك من المشرف الأول، وبعدين اضغط «لصق الكود».',
      );
      return;
    }
    _setDigits(clean);
  }

  void _showInfo(
    String title,
    String message, {
    bool showSupportButton = false,
  }) {
    showDialog<void>(
      context: context,
      barrierColor: GlassTokens.dialogBarrier,
      builder: (ctx) => Directionality(
        textDirection: TextDirection.rtl,
        child: GlassAlertDialog(
          title: Text(title),
          content: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Text(message),
              if (showSupportButton) ...[
                const SizedBox(height: 18),
                FilledButton.icon(
                  key: const ValueKey('inviteSupportWhatsAppButton'),
                  onPressed: () => _openSupportWhatsApp(ctx),
                  icon: const Icon(Icons.chat_rounded),
                  label: const Text('تواصل مع الدعم على واتساب'),
                  style: FilledButton.styleFrom(
                    backgroundColor: const Color(0xFF128C4B),
                    foregroundColor: Colors.white,
                    minimumSize: const Size.fromHeight(52),
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(16),
                    ),
                    textStyle: const TextStyle(
                      fontSize: 16,
                      fontWeight: FontWeight.w900,
                      fontFamily: 'Cairo',
                    ),
                  ),
                ),
              ],
            ],
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.of(ctx).pop(),
              child: const Text('تمام'),
            ),
          ],
        ),
      ),
    );
  }

  Future<void> _openSupportWhatsApp(BuildContext dialogContext) async {
    var opened = false;
    try {
      opened = await (widget.supportLauncher?.call(
            InviteEntry.supportWhatsAppUri,
          ) ??
          launchUrl(
            InviteEntry.supportWhatsAppUri,
            mode: LaunchMode.externalApplication,
          ));
    } catch (_) {
      opened = false;
    }
    if (opened || !mounted) return;
    await Clipboard.setData(
      ClipboardData(text: InviteEntry.supportWhatsAppUri.toString()),
    );
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(
      const SnackBar(
        content: Text(
          'مقدرناش نفتح واتساب، فنسخنا رابط الدعم. الصقه في المتصفح أو كلّم الدعم على 01557887719.',
          textDirection: TextDirection.rtl,
        ),
      ),
    );
  }

  void _requestNewCode() {
    _showInfo(
      'طلب كود جديد',
      'الكود بيطلع من المشرف أو إدارة الفريق، وصلاحيته 5 دقائق من '
          'إصداره. اطلب كود دعوة جديد من الدعم، وادخله على طول '
          'قبل ما تنتهي صلاحيته.',
      showSupportButton: true,
    );
  }

  void _showNoCodeHelp() {
    _showInfo(
      'معنديش كود — أعمل إيه؟',
      'الكود بييجي من المشرف أو إدارة الفريق. دوس زرار الدعم '
          'واطلب كود دعوة، وادخله قبل ما تعدي 5 دقائق على إصداره.',
      showSupportButton: true,
    );
  }

  void _startLockout(int seconds) {
    _lockoutTimer?.cancel();
    setState(() => _lockoutSecondsLeft = seconds);
    _lockoutTimer = Timer.periodic(const Duration(seconds: 1), (timer) {
      if (!mounted) {
        timer.cancel();
        return;
      }
      setState(() {
        _lockoutSecondsLeft = math.max(0, _lockoutSecondsLeft - 1);
        if (_lockoutSecondsLeft == 0) {
          _result = null;
          timer.cancel();
        }
      });
      if (_lockoutSecondsLeft == 0 && mounted) _focusBox(0);
    });
  }

  Future<void> _submit() async {
    if (!_complete || !_inputEnabled) return;
    FocusScope.of(context).unfocus();
    setState(() {
      _phase = _Phase.verifying;
      _result = null;
    });
    InviteRedeemResult result;
    try {
      result = await widget.verify(_digits);
    } catch (_) {
      result = const InviteRedeemResult(InviteRedeemStatus.unavailable);
    }
    if (!mounted) return;

    if (result.isSuccess) {
      setState(() => _phase = _Phase.success);
      await Future<void>.delayed(const Duration(milliseconds: 800));
      if (!mounted || _verifiedFired) return;
      _verifiedFired = true;
      widget.onVerified();
      return;
    }

    setState(() {
      _phase = _Phase.entering;
      _result = result;
    });
    switch (result.status) {
      case InviteRedeemStatus.wrong:
        _shake.forward(from: 0);
        _setDigits('');
        _focusBox(0);
        break;
      case InviteRedeemStatus.expired:
      case InviteRedeemStatus.used:
        _setDigits('');
        break;
      case InviteRedeemStatus.lockout:
        _setDigits('');
        _startLockout(result.retryAfterSeconds ?? 600);
        break;
      case InviteRedeemStatus.unavailable:
        // Keep the digits: the code was not judged, retry as-is.
        break;
      case InviteRedeemStatus.success:
        break;
    }
  }

  // ---------------------------------------------------------------- UI

  @override
  Widget build(BuildContext context) {
    return Directionality(
      textDirection: TextDirection.rtl,
      child: Container(
        decoration: const BoxDecoration(
          gradient: LinearGradient(
            begin: Alignment.topCenter,
            end: Alignment.bottomCenter,
            colors: [_sky, _blue, _deep],
            stops: [0, 0.48, 1],
          ),
        ),
        child: Stack(
          children: [
            Positioned(
              top: 54,
              left: -54,
              child: Opacity(
                opacity: 0.13,
                child: ClipRRect(
                  borderRadius: BorderRadius.circular(48),
                  child: Image.asset(
                    'assets/branding/deliveryflow_logo.png',
                    width: 230,
                    height: 230,
                    fit: BoxFit.cover,
                  ),
                ),
              ),
            ),
            SafeArea(
              child: LayoutBuilder(
                builder: (context, constraints) {
                  return SingleChildScrollView(
                    child: ConstrainedBox(
                      constraints: BoxConstraints(
                        minHeight: constraints.maxHeight,
                      ),
                      child: IntrinsicHeight(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.stretch,
                          children: [
                            Padding(
                              padding: const EdgeInsets.fromLTRB(22, 18, 22, 0),
                              child: _header(),
                            ),
                            const Spacer(),
                            _sheet(),
                          ],
                        ),
                      ),
                    ),
                  );
                },
              ),
            ),
            if (_phase == _Phase.verifying) _overlayLoading(),
            if (_phase == _Phase.success) _overlaySuccess(),
          ],
        ),
      ),
    );
  }

  Widget _header() {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          children: [
            ClipRRect(
              borderRadius: BorderRadius.circular(14),
              child: Image.asset(
                'assets/branding/deliveryflow_logo.png',
                key: const ValueKey('inviteNewLogo'),
                width: 46,
                height: 46,
                fit: BoxFit.cover,
              ),
            ),
            const SizedBox(width: 10),
            const Column(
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
                  'بوابة الدعوة',
                  style: TextStyle(
                    color: Color(0xB8FFFFFF),
                    fontSize: 11.5,
                    fontWeight: FontWeight.w700,
                  ),
                ),
              ],
            ),
          ],
        ),
        const SizedBox(height: 44),
        const Text(
          'أهلًا بيك في\nDeliveryFlow',
          style: TextStyle(
            color: Colors.white,
            fontSize: 36,
            height: 1.3,
            fontWeight: FontWeight.w900,
          ),
        ),
        const SizedBox(height: 9),
        const Text(
          'خطوة واحدة وتدخل: أدخل كود الدعوة اللي وصلك من المشرف.',
          style: TextStyle(
            color: Color(0xEBFFFFFF),
            fontSize: 15.5,
            height: 1.75,
          ),
        ),
        const SizedBox(height: 28),
      ],
    );
  }

  Widget _sheet() {
    return Container(
      decoration: const BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.vertical(top: Radius.circular(34)),
        boxShadow: [
          BoxShadow(
            color: Color(0x590F2A63),
            blurRadius: 44,
            offset: Offset(0, -18),
          ),
        ],
      ),
      padding: const EdgeInsets.fromLTRB(18, 22, 18, 20),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              Container(
                width: 58,
                height: 58,
                decoration: BoxDecoration(
                  color: _boxBg,
                  shape: BoxShape.circle,
                  border: Border.all(color: const Color(0xFFC9DDF8), width: 2),
                ),
                child: const Icon(
                  Icons.shield_outlined,
                  color: _blue,
                  size: 30,
                ),
              ),
              const SizedBox(width: 13),
              const Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      'كود الدعوة',
                      style: TextStyle(
                        color: _ink,
                        fontSize: 20,
                        fontWeight: FontWeight.w900,
                      ),
                    ),
                    Text(
                      '6 أرقام — اكتبها أو الصقها مرة واحدة',
                      style: TextStyle(color: _muted, fontSize: 13),
                    ),
                  ],
                ),
              ),
            ],
          ),
          const SizedBox(height: 16),
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 9),
            decoration: BoxDecoration(
              color: const Color(0xFFFFF6DE),
              borderRadius: BorderRadius.circular(999),
              border: Border.all(color: const Color(0xFFF2D98C)),
            ),
            child: const Row(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                Icon(
                  Icons.schedule_rounded,
                  color: Color(0xFF8A6400),
                  size: 19,
                ),
                SizedBox(width: 8),
                Flexible(
                  child: Text(
                    'الكود صالح لمدة 5 دقائق من إصداره',
                    textAlign: TextAlign.center,
                    style: TextStyle(
                      color: Color(0xFF8A6400),
                      fontSize: 14,
                      fontWeight: FontWeight.w800,
                    ),
                  ),
                ),
              ],
            ),
          ),
          if (_result != null) ...[
            const SizedBox(height: 14),
            _banner(_result!),
          ],
          const SizedBox(height: 17),
          _boxes(),
          const SizedBox(height: 13),
          const Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Icon(Icons.content_paste_rounded, color: _muted, size: 19),
              SizedBox(width: 8),
              Expanded(
                child: Text(
                  'تقدر تلصق الكود كله مرة واحدة، وهيتوزع على الخانات '
                  'تلقائيًا. الخانات بتتنقل لوحدها وانت بتكتب.',
                  style: TextStyle(color: _muted, fontSize: 13.5, height: 1.7),
                ),
              ),
            ],
          ),
          const SizedBox(height: 16),
          _primaryButton(),
          const SizedBox(height: 10),
          Row(
            children: [
              Expanded(
                child: _ghostButton(
                  icon: Icons.content_paste_rounded,
                  label: 'لصق الكود',
                  onPressed: _inputEnabled ? _paste : null,
                ),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: _ghostButton(
                  label: 'مسح الكود',
                  onPressed: _inputEnabled ? _clear : null,
                ),
              ),
            ],
          ),
          TextButton(
            onPressed: _busy ? null : _requestNewCode,
            child: const Text('طلب كود جديد'),
          ),
          TextButton(
            onPressed: _busy ? null : _showNoCodeHelp,
            child: const Text('معنديش كود — أعمل إيه؟'),
          ),
          const SizedBox(height: 4),
          const Text(
            'الكود خاص بيك، متشاركوش مع أي حد.\nDeliveryFlow — Frost Clay',
            textAlign: TextAlign.center,
            style: TextStyle(color: _muted, fontSize: 12.5, height: 1.7),
          ),
        ],
      ),
    );
  }

  Widget _boxes() {
    return AnimatedBuilder(
      animation: _shake,
      builder: (context, child) {
        final dx =
            math.sin(_shake.value * math.pi * 4) * 7 * (1 - _shake.value);
        return Transform.translate(offset: Offset(dx, 0), child: child);
      },
      child: Directionality(
        textDirection: TextDirection.ltr,
        child: Row(
          key: const ValueKey('inviteBoxesRow'),
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            for (var i = 0; i < InviteEntry.digitCount; i++) ...[
              if (i > 0) const SizedBox(width: 7),
              _box(i),
            ],
          ],
        ),
      ),
    );
  }

  Widget _box(int index) {
    final filled = _controllers[index].text.isNotEmpty;
    final focused = _focusNodes[index].hasFocus;
    final status = _result?.status;
    final errored = status == InviteRedeemStatus.wrong ||
        status == InviteRedeemStatus.lockout;
    return AnimatedContainer(
      duration: const Duration(milliseconds: 140),
      width: 48,
      height: 66,
      transform: Matrix4.translationValues(0, focused ? -3 : 0, 0),
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(15),
        gradient: filled && !errored
            ? const LinearGradient(
                begin: Alignment.topCenter,
                end: Alignment.bottomCenter,
                colors: [_sky, _deep],
              )
            : null,
        color: filled && !errored
            ? null
            : errored
                ? const Color(0x1FFF453A)
                : _boxBg,
        border: Border.all(
          color: errored
              ? _err
              : focused
                  ? _gold
                  : filled
                      ? Colors.transparent
                      : _boxBorder,
          width: 2,
        ),
        boxShadow: focused && !errored
            ? const [
                BoxShadow(
                  color: Color(0x38D4A017),
                  blurRadius: 0,
                  spreadRadius: 4,
                ),
              ]
            : const [
                BoxShadow(
                  color: Color(0x241D4ED8),
                  blurRadius: 10,
                  offset: Offset(0, 3),
                ),
              ],
      ),
      child: Center(
        child: TextField(
          key: ValueKey('inviteBox-$index'),
          controller: _controllers[index],
          focusNode: _focusNodes[index],
          enabled: _inputEnabled,
          keyboardType: TextInputType.number,
          textAlign: TextAlign.center,
          textAlignVertical: TextAlignVertical.center,
          autofillHints: index == 0 ? const [AutofillHints.oneTimeCode] : null,
          style: TextStyle(
            fontSize: 27,
            height: 1.0,
            fontWeight: FontWeight.w900,
            color: filled && !errored ? Colors.white : _deep,
          ),
          showCursor: false,
          inputFormatters: [FilteringTextInputFormatter.digitsOnly],
          decoration: const InputDecoration(
            filled: false,
            isCollapsed: true,
            border: InputBorder.none,
            enabledBorder: InputBorder.none,
            focusedBorder: InputBorder.none,
            disabledBorder: InputBorder.none,
            errorBorder: InputBorder.none,
            focusedErrorBorder: InputBorder.none,
            contentPadding: EdgeInsets.zero,
          ),
          onTap: () {
            // Sequential fill: tapping ahead jumps to the first empty box.
            final firstEmpty = _controllers.indexWhere((c) => c.text.isEmpty);
            if (firstEmpty != -1 && index > firstEmpty) {
              _focusBox(firstEmpty);
            }
          },
          onChanged: (value) => _onBoxChanged(index, value),
        ),
      ),
    );
  }

  Widget _primaryButton() {
    final enabled = _complete && _inputEnabled;
    return SizedBox(
      height: 56,
      child: DecoratedBox(
        decoration: BoxDecoration(
          borderRadius: BorderRadius.circular(16),
          gradient: const LinearGradient(
            begin: Alignment.topCenter,
            end: Alignment.bottomCenter,
            colors: [_goldLight, _gold],
          ),
          boxShadow: enabled
              ? const [
                  BoxShadow(
                    color: Color(0x66D4A017),
                    blurRadius: 28,
                    offset: Offset(0, 14),
                  ),
                ]
              : null,
        ),
        child: Material(
          color: Colors.transparent,
          child: InkWell(
            key: const ValueKey('inviteVerifyButton'),
            borderRadius: BorderRadius.circular(16),
            onTap: enabled ? _submit : null,
            child: Opacity(
              opacity: enabled || _busy ? 1 : 0.45,
              child: Center(
                child: _phase == _Phase.verifying
                    ? const Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          SizedBox(
                            width: 20,
                            height: 20,
                            child: CircularProgressIndicator(
                              strokeWidth: 2.6,
                              color: Color(0xFF2A1E00),
                            ),
                          ),
                          SizedBox(width: 9),
                          Text(
                            'جارٍ التحقق…',
                            style: TextStyle(
                              color: Color(0xFF2A1E00),
                              fontSize: 17,
                              fontWeight: FontWeight.w900,
                            ),
                          ),
                        ],
                      )
                    : Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          const Icon(
                            Icons.check_rounded,
                            color: Color(0xFF2A1E00),
                            size: 20,
                          ),
                          const SizedBox(width: 9),
                          Text(
                            _locked
                                ? 'العودة بعد ${_mmss(_lockoutSecondsLeft)}'
                                : 'تأكيد الكود',
                            style: const TextStyle(
                              color: Color(0xFF2A1E00),
                              fontSize: 17,
                              fontWeight: FontWeight.w900,
                            ),
                          ),
                        ],
                      ),
              ),
            ),
          ),
        ),
      ),
    );
  }

  Widget _ghostButton({
    IconData? icon,
    required String label,
    required VoidCallback? onPressed,
  }) {
    return SizedBox(
      height: 52,
      child: OutlinedButton.icon(
        onPressed: onPressed,
        icon: icon == null ? const SizedBox.shrink() : Icon(icon, size: 19),
        label: Text(
          label,
          style: const TextStyle(fontSize: 15, fontWeight: FontWeight.w800),
        ),
        style: OutlinedButton.styleFrom(
          foregroundColor: _deep,
          side: const BorderSide(color: Color(0xFFBFD4F2), width: 1.5),
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(16),
          ),
        ),
      ),
    );
  }

  Widget _banner(InviteRedeemResult result) {
    final (color, icon, title, message) = switch (result.status) {
      InviteRedeemStatus.wrong => (
          _err,
          Icons.close_rounded,
          'الكود غير صحيح',
          result.attemptsLeft != null
              ? 'راجع الأرقام وحاول تاني. المحاولات المتبقية: '
                  '${result.attemptsLeft}.'
              : 'راجع الأرقام وحاول تاني.',
        ),
      InviteRedeemStatus.expired => (
          _warn,
          Icons.schedule_rounded,
          'انتهت صلاحية الكود',
          'عدّت 5 دقائق على إصدار الكود، فمبقاش ينفع. '
              'اطلب كود جديد وادخله على طول.',
        ),
      InviteRedeemStatus.used => (
          _used,
          Icons.replay_rounded,
          'الكود اتستخدم قبل كده',
          'الكود ده اتفعّل بيه حساب قبل كده ومينفعش يتعاد استخدامه. '
              'اطلب كود جديد من المشرف.',
        ),
      InviteRedeemStatus.lockout => (
          _err,
          Icons.lock_outline_rounded,
          'محاولات كتير غلط',
          'اتقفل الإدخال مؤقتًا لحماية الحساب. استنى '
              '${_mmss(_lockoutSecondsLeft)} وحاول تاني، أو كلّم المشرف.',
        ),
      InviteRedeemStatus.unavailable => (
          _warn,
          Icons.wifi_off_rounded,
          'مقدرناش نتحقق دلوقتي',
          'في مشكلة في الاتصال، والكود لسه متقيّمش. '
              'اتأكد من النت وحاول تاني بنفس الكود.',
        ),
      InviteRedeemStatus.success => (
          _ok,
          Icons.check_rounded,
          'تم قبول الكود',
          'أهلًا بيك في DeliveryFlow.',
        ),
    };
    return Container(
      key: const ValueKey('inviteStatusBanner'),
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
      decoration: BoxDecoration(
        color: color.withValues(alpha: 0.1),
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: color.withValues(alpha: 0.55), width: 1.5),
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Icon(icon, color: color, size: 24),
          const SizedBox(width: 10),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  title,
                  style: TextStyle(
                    color: color,
                    fontSize: 16,
                    fontWeight: FontWeight.w900,
                  ),
                ),
                const SizedBox(height: 2),
                Text(
                  message,
                  style: const TextStyle(
                    color: _ink,
                    fontSize: 13.5,
                    height: 1.65,
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _overlay({required Widget child}) {
    return Positioned.fill(
      child: Container(
        color: const Color(0xE60F2A63),
        alignment: Alignment.center,
        padding: const EdgeInsets.all(26),
        child: child,
      ),
    );
  }

  Widget _overlayLoading() {
    return _overlay(
      child: const Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          SizedBox(
            width: 76,
            height: 76,
            child: CircularProgressIndicator(
              strokeWidth: 7,
              color: _sky,
              backgroundColor: Color(0x4D7FA0DC),
            ),
          ),
          SizedBox(height: 18),
          Text(
            'جارٍ التحقق من الكود…',
            style: TextStyle(
              color: Colors.white,
              fontSize: 25,
              fontWeight: FontWeight.w900,
            ),
          ),
          SizedBox(height: 8),
          Text(
            'استنى ثانية، بنراجع الكود. متقفش الصفحة.',
            style: TextStyle(color: Color(0xD9FFFFFF), fontSize: 15),
          ),
        ],
      ),
    );
  }

  Widget _overlaySuccess() {
    return _overlay(
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Container(
            width: 92,
            height: 92,
            decoration: BoxDecoration(
              shape: BoxShape.circle,
              color: const Color(0x2134C759),
              border: Border.all(color: const Color(0xFF34C759), width: 2.5),
            ),
            child: const Icon(
              Icons.check_rounded,
              color: Color(0xFF34C759),
              size: 46,
            ),
          ),
          const SizedBox(height: 16),
          const Text(
            'تم قبول الكود',
            style: TextStyle(
              color: Colors.white,
              fontSize: 25,
              fontWeight: FontWeight.w900,
            ),
          ),
          const SizedBox(height: 8),
          const Text(
            'أهلًا بيك في DeliveryFlow. جارٍ تجهيز حسابك.',
            style: TextStyle(color: Color(0xD9FFFFFF), fontSize: 15),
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
