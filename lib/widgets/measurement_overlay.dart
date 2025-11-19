import 'package:flutter/material.dart';
import '../models/measurement.dart';

/// Overlay widget that handles measurement drawing and interaction
class MeasurementOverlay extends StatelessWidget {
  final Size imageSize;
  final List<Measurement> measurements;
  final MeasurementType? activeTool;
  final List<MeasurementPoint> currentPoints;
  final Function(Offset) onTap;
  final VoidCallback? onComplete;
  final VoidCallback? onCancel;

  const MeasurementOverlay({
    super.key,
    required this.imageSize,
    required this.measurements,
    this.activeTool,
    required this.currentPoints,
    required this.onTap,
    this.onComplete,
    this.onCancel,
  });

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      onTapDown: (details) {
        if (activeTool != null) {
          onTap(details.localPosition);
        }
      },
      child: CustomPaint(
        size: imageSize,
        painter: MeasurementPainter(
          measurements: measurements,
          activeTool: activeTool,
          currentPoints: currentPoints,
        ),
      ),
    );
  }
}

/// Custom painter for drawing measurements on DICOM images
class MeasurementPainter extends CustomPainter {
  final List<Measurement> measurements;
  final MeasurementType? activeTool;
  final List<MeasurementPoint> currentPoints;

  MeasurementPainter({
    required this.measurements,
    this.activeTool,
    required this.currentPoints,
  });

  @override
  void paint(Canvas canvas, Size size) {
    // Draw completed measurements
    for (final measurement in measurements) {
      _drawMeasurement(canvas, measurement, isActive: false);
    }

    // Draw current measurement being created
    if (activeTool != null && currentPoints.isNotEmpty) {
      _drawCurrentMeasurement(canvas);
    }
  }

  void _drawMeasurement(Canvas canvas, Measurement measurement, {required bool isActive}) {
    final color = isActive
        ? Measurement.getTypeColor(measurement.type)
        : Measurement.getTypeColor(measurement.type).withValues(alpha: 0.7);

    switch (measurement.type) {
      case MeasurementType.distance:
        _drawDistance(canvas, measurement.points, color, measurement.label);
        break;
      case MeasurementType.area:
        _drawArea(canvas, measurement.points, color, measurement.label);
        break;
      case MeasurementType.angle:
        _drawAngle(canvas, measurement.points, color, measurement.label);
        break;
      case MeasurementType.circle:
        _drawCircle(canvas, measurement.points, color, measurement.label);
        break;
    }
  }

  void _drawCurrentMeasurement(Canvas canvas) {
    if (activeTool == null) return;

    final color = Measurement.getTypeColor(activeTool!);

    // Draw based on active tool type
    switch (activeTool!) {
      case MeasurementType.distance:
        if (currentPoints.isNotEmpty) {
          _drawDistance(canvas, currentPoints, color, 'Measuring...');
        }
        break;
      case MeasurementType.area:
        if (currentPoints.length >= 2) {
          _drawArea(canvas, currentPoints, color, 'Measuring...');
        }
        break;
      case MeasurementType.angle:
        if (currentPoints.isNotEmpty) {
          _drawAngle(canvas, currentPoints, color, 'Measuring...');
        }
        break;
      case MeasurementType.circle:
        if (currentPoints.isNotEmpty) {
          _drawCircle(canvas, currentPoints, color, 'Measuring...');
        }
        break;
    }
  }

  void _drawDistance(Canvas canvas, List<MeasurementPoint> points, Color color, String label) {
    if (points.length < 2) {
      // Just draw the first point
      if (points.isNotEmpty) {
        _drawPoint(canvas, points[0].toOffset(), color);
      }
      return;
    }

    final paint = Paint()
      ..color = color
      ..strokeWidth = 2.0
      ..style = PaintingStyle.stroke;

    final p1 = points[0].toOffset();
    final p2 = points[1].toOffset();

    // Draw line
    canvas.drawLine(p1, p2, paint);

    // Draw endpoints
    _drawPoint(canvas, p1, color);
    _drawPoint(canvas, p2, color);

    // Draw label at midpoint
    final midpoint = Offset((p1.dx + p2.dx) / 2, (p1.dy + p2.dy) / 2);
    _drawLabel(canvas, label, midpoint, color);
  }

  void _drawArea(Canvas canvas, List<MeasurementPoint> points, Color color, String label) {
    if (points.length < 2) {
      if (points.isNotEmpty) {
        _drawPoint(canvas, points[0].toOffset(), color);
      }
      return;
    }

    // Draw polygon
    final paint = Paint()
      ..color = color.withValues(alpha: 0.3)
      ..style = PaintingStyle.fill;

    final outlinePaint = Paint()
      ..color = color
      ..strokeWidth = 2.0
      ..style = PaintingStyle.stroke;

    final path = Path();
    path.moveTo(points[0].x, points[0].y);
    for (int i = 1; i < points.length; i++) {
      path.lineTo(points[i].x, points[i].y);
    }
    path.close();

    // Draw filled area
    canvas.drawPath(path, paint);
    // Draw outline
    canvas.drawPath(path, outlinePaint);

    // Draw vertices
    for (final point in points) {
      _drawPoint(canvas, point.toOffset(), color);
    }

    // Draw label at centroid
    final centroid = _calculateCentroid(points);
    _drawLabel(canvas, label, centroid, color);
  }

  void _drawAngle(Canvas canvas, List<MeasurementPoint> points, Color color, String label) {
    if (points.isEmpty) return;

    // Draw points
    for (final point in points) {
      _drawPoint(canvas, point.toOffset(), color);
    }

    if (points.length < 2) return;

    final paint = Paint()
      ..color = color
      ..strokeWidth = 2.0
      ..style = PaintingStyle.stroke;

    // Draw first line (point 0 to point 1 - vertex)
    canvas.drawLine(points[0].toOffset(), points[1].toOffset(), paint);

    if (points.length < 3) return;

    // Draw second line (vertex to point 2)
    canvas.drawLine(points[1].toOffset(), points[2].toOffset(), paint);

    // Draw angle arc at vertex
    final vertex = points[1].toOffset();
    final v1 = points[0].toOffset() - vertex;
    final v2 = points[2].toOffset() - vertex;

    // Calculate angle
    final angle1 = v1.direction;
    final angle2 = v2.direction;
    var sweepAngle = angle2 - angle1;
    
    // Normalize sweep angle to [0, 2π]
    while (sweepAngle < 0) {
      sweepAngle += 2 * 3.14159;
    }
    while (sweepAngle > 2 * 3.14159) {
      sweepAngle -= 2 * 3.14159;
    }

    // Draw arc
    const radius = 30.0;
    final rect = Rect.fromCircle(center: vertex, radius: radius);
    canvas.drawArc(rect, angle1, sweepAngle, false, paint);

    // Draw label near vertex
    _drawLabel(canvas, label, vertex + const Offset(40, -20), color);
  }

  void _drawCircle(Canvas canvas, List<MeasurementPoint> points, Color color, String label) {
    if (points.isEmpty) return;

    final center = points[0].toOffset();
    _drawPoint(canvas, center, color);

    if (points.length < 2) return;

    final edge = points[1].toOffset();
    final radius = (edge - center).distance;

    // Draw circle outline
    final paint = Paint()
      ..color = color
      ..strokeWidth = 2.0
      ..style = PaintingStyle.stroke;

    canvas.drawCircle(center, radius, paint);

    // Draw radius line
    canvas.drawLine(center, edge, paint);

    // Draw edge point
    _drawPoint(canvas, edge, color);

    // Draw cross at center
    const crossSize = 8.0;
    canvas.drawLine(
      Offset(center.dx - crossSize, center.dy),
      Offset(center.dx + crossSize, center.dy),
      paint,
    );
    canvas.drawLine(
      Offset(center.dx, center.dy - crossSize),
      Offset(center.dx, center.dy + crossSize),
      paint,
    );

    // Draw label
    final labelPos = center + Offset(0, -radius - 20);
    _drawLabel(canvas, label, labelPos, color);
  }

  void _drawPoint(Canvas canvas, Offset position, Color color) {
    // Outer circle
    final outerPaint = Paint()
      ..color = Colors.white
      ..style = PaintingStyle.fill;
    canvas.drawCircle(position, 6, outerPaint);

    // Inner circle
    final innerPaint = Paint()
      ..color = color
      ..style = PaintingStyle.fill;
    canvas.drawCircle(position, 4, innerPaint);
  }

  void _drawLabel(Canvas canvas, String text, Offset position, Color color) {
    final textSpan = TextSpan(
      text: text,
      style: TextStyle(
        color: Colors.white,
        fontSize: 14,
        fontWeight: FontWeight.bold,
        shadows: [
          Shadow(
            color: Colors.black.withValues(alpha: 0.8),
            offset: const Offset(1, 1),
            blurRadius: 3,
          ),
        ],
      ),
    );

    final textPainter = TextPainter(
      text: textSpan,
      textDirection: TextDirection.ltr,
    );

    textPainter.layout();

    // Draw background
    final bgRect = Rect.fromLTWH(
      position.dx - textPainter.width / 2 - 4,
      position.dy - textPainter.height / 2 - 2,
      textPainter.width + 8,
      textPainter.height + 4,
    );

    final bgPaint = Paint()
      ..color = color.withValues(alpha: 0.9)
      ..style = PaintingStyle.fill;

    canvas.drawRRect(
      RRect.fromRectAndRadius(bgRect, const Radius.circular(4)),
      bgPaint,
    );

    // Draw text
    textPainter.paint(
      canvas,
      Offset(
        position.dx - textPainter.width / 2,
        position.dy - textPainter.height / 2,
      ),
    );
  }

  Offset _calculateCentroid(List<MeasurementPoint> points) {
    double x = 0;
    double y = 0;
    for (final point in points) {
      x += point.x;
      y += point.y;
    }
    return Offset(x / points.length, y / points.length);
  }

  @override
  bool shouldRepaint(MeasurementPainter oldDelegate) {
    return measurements != oldDelegate.measurements ||
        activeTool != oldDelegate.activeTool ||
        currentPoints != oldDelegate.currentPoints;
  }
}
