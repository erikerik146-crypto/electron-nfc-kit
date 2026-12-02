import 'package:flutter/material.dart';

/// Ikon NFC dengan gelombang membesar, tanda aplikasi siap menunggu tag.
class NfcPulse extends StatefulWidget {
  const NfcPulse({super.key, this.size = 200});
  final double size;
  @override
  State<NfcPulse> createState() => _NfcPulseState();
}

class _NfcPulseState extends State<NfcPulse>
    with SingleTickerProviderStateMixin {
  late final AnimationController _c = AnimationController(
      vsync: this, duration: const Duration(milliseconds: 2400))
    ..repeat();

  @override
  void dispose() {
    _c.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final color = Theme.of(context).colorScheme.primary;
    return SizedBox(
      width: widget.size,
      height: widget.size,
      child: AnimatedBuilder(
        animation: _c,
        builder: (_, __) => CustomPaint(
          painter: _PulsePainter(color, _c.value),
          child: Center(
            child: Container(
              width: widget.size * 0.38,
              height: widget.size * 0.38,
              decoration: BoxDecoration(color: color, shape: BoxShape.circle),
              child: Icon(Icons.nfc,
                  color: Colors.white, size: widget.size * 0.2),
            ),
          ),
        ),
      ),
    );
  }
}

class _PulsePainter extends CustomPainter {
  _PulsePainter(this.color, this.t);
  final Color color;
  final double t;

  @override
  void paint(Canvas canvas, Size s) {
    final c = s.center(Offset.zero);
    for (var i = 0; i < 3; i++) {
      final p = (t + i / 3) % 1.0;
      final r = s.width * (0.19 + 0.31 * p);
      canvas.drawCircle(
          c,
          r,
          Paint()
            ..color = color.withValues(alpha: 0.35 * (1 - p))
            ..style = PaintingStyle.stroke
            ..strokeWidth = 3);
    }
  }

  @override
  bool shouldRepaint(_PulsePainter o) => o.t != t;
}
