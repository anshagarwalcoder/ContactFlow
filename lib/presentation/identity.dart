part of 'app.dart';

/// The same print sits behind the launch mark, directory and profile.
class InkPanel extends StatelessWidget {
  final Widget child;
  final double radius;
  const InkPanel({super.key, required this.child, this.radius = 26});
  @override
  Widget build(BuildContext context) => ClipRRect(
    borderRadius: BorderRadius.circular(radius),
    child: DecoratedBox(
      decoration: const BoxDecoration(
        gradient: LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: [Color(0xff231852), Color(0xff5437c5), Color(0xff8064ee)],
          stops: [0, .65, 1],
        ),
      ),
      child: CustomPaint(painter: const _Lines(), child: child),
    ),
  );
}

class _Lines extends CustomPainter {
  const _Lines();
  @override
  void paint(Canvas canvas, Size size) {
    final pen = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1.0;
    for (int i = 0; i < 22; i++) {
      final y = size.height * (.22 + .036 * i);
      pen.color = Colors.white.withValues(alpha: .045 + i * .004);
      final path = Path()
        ..moveTo(size.width * .26, size.height + 25)
        ..cubicTo(
          size.width * .8,
          size.height * 1.07,
          size.width * .62,
          y - 42,
          size.width + 20,
          y - 70,
        );
      canvas.drawPath(path, pen);
    }
  }

  @override
  bool shouldRepaint(_Lines old) => false;
}

class Brand extends StatelessWidget {
  final double size;
  final double spread;
  const Brand({super.key, this.size = 34, this.spread = 1});
  @override
  Widget build(BuildContext context) => SizedBox.square(
    dimension: size,
    child: Stack(
      alignment: Alignment.center,
      children: [
        Transform.translate(
          offset: Offset(-size * .09 * spread, -size * .09 * spread),
          child: Transform.rotate(
            angle: -.22 * spread,
            child: tile(const Color(0xffb8fbdb)),
          ),
        ),
        Transform.translate(
          offset: Offset(size * .08 * spread, size * .07 * spread),
          child: tile(
            Colors.white,
            Icon(
              Icons.person_rounded,
              size: size * .55,
              color: const Color(0xff5a3ad2),
            ),
          ),
        ),
      ],
    ),
  );
  Widget tile(Color color, [Widget? child]) => Container(
    width: size * .74,
    height: size * .74,
    decoration: BoxDecoration(
      color: color,
      borderRadius: BorderRadius.circular(size * .20),
    ),
    child: child,
  );
}

class Intro extends StatefulWidget {
  final Widget child;
  const Intro({super.key, required this.child});
  @override
  State<Intro> createState() => _IntroState();
}

class _IntroState extends State<Intro> with SingleTickerProviderStateMixin {
  late final AnimationController motion = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 1550),
  );
  @override
  void initState() {
    super.initState();
    motion.forward();
  }

  @override
  void dispose() {
    motion.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    if (MediaQuery.disableAnimationsOf(context)) return widget.child;
    return AnimatedBuilder(
      animation: motion,
      child: widget.child,
      builder: (context, child) {
        final t = motion.value;
        final enter = Curves.easeOutBack.transform((t / .48).clamp(0, 1));
        final text = Curves.easeOut.transform(((t - .23) / .32).clamp(0, 1));
        final exit = Curves.easeInOut.transform(((t - .76) / .24).clamp(0, 1));
        return Stack(
          fit: StackFit.expand,
          children: [
            child!,
            if (t < 1)
              AbsorbPointer(
                child: Opacity(
                  opacity: 1 - exit,
                  child: InkPanel(
                    radius: 0,
                    child: Center(
                      child: ConstrainedBox(
                        constraints: const BoxConstraints(maxWidth: 360),
                        child: FittedBox(
                          fit: BoxFit.scaleDown,
                          child: Column(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              Transform.scale(
                                scale: enter,
                                child: Transform.rotate(
                                  angle: (1 - enter) * -.4,
                                  child: Brand(size: 108, spread: enter),
                                ),
                              ),
                              const SizedBox(height: 22),
                              Opacity(
                                opacity: text,
                                child: Transform.translate(
                                  offset: Offset(0, 16 * (1 - text)),
                                  child: const Text(
                                    'ContactFlow',
                                    style: TextStyle(
                                      decoration: TextDecoration.none,
                                      fontFamily: 'Roboto',
                                      fontWeight: FontWeight.w800,
                                      fontSize: 37,
                                      color: Colors.white,
                                      letterSpacing: -1.4,
                                    ),
                                  ),
                                ),
                              ),
                              const SizedBox(height: 24),
                              SizedBox(
                                width: 92,
                                child: LinearProgressIndicator(
                                  value: (t / .76).clamp(0, 1),
                                  minHeight: 3,
                                  color: const Color(0xffb8fbdb),
                                  backgroundColor: Colors.white24,
                                  borderRadius: BorderRadius.circular(4),
                                ),
                              ),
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
      },
    );
  }
}
