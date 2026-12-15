import 'dart:math';

import 'package:flutter/material.dart';

import '../theme/tamam_theme.dart';

/// Traditional Arabic lettering where the phone has it; otherwise its default.
const arabicFonts = ['Noto Naskh Arabic', 'Geeza Pro'];

/// An eight-pointed star, the base of the pattern and the app's check mark.
Path starPath(Offset center, double radius) {
  // Two overlapping squares meet at this fraction of the outer radius.
  final inner = radius * cos(pi / 4) / cos(pi / 8);
  final path = Path();
  for (var i = 0; i < 16; i++) {
    final reach = i.isEven ? radius : inner;
    final angle = i * pi / 8 - pi / 2;
    final point = center + Offset(cos(angle), sin(angle)) * reach;
    i == 0 ? path.moveTo(point.dx, point.dy) : path.lineTo(point.dx, point.dy);
  }
  return path..close();
}

class StarPainter extends CustomPainter {
  const StarPainter({this.fill, this.stroke});

  final Color? fill;
  final Color? stroke;

  @override
  void paint(Canvas canvas, Size size) {
    final star = starPath(size.center(Offset.zero), size.shortestSide / 2);
    if (fill != null) canvas.drawPath(star, Paint()..color = fill!);
    if (stroke != null) {
      canvas.drawPath(
        star,
        Paint()
          ..color = stroke!
          ..style = PaintingStyle.stroke
          ..strokeWidth = 1.5,
      );
    }
  }

  @override
  bool shouldRepaint(StarPainter old) =>
      fill != old.fill || stroke != old.stroke;
}

/// Stars that touch at their points, leaving crosses between them.
class _LatticePainter extends CustomPainter {
  const _LatticePainter(this.color);

  final Color color;

  static const _step = 52.0;

  @override
  void paint(Canvas canvas, Size size) {
    canvas.clipRect(Offset.zero & size);
    final paint = Paint()
      ..color = color
      ..style = PaintingStyle.stroke
      ..strokeWidth = 0.8;
    // Centered, so both edges of the screen cut the pattern equally.
    final start = size.width / 2 % _step - _step;
    for (var x = start; x < size.width + _step; x += _step) {
      for (var y = 0.0; y < size.height + _step; y += _step) {
        canvas.drawPath(starPath(Offset(x, y), _step / 2), paint);
      }
    }
  }

  @override
  bool shouldRepaint(_LatticePainter old) => color != old.color;
}

/// A pointed mihrab arch around its child. With [stops], the prayers of the
/// day sit along it as stars and gold fills the line as the day passes.
class ArchPainter extends CustomPainter {
  const ArchPainter({
    required this.gold,
    this.stops = 0,
    this.completed = const {},
    this.next,
    this.progress,
  });

  final Color gold;
  final int stops;
  final Set<int> completed;
  final int? next;

  /// Position between the first stop (0) and the last (stops - 1).
  final double? progress;

  static double _along(double stop, int stops) =>
      0.07 + 0.86 * stop / (stops - 1);

  @override
  void paint(Canvas canvas, Size size) {
    final w = size.width;
    final spring = min(w * 0.52, size.height * 0.7);
    final arch = Path()
      ..moveTo(0, size.height)
      ..lineTo(0, spring)
      ..cubicTo(0, spring * 0.42, w * 0.35, spring * 0.34, w / 2, 0)
      ..cubicTo(w * 0.65, spring * 0.34, w, spring * 0.42, w, spring)
      ..lineTo(w, size.height);
    // A quiet, darker niche keeps the lettering clear of the pattern.
    canvas.drawPath(
      Path.from(arch)..close(),
      Paint()..color = const Color(0xFF04150F).withValues(alpha: 0.42),
    );
    final line = Paint()
      ..color = gold.withValues(alpha: stops == 0 ? 0.9 : 0.35)
      ..style = PaintingStyle.stroke
      ..strokeJoin = StrokeJoin.round
      ..strokeWidth = 1.5;
    canvas.drawPath(Path.from(arch)..close(), line);
    if (stops < 2) return;

    final metric = arch.computeMetrics().first;
    Offset at(double stop) => metric
        .getTangentForOffset(metric.length * _along(stop, stops))!
        .position;
    if (progress != null) {
      canvas.drawPath(
        metric.extractPath(0, metric.length * _along(progress!, stops)),
        line
          ..color = gold
          ..strokeWidth = 2.5,
      );
    }
    for (var i = 0; i < stops; i++) {
      final center = at(i.toDouble());
      final isNext = i == next;
      if (isNext) {
        canvas.drawCircle(
          center,
          20,
          Paint()..color = gold.withValues(alpha: 0.16),
        );
      }
      final star = starPath(center, isNext ? 12 : 9);
      canvas.drawPath(
        star,
        Paint()..color = completed.contains(i) ? gold : const Color(0xFF08271D),
      );
      canvas.drawPath(
        star,
        Paint()
          ..color = gold
          ..style = PaintingStyle.stroke
          ..strokeWidth = 1.5,
      );
    }
  }

  @override
  bool shouldRepaint(ArchPainter old) => true;
}

/// The emerald top of a page, drawn behind the status bar.
class HeroPanel extends StatelessWidget {
  const HeroPanel({super.key, required this.child});

  final Widget child;

  @override
  Widget build(BuildContext context) {
    final colors = context.tamam;
    return ColoredBox(
      color: colors.hero,
      child: CustomPaint(
        painter: _LatticePainter(colors.gold.withValues(alpha: 0.11)),
        child: Padding(
          padding: EdgeInsets.fromLTRB(
            20,
            MediaQuery.paddingOf(context).top + 20,
            20,
            24,
          ),
          child: Center(
            heightFactor: 1,
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 520),
              child: SizedBox(width: double.infinity, child: child),
            ),
          ),
        ),
      ),
    );
  }
}

/// Decorative Arabic lettering. Screen readers get the English text beside it.
class ArabicText extends StatelessWidget {
  const ArabicText(this.text, {super.key, required this.size});

  final String text;
  final double size;

  @override
  Widget build(BuildContext context) => ExcludeSemantics(
    child: FittedBox(
      fit: BoxFit.scaleDown,
      child: Text(
        text,
        textDirection: TextDirection.rtl,
        style: TextStyle(
          color: context.tamam.gold,
          fontSize: size,
          height: 1.4,
          fontFamilyFallback: arabicFonts,
        ),
      ),
    ),
  );
}
