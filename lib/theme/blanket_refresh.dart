import 'dart:async';
import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:flutter/material.dart';

/// Frost Clay 3D organic hand pull-to-refresh (drop-in replacement for
/// [BlanketRefresh] with identical API so existing call sites & logic
/// stay 100% unchanged).
///
/// Pulling down anywhere at the top of the screen reveals the 3D Frost Clay
/// blue hand descending from the top edge. Releasing past the threshold
/// triggers [onRefresh], then plays a single continuous 60fps sequence:
///   1. Smooth right -> left -> center search sweep with wrist sway & finger wiggle.
///   2. Hand lowers directly onto its raymarched shadow and clenches into a fist.
///   3. Radial cloth-pinch folds bloom around the fist contact point.
///   4. Fist tugs and pulls the page smoothly back to the top.
///
/// Uses Flutter's native GPU [ui.FragmentProgram] (`shaders/frost_clay_hand.frag`)
/// with an automatic pure-Canvas 3D-shaded fallback (for tests or devices without
/// the shader asset).
class BlanketRefresh extends StatefulWidget {
  final Future<void> Function() onRefresh;
  final Widget child;

  const BlanketRefresh({
    super.key,
    required this.onRefresh,
    required this.child,
  });

  /// Kept for backwards compatibility with any existing tests/references.
  static const phrases = <String>[
    'يسطا متشدش البطانية',
    'سيبني انام شوية',
    'واحدة واحدة عليا',
    'جايلك اهو',
    'شوفلك حاجة تاني تعملها غير الريفريش',
    'خلاص صحيت اهو',
  ];

  @override
  State<BlanketRefresh> createState() => _BlanketRefreshState();
}

enum _RefreshPhase { idle, pulling, refreshing, cancelling }

class _BlanketRefreshState extends State<BlanketRefresh>
    with SingleTickerProviderStateMixin {
  static const double _maxPull = 186.0;
  static const double _threshold = 78.0;
  static const double _stageHeight = 380.0;

  // Timeline segment durations (ms) — matches the approved preview 1:1
  static const int _searchMs = 860;
  static const int _grabMs = 310;
  static const int _holdMs = 190;
  static const int _pullUpMs = 540;
  static const int _totalRefreshMs =
      _searchMs + _grabMs + _holdMs + _pullUpMs;

  static Future<ui.FragmentProgram?>? _shaderFuture;
  ui.FragmentProgram? _program;

  late final AnimationController _controller;

  _RefreshPhase _phase = _RefreshPhase.idle;
  double _rawPull = 0.0;
  double _pageY = 0.0;
  double _gripY = 10.0;
  double _handZ = 0.14;
  double _curl = 0.0;
  double _pinch = 0.0;
  double _searchPxX = 0.0;
  double _wigglePhase = 0.0;

  // Start values captured when release begins
  double _animStartPageY = 0.0;
  double _animStartGripY = 10.0;

  static Future<ui.FragmentProgram?> _loadShader() {
    _shaderFuture ??= ui.FragmentProgram.fromAsset(
      'shaders/frost_clay_hand.frag',
    ).then<ui.FragmentProgram?>((p) => p).catchError((_) => null);
    return _shaderFuture!;
  }

  @override
  void initState() {
    super.initState();
    _controller = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: _totalRefreshMs),
    )..addListener(_onAnimTick);

    _loadShader().then((prog) {
      if (mounted && prog != null) {
        setState(() => _program = prog);
      }
    });
  }

  @override
  void dispose() {
    _controller.removeListener(_onAnimTick);
    _controller.dispose();
    super.dispose();
  }

  double _easeOutCubic(double x) {
    final t = x.clamp(0.0, 1.0);
    return 1.0 - math.pow(1.0 - t, 3).toDouble();
  }

  double _easeInOutCubic(double x) {
    final t = x.clamp(0.0, 1.0);
    return t < 0.5
        ? 4.0 * t * t * t
        : 1.0 - math.pow(-2.0 * t + 2.0, 3).toDouble() / 2.0;
  }

  void _onAnimTick() {
    if (!mounted) return;
    if (_phase == _RefreshPhase.cancelling) {
      final e = _easeOutCubic(_controller.value);
      setState(() {
        _pageY = _animStartPageY * (1.0 - e);
        _gripY = _animStartGripY + (10.0 - _animStartGripY) * e;
        _handZ = 0.14;
        _curl = 0.0;
        _pinch = 0.0;
        _searchPxX = 0.0;
        _wigglePhase = 0.0;
      });
      return;
    }

    if (_phase == _RefreshPhase.refreshing) {
      final elapsed = _controller.value * _totalRefreshMs;
      final peakPageY = math.max(_animStartPageY, 156.0);
      final hoverGripY = peakPageY + 14.0;
      final contactGripY = peakPageY + 78.0;

      double pageY = _pageY;
      double gripY = _gripY;
      double handZ = 0.14;
      double curl = 0.0;
      double pinch = 0.0;
      double searchPxX = 0.0;
      double wigglePhase = 0.0;

      if (elapsed < _searchMs) {
        // 1. Searching RIGHT -> LEFT -> CENTER while hovering over page
        final p = elapsed / _searchMs;
        final settle = _easeOutCubic(math.min(1.0, p * 2.6));
        pageY = _animStartPageY + (peakPageY - _animStartPageY) * settle;
        gripY = _animStartGripY + (hoverGripY - _animStartGripY) * settle;
        final env = math.sin(p * math.pi);
        searchPxX = math.sin(p * math.pi * 2.0) * 66.0 * (0.38 + 0.62 * env);
        final bobY = math.sin(p * math.pi * 2.0).abs() * 9.0;
        gripY += bobY;
        handZ = 0.14;
        curl = 0.08;
        pinch = 0.0;
        wigglePhase = p;
      } else if (elapsed < _searchMs + _grabMs) {
        // 2. Descends in Y & Z directly onto its shadow and clenches fist
        final p = _easeInOutCubic((elapsed - _searchMs) / _grabMs);
        pageY = peakPageY;
        gripY = hoverGripY + (contactGripY - hoverGripY) * p;
        handZ = 0.14 * (1.0 - p);
        curl = _easeInOutCubic(((p - 0.18) / 0.82).clamp(0.0, 1.0));
        pinch = _easeOutCubic(((p - 0.48) / 0.52).clamp(0.0, 1.0));
      } else if (elapsed < _searchMs + _grabMs + _holdMs) {
        // 3. Tactile upward pinch-tug
        final p = (elapsed - _searchMs - _grabMs) / _holdMs;
        final tug = math.sin(p * math.pi) * 12.0;
        pageY = peakPageY - tug;
        gripY = contactGripY - tug;
        handZ = 0.0;
        curl = 1.0;
        pinch = 1.0;
      } else {
        // 4. Clenched fist pulls page + cloth folds smoothly back up
        final p = _easeInOutCubic(
          (elapsed - _searchMs - _grabMs - _holdMs) / _pullUpMs,
        );
        final travel = peakPageY * p;
        pageY = peakPageY - travel;
        final retractExtra = math.pow(p, 2.2).toDouble() * 76.0;
        gripY = contactGripY - travel - retractExtra;
        handZ = 0.0;
        curl = 1.0;
        pinch = p < 0.72 ? 1.0 : (1.0 - (p - 0.72) / 0.28).clamp(0.0, 1.0);
      }

      setState(() {
        _pageY = pageY;
        _gripY = gripY;
        _handZ = handZ;
        _curl = curl;
        _pinch = pinch;
        _searchPxX = searchPxX;
        _wigglePhase = wigglePhase;
      });
    }
  }

  void _resetToIdle() {
    if (!mounted) return;
    setState(() {
      _phase = _RefreshPhase.idle;
      _rawPull = 0.0;
      _pageY = 0.0;
      _gripY = 10.0;
      _handZ = 0.14;
      _curl = 0.0;
      _pinch = 0.0;
      _searchPxX = 0.0;
      _wigglePhase = 0.0;
    });
  }

  void _updatePull(double rawDelta) {
    _rawPull = (_rawPull + rawDelta).clamp(0.0, 420.0);
    final easedPage = _maxPull * (1.0 - math.exp(-_rawPull / 210.0));
    final grip = 10.0 + (easedPage / _maxPull) * 165.0;
    setState(() {
      _phase = easedPage > 0.5 ? _RefreshPhase.pulling : _RefreshPhase.idle;
      _pageY = easedPage;
      _gripY = grip;
      _handZ = 0.14;
      _curl = 0.0;
      _pinch = 0.0;
      _searchPxX = 0.0;
      _wigglePhase = 0.0;
    });
  }

  void _releasePull() {
    if (_phase != _RefreshPhase.pulling) return;
    final shouldRefresh = _pageY >= _threshold;
    _animStartPageY = _pageY;
    _animStartGripY = _gripY;
    _rawPull = 0.0;

    final reduceMotion = MediaQuery.disableAnimationsOf(context);
    if (shouldRefresh) {
      widget.onRefresh();
    }
    if (reduceMotion) {
      _resetToIdle();
      return;
    }

    if (shouldRefresh) {
      setState(() => _phase = _RefreshPhase.refreshing);
      _controller.duration = const Duration(milliseconds: _totalRefreshMs);
      _controller.forward(from: 0.0).whenComplete(_resetToIdle);
    } else {
      setState(() => _phase = _RefreshPhase.cancelling);
      _controller.duration = const Duration(milliseconds: 320);
      _controller.forward(from: 0.0).whenComplete(_resetToIdle);
    }
  }

  bool _onScroll(ScrollNotification n) {
    if (_phase == _RefreshPhase.refreshing ||
        _phase == _RefreshPhase.cancelling) {
      return false;
    }
    if (n is OverscrollNotification && n.overscroll < 0) {
      _updatePull(-n.overscroll);
    } else if (n is ScrollUpdateNotification &&
        _phase == _RefreshPhase.pulling) {
      final delta = n.scrollDelta ?? 0.0;
      if (delta > 0 && _rawPull > 0) {
        _updatePull(-delta);
      } else if (delta < 0 && n.metrics.pixels <= 0) {
        _updatePull(-delta);
      }
    } else if (n is ScrollEndNotification &&
        _phase == _RefreshPhase.pulling) {
      _releasePull();
    }
    return false;
  }

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final topInset = MediaQuery.paddingOf(context).top;
    final visible = _gripY > 22.0;
    final pinchScaleX = 1.0 - _pinch * 0.042;
    final pinchScaleY = 1.0 + _pinch * 0.022;

    return NotificationListener<ScrollNotification>(
      onNotification: _onScroll,
      child: Stack(
        clipBehavior: Clip.none,
        children: [
          // 1. Page content — translates down on pull, pinches & lifts with fist!
          Transform(
            alignment: Alignment.topCenter,
            transform: Matrix4.identity()
              ..translate(0.0, _pageY)
              ..scale(pinchScaleX, pinchScaleY),
            child: widget.child,
          ),

          // 2. Radial cloth-pinch folds anchored pixel-for-pixel to fist contact
          if (visible && _pinch > 0.01)
            Positioned(
              top: 0,
              left: 0,
              right: 0,
              height: _stageHeight,
              child: IgnorePointer(
                child: CustomPaint(
                  painter: _ClothPinchPainter(
                    gripOffsetX: _searchPxX,
                    gripY: _gripY + topInset * 0.35,
                    pinch: _pinch,
                    isDark: isDark,
                  ),
                ),
              ),
            ),

          // 3. Organic 3D Frost Clay Hand + Real Raymarched Contact Shadow
          if (visible)
            Positioned(
              top: 0,
              left: 0,
              right: 0,
              height: _stageHeight,
              child: IgnorePointer(
                child: CustomPaint(
                  painter: _FrostClayHandPainter(
                    program: _program,
                    gripOffsetX: _searchPxX,
                    gripY: _gripY + topInset * 0.35,
                    handZ: _handZ,
                    curl: _curl,
                    sway: _searchPxX / 66.0,
                    wiggle: _wigglePhase,
                    isDark: isDark,
                    topAnchorY: math.max(12.0, topInset * 0.45),
                  ),
                ),
              ),
            ),

          // 4. Subtle Frost Clay status pill while dragging before release
          if (_phase == _RefreshPhase.pulling && _pageY > 24 && _pageY < 145)
            Positioned(
              top: topInset + 10,
              left: 0,
              right: 0,
              child: IgnorePointer(
                child: Center(
                  child: Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 12,
                      vertical: 5,
                    ),
                    decoration: BoxDecoration(
                      color: isDark
                          ? const Color(0xFF1F2736).withValues(alpha: 0.92)
                          : Colors.white.withValues(alpha: 0.94),
                      borderRadius: BorderRadius.circular(999),
                      border: Border.all(
                        color: isDark
                            ? Colors.white.withValues(alpha: 0.16)
                            : Colors.white,
                      ),
                      boxShadow: [
                        BoxShadow(
                          color: const Color(0xFF6780B2)
                              .withValues(alpha: isDark ? 0.35 : 0.24),
                          blurRadius: 12,
                          offset: const Offset(0, 4),
                        ),
                      ],
                    ),
                    child: Text(
                      _pageY >= _threshold
                          ? 'Release to refresh!'
                          : 'Pull down to refresh',
                      style: TextStyle(
                        fontSize: 11,
                        fontWeight: FontWeight.w700,
                        color: isDark
                            ? const Color(0xFF93C5FD)
                            : const Color(0xFF2563EB),
                      ),
                    ),
                  ),
                ),
              ),
            ),
        ],
      ),
    );
  }
}

/// Paints radial fabric-like cloth-pinch folds radiating from the exact
/// knuckle contact point as the fist grabs and pulls the page upward.
class _ClothPinchPainter extends CustomPainter {
  final double gripOffsetX;
  final double gripY;
  final double pinch;
  final bool isDark;

  const _ClothPinchPainter({
    required this.gripOffsetX,
    required this.gripY,
    required this.pinch,
    required this.isDark,
  });

  static const _folds = <({double ang, double len, double w, double curve})>[
    (ang: -2.92, len: 185, w: 17, curve: -16),
    (ang: -2.42, len: 195, w: 20, curve: 14),
    (ang: -1.95, len: 150, w: 14, curve: -10),
    (ang: -0.72, len: 195, w: 20, curve: -14),
    (ang: -0.22, len: 185, w: 17, curve: 16),
    (ang: 2.74, len: 175, w: 18, curve: 12),
    (ang: 2.20, len: 165, w: 15, curve: -11),
    (ang: 1.72, len: 145, w: 13, curve: 9),
    (ang: 0.40, len: 175, w: 18, curve: -12),
    (ang: 0.94, len: 165, w: 15, curve: 11),
  ];

  @override
  void paint(Canvas canvas, Size size) {
    final cx = size.width * 0.5 + gripOffsetX;
    final cy = gripY;
    final center = Offset(cx, cy);

    // Subtle pinched dimple directly beneath the fist
    final dimplePaint = Paint()
      ..shader = ui.Gradient.radial(
        center,
        56,
        [
          (isDark ? Colors.black : const Color(0xFF1D4ED8))
              .withValues(alpha: 0.22 * pinch),
          (isDark ? const Color(0xFF1E293B) : const Color(0xFF7490C6))
              .withValues(alpha: 0.12 * pinch),
          Colors.transparent,
        ],
        const [0.0, 0.55, 1.0],
      );
    canvas.drawCircle(center, 56, dimplePaint);

    for (final f in _folds) {
      final reach = f.len * (0.65 + 0.35 * pinch);
      final ex = cx + math.cos(f.ang) * reach;
      final ey = cy + math.sin(f.ang) * reach;
      final perp = f.ang + math.pi * 0.5;
      final mx = (cx + ex) * 0.5 + math.cos(perp) * f.curve;
      final my = (cy + ey) * 0.5 + math.sin(perp) * f.curve;

      final valleyPath = Path()
        ..moveTo(cx, cy)
        ..quadraticBezierTo(mx, my, ex, ey);

      final valleyColor =
          isDark ? const Color(0xFF020617) : const Color(0xFF6886C0);
      final valleyPaint = Paint()
        ..style = PaintingStyle.stroke
        ..strokeCap = StrokeCap.round
        ..strokeWidth = f.w * (0.65 + 0.35 * pinch)
        ..shader = ui.Gradient.linear(
          Offset(cx, cy),
          Offset(ex, ey),
          [
            valleyColor.withValues(alpha: 0.42 * pinch),
            valleyColor.withValues(alpha: 0.16 * pinch),
            Colors.transparent,
          ],
          const [0.0, 0.45, 1.0],
        );
      canvas.drawPath(valleyPath, valleyPaint);

      final ox = math.cos(perp) * 4.5;
      final oy = math.sin(perp) * 4.5;
      final ridgePath = Path()
        ..moveTo(cx + ox, cy + oy)
        ..quadraticBezierTo(mx + ox, my + oy, ex + ox, ey + oy);
      final ridgeColor = isDark ? const Color(0xFF93C5FD) : Colors.white;
      final ridgePaint = Paint()
        ..style = PaintingStyle.stroke
        ..strokeCap = StrokeCap.round
        ..strokeWidth = f.w * 0.42
        ..shader = ui.Gradient.linear(
          Offset(cx + ox, cy + oy),
          Offset(ex + ox, ey + oy),
          [
            ridgeColor.withValues(alpha: (isDark ? 0.28 : 0.94) * pinch),
            ridgeColor.withValues(alpha: (isDark ? 0.12 : 0.40) * pinch),
            Colors.transparent,
          ],
          const [0.0, 0.5, 1.0],
        );
      canvas.drawPath(ridgePath, ridgePaint);
    }
  }

  @override
  bool shouldRepaint(_ClothPinchPainter old) =>
      old.gripOffsetX != gripOffsetX ||
      old.gripY != gripY ||
      old.pinch != pinch ||
      old.isDark != isDark;
}

/// Renders the organic 3D Frost Clay sculpted hand via GPU [ui.FragmentProgram]
/// (`shaders/frost_clay_hand.frag`), with an automatic high-craft Canvas 3D
/// fallback if the shader has not loaded or is unavailable in tests.
class _FrostClayHandPainter extends CustomPainter {
  final ui.FragmentProgram? program;
  final double gripOffsetX;
  final double gripY;
  final double handZ;
  final double curl;
  final double sway;
  final double wiggle;
  final bool isDark;
  final double topAnchorY;

  const _FrostClayHandPainter({
    required this.program,
    required this.gripOffsetX,
    required this.gripY,
    required this.handZ,
    required this.curl,
    required this.sway,
    required this.wiggle,
    required this.isDark,
    required this.topAnchorY,
  });

  @override
  void paint(Canvas canvas, Size size) {
    if (size.width <= 0 || size.height <= 0) return;

    final prog = program;
    if (prog != null) {
      final aspect = size.width / size.height;
      final gripPxX = size.width * 0.5 + gripOffsetX;
      final worldX = ((2.0 * gripPxX / size.width) - 1.0) * aspect;
      final worldY = 1.0 - (2.0 * gripY / size.height);
      final islandY = 1.0 - (2.0 * topAnchorY / size.height);

      final shader = prog.fragmentShader();
      shader
        ..setFloat(0, size.width)
        ..setFloat(1, size.height)
        ..setFloat(2, worldX)
        ..setFloat(3, worldY)
        ..setFloat(4, handZ)
        ..setFloat(5, curl)
        ..setFloat(6, sway)
        ..setFloat(7, wiggle)
        ..setFloat(8, 1.0)
        ..setFloat(9, islandY)
        ..setFloat(10, isDark ? 1.0 : 0.0);

      canvas.drawRect(Offset.zero & size, Paint()..shader = shader);
      return;
    }

    // Pure-Canvas 3D-shaded fallback (for widget tests / non-shader targets)
    _paintFallbackHand(canvas, size);
  }

  void _paintFallbackHand(Canvas canvas, Size size) {
    final cx = size.width * 0.5 + gripOffsetX;
    final cy = gripY;
    final shadowShift = Offset(handZ * 42, handZ * 48);

    // Contact shadow locked to handZ
    final shPaint = Paint()
      ..color = const Color(0xFF1E3A8A).withValues(alpha: 0.22 + (1 - handZ / 0.14) * 0.16)
      ..maskFilter = MaskFilter.blur(BlurStyle.normal, 8 + handZ * 65);
    canvas.drawOval(
      Rect.fromCenter(center: Offset(cx, cy) + shadowShift, width: 64, height: 48),
      shPaint,
    );

    final clayPaint = Paint()
      ..shader = ui.Gradient.linear(
        Offset(cx - 32, cy - 80),
        Offset(cx + 32, cy + 20),
        const [Color(0xFF4F94FF), Color(0xFF2563EB), Color(0xFF14358A)],
        const [0.0, 0.5, 1.0],
      );

    // Curved forearm from top center to wrist
    final armPath = Path()
      ..moveTo(size.width * 0.5 - 26, topAnchorY - 12)
      ..quadraticBezierTo(size.width * 0.5 + gripOffsetX * 0.35 - 22, cy * 0.5, cx - 20, cy - 28)
      ..lineTo(cx + 20, cy - 28)
      ..quadraticBezierTo(size.width * 0.5 + gripOffsetX * 0.35 + 22, cy * 0.5, size.width * 0.5 + 26, topAnchorY - 12)
      ..close();
    canvas.drawPath(armPath, clayPaint);

    // Plump palm + curled/open fingers
    canvas.save();
    canvas.translate(cx, cy - 12);
    canvas.rotate(sway * 0.22);
    canvas.drawRRect(
      RRect.fromRectAndRadius(
        Rect.fromCenter(center: Offset.zero, width: 56, height: 48),
        const Radius.circular(24),
      ),
      clayPaint,
    );
    final fingerLen = 24.0 * (1.0 - curl * 0.65);
    for (var i = 0; i < 4; i++) {
      final fx = -18.0 + i * 12.0;
      canvas.drawRRect(
        RRect.fromRectAndRadius(
          Rect.fromLTWH(fx - 5.5, 8, 11, fingerLen + 8),
          const Radius.circular(6),
        ),
        clayPaint,
      );
    }
    canvas.restore();
  }

  @override
  bool shouldRepaint(_FrostClayHandPainter old) =>
      old.program != program ||
      old.gripOffsetX != gripOffsetX ||
      old.gripY != gripY ||
      old.handZ != handZ ||
      old.curl != curl ||
      old.sway != sway ||
      old.wiggle != wiggle ||
      old.isDark != isDark ||
      old.topAnchorY != topAnchorY;
}
