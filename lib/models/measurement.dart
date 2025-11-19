import 'dart:ui';

/// Measurement types supported by RadCert
enum MeasurementType {
  distance,  // Ruler tool (2 points)
  area,      // Polygon area (3+ points)
  angle,     // Angle measurement (3 points)
  circle,    // Circle/nodule (2 points: center + edge)
}

/// Point in image coordinates
class MeasurementPoint {
  final double x;
  final double y;

  MeasurementPoint({required this.x, required this.y});

  Map<String, dynamic> toJson() => {'x': x, 'y': y};

  factory MeasurementPoint.fromJson(Map<String, dynamic> json) {
    return MeasurementPoint(
      x: (json['x'] as num).toDouble(),
      y: (json['y'] as num).toDouble(),
    );
  }

  Offset toOffset() => Offset(x, y);
}

/// Clinical measurement result with real-world units
class Measurement {
  final String id;
  final MeasurementType type;
  final List<MeasurementPoint> points;
  final double value;           // Primary value (mm for distance, mm² for area, degrees for angle)
  final String unit;            // Unit of measurement
  final String label;           // Display label (e.g., "15.3 mm (1.5 cm)")
  final DateTime timestamp;
  final String? dicomUrl;
  final double? pixelSpacing;   // mm per pixel
  
  // Type-specific fields
  final double? valueCm;        // For distance: value in cm
  final double? valueCm2;       // For area: value in cm²
  final double? diameter;       // For circle: diameter in mm
  final double? radius;         // For circle: radius in mm
  final double? area;           // For circle: area in mm²
  final double? areaCm2;        // For circle: area in cm²
  final double? angleRadians;   // For angle: value in radians

  Measurement({
    required this.id,
    required this.type,
    required this.points,
    required this.value,
    required this.unit,
    required this.label,
    required this.timestamp,
    this.dicomUrl,
    this.pixelSpacing,
    this.valueCm,
    this.valueCm2,
    this.diameter,
    this.radius,
    this.area,
    this.areaCm2,
    this.angleRadians,
  });

  /// Create measurement from backend response
  factory Measurement.fromJson(Map<String, dynamic> json) {
    final typeStr = json['type'] as String;
    final type = MeasurementType.values.firstWhere(
      (e) => e.toString().split('.').last == typeStr,
      orElse: () => MeasurementType.distance,
    );

    final pointsList = json['points'] as List;
    final points = pointsList
        .map((p) => MeasurementPoint.fromJson(p as Map<String, dynamic>))
        .toList();

    return Measurement(
      id: json['id'] ?? DateTime.now().millisecondsSinceEpoch.toString(),
      type: type,
      points: points,
      value: (json['value'] as num).toDouble(),
      unit: json['unit'] as String,
      label: json['label'] as String,
      timestamp: json['timestamp'] != null
          ? DateTime.parse(json['timestamp'])
          : DateTime.now(),
      dicomUrl: json['dicom_url'] as String?,
      pixelSpacing: json['pixel_spacing'] != null
          ? (json['pixel_spacing'] as num).toDouble()
          : null,
      valueCm: json['value_cm'] != null
          ? (json['value_cm'] as num).toDouble()
          : null,
      valueCm2: json['value_cm2'] != null
          ? (json['value_cm2'] as num).toDouble()
          : null,
      diameter: json['diameter'] != null
          ? (json['diameter'] as num).toDouble()
          : null,
      radius: json['radius'] != null
          ? (json['radius'] as num).toDouble()
          : null,
      area: json['area'] != null ? (json['area'] as num).toDouble() : null,
      areaCm2: json['area_cm2'] != null
          ? (json['area_cm2'] as num).toDouble()
          : null,
      angleRadians: json['angle_radians'] != null
          ? (json['angle_radians'] as num).toDouble()
          : null,
    );
  }

  Map<String, dynamic> toJson() {
    return {
      'id': id,
      'type': type.toString().split('.').last,
      'points': points.map((p) => p.toJson()).toList(),
      'value': value,
      'unit': unit,
      'label': label,
      'timestamp': timestamp.toIso8601String(),
      'dicom_url': dicomUrl,
      'pixel_spacing': pixelSpacing,
      'value_cm': valueCm,
      'value_cm2': valueCm2,
      'diameter': diameter,
      'radius': radius,
      'area': area,
      'area_cm2': areaCm2,
      'angle_radians': angleRadians,
    };
  }

  /// Get icon for measurement type
  static String getTypeIcon(MeasurementType type) {
    switch (type) {
      case MeasurementType.distance:
        return '📏';
      case MeasurementType.area:
        return '📐';
      case MeasurementType.angle:
        return '📊';
      case MeasurementType.circle:
        return '⭕';
    }
  }

  /// Get color for measurement type
  static Color getTypeColor(MeasurementType type) {
    switch (type) {
      case MeasurementType.distance:
        return const Color(0xFF2196F3); // Blue
      case MeasurementType.area:
        return const Color(0xFF4CAF50); // Green
      case MeasurementType.angle:
        return const Color(0xFFFF9800); // Orange
      case MeasurementType.circle:
        return const Color(0xFF9C27B0); // Purple
    }
  }

  /// Get display name for measurement type
  static String getTypeName(MeasurementType type) {
    switch (type) {
      case MeasurementType.distance:
        return 'Distance';
      case MeasurementType.area:
        return 'Area';
      case MeasurementType.angle:
        return 'Angle';
      case MeasurementType.circle:
        return 'Circle';
    }
  }
}
