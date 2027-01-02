import 'dart:ui';

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

/// The font family Gemini's kit actually used for the splash text.
///
/// The kit (`DeliveryFlow_DF2_Flutter_Kit_1_ck3r.zip`,
/// `03_Flutter_Animated_Splash/lib/splash/deliveryflow_splash_screen.dart`)
/// specifies no `fontFamily` on the wordmark/tagline and bundles no
/// font file; its README runs the splash in a vanilla `MaterialApp`
/// with no theme font. So the original font is Flutter Material's
/// platform-default text family — the `bodyMedium` family the
/// `RichText`/`Text` inherit there: Roboto on Android (the target
/// platform), San Francisco on iOS/macOS, Segoe UI on Windows.
///
/// DeliveryFlow's app theme is Cairo, so leaving the family unset
/// here silently substitutes the app font for Gemini's. Pinning the
/// platform default on the splash text only restores the exact
/// original; the rest of the app keeps Cairo. No font is bundled or
/// substituted: on Android this resolves to the device's own system
/// Roboto, with the system Arabic fallback for the tagline, exactly
/// as in Gemini's vanilla app.
String get geminiSplashFontFamily => switch (defaultTargetPlatform) {
      TargetPlatform.android ||
      TargetPlatform.fuchsia ||
      TargetPlatform.linux =>
        'Roboto',
      TargetPlatform.iOS => 'CupertinoSystemText',
      TargetPlatform.macOS => '.AppleSystemUIFont',
      TargetPlatform.windows => 'Segoe UI',
    };

/// Fallbacks matching Flutter Material's platform defaults (the
/// Helsinki list on Linux, none elsewhere). Explicitly empty on
/// Android so no app-theme fallback can leak into the splash; the
/// operating system's own glyph fallback still applies.
List<String> get geminiSplashFontFamilyFallback =>
    defaultTargetPlatform == TargetPlatform.linux
        ? const <String>[
            'Ubuntu',
            'Adwaita Sans',
            'Cantarell',
            'DejaVu Sans',
            'Liberation Sans',
            'Arial',
          ]
        : const <String>[];

/// DeliveryFlow Animated Splash Screen
/// Exact frame-by-frame choreography:
/// 1. Obsidian blueprint grid background (#0B0D12)
/// 2. Laser-dot stroke tracing the rounded D outline
/// 3. Simultaneous tracing of the two slanted F bars inside D
/// 4. Bottom-to-top liquid fill wipe (White D + Electric Blue #3B82F6 F)
/// 5. Logo lift + "DeliveryFlow" wordmark & tagline reveal
/// 6. Giant zoom-through DF portal transition into the existing
/// DeliveryFlow login/app-lock flow.
///
/// Mohamed's integration rule: this Gemini animation is kept exactly
/// as supplied. The only adaptation is the handoff: instead of
/// pushing Gemini's Welcome back email/password page, [onCompleted]
/// lets the existing router/app-lock flow decide the destination.
class DeliveryFlowSplashScreen extends StatefulWidget {
  final VoidCallback onCompleted;
  final String tagline;
  final Duration duration;

  const DeliveryFlowSplashScreen({
    super.key,
    required this.onCompleted,
    this.tagline = 'إدارة السواقين والطلبات والمرتبات بذكاء',
    this.duration = const Duration(milliseconds: 4900),
  });

  @override
  State<DeliveryFlowSplashScreen> createState() =>
      _DeliveryFlowSplashScreenState();
}

class _DeliveryFlowSplashScreenState extends State<DeliveryFlowSplashScreen>
    with SingleTickerProviderStateMixin {
  late final AnimationController _ctrl;

  @override
  void initState() {
    super.initState();
    SystemChrome.setSystemUIOverlayStyle(SystemUiOverlayStyle.light);

    _ctrl = AnimationController(vsync: this, duration: widget.duration)
      ..forward();

    _ctrl.addStatusListener((status) {
      if (status == AnimationStatus.completed && mounted) {
        widget.onCompleted();
      }
    });
  }

  @override
  void dispose() {
    _ctrl.dispose();
    // Restore DeliveryFlow's edge-to-edge transparent system bars.
    // Gemini's file set the light overlay style and never restored it.
    SystemChrome.setSystemUIOverlayStyle(
      const SystemUiOverlayStyle(
        statusBarColor: Colors.transparent,
        systemNavigationBarColor: Colors.transparent,
      ),
    );
    super.dispose();
  }

  double _seg(double start, double end, [Curve curve = Curves.easeInOutCubic]) {
    final raw = ((_ctrl.value - start) / (end - start)).clamp(0.0, 1.0);
    return curve.transform(raw);
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: const Color(0xFF0B0D12),
      body: AnimatedBuilder(
        animation: _ctrl,
        builder: (context, _) {
          final drawD = _seg(0.03, 0.25);
          final drawF = _seg(0.25, 0.39);
          final fillD = _seg(0.39, 0.55);
          final fillF = _seg(0.42, 0.58);
          final lift = _seg(0.57, 0.69, Curves.easeOutCubic);
          final wordIn = _seg(0.59, 0.71, Curves.easeOutCubic);
          final tagIn = _seg(0.65, 0.75, Curves.easeOutCubic);
          final textOut = _seg(0.80, 0.86, Curves.easeIn);
          final zoom = _seg(0.83, 1.00, Curves.easeInExpo);

          final scale = (1.0 - 0.08 * lift) + (15.0 * zoom);
          final dy = (-24.0 * lift) * (1.0 - zoom);
          final splashFade = 1.0 - _seg(0.94, 1.00, Curves.easeOut);

          return Opacity(
            opacity: splashFade.clamp(0.0, 1.0),
            child: Stack(
              fit: StackFit.expand,
              children: [
                const CustomPaint(painter: _BlueprintGridPainter()),
                Center(
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Transform.translate(
                        offset: Offset(0, dy),
                        child: Transform.scale(
                          scale: scale,
                          child: SizedBox(
                            width: 132,
                            height: 132,
                            child: CustomPaint(
                              painter: DFLogoPainter(
                                drawD: drawD,
                                drawF: drawF,
                                fillD: fillD,
                                fillF: fillF,
                              ),
                            ),
                          ),
                        ),
                      ),
                      const SizedBox(height: 12),
                      Opacity(
                        opacity: (wordIn * (1.0 - textOut)).clamp(0.0, 1.0),
                        child: Transform.translate(
                          offset: Offset(0, 14 * (1.0 - wordIn)),
                          child: RichText(
                            textDirection: TextDirection.ltr,
                            text: TextSpan(
                              style: TextStyle(
                                // Gemini's original platform-default
                                // family (Roboto on Android), pinned
                                // so the app's Cairo theme cannot
                                // substitute into the splash.
                                fontFamily: geminiSplashFontFamily,
                                fontFamilyFallback:
                                    geminiSplashFontFamilyFallback,
                                fontSize: 28,
                                fontWeight: FontWeight.w800,
                                fontStyle: FontStyle.italic,
                                letterSpacing: -0.5,
                              ),
                              children: const [
                                TextSpan(
                                  text: 'Delivery',
                                  style: TextStyle(color: Colors.white),
                                ),
                                TextSpan(
                                  text: 'Flow',
                                  style: TextStyle(color: Color(0xFF3B82F6)),
                                ),
                              ],
                            ),
                          ),
                        ),
                      ),
                      const SizedBox(height: 8),
                      Opacity(
                        opacity: (tagIn * (1.0 - textOut)).clamp(0.0, 1.0),
                        child: Text(
                          widget.tagline,
                          style: TextStyle(
                            // Same pinned Gemini family as the
                            // wordmark; Arabic glyphs resolve via
                            // the system fallback, as in the kit.
                            fontFamily: geminiSplashFontFamily,
                            fontFamilyFallback: geminiSplashFontFamilyFallback,
                            color: const Color(0xFF94A3B8),
                            fontSize: 12,
                            fontWeight: FontWeight.w500,
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
              ],
            ),
          );
        },
      ),
    );
  }
}

/// Static reusable DF vector mark for Login/Auth headers & drawers.
class DFLogoMark extends StatelessWidget {
  final double size;
  const DFLogoMark({super.key, this.size = 28});

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      width: size,
      height: size,
      child: CustomPaint(
        painter: DFLogoPainter(drawD: 1, drawF: 1, fillD: 1, fillF: 1),
      ),
    );
  }
}

class _BlueprintGridPainter extends CustomPainter {
  const _BlueprintGridPainter();

  @override
  void paint(Canvas canvas, Size size) {
    final p = Paint()
      ..color = const Color(0x09FFFFFF)
      ..strokeWidth = 1.0;
    const step = 32.0;
    for (double x = 0; x < size.width; x += step) {
      canvas.drawLine(Offset(x, 0), Offset(x, size.height), p);
    }
    for (double y = 0; y < size.height; y += step) {
      canvas.drawLine(Offset(0, y), Offset(size.width, y), p);
    }
  }

  @override
  bool shouldRepaint(covariant CustomPainter oldDelegate) => false;
}

class DFLogoPainter extends CustomPainter {
  final double drawD;
  final double drawF;
  final double fillD;
  final double fillF;

  DFLogoPainter({
    required this.drawD,
    required this.drawF,
    required this.fillD,
    required this.fillF,
  });

  Path _dPath(double s) => Path()
    ..moveTo(32 * s, 32 * s)
    ..lineTo(104 * s, 32 * s)
    ..cubicTo(148 * s, 32 * s, 174 * s, 60 * s, 174 * s, 100 * s)
    ..cubicTo(174 * s, 140 * s, 148 * s, 168 * s, 104 * s, 168 * s)
    ..lineTo(32 * s, 168 * s)
    ..lineTo(32 * s, 136 * s)
    ..lineTo(102 * s, 136 * s)
    ..cubicTo(126 * s, 136 * s, 140 * s, 122 * s, 140 * s, 100 * s)
    ..cubicTo(140 * s, 78 * s, 126 * s, 64 * s, 102 * s, 64 * s)
    ..lineTo(32 * s, 64 * s)
    ..close();

  Path _fTopPath(double s) => Path()
    ..moveTo(56 * s, 76 * s)
    ..lineTo(122 * s, 76 * s)
    ..lineTo(109 * s, 98 * s)
    ..lineTo(43 * s, 98 * s)
    ..close();

  Path _fBotPath(double s) => Path()
    ..moveTo(40 * s, 108 * s)
    ..lineTo(98 * s, 108 * s)
    ..lineTo(85 * s, 130 * s)
    ..lineTo(27 * s, 130 * s)
    ..close();

  void _drawPartial(
      Canvas canvas, Path path, double t, Paint paint, bool withLaserDot) {
    if (t <= 0) return;
    for (final metric in path.computeMetrics()) {
      final len = metric.length * t;
      canvas.drawPath(metric.extractPath(0, len), paint);
      if (withLaserDot && t > 0.01 && t < 0.99) {
        final pos = metric.getTangentForOffset(len)?.position;
        if (pos != null) {
          canvas.drawCircle(
            pos,
            4.5,
            Paint()
              ..color = Colors.white
              ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 4.0),
          );
          canvas.drawCircle(pos, 2.5, Paint()..color = Colors.white);
        }
      }
    }
  }

  @override
  void paint(Canvas canvas, Size size) {
    final s = size.width / 200.0;
    final d = _dPath(s);
    final ft = _fTopPath(s);
    final fb = _fBotPath(s);

    // 1. Bottom-to-top White fill for D
    if (fillD > 0) {
      canvas.save();
      final topY = (175 - 150 * fillD) * s;
      canvas.clipRect(Rect.fromLTRB(0, topY, size.width, size.height));
      canvas.drawPath(d, Paint()..color = Colors.white);
      canvas.restore();
    }

    // 2. Bottom-to-top Electric Blue gradient fill for F
    if (fillF > 0) {
      canvas.save();
      final topY = (140 - 75 * fillF) * s;
      canvas.clipRect(Rect.fromLTRB(0, topY, size.width, size.height));
      final bluePaint = Paint()
        ..shader = const LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: [Color(0xFF60A5FA), Color(0xFF3B82F6), Color(0xFF2563EB)],
        ).createShader(Rect.fromLTWH(0, 0, size.width, size.height));
      canvas.drawPath(ft, bluePaint);
      canvas.drawPath(fb, bluePaint);
      canvas.restore();
    }

    // 3. Wireframe laser strokes (fade smoothly once solid fill completes)
    final wireAlpha = (1.0 - ((fillF - 0.55) / 0.45).clamp(0.0, 1.0));
    if (wireAlpha > 0.01) {
      final pD = Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = 1.9
        ..strokeCap = StrokeCap.round
        ..strokeJoin = StrokeJoin.round
        ..color = Colors.white.withOpacity(0.85 * wireAlpha);
      final pF = Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = 1.9
        ..strokeCap = StrokeCap.round
        ..strokeJoin = StrokeJoin.round
        ..color = const Color(0xFF60A5FA).withOpacity(wireAlpha);

      _drawPartial(canvas, d, drawD, pD, drawF == 0);
      _drawPartial(canvas, ft, drawF, pF, drawF > 0 && drawF < 1);
      _drawPartial(canvas, fb, drawF, pF, false);
    }
  }

  @override
  bool shouldRepaint(covariant DFLogoPainter old) =>
      old.drawD != drawD ||
      old.drawF != drawF ||
      old.fillD != fillD ||
      old.fillF != fillF;
}

/// Handoff fade matching Gemini's 520ms FadeTransition into the next
/// screen, without inserting Gemini's login page. The existing
/// DeliveryFlow destination is revealed from the splash background.
final geminiSplashFadeTrigger = ValueNotifier<int>(0);

class GeminiSplashFadeOverlay extends StatefulWidget {
  const GeminiSplashFadeOverlay({super.key});

  @override
  State<GeminiSplashFadeOverlay> createState() =>
      _GeminiSplashFadeOverlayState();
}

class _GeminiSplashFadeOverlayState extends State<GeminiSplashFadeOverlay>
    with SingleTickerProviderStateMixin {
  late final AnimationController _fade = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 520),
    value: 0,
  );

  void _onTrigger() {
    if (geminiSplashFadeTrigger.value == 0) return;
    _fade.value = 1;
    _fade.reverse();
  }

  @override
  void initState() {
    super.initState();
    geminiSplashFadeTrigger.addListener(_onTrigger);
  }

  @override
  void dispose() {
    geminiSplashFadeTrigger.removeListener(_onTrigger);
    _fade.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return IgnorePointer(
      child: AnimatedBuilder(
        animation: _fade,
        builder: (context, _) => Opacity(
          opacity: _fade.value.clamp(0.0, 1.0),
          child: const ColoredBox(color: Color(0xFF0B0D12)),
        ),
      ),
    );
  }
}
