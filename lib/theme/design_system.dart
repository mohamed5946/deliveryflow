import 'dart:ui';

import 'package:deliveryflow/l10n/gen/app_localizations.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:intl/intl.dart' hide TextDirection;

import '../core/date_time/week_calendar.dart';
import '../core/providers.dart';
import 'app_theme.dart';
import 'pressable.dart';

/// Central design tokens for the Liquid Glass aesthetic.
///
/// v27.42: Mohamed's Liquid Glass Kit reference — almost fully
/// transparent CLEAR glass, bright specular edge highlights,
/// shiny clean rim, no garish colors, light-blue background and
/// blue accents kept. The v27.41 degree read dirty/dark-smudged
/// to him (cards over aurora blobs, dialog body text hard to
/// read), so:
/// - fill: near-clear 3-stop vertical gradient — light white
///   .18 → .10 → .05 (tinted .16 → .09 → .05), dark white
///   .08 → .04 → .015 (tinted .14 → .06 → .03). Floating
///   emphasis surfaces (dialog body) get a brighter white fill
///   so dark text keeps high contrast over the blurred backdrop:
///   light .46 → .34 → .24, dark tint .30 → .20 → .14.
/// - rim: GRADIENT specular edge (see [_GlassRimPainter]),
///   brightest at the top edge fading down — light white .95 →
///   primary blue .18, dark white .55 → white .08. A flat
///   hairline read as a grey outline; the gradient is what makes
///   the edge look like polished glass catching light.
/// - aurora blobs lightened (light opacity .55/.5/.45/.38 →
///   .34/.30/.26/.22) and light shadow softened (black .16 →
///   .10) so nothing grey shows through the clear fill.
/// - blur sigma 28, floating surfaces only (nav bar, dialogs,
///   sheets, menus/overlays, floating banners); scrolling list
///   cards keep the clear fill WITHOUT a BackdropFilter.
/// - dialogs/sheets: full-screen backdrop blur sigma 20 over a
///   black .20 barrier (was .32 — the heavier dim greyed the
///   dialog), body Glass(blur: true, emphasis: true, radius 30,
///   navy tint in dark).
abstract class GlassTokens {
  static const double radiusL = 22;
  static const double radiusM = 16;
  static const double radiusS = 10;

  /// Dialog body radius (PlayHub).
  static const double radiusDialog = 30;

  /// Floating nav-bar pill radius (Mohamed's pill rule).
  static const double radiusNav = 30;

  /// BackdropFilter sigma for floating glass (Apple degree).
  static const double blurSigma = 28;

  /// Full-screen backdrop blur behind a dialog body.
  static const double dialogBackdropSigma = 28;

  /// Dialog/sheet barrier: black at .20 — light dim so the
  /// sigma-20 backdrop blur reads and the clear dialog body
  /// stays bright, Apple-style (v27.42, was .32).
  static const Color dialogBarrier = Color(0x66071426);

  /// Navy tint for the dialog body in dark mode (PlayHub).
  static const Color dialogTint = Color(0xFF16283F);

  static const EdgeInsets cardPadding =
      EdgeInsets.symmetric(horizontal: 18, vertical: 16);
  static const EdgeInsets screenPadding = EdgeInsets.all(16);

  /// Stops for the 3-color fill gradient: bright sheen at the
  /// top edge, settling quickly to the transparent base.
  static const List<double> fillStops = [0, 0.45, 1];

  /// Vertical fill gradient colors for a glass surface.
  /// [tint] null = plain white fill; non-null = tinted fill.
  /// [emphasis] = floating surface that must stay bright enough
  /// for high-contrast text over a blurred backdrop (dialog
  /// body); plain surfaces are near-clear Liquid Glass.
  /// Frost Clay 3D soft-bevel porcelain gradient (light) & slate clay (dark).
  static List<Color> fillColors({
    required bool isDark,
    Color? tint,
    bool emphasis = false,
  }) {
    if (tint != null) {
      final alphas = isDark
          ? (emphasis ? const [0.44, 0.32, 0.24] : const [0.24, 0.14, 0.09])
          : (emphasis ? const [0.88, 0.78, 0.70] : const [0.24, 0.15, 0.10]);
      return [for (final a in alphas) tint.withValues(alpha: a)];
    }
    if (isDark) {
      return emphasis
          ? const [Color(0xEB262E3E), Color(0xE81E2534), Color(0xE8171D29)]
          : const [Color(0xE6222938), Color(0xE01B212E), Color(0xDC151A25)];
    }
    return emphasis
        ? const [Color(0xFAFFFFFF), Color(0xF5F7FAFF), Color(0xF0E9F0FB)]
        : const [Color(0xFCFFFFFF), Color(0xF8F7FAFF), Color(0xF5E9F0FB)];
  }

  /// Gradient specular rim: brightest at the top edge, fading
  /// down the sides to a faint base — polished glass catching
  /// light from above (v27.42 Liquid Glass).
  static List<Color> rimColors(bool isDark) => isDark
      ? [
          Colors.white.withValues(alpha: 0.26),
          Colors.white.withValues(alpha: 0.10),
          Colors.black.withValues(alpha: 0.32),
        ]
      : [
          Colors.white.withValues(alpha: 0.98),
          const Color(0xFFE2ECFA).withValues(alpha: 0.85),
          const Color(0xFFADC1E4).withValues(alpha: 0.52),
        ];

  static const List<double> rimStops = [0, 0.45, 1];

  /// Bottom scroll clearance so the last item can scroll clear of
  /// the floating nav pill (pill ~76 + 14 margin + breathing),
  /// including the system gesture-bar inset the pill floats above.
  /// Tab screens add this to their scrollable's bottom padding;
  /// the shell itself reserves NO strip behind the pill, so
  /// content scrolls visibly behind and around it.
  static double navClearanceOf(BuildContext context) =>
      96 + MediaQuery.viewPaddingOf(context).bottom;

  /// Drop shadow painted OUTSIDE the clip (see [Glass]).
  /// Frost Clay 3D multi-layered tactile elevation shadow.
  static List<BoxShadow> shadow(bool isDark) => isDark
      ? [
          BoxShadow(
            color: Colors.black.withValues(alpha: 0.48),
            blurRadius: 24,
            spreadRadius: -4,
            offset: const Offset(0, 12),
          ),
          BoxShadow(
            color: Colors.white.withValues(alpha: 0.05),
            blurRadius: 8,
            offset: const Offset(-2, -2),
          ),
        ]
      : [
          BoxShadow(
            color: const Color(0xFF6780B2).withValues(alpha: 0.28),
            blurRadius: 22,
            spreadRadius: -5,
            offset: const Offset(0, 11),
          ),
          BoxShadow(
            color: const Color(0xFF5A72A2).withValues(alpha: 0.14),
            blurRadius: 9,
            spreadRadius: -2,
            offset: const Offset(0, 4),
          ),
          BoxShadow(
            color: Colors.white.withValues(alpha: 0.92),
            blurRadius: 10,
            offset: const Offset(-3, -3),
          ),
        ];
}

/// Brand palette — exact colors from the approved Arabic mockup.
/// Primary Blue #0A84FF (buttons, active states), Sky Blue #5AC8FA
/// (accents, chart highlights), Glass Tint #E5F1FF (light surfaces),
/// Dark #1C1C1E (dark surfaces).
abstract class LiquidPalette {
  static const Color primaryBlue = Color(0xFF2563EB);
  static const Color skyBlue = Color(0xFF4F94FF);
  static const Color deepBlue = Color(0xFF1D4ED8);
  static const Color glassTint = Color(0xFFE9F0FB);
  static const Color darkSurface = Color(0xFF1A202E);

  // Frost Clay 3D palette.
  static const Color backgroundLight = Color(0xFFF3F7FE);
  static const Color textPrimary = Color(0xFF0F172A);
  static const Color textOnDark = Color(0xFFF5F9FF);
  static const Color textSecondary = Color(0xFF64748B);

  // Legacy accents (kept for compatibility with older screens).
  static const Color primaryPurple = Color(0xFF8B5CF6);
  static const Color accentCyan = Color(0xFF06B6D4);
  static const Color accentViolet = Color(0xFFA855F7);

  static const Color success = Color(0xFF34C759);
  static const Color warning = Color(0xFFFFB020);
  static const Color error = Color(0xFFFF453A);
  static const Color info = Color(0xFF3B82F6);

  /// The signature brand gradient: primary blue → sky blue.
  static const List<Color> brandGradient = [skyBlue, primaryBlue, deepBlue];

  static LinearGradient get brandGradientLg => const LinearGradient(
        begin: Alignment.topCenter,
        end: Alignment.bottomCenter,
        stops: [0.0, 0.58, 1.0],
        colors: brandGradient,
      );

  /// Soft tinted surface for cards in light mode (mockup glass tint).
  static Color cardTint(bool isDark) => isDark ? darkSurface : glassTint;
}

/// The PlayHub v1.3.2 glass surface, ported 1:1 in structure:
///
///   DecoratedBox(shadow) > ClipRRect > BackdropFilter(sigma 22)
///     > Container(vertical gradient fill + border, child)
///
/// - The shadow lives OUTSIDE the ClipRRect. It used to sit inside
///   the clipped Container, so the clip cut it at the corners and
///   left dark wedges ("triangles") on the rounded corners.
/// - No RepaintBoundary around the BackdropFilter. The old code
///   wrapped every blur in one for performance; on Impeller that
///   caches a stale backdrop while scrolling/animating, which is
///   the other half of the corner-artifact bug. PlayHub has none.
/// - The gradient is vertical (top → bottom), not diagonal.
/// - [child] sits inside the fill Container, i.e. above the fill —
///   text is never under the surface. (The "hidden text" complaint
///   was fill opacity, .75–.92, not layer order.)
///
/// [blur] is for FLOATING surfaces only (nav bar, dialogs, sheets,
/// menus, floating banners/panels). Scrolling list cards use
/// blur: false — translucent fill, no BackdropFilter — which is
/// both PlayHub's approach and the performance-safe one.
class Glass extends StatelessWidget {
  final Widget child;

  /// Corner radius when [borderRadius] is not given (PlayHub
  /// default 22; menus/overlays 16; dialog body 30).
  final double radius;

  /// Explicit corner radii, e.g. top-only for a bottom sheet.
  final BorderRadiusGeometry? borderRadius;

  /// Real backdrop blur (floating surfaces only).
  final bool blur;

  /// Optional fill tint; null = plain clear white fill.
  final Color? tint;

  /// Brighter fill for floating surfaces that carry text over a
  /// blurred backdrop (dialog body) — see
  /// [GlassTokens.fillColors]. Plain surfaces stay near-clear.
  final bool emphasis;

  final EdgeInsetsGeometry? padding;

  /// Force a dark surface in both themes. For content designed
  /// white-on-dark (developer OTP dialog): the fill becomes the
  /// tint (or darkSurface color) at .85 → .75 instead of the
  /// translucent glass alphas, because white text over a .16-alpha
  /// tint on a light background would be unreadable. This is the
  /// one deliberately near-opaque glass surface.
  final bool darkSurface;

  const Glass({
    super.key,
    required this.child,
    this.radius = GlassTokens.radiusL,
    this.borderRadius,
    this.blur = false,
    this.tint,
    this.emphasis = false,
    this.padding,
    this.darkSurface = false,
  });

  @override
  Widget build(BuildContext context) {
    final isDark =
        darkSurface || Theme.of(context).brightness == Brightness.dark;
    final corners = borderRadius ?? BorderRadius.circular(radius);
    final surface = Container(
      padding: padding,
      decoration: BoxDecoration(
        borderRadius: corners,
        gradient: LinearGradient(
          begin: Alignment.topCenter,
          end: Alignment.bottomCenter,
          stops: darkSurface ? null : GlassTokens.fillStops,
          colors: darkSurface
              ? [
                  (tint ?? LiquidPalette.darkSurface).withValues(alpha: 0.85),
                  (tint ?? LiquidPalette.darkSurface).withValues(alpha: 0.75),
                ]
              : GlassTokens.fillColors(
                  isDark: isDark,
                  tint: tint,
                  // Floating (blurred) surfaces — nav pill,
                  // dialogs, sheets, menus — take the brighter
                  // emphasis fill so their text stays readable
                  // over whatever scrolls behind them; only
                  // in-flow cards are near-clear.
                  emphasis: emphasis || blur),
        ),
      ),
      child: child,
    );
    // v27.42 Liquid Glass rim: gradient specular edge painted
    // over the fill, brightest at the top. IgnorePointer so it
    // never eats taps meant for the child.
    final rimmed = Stack(
      children: [
        surface,
        Positioned.fill(
          child: IgnorePointer(
            // v27.43: cached rim — repainting the gradient edge on
            // every frame was first-animation jank on weak phones.
            child: RepaintBoundary(
              child: CustomPaint(
                painter: _GlassRimPainter(
                  borderRadius: corners.resolve(Directionality.of(context)),
                  colors: GlassTokens.rimColors(isDark),
                ),
              ),
            ),
          ),
        ),
      ],
    );
    return DecoratedBox(
      // Shadow OUTSIDE the clip so the rounded corners cannot cut
      // it into wedges.
      decoration: BoxDecoration(
        borderRadius: corners,
        boxShadow: GlassTokens.shadow(isDark),
      ),
      child: ClipRRect(
        borderRadius: corners,
        child: blur
            ? BackdropFilter(
                filter: ImageFilter.blur(
                  sigmaX: GlassTokens.blurSigma,
                  sigmaY: GlassTokens.blurSigma,
                ),
                child: rimmed,
              )
            : rimmed,
      ),
    );
  }
}

/// Paints the Liquid Glass specular rim: a rounded-rect stroke
/// whose color is a vertical gradient — bright white at the top
/// edge (light catching the polished edge), fading down the
/// sides. Plus a soft inner top highlight just inside the rim,
/// the second light catch that sells thick glass.
class _GlassRimPainter extends CustomPainter {
  final BorderRadius borderRadius;
  final List<Color> colors;

  const _GlassRimPainter({
    required this.borderRadius,
    required this.colors,
  });

  @override
  void paint(Canvas canvas, Size size) {
    final rect = Offset.zero & size;
    final rrect = borderRadius.toRRect(rect).deflate(0.6);
    final shader = LinearGradient(
      begin: Alignment.topCenter,
      end: Alignment.bottomCenter,
      stops: GlassTokens.rimStops,
      colors: colors,
    ).createShader(rect);
    canvas.drawRRect(
      rrect,
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = 1.2
        ..shader = shader,
    );
    // Inner top highlight: a fainter, thicker stroke inset by
    // 2px, masked to the top half by its own fading gradient.
    final inner = borderRadius.toRRect(rect).deflate(2.2);
    canvas.drawRRect(
      inner,
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = 1.6
        ..shader = LinearGradient(
          begin: Alignment.topCenter,
          end: Alignment.center,
          colors: [
            colors.first.withValues(alpha: colors.first.a * 0.35),
            colors.first.withValues(alpha: 0),
          ],
        ).createShader(rect),
    );
  }

  @override
  bool shouldRepaint(_GlassRimPainter old) {
    if (old.borderRadius != borderRadius) return true;
    // Value compare: rimColors() builds a fresh list per build,
    // so identity compare repainted every frame (v27.43 fix).
    if (old.colors.length != colors.length) return true;
    for (var i = 0; i < colors.length; i++) {
      if (old.colors[i] != colors[i]) return true;
    }
    return false;
  }
}

/// A translucent frosted-glass card: [Glass] with card padding and
/// an optional tap. Cards in scrolling lists keep blur: false (the
/// default); pass blur: true only when the card itself floats
/// (sheet bodies, panels over the map).
class GlassCard extends StatelessWidget {
  final Widget child;
  final EdgeInsetsGeometry padding;
  final double borderRadius;
  final VoidCallback? onTap;
  final bool blur;
  final Color? tint;
  final bool emphasis;

  const GlassCard({
    super.key,
    required this.child,
    this.padding = GlassTokens.cardPadding,
    this.borderRadius = GlassTokens.radiusM,
    this.onTap,
    this.blur = false,
    this.tint,
    this.emphasis = false,
  });

  @override
  Widget build(BuildContext context) {
    final card = Glass(
      radius: borderRadius,
      blur: blur,
      tint: tint,
      emphasis: emphasis,
      padding: padding,
      child: child,
    );
    if (onTap == null) return card;
    return Material(
      color: Colors.transparent,
      child: InkWell(
        borderRadius: BorderRadius.circular(borderRadius),
        onTap: onTap,
        child: card,
      ),
    );
  }
}

/// Animated glass button with a soft gradient fill.
class GlassButton extends StatelessWidget {
  final String label;
  final VoidCallback? onPressed;
  final bool primary;
  final IconData? icon;

  /// v27.40: smaller button for side-by-side action rows (order
  /// details): vertical padding 10, icon 18, font 15.
  final bool compact;

  /// v27.40: explicit gradient colors, e.g. the yellow return
  /// button. Defaults to the primary/secondary gradient.
  final List<Color>? gradientColors;

  /// v27.40: explicit label/icon color (dark text on a yellow
  /// gradient). Defaults to white for primary, onSurface otherwise.
  final Color? foregroundColor;

  const GlassButton({
    super.key,
    required this.label,
    this.onPressed,
    this.primary = true,
    this.icon,
    this.compact = false,
    this.gradientColors,
    this.foregroundColor,
  });

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final colors = gradientColors ??
        (primary
            ? LiquidPalette.brandGradient
            : (isDark
                ? const [Color(0xFF262F40), Color(0xFF1A202E)]
                : const [
                    Color(0xFFFFFFFF),
                    Color(0xFFF4F8FF),
                    Color(0xFFE7EFFA)
                  ]));
    final foreground =
        foregroundColor ?? (primary ? Colors.white : scheme.onSurface);
    final narrow = MediaQuery.of(context).size.width < 380;
    final pillRadius = BorderRadius.circular(999);
    return AnimatedContainer(
      duration: const Duration(milliseconds: 220),
      curve: Curves.easeOut,
      decoration: BoxDecoration(
        borderRadius: pillRadius,
        gradient: LinearGradient(
          begin: Alignment.topCenter,
          end: Alignment.bottomCenter,
          colors: colors,
        ),
        border: Border.all(
          color: primary
              ? Colors.white.withValues(alpha: 0.40)
              : (isDark
                  ? Colors.white.withValues(alpha: 0.16)
                  : Colors.white.withValues(alpha: 0.95)),
          width: 1.2,
        ),
        boxShadow: primary || gradientColors != null
            ? [
                BoxShadow(
                  color: (gradientColors != null
                          ? gradientColors!.first
                          : LiquidPalette.primaryBlue)
                      .withValues(alpha: 0.42),
                  blurRadius: 20,
                  spreadRadius: -4,
                  offset: const Offset(0, 10),
                ),
                BoxShadow(
                  color: (gradientColors != null
                          ? gradientColors!.last
                          : LiquidPalette.deepBlue)
                      .withValues(alpha: 0.26),
                  blurRadius: 8,
                  spreadRadius: -2,
                  offset: const Offset(0, 4),
                ),
              ]
            : GlassTokens.shadow(isDark),
      ),
      child: Pressable(
        scaleOnly: true,
        child: Material(
          color: Colors.transparent,
          child: InkWell(
            borderRadius: pillRadius,
            onTap: onPressed,
            child: Padding(
              // v23: adaptive padding — tighter on narrow phones so long
              // Arabic labels fit; the FittedBox below shrinks the label
              // instead of letting it paint outside the button.
              padding: EdgeInsets.symmetric(
                  horizontal: narrow ? 14 : 22, vertical: compact ? 10 : 14),
              child: Row(
                mainAxisSize: MainAxisSize.min,
                mainAxisAlignment: MainAxisAlignment.center,
                crossAxisAlignment: CrossAxisAlignment.center,
                children: [
                  if (icon != null) ...[
                    // Optical nudge: Arabic glyphs sit slightly above the
                    // geometric center of their line box, so a perfectly
                    // centered icon looks low next to them.
                    Padding(
                      padding: const EdgeInsets.only(bottom: 2),
                      child: Icon(icon,
                          size: compact ? 18 : 20, color: foreground),
                    ),
                    const SizedBox(width: 8),
                  ],
                  // v23: Flexible + FittedBox.scaleDown — the label shrinks
                  // to fit the available width instead of overflowing the
                  // button (seen with "عرض تفاصيل الأسبوع" at ~360dp).
                  // maxLines: 1 keeps the button height stable.
                  Flexible(
                    child: FittedBox(
                      fit: BoxFit.scaleDown,
                      alignment: Alignment.center,
                      child: Text(
                        label,
                        maxLines: 1,
                        style: TextStyle(
                          fontSize: compact ? 15 : 16,
                          fontWeight: FontWeight.w700,
                          color: foreground,
                        ),
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}

/// Small labeled statistic tile used on the dashboard.
class StatTile extends StatelessWidget {
  final String label;
  final String value;
  final IconData icon;
  final Color accent;

  const StatTile({
    super.key,
    required this.label,
    required this.value,
    required this.icon,
    required this.accent,
  });

  @override
  Widget build(BuildContext context) {
    final text = Theme.of(context).textTheme;
    return GlassCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Container(
            padding: const EdgeInsets.all(9),
            decoration: BoxDecoration(
              gradient: LinearGradient(
                begin: Alignment.topLeft,
                end: Alignment.bottomRight,
                colors: [
                  accent.withValues(alpha: 0.28),
                  accent.withValues(alpha: 0.10),
                ],
              ),
              borderRadius: BorderRadius.circular(14),
              border: Border.all(
                color: accent.withValues(alpha: 0.25),
                width: 1,
              ),
            ),
            child: Icon(icon, color: accent, size: 22),
          ),
          const SizedBox(height: 12),
          Text(value,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: text.headlineSmall
                  ?.copyWith(fontWeight: FontWeight.w800, height: 1.0)),
          const SizedBox(height: 4),
          Text(label,
              maxLines: 2,
              overflow: TextOverflow.ellipsis,
              style: text.bodySmall?.copyWith(
                  color: text.bodySmall?.color?.withValues(alpha: 0.75),
                  fontWeight: FontWeight.w600)),
        ],
      ),
    );
  }
}

/// Elegant empty state with an action button.
class EmptyState extends StatelessWidget {
  final IconData icon;
  final String title;
  final String body;
  final String actionLabel;
  final VoidCallback onAction;

  const EmptyState({
    super.key,
    required this.icon,
    required this.title,
    required this.body,
    required this.actionLabel,
    required this.onAction,
  });

  @override
  Widget build(BuildContext context) {
    final text = Theme.of(context).textTheme;
    final scheme = Theme.of(context).colorScheme;
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(32),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Container(
              padding: const EdgeInsets.all(22),
              decoration: BoxDecoration(
                shape: BoxShape.circle,
                gradient: LinearGradient(
                  colors: [
                    scheme.primary.withValues(alpha: 0.25),
                    scheme.secondary.withValues(alpha: 0.12),
                  ],
                ),
              ),
              child: Icon(icon, size: 44, color: scheme.primary),
            ),
            const SizedBox(height: 18),
            Text(title,
                style: text.titleLarge?.copyWith(fontWeight: FontWeight.w800),
                textAlign: TextAlign.center),
            const SizedBox(height: 8),
            Text(body, style: text.bodyMedium, textAlign: TextAlign.center),
            const SizedBox(height: 20),
            GlassButton(
                label: actionLabel, onPressed: onAction, icon: Icons.add),
          ],
        ),
      ),
    );
  }
}

/// Shimmer-free loading indicator inside a glass surface.
/// Honest stage-based progress for real multi-stage work.
///
/// The bar advances ONLY when a real stage completes
/// ([advance] is called by the actual work, never by a timer), sits at
/// 0.0 before the first stage, and reaches 1.0 exactly when the last
/// stage finishes. No looping, no creeping, no fake motion —
///
/// Mohamed's explicit rule: a loader must reflect real work, never
/// "kill time" for the viewer.
class LoadingStages {
  /// Number of real stages in the work being tracked.
  final int total;

  int _done = 0;

  /// 0.0–1.0 progress; listen with ValueListenableBuilder and pass to
  /// DeliveryLoadingBar(progress:).
  final ValueNotifier<double> progress = ValueNotifier<double>(0);

  LoadingStages(this.total) : assert(total > 0);

  /// Mark one real stage complete. Extra calls past [total] are
  /// ignored so the bar can never overshoot.
  void advance() {
    if (_done < total) {
      _done++;
      progress.value = _done / total;
    }
  }

  void dispose() => progress.dispose();
}

class GlassLoading extends StatelessWidget {
  /// Real progress 0.0–1.0 when the work has observable stages.
  ///
  /// Null means the work is a single in-flight operation (one DB
  /// query / one provider future): the bar parks at 50% — "waiting on
  /// the request" — and dismisses exactly when data arrives. It never
  /// loops or creeps, so it cannot fake progress it doesn't have.
  final double? progress;

  const GlassLoading({super.key, this.progress});

  @override
  Widget build(BuildContext context) {
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(48),
        child: DeliveryLoadingBar(progress: progress ?? 0.5),
      ),
    );
  }
}

/// Custom loading indicator replacing every CircularProgressIndicator
/// app-wide: a horizontal WHITE track; a delivery-scooter icon rides
/// from LEFT to RIGHT (always LTR, even in the RTL layout) while the
/// portion of the line BEHIND the scooter fills with brand blue
/// (#0A84FF) — white ahead, blue trail behind, reading as real
/// progress. GPU-cheap: a single short repeating animation driving one
/// tiny subtree, no blurs, no per-frame rebuild storms elsewhere.
///
/// Pass [progress] (0.0–1.0) for REAL determinate loading: the scooter
/// sits exactly at the progress position and reaches the end of the
/// track exactly at 1.0. Passing null keeps the legacy looping
/// animation — do NOT use it for new work: every loader in the app
/// must report real progress (see [LoadingStages] / [GlassLoading]).
class DeliveryLoadingBar extends StatefulWidget {
  final double width;
  final double trackHeight;
  final double? progress;

  const DeliveryLoadingBar({
    super.key,
    this.width = 200,
    this.trackHeight = 6,
    this.progress,
  });

  @override
  State<DeliveryLoadingBar> createState() => _DeliveryLoadingBarState();
}

class _DeliveryLoadingBarState extends State<DeliveryLoadingBar>
    with SingleTickerProviderStateMixin {
  static const double _scooterSize = 30;
  late final AnimationController _controller;

  @override
  void initState() {
    super.initState();
    _controller = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 1500),
    );
    // Only loop when no real progress is driving the scooter.
    if (widget.progress == null) _controller.repeat();
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    // Forced left-to-right: Mohamed explicitly wants the scooter to ride
    // from the left edge to the right edge.
    return Directionality(
      textDirection: TextDirection.ltr,
      child: SizedBox(
        width: widget.width,
        height: 44,
        child: AnimatedBuilder(
          animation: _controller,
          builder: (context, _) {
            // Real progress when provided (clamped); otherwise the
            // legacy looping ride.
            final t = widget.progress?.clamp(0.0, 1.0) ?? _controller.value;
            final rideWidth = widget.width - _scooterSize;
            final scooterX = t * rideWidth;
            // Blue trail covers everything behind the scooter's center.
            final trailWidth = scooterX + _scooterSize / 2;
            return Stack(
              alignment: Alignment.centerLeft,
              children: [
                // White track.
                Container(
                  width: widget.width,
                  height: widget.trackHeight,
                  decoration: BoxDecoration(
                    color: Colors.white,
                    borderRadius: BorderRadius.circular(widget.trackHeight / 2),
                    boxShadow: [
                      BoxShadow(
                        color: Colors.black.withValues(alpha: 0.12),
                        blurRadius: 6,
                        offset: const Offset(0, 2),
                      ),
                    ],
                  ),
                ),
                // Brand-blue trail behind the scooter.
                Container(
                  width: trailWidth,
                  height: widget.trackHeight,
                  decoration: BoxDecoration(
                    color: LiquidPalette.primaryBlue,
                    borderRadius: BorderRadius.circular(widget.trackHeight / 2),
                  ),
                ),
                // The scooter.
                Positioned(
                  left: scooterX,
                  top: (44 - _scooterSize) / 2,
                  child: Container(
                    width: _scooterSize,
                    height: _scooterSize,
                    decoration: BoxDecoration(
                      shape: BoxShape.circle,
                      gradient: LiquidPalette.brandGradientLg,
                      boxShadow: [
                        BoxShadow(
                          color:
                              LiquidPalette.primaryBlue.withValues(alpha: 0.4),
                          blurRadius: 8,
                          offset: const Offset(0, 2),
                        ),
                      ],
                    ),
                    child: const Icon(
                      Icons.delivery_dining_rounded,
                      color: Colors.white,
                      size: 17,
                    ),
                  ),
                ),
              ],
            );
          },
        ),
      ),
    );
  }
}

/// Animated aurora background: soft drifting color blobs over a subtle
/// vertical gradient. This is what makes the frosted-glass surfaces read
/// as real glass — they refract the color behind them.
class AuroraBackground extends ConsumerWidget {
  const AuroraBackground({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final presetId = ref.watch(settingsProvider.select((s) => s.themePreset));
    final preset = AppThemePreset.of(presetId);
    final blobs = isDark ? preset.auroraDark : preset.auroraLight;
    final bg = isDark ? preset.bgDark : preset.bgLight;
    // Static (no animation) for maximum smoothness: the blobs are pre-blurred
    // once and cached by the RepaintBoundary (background only — this
    // boundary is NOT around any BackdropFilter; see Glass).
    // Dark mode: keep blobs VERY subtle so the background reads as true
    // near-black #1C1C1E (per the mockup) instead of navy blue — just a
    // hint of brand glow.
    return RepaintBoundary(
      child: Container(
        decoration: BoxDecoration(
          gradient: LinearGradient(
            begin: Alignment.topCenter,
            end: Alignment.bottomCenter,
            colors: [bg[0], bg[1]],
          ),
        ),
        child: Stack(
          children: [
            _blob(
              top: -70,
              left: -70,
              size: 330,
              color: blobs[0],
              opacity: isDark ? 0.14 : 0.34,
            ),
            _blob(
              top: 130,
              right: -90,
              size: 290,
              color: blobs[1],
              opacity: isDark ? 0.10 : 0.30,
            ),
            _blob(
              bottom: -70,
              left: 30,
              size: 310,
              color: blobs[2],
              opacity: isDark ? 0.08 : 0.26,
            ),
            _blob(
              bottom: 90,
              right: 50,
              size: 240,
              color: blobs[3],
              opacity: isDark ? 0.06 : 0.22,
            ),
          ],
        ),
      ),
    );
  }

  Widget _blob({
    double? top,
    double? bottom,
    double? left,
    double? right,
    required double size,
    required Color color,
    required double opacity,
  }) {
    return Positioned(
      top: top,
      bottom: bottom,
      left: left,
      right: right,
      child: ImageFiltered(
        imageFilter: ImageFilter.blur(sigmaX: 72, sigmaY: 72),
        child: Container(
          width: size,
          height: size,
          decoration: BoxDecoration(
            shape: BoxShape.circle,
            color: color.withValues(alpha: opacity),
          ),
        ),
      ),
    );
  }
}

/// Scaffold with the aurora background behind a transparent body —
/// the standard shell for every screen in the Liquid Glass theme.
class GlassScaffold extends StatelessWidget {
  final PreferredSizeWidget? appBar;
  final Widget body;
  final Widget? floatingActionButton;
  final Widget? bottomNavigationBar;

  const GlassScaffold({
    super.key,
    this.appBar,
    required this.body,
    this.floatingActionButton,
    this.bottomNavigationBar,
  });

  @override
  Widget build(BuildContext context) {
    // Status-bar inset read above the Scaffold: with
    // extendBodyBehindAppBar the body (aurora) bleeds behind the
    // transparent app bar, so the body content is padded to start
    // below it — the title and back button stay exactly where they are,
    // only the black band behind them becomes the page background.
    final topInset = MediaQuery.paddingOf(context).top;
    return Scaffold(
      backgroundColor: Colors.transparent,
      // Extend the aurora body behind the floating nav bar so no black
      // shows around its rounded corners.
      extendBody: true,
      extendBodyBehindAppBar: true,
      appBar: appBar,
      floatingActionButton: floatingActionButton,
      bottomNavigationBar: bottomNavigationBar,
      body: Stack(
        children: [
          const AuroraBackground(),
          if (appBar != null)
            Padding(
              padding: EdgeInsets.only(top: topInset + kToolbarHeight),
              child: body,
            )
          else
            body,
        ],
      ),
    );
  }
}

/// Tiny "يدوي / Manual" pill marking manually entered distances,
/// so reports visually distinguish GPS vs manual values.
class ManualBadge extends StatelessWidget {
  const ManualBadge({super.key});

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
      decoration: BoxDecoration(
        color: Colors.amber.withValues(alpha: 0.18),
        borderRadius: BorderRadius.circular(6),
        border: Border.all(color: Colors.amber.withValues(alpha: 0.55)),
      ),
      child: Text(
        l10n.manualBadge,
        style: TextStyle(
          fontSize: 10,
          fontWeight: FontWeight.w800,
          color: Colors.amber.shade800,
        ),
      ),
    );
  }
}

/// Floating frosted-glass bottom navigation bar.
///
/// v27.41: the bar IS a [Glass] with blur: true (PlayHub floats its
/// menus/dialogs the same way; its sidebar is not glass at all, so
/// the DF bottom bar takes the floating treatment). No
/// RepaintBoundary around the blur, shadow outside the clip,
/// vertical fill — see [Glass].
class GlassNavBar extends StatelessWidget {
  final int selectedIndex;
  final ValueChanged<int> onDestinationSelected;
  final List<IconData> icons;
  final List<IconData> selectedIcons;
  final List<String> labels;

  const GlassNavBar({
    super.key,
    required this.selectedIndex,
    required this.onDestinationSelected,
    required this.icons,
    required this.selectedIcons,
    required this.labels,
  });

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 0, 16, 14),
      child: Glass(
        blur: true,
        radius: GlassTokens.radiusNav,
        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 10),
        child: Row(
          mainAxisAlignment: MainAxisAlignment.spaceAround,
          children: [
            for (var i = 0; i < labels.length; i++) _item(context, i),
          ],
        ),
      ),
    );
  }

  Widget _item(BuildContext context, int i) {
    final selected = i == selectedIndex;
    final scheme = Theme.of(context).colorScheme;
    return Pressable(
      onTap: () => onDestinationSelected(i),
      pressedScale: 0.9,
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 220),
        curve: Curves.easeOut,
        padding:
            EdgeInsets.symmetric(horizontal: selected ? 16 : 10, vertical: 8),
        decoration: selected
            ? BoxDecoration(
                borderRadius: BorderRadius.circular(20),
                gradient: LiquidPalette.brandGradientLg,
                boxShadow: [
                  BoxShadow(
                    color: LiquidPalette.primaryBlue.withValues(alpha: 0.4),
                    blurRadius: 14,
                    offset: const Offset(0, 4),
                  ),
                ],
              )
            : null,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(
              selected ? selectedIcons[i] : icons[i],
              size: 24,
              color: selected
                  ? Colors.white
                  : scheme.onSurface.withValues(alpha: 0.6),
            ),
            const SizedBox(height: 2),
            Text(
              labels[i],
              style: TextStyle(
                fontSize: 11,
                fontWeight: selected ? FontWeight.w700 : FontWeight.w500,
                color: selected
                    ? Colors.white
                    : scheme.onSurface.withValues(alpha: 0.6),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

/// Circular progress ring (mockup's "تقدم الأسبوع" / "ملخص اليوم").
///
/// Static one-shot render — no continuous animation, GPU-cheap.
class ProgressRing extends StatelessWidget {
  final double progress; // 0..1
  final double size;
  final String centerTop;
  final String centerBottom;
  final double strokeWidth;

  const ProgressRing({
    super.key,
    required this.progress,
    required this.centerTop,
    required this.centerBottom,
    this.size = 120,
    this.strokeWidth = 12,
  });

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final text = Theme.of(context).textTheme;
    final p = progress.clamp(0.0, 1.0);
    final innerSize = size - strokeWidth * 2 - 4;
    return Container(
      width: size,
      height: size,
      decoration: BoxDecoration(
        shape: BoxShape.circle,
        gradient: LinearGradient(
          begin: Alignment.topCenter,
          end: Alignment.bottomCenter,
          colors: isDark
              ? const [Color(0xFF121722), Color(0xFF1D2433)]
              : const [Color(0xFFDBE4F4), Color(0xFFE9F0FB)],
        ),
        boxShadow: [
          BoxShadow(
            color: isDark
                ? Colors.black.withValues(alpha: 0.45)
                : const Color(0xFF647CAA).withValues(alpha: 0.22),
            blurRadius: 6,
            offset: const Offset(0, 2),
          ),
          if (!isDark)
            const BoxShadow(
              color: Colors.white,
              blurRadius: 4,
              offset: Offset(0, -1),
            ),
        ],
      ),
      child: Stack(
        alignment: Alignment.center,
        children: [
          CustomPaint(
            size: Size(size, size),
            painter: _RingPainter(
              progress: p,
              strokeWidth: strokeWidth,
              trackColor: isDark
                  ? Colors.white.withValues(alpha: 0.08)
                  : const Color(0xFFCFDCEF),
            ),
          ),
          Container(
            width: innerSize > 32 ? innerSize : size * 0.68,
            height: innerSize > 32 ? innerSize : size * 0.68,
            decoration: BoxDecoration(
              shape: BoxShape.circle,
              gradient: LinearGradient(
                begin: Alignment.topCenter,
                end: Alignment.bottomCenter,
                colors: isDark
                    ? const [Color(0xFF252D3D), Color(0xFF1A202D)]
                    : const [
                        Color(0xFFFFFFFF),
                        Color(0xFFF4F8FF),
                        Color(0xFFE8EFFB)
                      ],
              ),
              boxShadow: GlassTokens.shadow(isDark),
            ),
            alignment: Alignment.center,
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                Text(
                  centerTop,
                  style: text.titleMedium?.copyWith(
                    fontWeight: FontWeight.w800,
                    color: LiquidPalette.primaryBlue,
                    height: 1.0,
                  ),
                ),
                if (centerBottom.isNotEmpty) ...[
                  const SizedBox(height: 2),
                  Text(
                    centerBottom,
                    style: text.bodySmall?.copyWith(
                      color: text.bodySmall?.color?.withValues(alpha: 0.65),
                      fontWeight: FontWeight.w600,
                    ),
                    textAlign: TextAlign.center,
                  ),
                ],
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class _RingPainter extends CustomPainter {
  final double progress;
  final double strokeWidth;
  final Color trackColor;

  _RingPainter({
    required this.progress,
    required this.strokeWidth,
    required this.trackColor,
  });

  @override
  void paint(Canvas canvas, Size size) {
    final center = size.center(Offset.zero);
    final radius = (size.shortestSide - strokeWidth) / 2;
    final trackPaint = Paint()
      ..color = trackColor
      ..style = PaintingStyle.stroke
      ..strokeWidth = strokeWidth
      ..strokeCap = StrokeCap.round;
    canvas.drawCircle(center, radius, trackPaint);
    if (progress <= 0) return;
    final arcPaint = Paint()
      ..shader = const LinearGradient(
        colors: LiquidPalette.brandGradient,
      ).createShader(Rect.fromCircle(center: center, radius: radius))
      ..style = PaintingStyle.stroke
      ..strokeWidth = strokeWidth
      ..strokeCap = StrokeCap.round;
    canvas.drawArc(
      Rect.fromCircle(center: center, radius: radius),
      -3.141592653589793 / 2,
      2 * 3.141592653589793 * progress,
      false,
      arcPaint,
    );
  }

  @override
  bool shouldRepaint(_RingPainter old) =>
      old.progress != progress ||
      old.strokeWidth != strokeWidth ||
      old.trackColor != trackColor;
}

/// 7-day week strip (mockup's "الجدول الأسبوعي" mini strip).
/// Sunday-first, like the rest of the app.
class WeekDayStrip extends StatelessWidget {
  final DateTime weekStart; // Sunday of the week
  final DateTime? highlightedDay; // defaults to today if in week
  final ValueChanged<DateTime>? onSelect;

  const WeekDayStrip({
    super.key,
    required this.weekStart,
    this.highlightedDay,
    this.onSelect,
  });

  /// v27.20: weekday names follow the app locale. 2023-01-01 was a
  /// Sunday, so formatting it + 0..6 days gives Sunday-first names
  /// in either locale ('ar': الأحد…السبت, 'en': Sunday…Saturday).
  /// Anything else is NOT a supported locale — it falls back to 'en'.
  static List<String> weekdayNames(String locale) {
    final loc = locale == 'ar' ? 'ar' : 'en';
    final sunday = DateTime(2023, 1, 1);
    return [
      for (var i = 0; i < 7; i++)
        DateFormat.EEEE(loc).format(WeekCalendar.addDays(sunday, i)),
    ];
  }

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final text = Theme.of(context).textTheme;
    // v27.20: names follow the live app locale (MaterialApp.locale
    // tracks settings.languageCode, so switching language in Profile
    // rebuilds this strip immediately — no restart). Previously this
    // was a hardcoded Arabic list, which is why the strip stayed
    // Arabic after switching the app to English.
    final dayNames = weekdayNames(Localizations.localeOf(context).languageCode);
    final today = DateTime.now();
    final todayKey = DateTime(today.year, today.month, today.day);
    return Row(
      children: [
        for (var i = 0; i < 7; i++)
          Expanded(
            child: Builder(
              builder: (context) {
                final day = WeekCalendar.addDays(weekStart, i);
                final dayKey = DateTime(day.year, day.month, day.day);
                final isToday = dayKey == todayKey;
                final isHighlighted = highlightedDay != null
                    ? dayKey ==
                        DateTime(highlightedDay!.year, highlightedDay!.month,
                            highlightedDay!.day)
                    : isToday;
                final cell = AnimatedContainer(
                  duration: const Duration(milliseconds: 200),
                  curve: Curves.easeOutCubic,
                  margin: const EdgeInsets.symmetric(horizontal: 2.5),
                  padding:
                      const EdgeInsets.symmetric(vertical: 9, horizontal: 2),
                  alignment: Alignment.center,
                  transform: Matrix4.translationValues(
                    0,
                    isHighlighted ? -2.0 : 0.0,
                    0,
                  ),
                  decoration: BoxDecoration(
                    borderRadius: BorderRadius.circular(15),
                    gradient: isHighlighted
                        ? LiquidPalette.brandGradientLg
                        : LinearGradient(
                            begin: Alignment.topCenter,
                            end: Alignment.bottomCenter,
                            colors: isDark
                                ? const [Color(0xFF252D3D), Color(0xFF1B212E)]
                                : const [
                                    Color(0xFFFFFFFF),
                                    Color(0xFFF5F9FF),
                                    Color(0xFFE8EFFB)
                                  ],
                          ),
                    border: Border.all(
                      color: isHighlighted
                          ? Colors.white.withValues(alpha: 0.38)
                          : (isDark
                              ? Colors.white.withValues(alpha: 0.12)
                              : Colors.white.withValues(alpha: 0.94)),
                      width: 1.1,
                    ),
                    boxShadow: isHighlighted
                        ? [
                            BoxShadow(
                              color: LiquidPalette.primaryBlue
                                  .withValues(alpha: 0.42),
                              blurRadius: 14,
                              spreadRadius: -3,
                              offset: const Offset(0, 6),
                            ),
                          ]
                        : [
                            BoxShadow(
                              color: (isDark
                                      ? Colors.black
                                      : const Color(0xFF6780B2))
                                  .withValues(alpha: isDark ? 0.32 : 0.20),
                              blurRadius: 10,
                              spreadRadius: -3,
                              offset: const Offset(0, 4),
                            ),
                          ],
                  ),
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    crossAxisAlignment: CrossAxisAlignment.center,
                    children: [
                      Text(
                        dayNames[i],
                        textAlign: TextAlign.center,
                        style: text.bodySmall?.copyWith(
                          fontSize: 10,
                          fontWeight: FontWeight.w600,
                          color: isHighlighted
                              ? Colors.white
                              : text.bodySmall?.color?.withValues(alpha: 0.65),
                        ),
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                      ),
                      const SizedBox(height: 4),
                      Text(
                        '${day.day}',
                        textAlign: TextAlign.center,
                        style: text.titleSmall?.copyWith(
                          fontWeight: FontWeight.w800,
                          color: isHighlighted
                              ? Colors.white
                              : (isDark
                                  ? Colors.white
                                  : LiquidPalette.primaryBlue),
                        ),
                      ),
                    ],
                  ),
                );
                if (onSelect == null) return cell;
                return Pressable(
                  onTap: () => onSelect!(dayKey),
                  child: cell,
                );
              },
            ),
          ),
      ],
    );
  }
}

/// Section header with optional action (mockup style).
class SectionHeader extends StatelessWidget {
  final String title;
  final String? actionLabel;
  final VoidCallback? onAction;

  const SectionHeader({
    super.key,
    required this.title,
    this.actionLabel,
    this.onAction,
  });

  @override
  Widget build(BuildContext context) {
    final text = Theme.of(context).textTheme;
    return Padding(
      padding: const EdgeInsets.only(bottom: 10),
      child: Row(
        mainAxisAlignment: MainAxisAlignment.spaceBetween,
        children: [
          // v23: long titles must not push the action button out.
          Flexible(
            child: Text(
              title,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: text.titleMedium?.copyWith(fontWeight: FontWeight.w800),
            ),
          ),
          if (actionLabel != null)
            TextButton(
              onPressed: onAction,
              style: TextButton.styleFrom(
                padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
                minimumSize: Size.zero,
                tapTargetSize: MaterialTapTargetSize.shrinkWrap,
              ),
              child: Text(
                actionLabel!,
                style: const TextStyle(
                  color: LiquidPalette.primaryBlue,
                  fontWeight: FontWeight.w700,
                  fontSize: 13,
                ),
              ),
            ),
        ],
      ),
    );
  }
}

/// Frosted-glass dialog — the PlayHub v1.3.2 two-layer treatment:
///
///   1. a full-screen backdrop blur (sigma 20) behind the dialog,
///      over the black .20 barrier;
///   2. the body: Glass(blur: true, radius 30, navy tint in dark
///      mode; plain light glass fill in light mode, where a navy
///      tint would fight the dark text).
///
/// Drop-in replacement for [AlertDialog] with the same
/// title/content/actions shape, so existing showDialog call sites
/// keep their return values, barrierDismissible and navigator
/// behavior untouched — only the surface changes. The backdrop
/// layer is IgnorePointer, so taps outside the body still reach
/// the route barrier and dismiss exactly as before.
///
/// Deliberately NOT built on [Dialog]: with a full-screen Stack
/// child, Dialog's Material expands to the whole screen and
/// absorbs every tap, so the route barrier never sees outside
/// taps and barrier dismissal silently breaks. Returning the
/// Stack directly lets hit testing defer to the body alone;
/// the route barrier behind it keeps owning dismissal (and
/// barrierDismissible: false keeps blocking it).
class GlassDialog extends StatelessWidget {
  final Widget? title;
  final Widget? content;
  final List<Widget> actions;

  const GlassDialog({
    super.key,
    this.title,
    this.content,
    this.actions = const [],
  });

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final text = theme.textTheme;
    final isDark = theme.brightness == Brightness.dark;
    return Stack(
      children: [
        // Layer 1: backdrop blur behind the dialog (Apple
        // sigma 20). IgnorePointer so barrier dismissal and
        // barrierDismissible: false behave exactly as with
        // AlertDialog.
        Positioned.fill(
          child: IgnorePointer(
            child: BackdropFilter(
              filter: ImageFilter.blur(
                sigmaX: GlassTokens.dialogBackdropSigma,
                sigmaY: GlassTokens.dialogBackdropSigma,
              ),
              child: const ColoredBox(color: Color(0x38071426)),
            ),
          ),
        ),
        // Layer 2: the glass body. AnimatedPadding mirrors
        // Dialog's keyboard handling (viewInsets + the manual
        // 28/24 inset); Padding/Center do not absorb hits, so
        // taps in the inset area still reach the route barrier.
        AnimatedPadding(
          padding: MediaQuery.viewInsetsOf(context) +
              const EdgeInsets.symmetric(horizontal: 28, vertical: 24),
          duration: const Duration(milliseconds: 100),
          curve: Curves.decelerate,
          child: Center(
            child: ConstrainedBox(
              // Same width envelope as Material's AlertDialog.
              constraints: const BoxConstraints(minWidth: 280, maxWidth: 560),
              child: IntrinsicWidth(
                // Material ancestor for ink/text-field content,
                // scoped to the body only (transparency paints
                // nothing; the Glass fill is the surface).
                child: Material(
                  type: MaterialType.transparency,
                  child: Glass(
                    blur: true,
                    // v27.42: brighter emphasis fill so the body
                    // text keeps high contrast over the blurred
                    // backdrop (Mohamed: dialog text was hard
                    // to read on the clear fill).
                    emphasis: true,
                    radius: GlassTokens.radiusDialog,
                    tint: isDark ? GlassTokens.dialogTint : null,
                    padding: const EdgeInsets.fromLTRB(22, 20, 22, 14),
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        if (title != null) ...[
                          DefaultTextStyle(
                            style: text.titleLarge!
                                .copyWith(fontWeight: FontWeight.w800),
                            child: title!,
                          ),
                          const SizedBox(height: 12),
                        ],
                        // Content is laid out exactly like
                        // AlertDialog's default (non-scrollable):
                        // bounded by the dialog, no extra scroll
                        // view, so SizedBox/ListView/TextField
                        // contents keep their sizing behavior.
                        if (content != null)
                          DefaultTextStyle(
                            // v27.42: dialog body text bigger,
                            // heavier, full-strength color — the
                            // title read fine, the body did not.
                            style: text.bodyMedium!.copyWith(
                              fontSize: 15.5,
                              height: 1.45,
                              fontWeight: FontWeight.w600,
                              color: isDark
                                  ? Colors.white
                                  : LiquidPalette.textPrimary,
                            ),
                            child: content!,
                          ),
                        if (actions.isNotEmpty) ...[
                          const SizedBox(height: 16),
                          // v27.42: every dialog action is a real
                          // pill — «No»/cancel a clear-glass pill
                          // with dark text (it used to be bare
                          // text, barely visible), confirm a
                          // filled blue pill. Central theme so
                          // all 50+ call sites inherit; explicit
                          // per-button styles still win.
                          Theme(
                            data: theme.copyWith(
                              textButtonTheme: TextButtonThemeData(
                                style: TextButton.styleFrom(
                                  foregroundColor: isDark
                                      ? Colors.white
                                      : LiquidPalette.textPrimary,
                                  backgroundColor: isDark
                                      ? Colors.white.withValues(alpha: 0.12)
                                      : Colors.white.withValues(alpha: 0.55),
                                  padding: const EdgeInsets.symmetric(
                                      horizontal: 20, vertical: 10),
                                  shape: StadiumBorder(
                                    side: BorderSide(
                                      color: isDark
                                          ? Colors.white.withValues(alpha: 0.35)
                                          : Colors.white.withValues(alpha: 0.9),
                                    ),
                                  ),
                                  textStyle: const TextStyle(
                                    fontSize: 15,
                                    fontWeight: FontWeight.w700,
                                  ),
                                ),
                              ),
                              filledButtonTheme: FilledButtonThemeData(
                                style: FilledButton.styleFrom(
                                  padding: const EdgeInsets.symmetric(
                                      horizontal: 22, vertical: 10),
                                  shape: const StadiumBorder(),
                                  textStyle: const TextStyle(
                                    fontSize: 15,
                                    fontWeight: FontWeight.w700,
                                  ),
                                ),
                              ),
                            ),
                            child: OverflowBar(
                              alignment: MainAxisAlignment.end,
                              spacing: 8,
                              overflowAlignment: OverflowBarAlignment.end,
                              children: actions,
                            ),
                          ),
                        ],
                      ],
                    ),
                  ),
                ),
              ),
            ),
          ),
        ),
      ],
    );
  }
}

/// [GlassDialog] under the name the 46 former AlertDialog call
/// sites use, so the conversion is a pure rename with identical
/// parameters and behavior.
class GlassAlertDialog extends GlassDialog {
  const GlassAlertDialog({
    super.key,
    super.title,
    super.content,
    super.actions,
  });
}

/// Shows a [GlassDialog] with the Apple barrier (black .20 +
/// sigma-20 backdrop blur of the whole app behind it).
///
/// Uses the nearest navigator (useRootNavigator: false) so the dialog
/// and any Navigator.pop from its actions target the SAME navigator —
/// popping the wrong (root) navigator used to leave a black screen.
Future<T?> showGlassDialog<T>({
  required BuildContext context,
  Widget? title,
  required Widget content,
  List<Widget> actions = const [],
  bool barrierDismissible = true,
}) {
  return showDialog<T>(
    context: context,
    barrierDismissible: barrierDismissible,
    barrierColor: GlassTokens.dialogBarrier,
    useRootNavigator: false,
    builder: (ctx) => GlassDialog(
      title: title,
      content: content,
      actions: actions,
    ),
  );
}

/// Shows a glass bottom sheet with the same Apple presentation as
/// [showGlassDialog]: the whole app behind the sheet blurs
/// (sigma 20) over the light black .20 barrier.
///
/// The blur layer overflows upward beyond the sheet bounds
/// (Stack clip none, IgnorePointer), so the sheet keeps its
/// natural size, drag-to-dismiss and barrier-tap behavior while
/// the backdrop above it is blurred like a system sheet.
Future<T?> showGlassBottomSheet<T>({
  required BuildContext context,
  required WidgetBuilder builder,
  bool isScrollControlled = false,
}) {
  return showModalBottomSheet<T>(
    context: context,
    isScrollControlled: isScrollControlled,
    backgroundColor: Colors.transparent,
    barrierColor: GlassTokens.dialogBarrier,
    builder: (ctx) => Stack(
      clipBehavior: Clip.none,
      children: [
        Positioned(
          left: 0,
          right: 0,
          top: -MediaQuery.sizeOf(ctx).height,
          bottom: 0,
          child: IgnorePointer(
            child: BackdropFilter(
              filter: ImageFilter.blur(
                sigmaX: GlassTokens.dialogBackdropSigma,
                sigmaY: GlassTokens.dialogBackdropSigma,
              ),
              child: const ColoredBox(color: Color(0x38071426)),
            ),
          ),
        ),
        builder(ctx),
      ],
    ),
  );
}
