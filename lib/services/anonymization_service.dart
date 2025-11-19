import 'dart:convert';
import 'dart:typed_data';
import 'package:http/http.dart' as http;
import 'package:flutter/foundation.dart';

class AnonymizationService {
  // Anonymization service endpoint
  static const String _anonymizationEndpoint = 
      'https://8086-igw9baqavkkwm9ak1zoyy-0e616f0a.sandbox.novita.ai';
  
  /// Anonymize DICOM file: detect and redact patient name on image, strip metadata
  Future<Map<String, dynamic>?> anonymizeDicom({
    required String dicomUrl,
  }) async {
    try {
      if (kDebugMode) {
        debugPrint('🔒 Starting anonymization for: $dicomUrl');
      }
      
      final response = await http.post(
        Uri.parse(_anonymizationEndpoint),
        headers: {'Content-Type': 'application/json'},
        body: json.encode({
          'dicom_url': dicomUrl,
        }),
      ).timeout(
        const Duration(seconds: 60),  // Longer timeout for OCR processing
        onTimeout: () {
          if (kDebugMode) {
            debugPrint('⏱️ Anonymization timeout after 60 seconds');
          }
          throw Exception('Anonymization timeout');
        },
      );
      
      if (kDebugMode) {
        debugPrint('📡 Anonymization response status: ${response.statusCode}');
      }
      
      if (response.statusCode == 200) {
        final responseData = json.decode(response.body);
        
        if (responseData['success'] == true) {
          final anonymizedUrl = responseData['anonymized_url'] as String;
          final textRegionsFound = responseData['text_regions_found'] as int;
          final previewImage = responseData['preview_image'] as String;
          final textDetected = responseData['text_detected'] as List<dynamic>;
          
          if (kDebugMode) {
            debugPrint('✅ Anonymization successful!');
            debugPrint('📁 Anonymized URL: $anonymizedUrl');
            debugPrint('🔍 Text regions found and redacted: $textRegionsFound');
            debugPrint('📝 Text detected: ${textDetected.join(", ")}');
          }
          
          return {
            'anonymized_url': anonymizedUrl,
            'anonymized_path': responseData['anonymized_path'],
            'preview_image': base64.decode(previewImage),
            'text_regions_found': textRegionsFound,
            'text_detected': textDetected,
          };
        } else {
          if (kDebugMode) {
            debugPrint('❌ Anonymization failed: ${responseData['error']}');
          }
          return null;
        }
      }
      
      if (kDebugMode) {
        debugPrint('❌ Anonymization failed with status: ${response.statusCode}');
        debugPrint('Response: ${response.body}');
      }
      return null;
      
    } catch (e, stackTrace) {
      if (kDebugMode) {
        debugPrint('❌ Anonymization error: $e');
        debugPrint('Stack trace: $stackTrace');
      }
      return null;
    }
  }
  
  /// Download anonymized DICOM file as bytes
  Future<Uint8List?> downloadAnonymizedDicom(String anonymizedUrl) async {
    try {
      if (kDebugMode) {
        debugPrint('📥 Downloading anonymized DICOM: $anonymizedUrl');
      }
      
      // Use download proxy for authenticated access
      final downloadProxyUrl = 'https://8080-igw9baqavkkwm9ak1zoyy-0e616f0a.sandbox.novita.ai';
      final filePath = anonymizedUrl.replaceFirst('https://storage.googleapis.com/dicom-eu/', '');
      
      final response = await http.get(
        Uri.parse('$downloadProxyUrl/download?file=$filePath'),
      ).timeout(const Duration(seconds: 30));
      
      if (response.statusCode == 200) {
        if (kDebugMode) {
          debugPrint('✅ Downloaded ${response.bodyBytes.length} bytes');
        }
        return response.bodyBytes;
      }
      
      if (kDebugMode) {
        debugPrint('❌ Download failed: ${response.statusCode}');
      }
      return null;
      
    } catch (e) {
      if (kDebugMode) {
        debugPrint('❌ Download error: $e');
      }
      return null;
    }
  }
}
