import 'dart:convert';
import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import '../models/dicom_image.dart';
import '../services/dicom_processing_service.dart';
import '../services/gcp_storage_service.dart';

class DicomProvider with ChangeNotifier {
  final List<DicomImage> _uploadedImages = [];
  final DicomProcessingService _processingService = DicomProcessingService();
  GCPStorageService? _storageService;
  
  bool _isLoading = false;
  String? _error;
  DicomImage? _selectedImage;

  List<DicomImage> get uploadedImages => List.unmodifiable(_uploadedImages);
  bool get isLoading => _isLoading;
  String? get error => _error;
  DicomImage? get selectedImage => _selectedImage;

  /// Initialize GCP Storage service
  Future<void> initializeGCPStorage() async {
    try {
      // Load GCP configuration from assets
      final configJson = await rootBundle.loadString('assets/gcp_config.json');
      final config = json.decode(configJson);
      
      _storageService = GCPStorageService(
        projectId: config['project_id'] as String,
        bucketName: config['bucket_name'] as String,
      );
      
      if (kDebugMode) {
        debugPrint('✅ GCP Storage initialized');
        debugPrint('📦 Bucket: ${config['bucket_name']}');
      }
    } catch (e) {
      if (kDebugMode) {
        debugPrint('❌ Failed to initialize GCP Storage: $e');
      }
      _error = 'Failed to initialize cloud storage: $e';
    }
  }

  /// Upload and process DICOM file
  Future<void> uploadDicomFile({
    required Uint8List fileBytes,
    required String fileName,
  }) async {
    _isLoading = true;
    _error = null;
    notifyListeners();

    try {
      if (kDebugMode) {
        debugPrint('📤 Starting DICOM upload: $fileName');
      }

      // Process DICOM file
      final dicomImage = await _processingService.processDicomFile(
        fileBytes: fileBytes,
        fileName: fileName,
      );

      if (dicomImage == null) {
        throw Exception('Failed to process DICOM file');
      }

      // Upload to GCP Storage with metadata for organized storage
      if (_storageService != null) {
        final gcpUrl = await _storageService!.uploadDicomFile(
          fileBytes: fileBytes,
          fileName: fileName,
          contentType: 'application/dicom',
          patientName: dicomImage.metadata.patientName,
          modality: dicomImage.metadata.modality,
        );

        if (gcpUrl != null) {
          final updatedImage = dicomImage.copyWith(gcpUrl: gcpUrl);
          _uploadedImages.insert(0, updatedImage);
          _selectedImage = updatedImage;
          
          if (kDebugMode) {
            debugPrint('✅ DICOM file uploaded successfully');
            debugPrint('🔗 GCP URL: $gcpUrl');
          }
        } else {
          // Add image without GCP URL if upload fails
          _uploadedImages.insert(0, dicomImage);
          _selectedImage = dicomImage;
          _error = 'Image processed but cloud upload failed';
        }
      } else {
        // Add image without GCP URL if storage not initialized
        _uploadedImages.insert(0, dicomImage);
        _selectedImage = dicomImage;
      }

      _isLoading = false;
      notifyListeners();
    } catch (e) {
      if (kDebugMode) {
        debugPrint('❌ Upload error: $e');
      }
      _error = 'Upload failed: $e';
      _isLoading = false;
      notifyListeners();
    }
  }

  /// Select image for viewing
  void selectImage(DicomImage image) {
    _selectedImage = image;
    notifyListeners();
  }

  /// Add pathology annotation to selected image
  void addPathology(PathologyAnnotation pathology) {
    if (_selectedImage != null) {
      final index = _uploadedImages.indexWhere((img) => img.id == _selectedImage!.id);
      if (index != -1) {
        final updatedPathologies = [..._selectedImage!.pathologies, pathology];
        final updatedImage = _selectedImage!.copyWith(pathologies: updatedPathologies);
        _uploadedImages[index] = updatedImage;
        _selectedImage = updatedImage;
        notifyListeners();
      }
    }
  }

  /// Remove pathology annotation
  void removePathology(String pathologyId) {
    if (_selectedImage != null) {
      final index = _uploadedImages.indexWhere((img) => img.id == _selectedImage!.id);
      if (index != -1) {
        final updatedPathologies = _selectedImage!.pathologies
            .where((p) => p.id != pathologyId)
            .toList();
        final updatedImage = _selectedImage!.copyWith(pathologies: updatedPathologies);
        _uploadedImages[index] = updatedImage;
        _selectedImage = updatedImage;
        notifyListeners();
      }
    }
  }

  /// Clear error message
  void clearError() {
    _error = null;
    notifyListeners();
  }

  /// Delete image
  Future<void> deleteImage(String imageId) async {
    try {
      final index = _uploadedImages.indexWhere((img) => img.id == imageId);
      if (index != -1) {
        _uploadedImages.removeAt(index);
        if (_selectedImage?.id == imageId) {
          _selectedImage = null;
        }
        notifyListeners();
      }
    } catch (e) {
      if (kDebugMode) {
        debugPrint('❌ Delete error: $e');
      }
    }
  }
}
