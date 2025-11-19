import 'dart:convert';
import 'package:http/http.dart' as http;
import 'package:flutter/foundation.dart';
import '../config/api_config.dart';

class GCPStorageService {
  // Use proxy server for authenticated uploads (environment-aware)
  String get _uploadProxyEndpoint => ApiConfig.uploadProxyEndpoint;
  
  final String projectId;
  final String bucketName;
  
  GCPStorageService({
    required this.projectId,
    required this.bucketName,
  });

  /// Upload DICOM file to GCP Storage bucket via proxy with organized structure
  Future<String?> uploadDicomFile({
    required Uint8List fileBytes,
    required String fileName,
    required String contentType,
    String? patientName,
    String? modality,
  }) async {
    try {
      if (kDebugMode) {
        debugPrint('📤 Uploading file: $fileName');
        debugPrint('👤 Patient: ${patientName ?? "Unknown"}');
        debugPrint('📊 Modality: ${modality ?? "Unknown"}');
        debugPrint('📦 File size: ${fileBytes.length} bytes');
        debugPrint('🌐 Upload endpoint: $_uploadProxyEndpoint');
      }

      // Upload via proxy server
      final uploadUrl = Uri.parse(_uploadProxyEndpoint);

      // Prepare headers with metadata for organized storage
      final headers = {
        'Content-Type': contentType,
        'Content-Length': fileBytes.length.toString(),
        'X-Filename': fileName,
      };
      
      // Add optional metadata headers
      if (patientName != null && patientName.isNotEmpty) {
        headers['X-Patient-Name'] = patientName;
      }
      if (modality != null && modality.isNotEmpty) {
        headers['X-Modality'] = modality;
      }

      // Upload file via proxy
      final response = await http.post(
        uploadUrl,
        headers: headers,
        body: fileBytes,
      ).timeout(
        const Duration(seconds: 30),
        onTimeout: () {
          if (kDebugMode) {
            debugPrint('⏱️ Upload timeout after 30 seconds');
          }
          throw Exception('Upload timeout');
        },
      );

      if (kDebugMode) {
        debugPrint('📡 Response status: ${response.statusCode}');
        debugPrint('📄 Response body: ${response.body}');
      }

      if (response.statusCode == 200) {
        final responseData = json.decode(response.body);
        
        if (responseData['success'] == true) {
          final fileUrl = responseData['url'] as String;
          final organizedPath = responseData['filename'] as String?;
          
          if (kDebugMode) {
            debugPrint('✅ Upload successful!');
            debugPrint('📁 Organized path: $organizedPath');
            debugPrint('🔗 File URL: $fileUrl');
          }
          
          return fileUrl;
        } else {
          if (kDebugMode) {
            debugPrint('❌ Upload failed: ${responseData['error']}');
          }
          return null;
        }
      }
      
      if (kDebugMode) {
        debugPrint('❌ Upload failed with status: ${response.statusCode}');
        debugPrint('Response: ${response.body}');
      }
      return null;
    } catch (e, stackTrace) {
      if (kDebugMode) {
        debugPrint('❌ Upload error: $e');
        debugPrint('Stack trace: $stackTrace');
      }
      return null;
    }
  }

  /// List all DICOM files from GCP bucket
  Future<List<Map<String, dynamic>>> listDicomFiles() async {
    try {
      if (kDebugMode) {
        debugPrint('📋 Listing DICOM files from bucket: $bucketName');
        debugPrint('🌐 Calling endpoint: $_uploadProxyEndpoint/list');
      }

      // Call list endpoint via proxy
      final listUrl = Uri.parse('$_uploadProxyEndpoint/list');
      
      final response = await http.get(listUrl).timeout(
        const Duration(seconds: 30),
      );

      if (kDebugMode) {
        debugPrint('📡 Response status: ${response.statusCode}');
        debugPrint('📄 Response body length: ${response.body.length}');
      }

      if (response.statusCode == 200) {
        final responseData = json.decode(response.body);
        
        if (kDebugMode) {
          debugPrint('✅ Response decoded successfully');
          debugPrint('📊 Success flag: ${responseData['success']}');
        }
        
        if (responseData['success'] == true) {
          final files = responseData['files'] as List<dynamic>;
          
          if (kDebugMode) {
            debugPrint('✅ Found ${files.length} DICOM files in bucket');
            if (files.isNotEmpty) {
              debugPrint('📝 Sample file: ${files.first['name']} - Patient: ${files.first['patient_name']}');
            }
          }
          
          return files.map((file) => {
            'name': file['name'] as String,
            'url': file['url'] as String,
            'size': file['size'] as int,
            'created': file['created'] as String,
            'patient_name': file['patient_name'] as String?,
            'modality': file['modality'] as String?,
          }).toList();
        }
      }
      
      if (kDebugMode) {
        debugPrint('❌ Failed to list files: ${response.statusCode}');
        debugPrint('❌ Response body: ${response.body.substring(0, 200)}');
      }
      return [];
    } catch (e, stackTrace) {
      if (kDebugMode) {
        debugPrint('❌ Error listing files: $e');
        debugPrint('❌ Stack trace: $stackTrace');
      }
      return [];
    }
  }

  /// Get public URL for uploaded file
  String getFileUrl(String fileName) {
    return 'https://storage.googleapis.com/$bucketName/$fileName';
  }

  /// Delete file from bucket
  Future<bool> deleteFile(String fileName) async {
    try {
      final deleteUrl = Uri.parse(
        'https://storage.googleapis.com/storage/v1/b/$bucketName/o/$fileName'
      );

      final response = await http.delete(deleteUrl);

      if (response.statusCode == 204) {
        if (kDebugMode) {
          debugPrint('✅ File deleted: $fileName');
        }
        return true;
      } else {
        if (kDebugMode) {
          debugPrint('❌ Delete failed: ${response.statusCode}');
        }
        return false;
      }
    } catch (e) {
      if (kDebugMode) {
        debugPrint('❌ Delete error: $e');
      }
      return false;
    }
  }
}
