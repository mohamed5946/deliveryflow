import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import 'design_system.dart';

/// DeliveryFlow adaptation of Mohamed's tactile 3D inbox buttons.
///
/// Only the claymorphic depth/motion language is reused. Every widget
/// here is bound to a real DeliveryFlow action by its caller, exposes
/// button semantics, keeps a 48dp target where it is itself tappable,
/// and becomes still when the platform asks for reduced motion.
BoxDecoration _clayDecoration(BuildContext context,
    {double radius = 18, bool pressed = false, Color? tint}) {
  final dark = Theme.of(context).brightness == Brightness.dark;
  return BoxDecoration(
    borderRadius: BorderRadius.circular(radius),
    gradient: LinearGradient(
      begin: Alignment.topCenter,
      end: Alignment.bottomCenter,
      colors: dark
          ? [
              tint ?? const Color(0xFF26344D),
              tint ?? const Color(0xFF182338),
            ]
          : [
              tint ?? Colors.white,
              tint ?? const Color(0xFFE9F0FB),
            ],
    ),
    border: Border.all(
      color: dark
          ? Colors.white.withValues(alpha: 0.14)
          : Colors.white.withValues(alpha: 0.94),
      width: 1.2,
    ),
    boxShadow: pressed
        ? [
            BoxShadow(
              color:
                  const Color(0xFF6780B2).withValues(alpha: dark ? 0.18 : 0.24),
              blurRadius: 8,
              offset: const Offset(0, 3),
            ),
          ]
        : [
            BoxShadow(
              color:
                  const Color(0xFF6780B2).withValues(alpha: dark ? 0.22 : 0.34),
              blurRadius: 18,
              spreadRadius: -4,
              offset: const Offset(0, 9),
            ),
            BoxShadow(
              color: Colors.white.withValues(alpha: dark ? 0.04 : 0.9),
              blurRadius: 8,
              offset: const Offset(-2, -2),
            ),
          ],
  );
}

/// Raised clay icon used inside an existing settings inner card. The
/// surrounding card owns the tap, so this is deliberately not a second
/// nested button; semantics stay on the real row action.
class TactileIconChip extends StatelessWidget {
  const TactileIconChip({super.key, required this.icon, this.color});

  final IconData icon;
  final Color? color;

  @override
  Widget build(BuildContext context) {
    return ExcludeSemantics(
      child: Container(
        width: 40,
        height: 40,
        decoration: _clayDecoration(context, radius: 14),
        child: Icon(icon, size: 22, color: color ?? LiquidPalette.primaryBlue),
      ),
    );
  }
}

/// Mark-all-read pill adapted from the inbox library, with a real
/// unread count and a short check-pop after the caller completes.
class TactileMarkAllReadButton extends StatefulWidget {
  const TactileMarkAllReadButton({
    super.key,
    required this.label,
    required this.unreadCount,
    required this.onPressed,
  });

  final String label;
  final int unreadCount;
  final Future<void> Function() onPressed;

  @override
  State<TactileMarkAllReadButton> createState() =>
      _TactileMarkAllReadButtonState();
}

class _TactileMarkAllReadButtonState extends State<TactileMarkAllReadButton> {
  bool _pressed = false;
  bool _done = false;
  bool _busy = false;

  Future<void> _tap() async {
    if (_busy) return;
    setState(() => _busy = true);
    await widget.onPressed();
    if (!mounted) return;
    setState(() {
      _busy = false;
      _done = true;
    });
  }

  @override
  Widget build(BuildContext context) {
    final reduced = MediaQuery.disableAnimationsOf(context);
    return Semantics(
      button: true,
      label: widget.label,
      child: GestureDetector(
        onTapDown: (_) => setState(() => _pressed = true),
        onTapCancel: () => setState(() => _pressed = false),
        onTapUp: (_) => setState(() => _pressed = false),
        onTap: _tap,
        child: AnimatedScale(
          scale: _pressed && !reduced ? 0.96 : 1,
          duration: reduced ? Duration.zero : const Duration(milliseconds: 140),
          curve: Curves.easeOut,
          child: Container(
            constraints: const BoxConstraints(minHeight: 48),
            margin: const EdgeInsets.symmetric(vertical: 4),
            padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
            decoration:
                _clayDecoration(context, radius: 999, pressed: _pressed),
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                AnimatedSwitcher(
                  duration: reduced
                      ? Duration.zero
                      : const Duration(milliseconds: 220),
                  child: Icon(
                    _done
                        ? Icons.check_circle_rounded
                        : Icons.mark_email_read_rounded,
                    key: ValueKey(_done),
                    size: 22,
                    color: _done
                        ? const Color(0xFF059669)
                        : LiquidPalette.primaryBlue,
                  ),
                ),
                const SizedBox(width: 8),
                Text(widget.label,
                    style: const TextStyle(fontWeight: FontWeight.w700)),
                if (!_done && widget.unreadCount > 0) ...[
                  const SizedBox(width: 8),
                  Container(
                    padding:
                        const EdgeInsets.symmetric(horizontal: 7, vertical: 2),
                    decoration: BoxDecoration(
                      color: LiquidPalette.primaryBlue,
                      borderRadius: BorderRadius.circular(999),
                    ),
                    child: Text('${widget.unreadCount}',
                        style: const TextStyle(
                            color: Colors.white,
                            fontSize: 12,
                            fontWeight: FontWeight.w800)),
                  ),
                ],
              ],
            ),
          ),
        ),
      ),
    );
  }
}

/// Swipe-to-archive reveal adapted from the library. The Dismissible
/// owns the gesture/action; this is its tactile archive surface.
class TactileArchiveSwipeBackground extends StatelessWidget {
  const TactileArchiveSwipeBackground({super.key, required this.label});

  final String label;

  @override
  Widget build(BuildContext context) {
    final dark = Theme.of(context).brightness == Brightness.dark;
    return Container(
      alignment: AlignmentDirectional.centerEnd,
      padding: const EdgeInsets.symmetric(horizontal: 20),
      decoration: BoxDecoration(
        gradient: LinearGradient(
          colors: dark
              ? const [Color(0xFF064E3B), Color(0xFF065F46)]
              : const [Color(0xFFD1FAE5), Color(0xFFA7F3D0)],
        ),
        borderRadius: BorderRadius.circular(24),
        boxShadow: [
          BoxShadow(
            color: const Color(0xFF059669).withValues(alpha: 0.25),
            blurRadius: 16,
            offset: const Offset(0, 6),
          ),
        ],
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          const Icon(Icons.archive_rounded, color: Color(0xFF059669), size: 26),
          const SizedBox(width: 8),
          Text(label,
              style: const TextStyle(
                  color: Color(0xFF065F46), fontWeight: FontWeight.w800)),
        ],
      ),
    );
  }
}

/// Hold-to-delete adapted from the library for irreversible actions.
/// A short tap does nothing; holding fills the button, then fires once.
/// Reduced-motion users get the same hold protection without scale.
class TactileHoldDeleteButton extends StatefulWidget {
  const TactileHoldDeleteButton({
    super.key,
    required this.label,
    required this.holdLabel,
    required this.onConfirmed,
  });

  final String label;
  final String holdLabel;
  final VoidCallback onConfirmed;

  @override
  State<TactileHoldDeleteButton> createState() =>
      _TactileHoldDeleteButtonState();
}

class _TactileHoldDeleteButtonState extends State<TactileHoldDeleteButton>
    with SingleTickerProviderStateMixin {
  late final AnimationController _hold = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 1100),
    reverseDuration: const Duration(milliseconds: 260),
  );
  bool _fired = false;

  @override
  void initState() {
    super.initState();
    _hold.addStatusListener((status) {
      if (status == AnimationStatus.completed && !_fired) {
        _fired = true;
        HapticFeedback.mediumImpact();
        widget.onConfirmed();
      }
    });
  }

  @override
  void dispose() {
    _hold.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final reduced = MediaQuery.disableAnimationsOf(context);
    return Semantics(
      button: true,
      label: widget.holdLabel,
      child: GestureDetector(
        onTapDown: (_) => _hold.forward(),
        onTapUp: (_) {
          if (!_fired) _hold.reverse();
        },
        onTapCancel: () {
          if (!_fired) _hold.reverse();
        },
        child: AnimatedBuilder(
          animation: _hold,
          builder: (context, _) {
            final t = _hold.value;
            return Transform.scale(
              scale: reduced ? 1 : 1 - (0.03 * t),
              child: Container(
                constraints: const BoxConstraints(minHeight: 52, minWidth: 168),
                clipBehavior: Clip.antiAlias,
                decoration:
                    _clayDecoration(context, radius: 999, pressed: t > 0),
                child: Stack(
                  alignment: Alignment.center,
                  children: [
                    Positioned.fill(
                      child: FractionallySizedBox(
                        alignment: AlignmentDirectional.centerStart,
                        widthFactor: t,
                        child: const DecoratedBox(
                          decoration: BoxDecoration(
                            gradient: LinearGradient(colors: [
                              Color(0xFFDC2626),
                              Color(0xFFE11D48),
                            ]),
                          ),
                        ),
                      ),
                    ),
                    Padding(
                      padding: const EdgeInsets.symmetric(
                          horizontal: 18, vertical: 12),
                      child: Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Icon(Icons.delete_forever_rounded,
                              color: t > 0.45
                                  ? Colors.white
                                  : const Color(0xFFDC2626)),
                          const SizedBox(width: 8),
                          Flexible(
                            child: Text(
                              t == 0 ? widget.label : widget.holdLabel,
                              softWrap: true,
                              textAlign: TextAlign.center,
                              style: TextStyle(
                                color: t > 0.45
                                    ? Colors.white
                                    : const Color(0xFFDC2626),
                                fontWeight: FontWeight.w800,
                              ),
                            ),
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
              ),
            );
          },
        ),
      ),
    );
  }
}
