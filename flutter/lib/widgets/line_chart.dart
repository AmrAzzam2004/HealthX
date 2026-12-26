import 'dart:math' as math;

import 'package:material_ui/material_ui.dart';

class ChartSeries {
  const ChartSeries(this.label, this.values, this.color);
  final String label;
  final List<double?> values; // null = no reading at that point
  final Color color;
}

/// Simple line chart: each series is scaled to its own range (like the
/// dashboard's separate axes), with a grid, a legend and optional x labels.
class LineChart extends StatelessWidget {
  const LineChart({super.key, required this.series, this.xLabels = const [], this.height = 200, this.showLegend = true});
  final List<ChartSeries> series;
  final List<String> xLabels;
  final double height;
  final bool showLegend;

  @override
  Widget build(BuildContext context) {
    final hasData = series.any((s) => s.values.whereType<double>().isNotEmpty);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        if (showLegend)
          Wrap(
            spacing: 14,
            children: [
              for (final s in series)
                Row(mainAxisSize: MainAxisSize.min, children: [
                  Container(width: 14, height: 4, color: s.color),
                  const SizedBox(width: 4),
                  Text(s.label, style: const TextStyle(fontSize: 12)),
                ]),
            ],
          ),
        const SizedBox(height: 8),
        SizedBox(
          height: height,
          width: double.infinity,
          child: hasData
              ? CustomPaint(painter: _LineChartPainter(series, xLabels))
              : const Center(child: Text('No data yet', style: TextStyle(color: Colors.grey))),
        ),
      ],
    );
  }
}

class _LineChartPainter extends CustomPainter {
  _LineChartPainter(this.series, this.xLabels);
  final List<ChartSeries> series;
  final List<String> xLabels;

  @override
  void paint(Canvas canvas, Size size) {
    final bottom = xLabels.isEmpty ? 0.0 : 18.0;
    final chart = Rect.fromLTWH(0, 4, size.width, size.height - 8 - bottom);

    final grid = Paint()
      ..color = const Color(0xFFE5E7EB)
      ..strokeWidth = 1;
    for (var i = 0; i <= 4; i++) {
      final y = chart.top + chart.height * i / 4;
      canvas.drawLine(Offset(chart.left, y), Offset(chart.right, y), grid);
    }

    for (final s in series) {
      final values = s.values.whereType<double>();
      if (values.isEmpty) continue;
      var lo = values.reduce(math.min), hi = values.reduce(math.max);
      final pad = hi == lo ? 1.0 : (hi - lo) * 0.1;
      lo -= pad;
      hi += pad;
      final n = s.values.length;
      Offset point(int i, double v) => Offset(
            chart.left + (n == 1 ? chart.width / 2 : chart.width * i / (n - 1)),
            chart.bottom - (v - lo) / (hi - lo) * chart.height,
          );

      final line = Paint()
        ..color = s.color
        ..strokeWidth = 2
        ..style = PaintingStyle.stroke
        ..strokeJoin = StrokeJoin.round;
      final path = Path();
      var penDown = false;
      for (var i = 0; i < n; i++) {
        final v = s.values[i];
        if (v == null) {
          penDown = false;
          continue;
        }
        final p = point(i, v);
        penDown ? path.lineTo(p.dx, p.dy) : path.moveTo(p.dx, p.dy);
        penDown = true;
      }
      canvas.drawPath(path, line);
      if (n <= 30) {
        final dot = Paint()..color = s.color;
        for (var i = 0; i < n; i++) {
          if (s.values[i] != null) canvas.drawCircle(point(i, s.values[i]!), 3, dot);
        }
      }
    }

    if (xLabels.isNotEmpty) {
      final step = math.max(1, (xLabels.length / 4).ceil());
      for (var i = 0; i < xLabels.length; i += step) {
        final tp = TextPainter(
          text: TextSpan(text: xLabels[i], style: const TextStyle(fontSize: 10, color: Colors.black54)),
          textDirection: TextDirection.ltr,
        )..layout();
        final x = xLabels.length == 1 ? chart.width / 2 : chart.width * i / (xLabels.length - 1);
        tp.paint(canvas, Offset((x - tp.width / 2).clamp(0, size.width - tp.width), size.height - 14));
      }
    }
  }

  @override
  bool shouldRepaint(_LineChartPainter old) => old.series != series || old.xLabels != xLabels;
}
