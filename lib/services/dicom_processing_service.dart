import 'dart:convert';
import 'package:flutter/foundation.dart';
import 'package:http/http.dart' as http;
import '../models/dicom_image.dart';
import 'package:image/image.dart' as img;

class DicomProcessingService {
  static const String _dicomConverterEndpoint = 'https://8081-igw9baqavkkwm9ak1zoyy-5c13a017.sandbox.novita.ai';

  /// Parse DICOM file and extract metadata
  Future<DicomImage?> processDicomFile({
    required Uint8List fileBytes,
    required String fileName,
  }) async {
    try {
      if (kDebugMode) {
        debugPrint('🔍 Processing DICOM file: $fileName');
      }

      // Check if it's a DICOM file by looking for DICOM magic bytes
      if (fileBytes.length > 132 && 
          String.fromCharCodes(fileBytes.sublist(128, 132)) == 'DICM') {
        // This is a DICOM file - use converter service
        if (kDebugMode) {
          debugPrint('✅ DICOM file detected, converting to viewable image...');
        }
        
        return await _convertDicomFile(fileBytes, fileName);
      } else {
        // Not a DICOM file, treat as regular image
        if (kDebugMode) {
          debugPrint('ℹ️ Not a DICOM file, processing as regular image');
        }
        return _processAsRegularImage(fileBytes, fileName);
      }
    } catch (e) {
      if (kDebugMode) {
        debugPrint('❌ Error processing DICOM: $e');
      }
      
      // If DICOM parsing fails, treat as regular image
      return _processAsRegularImage(fileBytes, fileName);
    }
  }

  /// Convert DICOM file using backend service
  Future<DicomImage?> _convertDicomFile(Uint8List fileBytes, String fileName) async {
    try {
      if (kDebugMode) {
        debugPrint('📤 Sending DICOM to converter service...');
      }

      final response = await http.post(
        Uri.parse(_dicomConverterEndpoint),
        headers: {
          'Content-Type': 'application/dicom',
        },
        body: fileBytes,
      ).timeout(const Duration(seconds: 30));

      if (response.statusCode == 200) {
        final responseData = json.decode(response.body);
        
        if (responseData['success'] == true) {
          // Convert hex string back to bytes
          final imageHex = responseData['imageData'] as String;
          final pngBytes = Uint8List.fromList(
            List.generate(
              imageHex.length ~/ 2,
              (i) => int.parse(imageHex.substring(i * 2, i * 2 + 2), radix: 16),
            ),
          );
          
          // Extract metadata
          final metadataJson = responseData['metadata'] as Map<String, dynamic>;
          final metadata = DicomMetadata(
            patientName: metadataJson['patientName'] as String?,
            patientId: metadataJson['patientId'] as String?,
            studyDate: metadataJson['studyDate'] as String?,
            modality: metadataJson['modality'] as String?,
            studyDescription: metadataJson['studyDescription'] as String?,
            seriesDescription: metadataJson['seriesDescription'] as String?,
            imageWidth: metadataJson['imageWidth'] as int?,
            imageHeight: metadataJson['imageHeight'] as int?,
          );
          
          if (kDebugMode) {
            debugPrint('✅ DICOM converted successfully');
            debugPrint('   PNG size: ${pngBytes.length} bytes');
            debugPrint('   Modality: ${metadata.modality}');
          }
          
          return DicomImage(
            id: DateTime.now().millisecondsSinceEpoch.toString(),
            fileName: fileName,
            imageBytes: pngBytes,  // Use converted PNG bytes
            uploadedAt: DateTime.now(),
            metadata: metadata,
            pathologies: [],
          );
        }
      }
      
      if (kDebugMode) {
        debugPrint('❌ DICOM conversion failed: ${response.statusCode}');
        debugPrint('Response: ${response.body}');
      }
      return null;
    } catch (e) {
      if (kDebugMode) {
        debugPrint('❌ DICOM conversion error: $e');
      }
      return null;
    }
  }

  /// Process file as regular image if DICOM parsing fails
  Future<DicomImage?> _processAsRegularImage(
    Uint8List fileBytes,
    String fileName,
  ) async {
    try {
      // Try to decode as regular image
      final image = img.decodeImage(fileBytes);
      
      if (image == null) {
        if (kDebugMode) {
          debugPrint('❌ Cannot decode image');
        }
        return null;
      }

      final metadata = DicomMetadata(
        imageWidth: image.width,
        imageHeight: image.height,
        modality: 'Image',
      );

      return DicomImage(
        id: DateTime.now().millisecondsSinceEpoch.toString(),
        fileName: fileName,
        imageBytes: fileBytes,
        uploadedAt: DateTime.now(),
        metadata: metadata,
        pathologies: [],
      );
    } catch (e) {
      if (kDebugMode) {
        debugPrint('❌ Error processing as image: $e');
      }
      return null;
    }
  }

  /// Detect potential pathologies (mock implementation for demo)
  List<PathologyAnnotation> detectPathologies(DicomImage dicomImage) {
    // This is a mock implementation
    // In production, this would use ML models or AI services
    
    final mockPathologies = <PathologyAnnotation>[];
    
    // Simulate pathology detection based on modality
    if (dicomImage.metadata.modality?.contains('CT') ?? false) {
      mockPathologies.add(
        PathologyAnnotation(
          id: '1',
          type: 'Potential Finding',
          description: 'Area of increased density detected',
          confidence: 0.75,
          severity: 'Moderate',
        ),
      );
    }

    return mockPathologies;
  }

  /// Convert DICOM image to displayable format
  Future<Uint8List?> convertToDisplayFormat(Uint8List dicomBytes) async {
    try {
      // Try to decode the image directly
      final image = img.decodeImage(dicomBytes);
      
      if (image != null) {
        // Convert to PNG for display
        return Uint8List.fromList(img.encodePng(image));
      }
      
      // If direct decode fails, return original bytes
      return dicomBytes;
    } catch (e) {
      if (kDebugMode) {
        debugPrint('⚠️ Image conversion warning: $e');
      }
      return dicomBytes;
    }
  }
}
