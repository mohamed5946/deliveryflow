import 'package:flutter/material.dart';

import 'design_system.dart';

/// v27.43: first-run animation warm-up.
///
/// Mohamed's report: the first animation after opening the app
/// stutters, then everything is smooth. That is first-use cost —
/// backdrop blur, glass gradients, soft shadows and the rim
/// painter compiling/rasterizing for the first time mid-animation.
///
/// This widget renders one tiny glass surface of each kind
/// (blurred floating glass, plain card, emphasis dialog glass)
/// just offscreen for a few frames right after the first frame,
/// then removes itself. First frame is never blocked and nothing
/// visible changes; by the time the user opens a dialog or
/// switches tabs, the expensive paths are already warm.
class GlassWarmUp extends StatefulWidget {
  const GlassWarmUp({super.key});

  @override
  State<GlassWarmUp> createState() => _GlassWarmUpState();
}

class _GlassWarmUpState extends State<GlassWarmUp> {
  bool _done = false;
  int _frames = 0;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback(_tick);
  }

  void _tick(Duration _) {
    if (!mounted || _done) return;
    _frames++;
    if (_frames >= 3) {
      setState(() => _done = true);
    } else {
      WidgetsBinding.instance.addPostFrameCallback(_tick);
    }
  }

  @override
  Widget build(BuildContext context) {
    if (_done) return const SizedBox.shrink();
    return Positioned(
      left: -240,
      top: -240,
      child: IgnorePointer(
        child: ExcludeSemantics(
          child: SizedBox(
            width: 200,
            height: 200,
            child: Stack(
              children: const [
                // Floating blurred glass (nav pill / sheet path).
                Positioned(
                  left: 0,
                  top: 0,
                  child: SizedBox(
                    width: 120,
                    height: 56,
                    child: Glass(blur: true, child: SizedBox.expand()),
                  ),
                ),
                // Plain in-flow card (fill + shadow + rim path).
                Positioned(
                  left: 0,
                  top: 64,
                  child: SizedBox(
                    width: 120,
                    height: 56,
                    child: GlassCard(child: SizedBox.expand()),
                  ),
                ),
                // Emphasis dialog glass path.
                Positioned(
                  left: 0,
                  top: 128,
                  child: SizedBox(
                    width: 120,
                    height: 56,
                    child: Glass(
                      blur: true,
                      emphasis: true,
                      radius: 30,
                      child: SizedBox.expand(),
                    ),
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
