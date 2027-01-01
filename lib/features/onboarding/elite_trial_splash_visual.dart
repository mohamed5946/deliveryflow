import 'package:flutter/material.dart';

/// Elite-trial splash VISUAL, adapted from the Gemini DF2 kit
/// (`03_Flutter_Animated_Splash`). Visual only, by design:
///
/// - No navigation: the existing [SplashScreen] keeps owning the
///   destination, the app-lock gate and the timing; this widget only
///   paints [progress] (0..1).
/// - No `SystemChrome` side effect (the kit set the overlay style in
///   `initState` and never restored it).
/// - No 4.9s choreography and no 15x zoom-through portal: the whole
///   sequence is compressed into the trial splash budget (<= 2.2s)
///   and ends on the settled mark + wordmark.
/// - Repaint cost is contained: the blueprint grid is a const
///   [RepaintBoundary] painted once, and only the 132px logo
///   [CustomPaint] repaints per tick.
class EliteTrialSplashVisual extends StatelessWidget {
  const EliteTrialSplashVisual({
    super.key,
    required this.progress,
    required this.tagline,
  });

  /// Animation progress, 0..1, driven by the splash controller.
  final double progress;
  final String tagline;

  double _seg(double start, double end, [Curve curve = Curves.easeInOut]) {
    final raw = ((progress - start) / (end - start)).clamp(0.0, 1.0);
    return curve.transform(raw);
  }

  @override
  Widget build(BuildContext context) {
    final drawD = _seg(0.02, 0.32);
    final drawF = _seg(0.28, 0.46);
    final fillD = _seg(0.42, 0.70);
    final fillF = _seg(0.48, 0.76);
    final wordIn = _seg(0.66, 0.90, Curves.easeOutCubic);
    final tagIn = _seg(0.78, 1.0, Curves.easeOutCubic);
    final lift = _seg(0.62, 0.86, Curves.easeOutCubic);

    return Stack(
      fit: StackFit.expand,
      children: [
        const RepaintBoundary(
          child: CustomPaint(painter: _BlueprintGridPainter()),
        ),
        Center(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Transform.translate(
                offset: Offset(0, -14 * lift),
                child: RepaintBoundary(
                  child: SizedBox(
                    width: 132,
                    height: 132,
                    child: Stack(
                      fit: StackFit.expand,
                      children: [
                        CustomPaint(
                          key: const ValueKey('eliteTrialDfMark'),
                          painter: _DfLogoPainter(
                            drawD: drawD,
                            drawF: drawF,
                            fillD: fillD,
                            fillF: fillF,
                          ),
                        ),
                        Opacity(
                          opacity: _seg(0.72, 0.96, Curves.easeOutCubic),
                          child: ClipRRect(
                            borderRadius: BorderRadius.circular(28),
                            child: Image.asset(
                              'assets/branding/deliveryflow_logo.png',
                              key: const ValueKey('eliteTrialNewLogo'),
                              fit: BoxFit.cover,
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
              ),
              const SizedBox(height: 12),
              Opacity(
                key: const ValueKey('eliteTrialSplashName'),
                opacity: wordIn.clamp(0.0, 1.0),
                child: Transform.translate(
                  offset: Offset(0, 14 * (1 - wordIn)),
                  child: const Text.rich(
                    TextSpan(
                      style: TextStyle(
                        fontSize: 28,
                        fontWeight: FontWeight.w800,
                        fontStyle: FontStyle.italic,
                        letterSpacing: -0.5,
                      ),
                      children: [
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
                    textDirection: TextDirection.ltr,
                  ),
                ),
              ),
              const SizedBox(height: 8),
              Opacity(
                opacity: tagIn.clamp(0.0, 1.0),
                child: Text(
                  tagline,
                  style: const TextStyle(
                    color: Color(0xFF94A3B8),
                    fontSize: 12,
                    fontWeight: FontWeight.w500,
                  ),
                ),
              ),
            ],
          ),
        ),
      ],
    );
  }
}

class _BlueprintGridPainter extends CustomPainter {
  const _BlueprintGridPainter();

  @override
  void paint(Canvas canvas, Size size) {
    final paint = Paint()
      ..color = const Color(0x09FFFFFF)
      ..strokeWidth = 1;
    const step = 32.0;
    for (var x = 0.0; x < size.width; x += step) {
      canvas.drawLine(Offset(x, 0), Offset(x, size.height), paint);
    }
    for (var y = 0.0; y < size.height; y += step) {
      canvas.drawLine(Offset(0, y), Offset(size.width, y), paint);
    }
  }

  @override
  bool shouldRepaint(covariant CustomPainter oldDelegate) => false;
}

/// DF mark painter from the kit, with `withValues` instead of the
/// deprecated `withOpacity`. Paths are rebuilt per paint; at 132px
/// with three small paths this is cheap, and the surrounding
/// [RepaintBoundary] keeps the rest of the screen out of the repaint.
class _DfLogoPainter extends CustomPainter {
  const _DfLogoPainter({
    required this.drawD,
    required this.drawF,
    required this.fillD,
    required this.fillF,
  });

  final double drawD;
  final double drawF;
  final double fillD;
  final double fillF;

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
    Canvas canvas,
    Path path,
    double t,
    Paint paint,
    bool withLaserDot,
  ) {
    if (t <= 0) return;
    for (final metric in path.computeMetrics()) {
      final length = metric.length * t;
      canvas.drawPath(metric.extractPath(0, length), paint);
      if (withLaserDot && t > 0.01 && t < 0.99) {
        final pos = metric.getTangentForOffset(length)?.position;
        if (pos != null) {
          canvas.drawCircle(
            pos,
            4.5,
            Paint()
              ..color = Colors.white
              ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 4),
          );
          canvas.drawCircle(pos, 2.5, Paint()..color = Colors.white);
        }
      }
    }
  }

  @override
  void paint(Canvas canvas, Size size) {
    final s = size.width / 200;
    final d = _dPath(s);
    final fTop = _fTopPath(s);
    final fBot = _fBotPath(s);

    if (fillD > 0) {
      canvas.save();
      final topY = (175 - 150 * fillD) * s;
      canvas.clipRect(Rect.fromLTRB(0, topY, size.width, size.height));
      canvas.drawPath(d, Paint()..color = Colors.white);
      canvas.restore();
    }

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
      canvas.drawPath(fTop, bluePaint);
      canvas.drawPath(fBot, bluePaint);
      canvas.restore();
    }

    final wireAlpha = 1 - ((fillF - 0.55) / 0.45).clamp(0.0, 1.0);
    if (wireAlpha > 0.01) {
      final paintD = Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = 1.9
        ..strokeCap = StrokeCap.round
        ..strokeJoin = StrokeJoin.round
        ..color = Colors.white.withValues(alpha: 0.85 * wireAlpha);
      final paintF = Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = 1.9
        ..strokeCap = StrokeCap.round
        ..strokeJoin = StrokeJoin.round
        ..color = const Color(0xFF60A5FA).withValues(alpha: wireAlpha);

      _drawPartial(canvas, d, drawD, paintD, drawF == 0);
      _drawPartial(canvas, fTop, drawF, paintF, drawF > 0 && drawF < 1);
      _drawPartial(canvas, fBot, drawF, paintF, false);
    }
  }

  @override
  bool shouldRepaint(covariant _DfLogoPainter old) =>
      old.drawD != drawD ||
      old.drawF != drawF ||
      old.fillD != fillD ||
      old.fillF != fillF;
}
