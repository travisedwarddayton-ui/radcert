import 'dart:convert';
import 'package:flutter/foundation.dart';
import 'package:http/http.dart' as http;
import '../models/measurement.dart';
import '../config/api_config.dart';

/// Service for calculating professional-grade clinical measurements
class MeasurementService {
  // Measurement service endpoint (environment-aware)
  String get _measurementEndpoint => ApiConfig.measurementEndpoint;
  
  /// Calculate measurement using DICOM-calibrated pixel spacing
  Future<Measurement?> calculateMeasurement({
    required MeasurementType type,
    required List<MeasurementPoint> points,
    required String dicomUrl,
  }) async {
    try {
      if (kDebugMode) {
        debugPrint('📏 Calculating ${type.toString().split('.').last} measurement');
        debugPrint('📍 Points: ${points.length}');
      }
      
      // Validate point count for measurement type
      final requiredPoints = _getRequiredPointCount(type);
      if (points.length < requiredPoints) {
        throw Exception(
          'Insufficient points: ${type.toString().split('.').last} requires $requiredPoints points'
        );
      }
      
      final response = await http.post(
        Uri.parse(_measurementEndpoint),
        headers: {'Content-Type': 'application/json'},
        body: json.encode({
          'type': type.toString().split('.').last,
          'points': points.map((p) => p.toJson()).toList(),
          'dicom_url': dicomUrl,
        }),
      ).timeout(
        const Duration(seconds: 30),
        onTimeout: () {
          if (kDebugMode) {
            debugPrint('⏱️ Measurement calculation timeout');
          }
          throw Exception('Measurement calculation timeout');
        },
      );
      
      if (kDebugMode) {
        debugPrint('📡 Measurement response status: ${response.statusCode}');
      }
      
      if (response.statusCode == 200) {
        final responseData = json.decode(response.body);
        
        if (responseData['success'] == true) {
          final measurementData = responseData['measurement'] as Map<String, dynamic>;
          
          // Add unique ID and ensure timestamp
          measurementData['id'] = DateTime.now().millisecondsSinceEpoch.toString();
          if (!measurementData.containsKey('timestamp')) {
            measurementData['timestamp'] = DateTime.now().toIso8601String();
          }
          
          final measurement = Measurement.fromJson(measurementData);
          
          if (kDebugMode) {
            debugPrint('✅ Measurement calculated successfully');
            debugPrint('📊 Result: ${measurement.label}');
            if (measurement.pixelSpacing != null) {
              debugPrint('🔍 Pixel spacing: ${measurement.pixelSpacing} mm/pixel');
            }
          }
          
          return measurement;
        } else {
          if (kDebugMode) {
            debugPrint('❌ Measurement failed: ${responseData['error']}');
          }
          return null;
        }
      }
      
      if (kDebugMode) {
        debugPrint('❌ Measurement failed with status: ${response.statusCode}');
        debugPrint('Response: ${response.body}');
      }
      return null;
      
    } catch (e, stackTrace) {
      if (kDebugMode) {
        debugPrint('❌ Measurement error: $e');
        debugPrint('Stack trace: $stackTrace');
      }
      return null;
    }
  }
  
  /// Get minimum required point count for measurement type
  int _getRequiredPointCount(MeasurementType type) {
    switch (type) {
      case MeasurementType.distance:
        return 2;
      case MeasurementType.area:
        return 3;
      case MeasurementType.angle:
        return 3;
      case MeasurementType.circle:
        return 2;
    }
  }
  
  /// Get instructions for measurement type
  static String getInstructions(MeasurementType type, int currentPoints) {
    switch (type) {
      case MeasurementType.distance:
        if (currentPoints == 0) return 'Tap to set start point';
        if (currentPoints == 1) return 'Tap to set end point';
        return 'Distance measurement complete';
      
      case MeasurementType.area:
        if (currentPoints == 0) return 'Tap to set first vertex';
        if (currentPoints == 1) return 'Tap to set second vertex';
        if (currentPoints == 2) return 'Tap to set third vertex (minimum)';
        return 'Tap to add more vertices, or complete';
      
      case MeasurementType.angle:
        if (currentPoints == 0) return 'Tap to set first point';
        if (currentPoints == 1) return 'Tap to set vertex (angle point)';
        if (currentPoints == 2) return 'Tap to set third point';
        return 'Angle measurement complete';
      
      case MeasurementType.circle:
        if (currentPoints == 0) return 'Tap to set center point';
        if (currentPoints == 1) return 'Tap to set edge point';
        return 'Circle measurement complete';
    }
  }
}
