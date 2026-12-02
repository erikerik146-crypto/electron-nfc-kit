import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

/// Lingkaran hijau yang membesar lalu centang tergambar, seperti NFC Tools.
class AnimatedCheck extends StatefulWidget {
  const AnimatedCheck({super.key, this.size = 96, this.color});
  final double size;
  final Color? color;
  @override
  State<AnimatedCheck> createState() => _AnimatedCheckState();
}

class _AnimatedCheckState extends State<AnimatedCheck>
    with SingleTickerProviderStateMixin {
  late final AnimationController _c = AnimationController(
      vsync: this, duration: const Duration(milliseconds: 700))
    ..forward();

  @override
  void dispose() {
    _c.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final color = widget.color ?? const Color(0xFF2E9E5B);
    return AnimatedBuilder(
      animation: _c,
      builder: (_, __) {
        final pop = Curves.elasticOut.transform((_c.value / 0.55).clamp(0, 1));
        final tick = Curves.easeOut.transform(((_c.value - 0.4) / 0.6).clamp(0, 1));
        return SizedBox(
          width: widget.size,
          height: widget.size,
          child: CustomPaint(painter: _CheckPainter(color, pop, tick)),
        );
      },
    );
  }
}

class _CheckPainter extends CustomPainter {
  _CheckPainter(this.color, this.pop, this.tick);
  final Color color;
  final double pop, tick;

  @override
  void paint(Canvas canvas, Size s) {
    final c = s.center(Offset.zero);
    canvas.drawCircle(c, s.width / 2 * pop, Paint()..color = color);
    final p1 = Offset(s.width * 0.28, s.height * 0.52);
    final p2 = Offset(s.width * 0.44, s.height * 0.67);
    final p3 = Offset(s.width * 0.72, s.height * 0.35);
    final path = Path()..moveTo(p1.dx, p1.dy);
    const split = 0.35;
    if (tick <= split) {
      path.lineTo(Offset.lerp(p1, p2, tick / split)!.dx,
          Offset.lerp(p1, p2, tick / split)!.dy);
    } else {
      final q = Offset.lerp(p2, p3, (tick - split) / (1 - split))!;
      path
        ..lineTo(p2.dx, p2.dy)
        ..lineTo(q.dx, q.dy);
    }
    canvas.drawPath(
        path,
        Paint()
          ..color = Colors.white
          ..style = PaintingStyle.stroke
          ..strokeWidth = s.width * 0.09
          ..strokeCap = StrokeCap.round
          ..strokeJoin = StrokeJoin.round);
  }

  @override
  bool shouldRepaint(_CheckPainter o) => o.pop != pop || o.tick != tick;
}

/// Tampilkan animasi berhasil di tengah layar, hilang sendiri atau saat disentuh.
Future<void> showSuccessAnimation(BuildContext context, String message) {
  HapticFeedback.mediumImpact();
  final timer = Timer(const Duration(milliseconds: 1800), () {
    if (context.mounted) Navigator.of(context, rootNavigator: true).maybePop();
  });
  return showDialog<void>(
    context: context,
    barrierColor: Colors.black54,
    builder: (ctx) => Dialog(
      backgroundColor: Theme.of(ctx).colorScheme.surface,
      child: Padding(
        padding: const EdgeInsets.fromLTRB(32, 28, 32, 24),
        child: Column(mainAxisSize: MainAxisSize.min, children: [
          const AnimatedCheck(),
          const SizedBox(height: 20),
          Text(message,
              textAlign: TextAlign.center,
              style: Theme.of(ctx).textTheme.titleMedium),
        ]),
      ),
    ),
  ).whenComplete(timer.cancel);
}
